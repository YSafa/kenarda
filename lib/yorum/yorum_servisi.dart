import '../depo/depo.dart';
import '../depo/modeller.dart';
import 'anahtar.dart';
import 'gemini.dart';
import 'hassas.dart';
import 'yorum.dart';

/// Okunmuş tweetleri, sayfaları ve videoları sırayla özetletir.
class YorumServisi {
  YorumServisi(
    this._depo,
    this._yorumlayici,
    this._anahtarlar, {
    this.arkaPlan = false,
    this.ara,
    this.sormaArasi = const Duration(seconds: 10),
  });

  static const enFazlaDeneme = 12;

  /// Ayrıntılı özetin günlük hakkı az ve hatalı istek de haktan düşer.
  static const enFazlaAyrintiliDeneme = 5;

  final Depo _depo;
  final Yorumlayici _yorumlayici;
  final AnahtarDeposu _anahtarlar;

  /// Bkz. OkumaServisi.arkaPlan.
  final bool arkaPlan;

  /// Testlerde verilir, yoksa [istekArasi].
  final Duration? ara;

  /// Ayrıntılı özetin bitip bitmediği bu aralıkla sorulur.
  final Duration sormaArasi;

  /// Android arka plan işini 10 dakikada keser, ondan önce bırakılır. İş
  /// Google'da sürer, sonraki açılışta sonucu alınır.
  static const _enUzunBekleme = Duration(minutes: 8);

  /// Bkz. OkumaServisi.arkaPlanSuresi.
  static const _arkaPlanSuresi = Duration(minutes: 4);

  static final _sonIstek = <bool, DateTime>{};

  /// Google'ın ücretsiz katmanda bir günde işlediği video süresi, 5 dakika
  /// payla.
  static const gunlukVideo = 8 * 3600 - 300;

  /// Toplu aktarılanlar günlük hakkın hepsini bitirmesin, kalanı yeni
  /// paylaşılanlara ayrılır (hızlı modelde günde 500 istek var).
  static const gunlukToplu = 300;
  static const gunlukTopluVideo = 5 * 3600;

  // Ayrıntılı özet dakikalarca sürer; yeni paylaşımlar onu beklemesin diye
  // iki sıra birbirinden bağımsız ilerler. Anahtar: ayrıntılı mı.
  final _suren = <bool, Future<bool>>{};
  final _yeniden = <bool>{};

  /// Yapılacak iş kalmadıysa true döner. Anahtar yoksa da true: anahtar
  /// girilene kadar yeniden denemenin anlamı yok.
  Future<bool> hepsiniYorumla() async {
    final bitti = await Future.wait([_sira(false), _sira(true)]);
    return bitti.every((b) => b);
  }

  Future<bool> _sira(bool ayrintili) {
    if (_suren[ayrintili] case final suren?) {
      _yeniden.add(ayrintili);
      return suren;
    }
    return _suren[ayrintili] = _calis(ayrintili).whenComplete(() {
      // remove işin kendisini döndürür; döndürülürse iş kendini bekler.
      _suren.remove(ayrintili);
    });
  }

  List<Not> _bekleyenler(bool ayrintili) => [
    for (final n in _depo.yorumlanacaklar)
      if (n.yorumIsi!.ayrintili == ayrintili) n,
  ];

  Future<bool> _calis(bool ayrintili) async {
    final gecen = Stopwatch()..start();
    final sinir = ayrintili ? Ayar.ayrintiliSinirGunu : Ayar.sinirGunu;
    do {
      _yeniden.remove(ayrintili);
      final anahtar = await _anahtarlar.oku();
      if (anahtar == null || _depo.ayar(Ayar.anahtarGecersiz) != null) {
        return true;
      }
      if (_bekleyenler(ayrintili).isEmpty) return true;
      if (_depo.ayar(sinir) == _kotaGunu(_depo.simdi())) return false;

      // Sıradaki her seferinde yeniden seçilir (bkz. OkumaServisi).
      final denenen = <int>{};
      while (!arkaPlan || gecen.elapsed < _arkaPlanSuresi) {
        final n = _bekleyenler(ayrintili)
            .where((n) => !denenen.contains(n.id) && _hakkiVar(n))
            .firstOrNull;
        if (n == null) break;
        denenen.add(n.id);
        if (!await _depo.yorumuSahiplen(n.id)) continue;
        if (!await _yorumla(n, anahtar)) return _bekleyenler(ayrintili).isEmpty;
      }
    } while (_yeniden.contains(ayrintili));
    return _bekleyenler(ayrintili).isEmpty;
  }

