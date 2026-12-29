import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../depo/modeller.dart';
import '../okuma/tweet.dart';
import 'hassas.dart';
import 'istem.dart';
import 'yorum.dart';

/// Her paylaşımda kullanılan hızlı model.
const geminiModeli = 'gemini-3.5-flash-lite';

/// Notta "Ayrıntılı özetle" denince. Daha iyi yazar ama dakikalarca sürer,
/// bu yüzden Google'da arka planda çalıştırılır ve sonucu sonra sorulur.
const ayrintiliModel = 'gemini-helium';

/// Ücretsiz katmanda hızlı modelde dakikada 15, ayrıntılıda 5 istek var.
Duration istekArasi({required bool ayrintili}) => ayrintili
    ? const Duration(milliseconds: 12500)
    : const Duration(milliseconds: 4200);

sealed class YorumHatasi implements Exception {
  const YorumHatasi();
}

/// Sonra düzelebilir: yeniden denenir.
class YorumGecici extends YorumHatasi {
  const YorumGecici({required this.internetYok});

  final bool internetYok;
}

/// Ücretsiz günlük istek sınırı doldu.
class GunlukSinirDoldu extends YorumHatasi {
  const GunlukSinirDoldu();
}

class AnahtarGecersiz extends YorumHatasi {
  const AnahtarGecersiz();
}

/// Yeniden denemek düzeltmez.
class YorumKalici extends YorumHatasi {
  const YorumKalici(this.neden);

  final String neden;
}

/// Gemini'nin izleyeceği video. Yalnızca herkese açık videolar çalışır.
class VideoGirdisi {
  const VideoGirdisi(this.id, this.sure);

  final String id;

  /// Saniye, bilinmiyorsa boş.
  final int? sure;

  /// 10 dakikadan uzunda 5 saniyede bir kare yeter; ses tam gider. Kullanılan
  /// hak yarıdan aza iner, önemli anların doğruluğu ölçümde değişmedi.
  bool get tutumlu => (sure ?? 0) > 600;
}

final _yokSayan = RegExp(
  r'(gerçekte|aslında)?\s*(var olmayan|bulunmayan|mevcut olmayan)|'
  r'kurgu(sal)?|hayal[iî]|uydurma|henüz (çıkma|duyurulma|yayınlanma)',
  caseSensitive: false,
);
final _yeniAd = RegExp(
  r'model|sürüm|ürün|marka|cihaz|telefon|yapay zek|isim|adı|adlar',
  caseSensitive: false,
);

/// Model, eğitildiği tarihten sonra çıkan ürünleri "gerçekte yok" sanabiliyor.
/// Bunu bilemeyeceği için o cümle atılır, diğer uyarılar kalır.
String bilgisizUyarisiz(String dikkat) => dikkat
    .split(RegExp(r'(?<=[.!?])\s+(?=[A-ZÇĞİÖŞÜ])'))
    .where((c) => !(_yokSayan.hasMatch(c) && _yeniAd.hasMatch(c)))
    .join(' ')
    .trim();

/// Gemini'ye giden en uzun sayfa metni.
const _enUzunSayfa = 30000;

/// Gemini'ye giden metin: tweetlerin orijinali veya sayfanın metni.
/// Kullanıcının kendi notu ve sayfanın tam adresi bilerek yoktur.
String gonderilecekMetin(Okuma okuma) {
  if (okuma.sayfa case final s?) {
    final metin = telefonlariSil('${s.baslik}\n${s.metin}');
    return '[Web sayfası, ${s.site}]\n'
        '${metin.length > _enUzunSayfa ? metin.substring(0, _enUzunSayfa) : metin}';
  }
  if (okuma.video case final v?) {
    return [
      'Video başlığı: ${v.baslik}',
      'Kanal: ${v.kanal}',
      // Açıklamada iletişim bilgisi olabilir; görünüyorsa hiç gönderilmez.
      if (v.aciklama.isNotEmpty && hassasBilgi(v.aciklama) == null)
        'Açıklama: ${v.aciklama}',
    ].join('\n');
  }
  final icerik = okuma.icerik;
  if (icerik == null) return okuma.elleMetin;
  String parca(TweetParcasi p, String etiket) => [
    '[$etiket, @${p.kullanici}]',
    p.metin,
    if (p.makaleBasligi.isNotEmpty || p.makale.isNotEmpty)
      '[Makale] ${p.makaleBasligi}\n${p.makale}',
    if (p.alinti case final a?) parca(a, 'Alıntılanan tweet'),
  ].where((s) => s.isNotEmpty).join('\n');
  return [
    for (final p in icerik.parcalar)
      parca(p, p.ana ? 'Paylaşılan tweet' : 'Zincirdeki diğer tweet'),
  ].join('\n\n');
}

