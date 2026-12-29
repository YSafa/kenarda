import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kenarda/depo/depo.dart';
import 'package:kenarda/depo/modeller.dart';
import 'package:kenarda/depo/veritabani.dart';
import 'package:kenarda/okuma/tweet.dart';
import 'package:kenarda/okuma/sayfa.dart';
import 'package:kenarda/okuma/tweet_okuyucu.dart';
import 'package:kenarda/okuma/video.dart';
import 'package:kenarda/okuma/web_okuyucu.dart';
import 'package:kenarda/okuma/youtube_okuyucu.dart';
import 'package:kenarda/yorum/anahtar.dart';
import 'package:kenarda/yorum/gemini.dart';
import 'package:kenarda/yorum/yorum.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final ornekSaat = DateTime(2026, 12, 27, 20);

Future<Depo> bosDepo({DateTime Function()? simdi}) async => Depo.ac(
  await veritabaniAc(
    databaseFactoryFfiNoIsolate,
    inMemoryDatabasePath,
    tekOrnek: false,
  ),
  simdi: simdi ?? () => ornekSaat,
);

/// Her türden birkaç örnek not.
Future<Depo> ornekDepo() async {
  var saat = ornekSaat;
  final d = await bosDepo(simdi: () => saat);
  Future<int> ekle(int gun, String baslik, String metin, Set<int> konular) {
    saat = ornekSaat.subtract(Duration(days: gun));
    return d
        .ekle(baslik: baslik, metin: metin, konuIdleri: konular)
        .then((k) => k.notId);
  }

  await ekle(
    5,
    "Claude için kendi skill'ini yazma",
    'Tekrarladığın işi tek dosyada tarif ediyorsun',
    {1},
  );
  await ekle(
    1,
    '',
    'https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PLabcdefghijklmnopqrstuvwxyz0123456789',
    {1, 3},
  );
  await ekle(0, 'Denenecek istem fikirleri', 'Kendi yazdığın düz not', {1});
  final denendi = await ekle(20, 'Önce plan isteme', 'Önce oku, sonra onayla', {
    1,
  });
  final arsiv = await ekle(
    60,
    'Eski model karşılaştırması',
    'Artık güncel değil',
    {1},
  );
  saat = ornekSaat;
  await d.ekle(
    metin: 'https://x.com/deneme/status/100?s=46 sonra dene',
    konuIdleri: {1, 2},
  );
  await d.okundu(tweetNotu, uzunTweet);
  await d.ekle(metin: 'https://x.com/gizli/status/101', konuIdleri: {2});
  await d.yorumYaz(tweetNotu, ornekYorum);
  await d.okunamadi(okunamayanNot, 'Hesap gizli.');
  await d.ekle(metin: 'https://x.com/deneme/status/102', paylasim: true);
  await d.okundu(konusuzTweet, uzunTweet);
  await d.yorumYaz(konusuzTweet, ornekYorum);
  await d.ekle(metin: 'https://youtu.be/dQw4w9WgXcA', paylasim: true);
  await d.durumDegistir(denendi, Durum.denendi);
  await d.durumDegistir(arsiv, Durum.arsiv);
  return d;
}

/// Sırayla verilen cevapları döndürür; hataysa fırlatır.
class SahteOkuyucu implements TweetOkuyucu {
  SahteOkuyucu(List<Object> cevaplar) : _cevaplar = [...cevaplar];

  final List<Object> _cevaplar;
  final istenen = <String>[];

  @override
  Future<TweetIcerigi> oku(String id) async {
    istenen.add(id);
    return switch (_cevaplar.removeAt(0)) {
      final TweetIcerigi t => t,
      final OkumaHatasi h => throw h,
      final baska => throw StateError('$baska'),
    };
  }
}

TweetIcerigi ornekTweet(String metin) => TweetIcerigi([
  TweetParcasi(
    kullanici: 'deneme',
    ad: 'Deneme Hesabı',
    metin: metin,
    ana: true,
  ),
]);

/// [ornekDepo] içindeki not numaraları.
const tweetNotu = 6;
const okunamayanNot = 7;
const konusuzTweet = 8;