  /// Sıradakine geçilebilecekse true döner.
  Future<bool> _yorumla(Not n, String anahtar) async {
    final okuma = n.okuma!;
    final ayrintili = n.yorumIsi!.ayrintili;
    final icerik = gonderilecekMetin(okuma);
    if (hassasBilgi(icerik) case final tur?) {
      await _depo.yorumYapilamadi(
        n.id,
        'İçinde $tur gibi görünen bir metin var, Gemini\'ye gönderilmedi.',
        hassas: true,
      );
      return true;
    }
    final video = switch (okuma.video) {
      final v? => VideoGirdisi(n.anahtar!.replaceFirst('youtube:', ''), v.sure),
      null => null,
    };
    final videoSuresi = video?.sure ?? (video == null ? 0 : sormadanVideo);
    if (video != null &&
        n.yorumIsi!.islem == null &&
        _bugunkuVideo() + videoSuresi >
            (n.toplu == 0 ? gunlukVideo : gunlukTopluVideo)) {
      await _depo.yorumBekliyor(
        n.id,
        'Bugünkü 8 saatlik video hakkı doldu, özet yarın kendiliğinden '
        'hazırlanacak.',
      );
      return true;
    }
    try {
      final Yorum? yorum;
      if (ayrintili) {
        yorum = await _ayrintiliYorumla(n, anahtar, icerik, video, videoSuresi);
        if (yorum == null) return false;
      } else {
        await _siraBekle(ayrintili);
        yorum = await _yorumlayici.yorumla(
          anahtar: anahtar,
          icerik: icerik,
          gorseller: tweetGorselleri(okuma),
          konular: _depo.onerilebilirKonular,
          ilgiAlani: _depo.ayar(Ayar.ilgiAlani) ?? '',
          duzeltmeler: _depo.konuDuzeltmeleri(haric: n.id),
          video: video,
        );
        await _videoyuSay(videoSuresi);
        if (n.toplu != 0) {
          await _depo.ayarYaz(
            Ayar.topluSayaci,
            '${_kotaGunu(_depo.simdi())} ${_bugunkuToplu() + 1}',
          );
        }
      }
      await _depo.yorumYaz(n.id, yorum);
      return true;
    } on _BaskasiBitirdi {
      // Sonucu diğer taraf (uygulama veya arka plan işi) aldı.
      await _depo.yenile();
      return true;
    } on YorumKalici catch (h) {
      await _depo.yorumYapilamadi(n.id, h.neden);
      return true;
    } on AnahtarGecersiz {
      await _depo.ayarYaz(Ayar.anahtarGecersiz, '1');
      await _depo.yorumBekliyor(n.id, '');
      return false;
    } on GunlukSinirDoldu {
      await _depo.ayarYaz(
        ayrintili ? Ayar.ayrintiliSinirGunu : Ayar.sinirGunu,
        _kotaGunu(_depo.simdi()),
      );
      await _depo.yorumBekliyor(n.id, '', islemBitti: true);
      return false;
    } on YorumGecici catch (h) {
      final deneme =
          (n.yorumIsi?.deneme ?? 0) + (arkaPlan || !h.internetYok ? 1 : 0);
      if (deneme >= (ayrintili ? enFazlaAyrintiliDeneme : enFazlaDeneme)) {
        await _depo.yorumYapilamadi(
          n.id,
          ayrintili
              ? 'Ayrıntılı özet modeli çok yoğun, daha sonra yeniden dene.'
              : 'Gemini\'ye uzun süre ulaşılamadı.',
        );
        return true;
      }
      await _depo.yorumBekliyor(
        n.id,
        h.internetYok
            ? 'Özet internet gelince hazırlanacak.'
            : 'Gemini şu an yoğun, özet kendiliğinden yeniden denenecek.',
        deneme: deneme,
        islemBitti: !h.internetYok,
      );
      return !h.internetYok;
    }
  }

