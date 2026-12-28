import 'dart:async';
import 'dart:isolate';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:sqflite/sqflite.dart';
import 'package:workmanager/workmanager.dart';

import '../depo/depo.dart';
import '../depo/modeller.dart';
import '../depo/veritabani.dart';
import '../hatirlatma.dart';
import '../yorum/anahtar.dart';
import '../yorum/gemini.dart';
import '../yorum/yorum_servisi.dart';
import 'icerik.dart';
import 'link.dart';
import 'tweet_okuyucu.dart';
import 'web_okuyucu.dart';
import 'youtube_okuyucu.dart';

/// Bekleyen tweetleri, web sayfalarını ve video bilgilerini sırayla okur.
class OkumaServisi {
  OkumaServisi(
    this._depo,
    this._okuyucu,
    this._sayfaOkuyucu, {
    this.videoOkuyucu = const YoutubeOkuyucu(),
    this.arkaPlan = false,
    this.topluArasi = const Duration(seconds: 1),
  });

  /// Bu kadar başarısız denemeden sonra (yaklaşık bir gün) vazgeçilir.
  static const enFazlaDeneme = 12;

  final Depo _depo;
  final TweetOkuyucu _okuyucu;
  final SayfaOkuyucu _sayfaOkuyucu;
  final VideoOkuyucu videoOkuyucu;

  /// Arka plan işi yalnızca internet varken çalışır, bu yüzden oradaki
  /// başarısızlık sayılır. Uygulama açıkken internetsizlik sayılmaz.
  final bool arkaPlan;

  /// Toplu aktarılan linkler okunurken istekler arası.
  final Duration topluArasi;

  /// Android arka plan işini 10 dakikada keser. Okuma ve özet bunu paylaşır,
  /// kalan iş sonraki çalışmaya bırakılır.
  static const arkaPlanSuresi = Duration(minutes: 4);

  Future<bool>? _suren;
  var _yeniden = false;

  /// Bekleyen kalmadıysa true döner. Aynı anda iki kez çalışmaz.
  Future<bool> hepsiniOku() {
    if (_suren case final suren?) {
      _yeniden = true;
      return suren;
    }
    return _suren = _calis().whenComplete(() => _suren = null);
  }

  Future<bool> _calis() async {
    final gecen = Stopwatch()..start();
    do {
      _yeniden = false;
      // Sıradaki her seferinde yeniden seçilir: toplu aktarma sürerken
      // paylaşılan link öne geçsin.
      final denenen = <int>{};
      while (!arkaPlan || gecen.elapsed < arkaPlanSuresi) {
        final n = _depo.okunacaklar
            .where((n) => !denenen.contains(n.id))
            .firstOrNull;
        if (n == null) break;
        denenen.add(n.id);
        await _oku(n);
        // Tweet sunucusu ücretsiz ve ortak, yüzlerce istek art arda gitmesin.
        if (n.toplu != 0) await Future<void>.delayed(topluArasi);
      }
    } while (_yeniden);
    if (!arkaPlan) await _cevirileriTamamla();
    return _depo.okunacaklar.isEmpty;
  }

  /// Önceden kaydedilmiş yabancı tweetlerin Türkçesini ekler. Geçici hatada
  /// uygulamanın sonraki açılışında yeniden denenir.
  Future<void> _cevirileriTamamla() async {
    for (final n in _depo.ceviriBekleyenler) {
      try {
        final yeni = await _okuyucu.oku(n.anahtar!.replaceFirst('tweet:', ''));
        await _depo.ceviriYaz(n.id, yeni);
      } on KaliciHata {
        await _depo.ceviriYaz(n.id, null);
      } on GeciciHata {
        return;
      }
    }
  }

  Future<Icerik> _getir(Not n) => switch (n.tur) {
    Tur.web => _sayfaOkuyucu.oku(Uri.parse(n.link!)),
    Tur.youtube => videoOkuyucu.oku(n.anahtar!.replaceFirst('youtube:', '')),
    _ => _okuyucu.oku(n.anahtar!.replaceFirst('tweet:', '')),
  };