final uzunTweet = TweetIcerigi([
  TweetParcasi(
    kullanici: 'deneme_hesabi',
    ad: 'Deneme Hesabı',
    metin: 'Tekrarladığın işi tek dosyada tarif et, araç gerektiğinde o tarifi kendisi açsın.\n\nÜç adımda anlattım.',
    ana: true,
    gorseller: const ['https://ornek.com/1.jpg', 'https://ornek.com/2.jpg'],
    videoSayisi: 1,
    alinti: TweetParcasi(
      kullanici: 'baska_hesap',
      ad: 'Uzun İsimli Başka Bir Hesap',
      metin: 'Makaleyi okuyun.',
      makaleBasligi: 'Uzun bir makale başlığı',
      makale: List.filled(60, 'Makalenin gövdesinden bir cümle.').join(' '),
    ),
  ),
  const TweetParcasi(
    kullanici: 'deneme_hesabi',
    ad: 'Deneme Hesabı',
    metin: 'Birinci adım: https://ornek.com/cok/uzun/bir/adres/burada/devam/ediyor',
  ),
]);

/// Android tarafının yerine geçer.
class SahteSistem {
  SahteSistem() {
    _mesajci.setMockMethodCallHandler(_kanal, (c) async {
      switch (c.method) {
        case 'paylasilanlariAl':
          final hepsi = [...paylasilanlar];
          paylasilanlar.clear();
          return hepsi;
        case 'paylasilanEkleriAl':
          final hepsi = [...paylasilanEkler];
          paylasilanEkler.clear();
          return hepsi;
        case 'ekKlasoru':
          return '/yok';
        case 'ekSec':
          ekTuru = c.arguments as bool;
          return secilenEkler;
        case 'ekAc':
          acilanEkler.add((c.arguments as Map)['dosya'] as String);
          return ekAcilir;
        case 'ekleriTemizle':
          kullanilanEkler = [...c.arguments as List];
        case 'ekleriGeriYukle':
          return ((c.arguments as Map)['dosyalar'] as List).length;
        case 'ekYedekYeriSec':
          ekYedekYeri = {..._bosYer};
          return 'content://ekler';
        case 'ekYedekDurumu':
          return ekYedekYeri;
        case 'ekYedekKapat':
          ekYedekYeri = null;
        case 'ekleriSimdiYedekle':
          ekYedekYeri!
            ..['son'] = ornekSaat.millisecondsSinceEpoch
            ..['notSayisi'] = 1;
          return 'tamam';
        case 'linkAc':
          acilanlar.add(c.arguments as String);
          return true;
        case 'arkayaGec':
          arkayaGecti++;
          return true;
        case 'geciciKlasor':
          return geciciKlasor;
        case 'dosyaKaydet':
          if (kaydetHatasi) throw PlatformException(code: 'dosya');
          if (kayitYeri == null) return null;
          File((c.arguments as Map)['yol'] as String).copySync(kayitYeri!);
          kaydedilenAd = (c.arguments as Map)['ad'] as String;
          return 'content://dosya';
        case 'dosyaSec':
          return secilenDosya;
        case 'yedekYeriSec':
          if (!yedekSecilir) return null;
          yedekYeri = {...yedekYeri ?? _bosYer, ..._bosYer};
          return 'content://yedek';
        case 'yedekYeriDurumu':
          return yedekYeri;
        case 'yedekPlanla':
          yedekPlanlandi++;
        case 'yedekYeriKapat':
          yedekYeri = null;
        case 'simdiYedekle':
          if (kaydetHatasi) throw PlatformException(code: 'dosya');
          if (yedekAzaldi && !(c.arguments as bool)) {
            yedekYeri!['azaldi'] = true;
            return 'azaldi';
          }
          yedekAzaldi = false;
          yedekYeri!
            ..['son'] = ornekSaat.millisecondsSinceEpoch
            ..['notSayisi'] = 9
            ..['bekliyor'] = 0
            ..['azaldi'] = false;
          return 'tamam';
        case 'hatirlatilanlariAl':
          final hepsi = hatirlatilanlar;
          hatirlatilanlar = const [];
          return hepsi;
        case 'hatirlatmaKur':
          alarmKuruldu++;
        case 'bildirimIzniVar':
          return bildirimIzni;
        case 'bildirimIzniIste':
          izinIstendi++;
          return bildirimIzni = izinVerilir;
        case 'bildirimAyarlari':
          ayarlarAcildi++;
          return true;
        case 'claudeaGonder':
          claudeaGiden = c.arguments as String;
          return true;
        case 'kasaVar':
          return kasa != null;
        case 'kasaAc':
          kasaSorulan++;
          if (kasaHatasi case final kod?) throw PlatformException(code: kod);
          kasaAcik = true;
          return kasa ??= '';
        case 'kasaYaz':
          if (!kasaAcik) throw PlatformException(code: 'kilitli');
          if (kasaYazHatasi) throw PlatformException(code: 'hata');
          kasa = c.arguments as String;
        case 'kasaKilitle':
          kasaAcik = false;
        case 'kasaSil':
          kasa = null;
          kasaHatasi = null;
          kasaAcik = false;
        case 'parolaylaSifrele':
          final a = c.arguments as Map;
          return jsonEncode([
            a['parola'],
            base64Encode(utf8.encode(a['metin'] as String)),
          ]);
        case 'yedekAnahtari':
          return 'anahtar:${c.arguments}';
        case 'onemliYedekYaz':
          if (onemliYedekHatasi) throw PlatformException(code: 'dosya');
          final a = c.arguments as Map;
          onemliYedek = (
            an: a['an'] as int,
            kutu: jsonEncode([
              (a['anahtar'] as String).substring('anahtar:'.length),
              base64Encode(utf8.encode(a['metin'] as String)),
            ]),
          );
        case 'onemliYedekSil':
          onemliYedek = null;
        case 'onemliYedekAni':
          return onemliYedek?.an;
        case 'parolaylaCoz':
          final a = c.arguments as Map;
          final kutu = jsonDecode(a['kutu'] as String) as List;
          return kutu[0] == a['parola']
              ? utf8.decode(base64Decode(kutu[1] as String))
              : null;
        case 'gizliEkran':
          gizliEkran = c.arguments as bool;
        case 'gizliKopyala':
          kopyalanan = c.arguments as String;
      }
      return null;
    });
    addTearDown(() => _mesajci.setMockMethodCallHandler(_kanal, null));
  }