/// Yalnızca herkese açık tweetlerin görselleri, en fazla 10. Kullanıcının
/// kendi görselleri hiç gönderilmez.
List<Uri> tweetGorselleri(Okuma okuma) => [
  for (final p
      in okuma.icerik?.parcalar.expand((p) => [p, ?p.alinti]) ??
          const <TweetParcasi>[])
    for (final g in p.gorseller)
      if (Uri.tryParse(g) case final u?
          when u.scheme == 'https' && u.host == 'pbs.twimg.com')
        // Orijinal boy gereksiz büyük, orta boyda yazılar okunuyor.
        u.replace(queryParameters: {...u.queryParameters, 'name': 'medium'}),
].take(10).toList();

abstract interface class Yorumlayici {
  /// Hata olursa yalnızca [YorumHatasi] fırlatır.
  Future<Yorum> yorumla({
    required String anahtar,
    required String icerik,
    required List<Uri> gorseller,
    required List<Konu> konular,
    required String ilgiAlani,
    List<KonuDuzeltmesi> duzeltmeler = const [],
    VideoGirdisi? video,
  });

  /// Ayrıntılı özeti Google'da başlatır, işin numarasını döndürür.
  Future<String> ayrintiliBaslat({
    required String anahtar,
    required String icerik,
    required List<Uri> gorseller,
    required List<Konu> konular,
    required String ilgiAlani,
    List<KonuDuzeltmesi> duzeltmeler = const [],
    VideoGirdisi? video,
  });

  /// Başlatılan işin sonucu, sürüyorsa null. Sonuç alınınca Google'dan
  /// sildirilir.
  Future<Yorum?> ayrintiliSonuc({
    required String anahtar,
    required String islem,
    required List<Konu> konular,
    VideoGirdisi? video,
  });

  /// Anahtarı kota harcamadan dener.
  Future<void> anahtariDene(String anahtar);
}

typedef Yanit = ({int kod, Uint8List govde, String tur});
typedef Istek = Future<Yanit> Function(
  Uri adres, {
  Map<String, String> basliklar,
  String? govde,
  bool sil,
  Duration sure,
});

class GeminiYorumlayici implements Yorumlayici {
  const GeminiYorumlayici({this.istek = _agIstegi, this.simdi = DateTime.now});

  final Istek istek;
  final DateTime Function() simdi;

  static const _sunucu = 'generativelanguage.googleapis.com';