  Future<void> _oku(Not n) async {
    final notId = n.id;
    final web = n.tur != Tur.tweet;
    try {
      await _depo.okundu(notId, await _getir(n));
    } on KaliciHata catch (h) {
      await _depo.okunamadi(notId, h.neden);
    } on GeciciHata catch (h) {
      final sayilir = arkaPlan || !h.internetYok;
      final deneme = (_depo.not(notId)?.okuma?.deneme ?? 0) + (sayilir ? 1 : 0);
      if (deneme >= enFazlaDeneme) {
        await _depo.okunamadi(
          notId,
          web
              ? 'Siteye uzun süre ulaşılamadı.'
              : 'Tweet sunucusuna uzun süre ulaşılamadı.',
        );
      } else {
        await _depo.okumaBekliyor(
          notId,
          h.internetYok && !arkaPlan
              ? 'İnternet gelince kendiliğinden okunacak.'
              : web
              ? 'Site yanıt vermiyor, kendiliğinden yeniden denenecek.'
              : 'Tweet sunucusu yanıt vermiyor, kendiliğinden yeniden denenecek.',
          deneme: deneme,
        );
      }
    }
  }
}

const _isAdi = 'tweet-oku';
const _portAdi = 'kenarda-okundu';

/// Uygulama kapalıyken okumayı Android'e bırakır.
abstract final class ArkaPlan {
  static Future<void> hazirla() => Workmanager().initialize(arkaPlanGirisi);

  /// İnternet gelince çalışır. Başarısız olursa aralığı her seferinde ikiye
  /// katlar: 1, 2, 4, 8 dakika... en fazla 5 saat.
  /// Toplu aktarmada her nottan sonra çağrılır, arka arkaya kurulmaz.
  static DateTime? _sonPlan;

  static Future<void> planla() async {
    final once = _sonPlan;
    if (once != null &&
        DateTime.now().difference(once) < const Duration(seconds: 20)) {
      return;
    }
    _sonPlan = DateTime.now();
    await _planla();
  }

  static Future<void> _planla() => Workmanager().registerOneOffTask(
    _isAdi,
    _isAdi,
    // Uygulama açıkken okuma çoğu zaman bundan önce biter.
    initialDelay: const Duration(seconds: 15),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingWorkPolicy.replace,
    backoffPolicy: BackoffPolicy.exponential,
    backoffPolicyDelay: const Duration(minutes: 1),
  );

  static Future<void> iptal() {
    _sonPlan = null;
    return Workmanager().cancelByUniqueName(_isAdi);
  }

  /// Arka plan bir tweet okuyunca açık olan uygulamaya haber verir.
  static StreamSubscription<Object?> dinle(void Function() okundu) {
    final kapi = ReceivePort();
    IsolateNameServer.removePortNameMapping(_portAdi);
    IsolateNameServer.registerPortWithName(kapi.sendPort, _portAdi);
    return kapi.listen((_) => okundu());
  }
}

@pragma('vm:entry-point')
void arkaPlanGirisi() {
  Workmanager().executeTask((_, _) async {
    WidgetsFlutterBinding.ensureInitialized();
    // Uygulama da açık olabilir: ayrı bağlantı açılır, iş bitince kapatılır.
    final depo = await Depo.ac(
      await veritabaniAc(
        databaseFactory,
        '${await getDatabasesPath()}/$veritabaniDosyasi',
        tekOrnek: false,
      ),
    );
    try {
      // false dönünce Android aralığı açarak yeniden dener.
      final okundu = await OkumaServisi(
        depo,
        const FxTwitterOkuyucu(),
        const WebOkuyucu(),
        arkaPlan: true,
      ).hepsiniOku();
      final yorumlandi = await YorumServisi(
        depo,
        const GeminiYorumlayici(),
        const GuvenliAnahtarDeposu(),
        arkaPlan: true,
      ).hepsiniYorumla();
      // Özetten gelen başlık bildirimde de görünsün.
      await hatirlatmaYaz(depo, await getDatabasesPath());
      return okundu && yorumlandi;
    } finally {
      await depo.kapat();
      IsolateNameServer.lookupPortByName(_portAdi)?.send(null);
    }
  });
}