  /// Google'da başlatır veya önceden başlatılmışın sonucunu bekler. Bu
  /// çalışmada bitmediyse null döner.
  Future<Yorum?> _ayrintiliYorumla(
    Not n,
    String anahtar,
    String icerik,
    VideoGirdisi? video,
    int videoSuresi,
  ) async {
    var islem = n.yorumIsi!.islem;
    if (islem == null) {
      await _siraBekle(true);
      islem = await _yorumlayici.ayrintiliBaslat(
        anahtar: anahtar,
        icerik: icerik,
        gorseller: tweetGorselleri(n.okuma!),
        konular: _depo.onerilebilirKonular,
        ilgiAlani: _depo.ayar(Ayar.ilgiAlani) ?? '',
        duzeltmeler: _depo.konuDuzeltmeleri(haric: n.id),
        video: video,
      );
      await _depo.islemYaz(n.id, islem);
      await _videoyuSay(videoSuresi);
    } else {
      // Önceki denemeden kalan "internet yok" yazısı kalkar.
      await _depo.islemYaz(n.id, islem);
    }
    // Uygulama arkadayken Android bağlantıyı dondurur, dönünce ilk soru kopar.
    var kopma = 0;
    final gecen = Stopwatch()..start();
    while (true) {
      if (!await _depo.islemSuruyor(n.id, islem)) throw const _BaskasiBitirdi();
      try {
        final yorum = await _yorumlayici.ayrintiliSonuc(
          anahtar: anahtar,
          islem: islem,
          konular: _depo.onerilebilirKonular,
          video: video,
        );
        if (yorum != null) return yorum;
        kopma = 0;
      } on YorumHatasi catch (h) {
        // Diğer taraf sonucu alıp Google'dan sildirmiş olabilir.
        if (!await _depo.islemSuruyor(n.id, islem)) {
          throw const _BaskasiBitirdi();
        }
        final koptu = h is YorumGecici && h.internetYok;
        if (!koptu || ++kopma >= 3) rethrow;
      }
      if (gecen.elapsed > _enUzunBekleme) return null;
      await Future<void>.delayed(sormaArasi);
    }
  }

  Future<void> _videoyuSay(int sure) async {
    if (sure == 0) return;
    await _depo.ayarYaz(
      Ayar.videoKotasi,
      '${_kotaGunu(_depo.simdi())} ${_bugunkuVideo() + sure}',
    );
  }

  bool _hakkiVar(Not n) =>
      n.toplu == 0 || n.yorumIsi!.ayrintili || _bugunkuToplu() < gunlukToplu;

  int _bugunkuToplu() => _bugunku(Ayar.topluSayaci);

  /// Bugün özetletilen videoların toplam süresi, saniye.
  int _bugunkuVideo() => _bugunku(Ayar.videoKotasi);

  /// "gün sayı" biçimindeki sayacın bugünkü değeri.
  int _bugunku(Ayar ayar) {
    final kayit = _depo.ayar(ayar)?.split(' ');
    return kayit != null && kayit.first == _kotaGunu(_depo.simdi())
        ? int.parse(kayit.last)
        : 0;
  }

  Future<void> _siraBekle(bool ayrintili) async {
    final onceki = _sonIstek[ayrintili];
    if (onceki != null) {
      final kalan =
          (ara ?? istekArasi(ayrintili: ayrintili)) -
          DateTime.now().difference(onceki);
      if (kalan > Duration.zero) await Future<void>.delayed(kalan);
    }
    _sonIstek[ayrintili] = DateTime.now();
  }
}

class _BaskasiBitirdi implements Exception {
  const _BaskasiBitirdi();
}

/// Google'ın kota günü. Sınır Pasifik saatiyle gece yarısı sıfırlanır; yazın
/// bir saat geç davranır, erken denemekten iyidir.
String _kotaGunu(DateTime an) => an
    .toUtc()
    .subtract(const Duration(hours: 8))
    .toIso8601String()
    .substring(0, 10);

/// Sınır bugün için dolduysa kullanıcıya gösterilir.
bool sinirDolu(Depo depo, {bool ayrintili = false}) =>
    depo.ayar(ayrintili ? Ayar.ayrintiliSinirGunu : Ayar.sinirGunu) ==
    _kotaGunu(depo.simdi());