  static const _kanal = MethodChannel('kenarda/sistem');
  static TestDefaultBinaryMessenger get _mesajci =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  /// Drive yedeğine eklenecek şifreli kopya.
  ({int an, String kutu})? onemliYedek;
  var onemliYedekHatasi = false;
  final paylasilanlar = <String>[];

  /// Ekler.kt'nin yerine geçer.
  final paylasilanEkler = <Map<String, Object?>>[];
  Map<String, Object?>? secilenEkler;
  bool? ekTuru;
  final acilanEkler = <String>[];
  var ekAcilir = true;
  List<Object?>? kullanilanEkler;
  Map<String, Object?>? ekYedekYeri;
  final acilanlar = <String>[];
  var arkayaGecti = 0;

  /// Dosya penceresinin yerine geçer; null ise vazgeçilmiş sayılır.
  String geciciKlasor = '';
  String? kayitYeri;
  String? kaydedilenAd;
  String? secilenDosya;
  var kaydetHatasi = false;

  /// YedekYeri.kt'nin yerine geçer; seçilmediyse null.
  Map<String, Object?>? yedekYeri;
  var yedekSecilir = true;
  var yedekAzaldi = false;
  var yedekPlanlandi = 0;

  static const _bosYer = <String, Object?>{
    'drive': true,
    'izin': true,
    'son': 0,
    'notSayisi': 0,
    'bekliyor': 0,
    'azaldi': false,
  };

  var hatirlatilanlar = const <int>[];
  var alarmKuruldu = 0;
  var bildirimIzni = true;
  var izinVerilir = true;
  var izinIstendi = 0;
  var ayarlarAcildi = 0;
  String? claudeaGiden;

  /// Uygulama açıkken bildirime dokunuldu.
  Future<void> bildirimeDokun(List<int> notlar) {
    hatirlatilanlar = notlar;
    return _mesajci.handlePlatformMessage(
      _kanal.name,
      _kanal.codec.encodeMethodCall(const MethodCall('bildirimAcildi')),
      null,
    );
  }

  /// Kasa.kt'nin yerine geçer: dosyanın çözülmüş hali, yoksa null.
  String? kasa;
  var kasaAcik = false;
  var kasaSorulan = 0;
  String? kasaHatasi;
  var kasaYazHatasi = false;
  var gizliEkran = false;
  String? kopyalanan;

  /// Uygulama açıkken paylaş menüsünden gelir.
  Future<void> paylas(String metin) {
    paylasilanlar.add(metin);
    return _mesajci.handlePlatformMessage(
      _kanal.name,
      _kanal.codec.encodeMethodCall(const MethodCall('paylasildi')),
      null,
    );
  }
}

class SahteAnahtarDeposu implements AnahtarDeposu {
  SahteAnahtarDeposu([this.anahtar]);

  String? anahtar;

  @override
  Future<String?> oku() async => anahtar;

  @override
  Future<void> yaz(String? yeni) async => anahtar = yeni;
}