  @override
  Future<void> anahtariDene(String anahtar) => _gonder(
    Uri.https(_sunucu, '/v1beta/models/$geminiModeli'),
    anahtar: anahtar,
  );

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
    final govde = await _govde(
      geminiModeli,
      icerik: icerik,
      gorseller: gorseller,
      konular: konular,
      ilgiAlani: ilgiAlani,
      duzeltmeler: duzeltmeler,
      video: video,
    );
    final veri = await _baslat(
      anahtar,
      govde,
      video,
      Duration(seconds: video == null ? 90 : 300),
    );
    return _cozumle(veri, konular, video, geminiModeli);
  }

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
    final govde = await _govde(
      ayrintiliModel,
      icerik: icerik,
      gorseller: gorseller,
      konular: konular,
      ilgiAlani: ilgiAlani,
      duzeltmeler: duzeltmeler,
      video: video,
    );
    final veri = await _baslat(
      anahtar,
      {
        ...govde,
        'background': true,
        // Arka planda çalışması için Google'da durması şart, sonra sildirilir.
        'store': true,
      },
      video,
      const Duration(seconds: 90),
    );
    if (veri['id'] case final String id when id.isNotEmpty) return id;
    throw const YorumGecici(internetYok: false);
  }

  @override
  Future<Yorum?> ayrintiliSonuc({
    required String anahtar,
    required String islem,
    required List<Konu> konular,
    VideoGirdisi? video,
  }) async {
    final adres = Uri.https(_sunucu, '/v1beta/interactions/$islem');
    final Map<String, Object?> veri;
    try {
      veri = await _gonder(adres, anahtar: anahtar);
    } on YorumGecici catch (h) {
      // Sorulamadı ama iş Google'da sürüyor, hakkı boşa gitmesin.
      if (h.internetYok) rethrow;
      return null;
    } on AnahtarGecersiz {
      // Anahtar değiştiyse eski anahtarın işine erişilemez, baştan başlatılır.
      await anahtariDene(anahtar);
      throw const YorumGecici(internetYok: false);
    } on YorumKalici {
      // Kayıt artık yok (bir gün sonra silinir), baştan başlatılır.
      throw const YorumGecici(internetYok: false);
    }
    if (veri['status'] == 'in_progress') return null;
    try {
      if (veri['status'] != 'completed' &&
          RegExp(
            'per ?day',
            caseSensitive: false,
          ).hasMatch(jsonEncode(veri['error']))) {
        throw const GunlukSinirDoldu();
      }
      return _cozumle(veri, konular, video, ayrintiliModel);
    } finally {
      await _sil(adres, anahtar);
    }
  }

  /// Silinemezse Google ücretsiz katmanda bir gün sonra kendisi siler.
  Future<void> _sil(Uri adres, String anahtar) async {
    try {
      await _gonder(
        adres,
        anahtar: anahtar,
        sil: true,
        sure: const Duration(seconds: 20),
      );
    } on YorumHatasi {
      return;
    }
  }

  Future<Map<String, Object?>> _govde(
    String model, {
    required String icerik,
    required List<Uri> gorseller,
    required List<Konu> konular,
    required String ilgiAlani,
    required List<KonuDuzeltmesi> duzeltmeler,
    required VideoGirdisi? video,
  }) async {
    final resimler = await _resimleriIndir(gorseller);
    final bugun = simdi();
    final istem = [
      'Bugünün tarihi: ${bugun.day}.${bugun.month}.${bugun.year}',
      'Var olan konular: ${konular.map((k) => k.ad).join(', ')}',
      'İlgi alanı notu: ${ilgiAlani.isEmpty ? '(verilmedi)' : ilgiAlani}',
      if (duzeltmeler.isNotEmpty)
        '<duzeltmeler>\n'
            '${duzeltmeler.map((d) => '- ${jsonEncode(d.baslik)} -> ${d.konular.join(', ')}').join('\n')}\n'
            '</duzeltmeler>',
      if (resimler.isNotEmpty)
        "Tweet'in görselleri aşağıda. Görsellerdeki bilgiyi de özetle ve ayrıntıya kat."
      else if (gorseller.isNotEmpty)
        "Tweet'te ayrıca ${gorseller.length} görsel var ama sana gösterilmedi.",
      if (video != null) videoEki,
      '<icerik>\n$icerik\n</icerik>',
    ].join('\n\n');

    return {
      'model': model,
      'store': false,
      'system_instruction': talimat,
      'input': [
        {'type': 'text', 'text': istem},
        ...resimler,
        if (video != null)
          {
            'type': 'video',
            'uri': 'https://www.youtube.com/watch?v=${video.id}',
            'processing': {'type': 'static', if (video.tutumlu) 'fps': 0.2},
          },
      ],
      'generation_config': {'thinking_level': 'low'},
      'response_format': {
        'type': 'text',
        'mime_type': 'application/json',
        'schema': yanitSemasi([
          for (final k in konular) k.ad,
        ], video: video != null),
      },
    };
  }

  Future<Map<String, Object?>> _baslat(
    String anahtar,
    Map<String, Object?> govde,
    VideoGirdisi? video,
    Duration sure,
  ) async {
    try {
      return await _gonder(
        Uri.https(_sunucu, '/v1beta/interactions'),
        anahtar: anahtar,
        govde: govde,
        sure: sure,
      );
    } on AnahtarGecersiz {
      if (video == null) rethrow;
      // Google ulaşılamayan video için de "yetki yok" diyor. Anahtar tek
      // başına çalışıyorsa sorun videodadır, diğer özetler durmaz.
      await anahtariDene(anahtar);
      throw const YorumKalici(
        'Google bu videoya ulaşamıyor. Gizli, yaş sınırlı veya bölgeye kapalı '
        'olabilir.',
      );
    }
  }

  static Yorum _cozumle(
    Map<String, Object?> veri,
    List<Konu> konular,
    VideoGirdisi? video,
    String model,
  ) {
    try {
      return _coz(veri, konular, video, model);
    } on TypeError {
      throw const YorumGecici(internetYok: false);
    } on FormatException {
      throw const YorumGecici(internetYok: false);
    }
  }

  static Yorum _coz(
    Map<String, Object?> veri,
    List<Konu> konular,
    VideoGirdisi? video,
    String model,
  ) {
    if (veri['status'] != 'completed') {
      throw const YorumGecici(internetYok: false);
    }
    // Video gerçekten izlenmediyse yalnızca başlıktan uydurulmuş özet olur.
    if (video != null && !_izlendi(veri)) {
      throw const YorumKalici('Gemini videoyu izleyemedi.');
    }
    final yazi = [
      for (final adim in veri['steps']! as List)
        if ((adim as Map)['type'] == 'model_output')
          for (final c in adim['content']! as List)
            (c as Map)['text'] as String? ?? '',
    ].join();
    final s = (jsonDecode(yazi) as Map).cast<String, Object?>();
    String metin(String ad) => (s[ad] as String? ?? '').trim();
    List<String> liste(String ad) => [
      for (final x in s[ad] as List? ?? const [])
        if (x is String && x.trim().isNotEmpty) x.trim(),
    ];

    if (s['okunabildi'] != true) {
      final neden = metin('okunamama_nedeni');
      throw YorumKalici(neden.isEmpty ? 'İçerik anlaşılamadı.' : neden);
    }
    if (metin('ozet').isEmpty || metin('baslik').isEmpty) {
      throw const YorumGecici(internetYok: false);
    }

    final bilinen = {for (final k in konular) sade(k.ad): k.id};
    final yeniler = <String, String>{};
    final eskiler = <int>{
      for (final ad in liste('konular')) ?bilinen[sade(ad)],
    };
    for (final ad in liste('yeni_konular')) {
      // Adı var olan konuyla aynıysa yeni sayılmaz.
      if (bilinen.containsKey(sade(ad)) || ad.length > 40) continue;
      yeniler.putIfAbsent(sade(ad), () => ad);
    }
    return Yorum(
      baslik: metin('baslik'),
      ozet: metin('ozet'),
      ayrinti: liste('ayrinti'),
      // Dayanağı olmayan fayda uydurmadır.
      fayda: s.containsKey('fayda_dayanagi') && metin('fayda_dayanagi').isEmpty
          ? 'Doğrudan faydası yok.'
          : metin('fayda'),
      dikkat: bilgisizUyarisiz(metin('dikkat')),
      eskiKonular: eskiler.take(3).toList(),
      yeniKonular: yeniler.values.take(3).toList(),
      anlar: video == null
          ? const []
          : _anlar(s['onemli_anlar'] as List? ?? const [], video.sure),
      model: model,
    );
  }

  static bool _izlendi(Map<String, Object?> veri) {
    final sayim =
        (veri['usage'] as Map?)?['input_tokens_by_modality'] as List? ??
        const [];
    return sayim.any(
      (x) => x is Map && x['modality'] == 'video' && (x['tokens'] as num) > 0,
    );
  }

  /// Biçimi bozuk veya videonun süresini aşan zamanlar atılır.
  static List<(int, String)> _anlar(List<Object?> ham, int? sure) {
    final sonuc = <(int, String)>[];
    for (final a in ham) {
      if (a is! Map) continue;
      final zaman = '${a['zaman']}'.trim();
      final yazi = '${a['aciklama'] ?? ''}'.trim();
      if (yazi.isEmpty || !RegExp(r'^\d{1,3}(:\d{2}){1,2}$').hasMatch(zaman)) {
        continue;
      }
      final saniye = zaman
          .split(':')
          .fold(0, (toplam, p) => toplam * 60 + int.parse(p));
      if (sure == null || saniye <= sure) sonuc.add((saniye, yazi));
    }
    return sonuc..sort((a, b) => a.$1 - b.$1);
  }

  /// İndirilemeyen görsel atlanır, özet metinden çıkarılır.
  Future<List<Map<String, Object?>>> _resimleriIndir(List<Uri> adresler) async {
    // Bir istekte en fazla 20 MB gidebiliyor, base64 boyu üçte bir büyütür.
    var kalan = 14 * 1024 * 1024;
    final sonuc = <Map<String, Object?>>[];
    for (final a in adresler) {
      try {
        final y = await istek(a);
        if (y.kod != 200 ||
            !y.tur.startsWith('image/') ||
            y.govde.length > kalan) {
          continue;
        }
        kalan -= y.govde.length;
        sonuc.add({
          'type': 'image',
          'data': base64Encode(y.govde),
          'mime_type': y.tur,
        });
      } on IOException {
        continue;
      } on TimeoutException {
        continue;
      }
    }
    return sonuc;
  }

  Future<Map<String, Object?>> _gonder(
    Uri adres, {
    required String anahtar,
    Map<String, Object?>? govde,
    bool sil = false,
    Duration sure = const Duration(seconds: 90),
  }) async {
    final Yanit y;
    try {
      y = await istek(
        adres,
        basliklar: {
          // Anahtar adrese değil başlığa yazılır, kayıtlara düşmez.
          'x-goog-api-key': anahtar,
          'Api-Revision': '2026-05-20',
          if (govde != null) 'Content-Type': 'application/json',
        },
        govde: govde == null ? null : jsonEncode(govde),
        sil: sil,
        sure: sure,
      );
    } on SocketException {
      throw const YorumGecici(internetYok: true);
    } on TimeoutException {
      throw const YorumGecici(internetYok: false);
    } on IOException {
      throw const YorumGecici(internetYok: false);
    }
    final yazi = utf8.decode(y.govde, allowMalformed: true);
    if (y.kod == 200) {
      try {
        return (jsonDecode(yazi) as Map).cast();
      } on FormatException {
        throw const YorumGecici(internetYok: false);
      }
    }
    if (y.kod == 429) {
      throw RegExp('per ?day', caseSensitive: false).hasMatch(yazi)
          ? const GunlukSinirDoldu()
          : const YorumGecici(internetYok: false);
    }
    if (y.kod == 401 ||
        y.kod == 403 ||
        (y.kod == 400 && yazi.toLowerCase().contains('api key'))) {
      throw const AnahtarGecersiz();
    }
    if (y.kod >= 500) throw const YorumGecici(internetYok: false);
    throw YorumKalici('Gemini isteği kabul etmedi (kod ${y.kod}).');
  }
}

Future<Yanit> _agIstegi(
  Uri adres, {
  Map<String, String> basliklar = const {},
  String? govde,
  bool sil = false,
  Duration sure = const Duration(seconds: 90),
}) async {
  final istemci = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    return await () async {
      final istek = sil
          ? await istemci.deleteUrl(adres)
          : govde == null
          ? await istemci.getUrl(adres)
          : await istemci.postUrl(adres);
      basliklar.forEach(istek.headers.set);
      if (govde != null) istek.add(utf8.encode(govde));
      final yanit = await istek.close();
      final parcalar = BytesBuilder(copy: false);
      await yanit.forEach(parcalar.add);
      return (
        kod: yanit.statusCode,
        govde: parcalar.takeBytes(),
        tur: yanit.headers.contentType?.mimeType ?? '',
      );
    }().timeout(sure);
  } finally {
    istemci.close(force: true);
  }
}
