import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'tweet_okuyucu.dart' show GeciciHata, KaliciHata, OkumaHatasi;
import 'video.dart';

abstract interface class VideoOkuyucu {
  /// Hata olursa yalnızca [OkumaHatasi] fırlatır.
  Future<VideoIcerigi> oku(String id);
}

typedef SayfaYaniti = ({int kod, String govde});

/// Başlığı YouTube'un oEmbed adresinden, süreyi ve açıklamayı video
/// sayfasından alır. Anahtar gerekmez.
class YoutubeOkuyucu implements VideoOkuyucu {
  const YoutubeOkuyucu({this.getir = _agdanGetir});

  final Future<SayfaYaniti> Function(Uri adres) getir;

  /// Notta ve istekte bundan uzunu gerekmez.
  static const _enUzunAciklama = 3000;

  @override
  Future<VideoIcerigi> oku(String id) async {
    final adres = Uri.https('www.youtube.com', '/watch', {'v': id});
    final o = await _iste(
      Uri.https('www.youtube.com', '/oembed', {
        'format': 'json',
        'url': '$adres',
      }),
    );
    if (o.kod == 401 || o.kod == 403) {
      throw const KaliciHata('Video gizli ya da paylaşıma kapalı.');
    }
    if (o.kod == 400 || o.kod == 404) {
      throw const KaliciHata('Video bulunamadı, silinmiş olabilir.');
    }
    if (o.kod != 200) throw const GeciciHata(internetYok: false);
    final Map<String, Object?> bilgi;
    try {
      bilgi = (jsonDecode(o.govde) as Map).cast();
    } on FormatException {
      throw const GeciciHata(internetYok: false);
    } on TypeError {
      throw const KaliciHata('Video bilgisi beklenmeyen bir biçimde geldi.');
    }

    // Süre resmî bir yerden gelmiyor; öğrenilemezse video yine kaydedilir.
    final sayfa = await _iste(adres);
    final govde = sayfa.kod == 200 ? sayfa.govde : '';
    final sure = int.tryParse(
      RegExp(r'"lengthSeconds":"(\d+)"').firstMatch(govde)?[1] ?? '',
    );
    return VideoIcerigi(
      baslik: '${bilgi['title'] ?? 'YouTube videosu'}'.trim(),
      kanal: '${bilgi['author_name'] ?? ''}'.trim(),
      sure: sure == 0 ? null : sure,
      canli: govde.contains('"isLiveNow":true'),
      aciklama: _aciklama(govde),
    );
  }

  static String _aciklama(String govde) {
    final ham = RegExp(r'"shortDescription":"((?:[^"\\]|\\.)*)"')
        .firstMatch(govde)?[1];
    if (ham == null) return '';
    try {
      final yazi = (jsonDecode('"$ham"') as String).trim();
      return yazi.length > _enUzunAciklama
          ? '${yazi.substring(0, _enUzunAciklama)}…'
          : yazi;
    } on FormatException {
      return '';
    }
  }

  Future<SayfaYaniti> _iste(Uri adres) async {
    try {
      return await getir(adres);
    } on SocketException {
      throw const GeciciHata(internetYok: true);
    } on TimeoutException {
      throw const GeciciHata(internetYok: false);
    } on IOException {
      throw const GeciciHata(internetYok: false);
    }
  }
}

Future<SayfaYaniti> _agdanGetir(Uri adres) async {
  final istemci = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..userAgent = 'link-notu/1.0';
  try {
    return await () async {
      final istek = await istemci.getUrl(adres);
      istek.headers.set('Accept-Language', 'tr,en;q=0.8');
      final yanit = await istek.close();
      return (
        kod: yanit.statusCode,
        govde: await yanit
            .transform(const Utf8Decoder(allowMalformed: true))
            .join(),
      );
    }().timeout(const Duration(seconds: 40));
  } finally {
    istemci.close(force: true);
  }
}