/// Sırayla verilen cevapları döndürür; hataysa fırlatır.
class SahteYorumlayici implements Yorumlayici {
  SahteYorumlayici([List<Object> cevaplar = const []])
    : _cevaplar = [...cevaplar];

  final List<Object> _cevaplar;
  final icerikler = <String>[];
  final gorseller = <List<Uri>>[];
  final ilgiAlanlari = <String>[];
  final duzeltmeler = <List<KonuDuzeltmesi>>[];
  final videolar = <VideoGirdisi?>[];

  /// Başlatılan ve sonucu sorulan ayrıntılı işler.
  final baslatilan = <String>[];
  final sorulan = <String>[];
  Object? anahtarHatasi;

  @override
  Future<Yorum> yorumla({
    required String anahtar,
    required String icerik,
    required List<Uri> gorseller,
    required List<Konu> konular,
    required String ilgiAlani,
    List<KonuDuzeltmesi> duzeltmeler = const [],
    VideoGirdisi? video,
  }) async {
    videolar.add(video);
    this.duzeltmeler.add(duzeltmeler);
    icerikler.add(icerik);
    this.gorseller.add(gorseller);
    ilgiAlanlari.add(ilgiAlani);
    return switch (_cevaplar.removeAt(0)) {
      final Yorum y => y,
      final YorumHatasi h => throw h,
      final baska => throw StateError('$baska'),
    };
  }

  /// Sıradaki cevap hataysa başlatırken verilir, değilse sonuçta.
  @override
  Future<String> ayrintiliBaslat({
    required String anahtar,
    required String icerik,
    required List<Uri> gorseller,
    required List<Konu> konular,
    required String ilgiAlani,
    List<KonuDuzeltmesi> duzeltmeler = const [],
    VideoGirdisi? video,
  }) async {
    if (_cevaplar.first case final YorumHatasi h) {
      _cevaplar.removeAt(0);
      throw h;
    }
    baslatilan.add('is-${baslatilan.length + 1}');
    return baslatilan.last;
  }

  /// 'sürüyor' yazısı iş bitmedi demektir.
  @override
  Future<Yorum?> ayrintiliSonuc({
    required String anahtar,
    required String islem,
    required List<Konu> konular,
    VideoGirdisi? video,
  }) async {
    sorulan.add(islem);
    return switch (_cevaplar.removeAt(0)) {
      final Yorum y => y,
      final YorumHatasi h => throw h,
      'sürüyor' => null,
      final baska => throw StateError('$baska'),
    };
  }

  @override
  Future<void> anahtariDene(String anahtar) async {
    if (anahtarHatasi case final hata?) throw hata;
  }
}

const ornekYorum = Yorum(
  baslik: 'Yapay zekâ başlığı',
  ozet: 'Tekrarlanan işi tek dosyada tarif etmeyi anlatıyor.',
  ayrinti: ['npm install ornek', 'Dosyayı proje köküne koy'],
  fayda:
      'Bulmaca oyununda her oturumda anlattığın kuralları buraya yazabilirsin.',
  dikkat: 'Yazar kendi aracını tanıtıyor.',
  eskiKonular: [2, 1, 4],
  yeniKonular: ['Çalışma düzeni', 'Belgeleme', 'Otomasyon'],
  model: 'deneme',
);

Future<AnahtarYoneticisi> ornekAnahtar({
  bool kayitli = true,
  SahteYorumlayici? yorumlayici,
}) async {
  final y = AnahtarYoneticisi(
    SahteAnahtarDeposu(kayitli ? 'anahtar' : null),
    yorumlayici ?? SahteYorumlayici(),
  );
  await y.yukle();
  return y;
}

class SahteSayfaOkuyucu implements SayfaOkuyucu {
  SahteSayfaOkuyucu([List<Object> cevaplar = const []])
    : _cevaplar = [...cevaplar];

  final List<Object> _cevaplar;

  @override
  Future<SayfaIcerigi> oku(Uri adres) async => switch (_cevaplar.removeAt(0)) {
    final SayfaIcerigi s => s,
    final OkumaHatasi h => throw h,
    final baska => throw StateError('$baska'),
  };
}

class SahteVideoOkuyucu implements VideoOkuyucu {
  SahteVideoOkuyucu(List<Object> cevaplar) : _cevaplar = [...cevaplar];

  final List<Object> _cevaplar;

  @override
  Future<VideoIcerigi> oku(String id) async => switch (_cevaplar.removeAt(0)) {
    final VideoIcerigi v => v,
    final OkumaHatasi h => throw h,
    final baska => throw StateError('$baska'),
  };
}
