import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kenarda/okuma/sayfa.dart';
import 'package:kenarda/okuma/tweet_okuyucu.dart';
import 'package:kenarda/okuma/web_okuyucu.dart';

void main() {
  final uzun = 'Asıl yazının uzun bir cümlesi burada duruyor. ' * 15;

  WebYaniti yanit(
    Object govde, {
    int kod = 200,
    String tur = 'text/html',
    String? kume,
    String? konum,
  }) => (
    kod: kod,
    tur: tur,
    karakterKumesi: kume,
    konum: konum,
    govde: Uint8List.fromList(
      govde is List<int> ? govde : utf8.encode(govde as String),
    ),
  );

  Future<SayfaIcerigi> oku(
    FutureOr<WebYaniti> Function(Uri u) istek, [
    String adres = 'https://www.ornek.com/yazi',
  ]) => WebOkuyucu(istek: (u, _) async => istek(u)).oku(Uri.parse(adres));

  test('asıl yazı alınıyor; menü, betik ve alt bölüm atılıyor', () async {
    final s = await oku(
      (_) => yanit('''
<html><head><title>Site | Yazı</title>
<meta property="og:title" content="Yazı &amp; başlığı">
<meta property="og:site_name" content="Örnek"></head>
<body><header>Üst menü</header><nav>Bağlantılar</nav>
<article><header><h1>İç başlık</h1></header>
<p>$uzun</p><script>kotu()</script>
<ul><li>birinci</li><li><p>ikinci</p></li></ul>
<pre>satır 1
  satır 2</pre></article>
<aside>Reklam</aside><footer>Telif</footer></body></html>'''),
    );
    expect(s.baslik, 'Yazı & başlığı');
    expect(s.site, 'Örnek');
    expect(s.metin, startsWith('İç başlık'));
    expect(s.metin, contains('• birinci\n'));
    expect(s.metin, contains('• ikinci'));
    expect(s.metin, contains('satır 1\n  satır 2'));
    for (final atilan in [
      'Üst menü',
      'Bağlantılar',
      'kotu',
      'Reklam',
      'Telif',
    ]) {
      expect(s.metin, isNot(contains(atilan)), reason: atilan);
    }
  });

  test('eski Türkçe karakter kodlaması çözülüyor', () async {
    final baytlar = [
      ...ascii.encode('<meta charset="windows-1254"><p>'),
      0xDE, 0xF0, 0xFD, 0xDD, 0xFE, 0xD0, 0xFC, //
      ...ascii.encode(' ${'yazi ' * 60}</p>'),
    ];
    expect((await oku((_) => yanit(baytlar))).metin, startsWith('ŞğıİşĞü'));
  });

  test('yönlendirme izleniyor, ev ağına yönlendirme durduruluyor', () async {
    final s = await oku(
      (u) => u.path == '/yazi'
          ? yanit('', kod: 301, konum: '/yeni')
          : yanit('<p>$uzun</p>'),
    );
    expect(s.site, 'ornek.com');
    expect(
      oku((_) => yanit('', kod: 302, konum: 'http://192.168.1.1/')),
      throwsA(isA<KaliciHata>()),
    );
    expect(
      oku((_) => yanit('', kod: 302, konum: '/yazi')),
      throwsA(isA<KaliciHata>()),
    );
  });

  test('GitHub deposunda README okunuyor', () async {
    final s = await oku((u) {
      expect(u.host, 'api.github.com');
      return u.path.endsWith('/readme')
          ? yanit('''
# Proje
[![rozet](https://a/b.svg)](https://a) ![resim](x.png)
<p align="center">Orta</p>
[Belgeler](https://ornek.com) $uzun''', tur: 'application/vnd.github.raw+json')
          : yanit(
              jsonEncode({
                'full_name': 'biri/proje',
                'description': 'Kısa tanım',
              }),
              tur: 'application/json',
            );
    }, 'https://github.com/biri/proje');
    expect(s.site, 'GitHub');
    expect(s.baslik, 'biri/proje');
    expect(s.metin, startsWith('Kısa tanım\n\nProje'));
    expect(s.metin, contains('Belgeler'));
    expect(s.metin, isNot(contains('rozet')));
    expect(s.metin, isNot(contains('<p')));
  });

  test('GitHub sınırı dolunca sayfanın kendisi okunuyor', () async {
    final s = await oku(
      (u) => u.host == 'api.github.com'
          ? yanit('{}', kod: 403)
          : yanit('<main>$uzun</main>'),
      'https://github.com/biri/proje',
    );
    expect(s.site, 'github.com');
  });

  for (final (ad, y, neden) in <(String, WebYaniti, String)>[
    ('engelleyen site', yanit('', kod: 403), 'izin vermiyor'),
    ('giriş isteyen', yanit('', kod: 401), 'giriş'),
    ('silinmiş', yanit('', kod: 404), 'bulunamadı'),
    ('PDF', yanit('', tur: 'application/pdf'), 'PDF'),
    ('resim', yanit('', tur: 'image/png'), 'web sayfası değil'),
    (
      'boş sayfa',
      yanit('<div id="app"></div><script>x</script>'),
      'metin bulunamadı',
    ),
  ]) {
    test('$ad: nedeni söyleniyor, yeniden denenmiyor', () {
      expect(
        oku((_) => y),
        throwsA(
          isA<KaliciHata>().having((h) => h.neden, 'neden', contains(neden)),
        ),
      );
    });
  }

  test('sunucu hatası ve internetsizlik geçici', () {
    expect(oku((_) => yanit('', kod: 503)), throwsA(isA<GeciciHata>()));
    expect(
      oku((_) => throw const SocketException('x')),
      throwsA(
        isA<GeciciHata>().having((h) => h.internetYok, 'internetYok', isTrue),
      ),
    );
  });

  test('çok uzun sayfa kısaltılıyor', () async {
    final s = await oku((_) => yanit('<p>${'uzun ' * 30000}</p>'));
    expect(s.metin.length, WebOkuyucu.enUzun + 1);
  });
}
