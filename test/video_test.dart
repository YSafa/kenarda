import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kenarda/okuma/link.dart';
import 'package:kenarda/okuma/tweet_okuyucu.dart';
import 'package:kenarda/okuma/video.dart';
import 'package:kenarda/okuma/youtube_okuyucu.dart';

void main() {
  Future<VideoIcerigi> oku({
    int oembed = 200,
    String bilgi = '{"title":" Ad ","author_name":"Kanal"}',
    int sayfaKodu = 200,
    String sayfa = '',
  }) => YoutubeOkuyucu(
    getir: (u) async => u.path == '/oembed'
        ? (kod: oembed, govde: bilgi)
        : (kod: sayfaKodu, govde: sayfa),
  ).oku('dQw4w9WgXcQ');

  test('başlık, kanal, süre ve açıklama okunuyor', () async {
    final aciklama = jsonEncode('Satır "1"\nİkinci ş');
    final v = await oku(
      sayfa:
          'x"lengthSeconds":"1120","shortDescription":$aciklama,"isLiveNow":false',
    );
    for (final i in [
      v,
      VideoIcerigi.jsondan((v.toJson()['video']! as Map).cast()),
    ]) {
      expect(
        (i.baslik, i.kanal, i.sure, i.canli),
        ('Ad', 'Kanal', 1120, false),
      );
      expect(i.aciklama, 'Satır "1"\nİkinci ş');
    }
  });

  test('sayfa okunamazsa süre bilinmiyor, canlı yayın tanınıyor', () async {
    expect((await oku(sayfaKodu: 429)).sure, isNull);
    final c = await oku(sayfa: '"lengthSeconds":"0","isLiveNow":true');
    expect(c.sure, isNull);
    expect(c.canli, isTrue);
  });

  test('gizli ve silinmiş video kalıcı, sunucu hatası geçici', () async {
    for (final kod in [400, 401, 403, 404]) {
      await expectLater(
        oku(oembed: kod),
        throwsA(isA<KaliciHata>()),
        reason: '$kod',
      );
    }
    await expectLater(oku(oembed: 503), throwsA(isA<GeciciHata>()));
    await expectLater(
      YoutubeOkuyucu(getir: (_) => throw const SocketException('x')).oku('a'),
      throwsA(isA<GeciciHata>()),
    );
  });

  test('süre ve an linki yazımı', () {
    expect([5, 65, 3600, 6980].map(sureYaz), [
      '00:05',
      '01:05',
      '1:00:00',
      '1:56:20',
    ]);
    expect([45, 720, 3590, 3600, 6980].map(kisaSure), [
      '45 sn',
      '12 dk',
      '1 sa',
      '1 sa',
      '1 sa 56 dk',
    ]);
    expect(
      videoAniLinki('https://youtube.com/shorts/dQw4w9WgXcQ?si=1', 7),
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=7s',
    );
  });
}
