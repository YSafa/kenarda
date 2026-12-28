import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import 'link.dart';
import 'sayfa.dart';
import 'tweet_okuyucu.dart' show GeciciHata, KaliciHata, OkumaHatasi;

abstract interface class SayfaOkuyucu {
  /// Hata olursa yalnızca [OkumaHatasi] fırlatır.
  Future<SayfaIcerigi> oku(Uri adres);
}

typedef WebYaniti = ({
  int kod,
  String tur,
  String? karakterKumesi,

  /// Yönlendirme adresi.
  String? konum,
  Uint8List govde,
});

typedef WebIstegi = Future<WebYaniti> Function(Uri adres, String kabul);

/// Sayfayı hesapsız ve çerezsiz açar. Otomatik okumayı engelleyen siteler
/// zorlanmaz, okunamadı sayılır.
class WebOkuyucu implements SayfaOkuyucu {
  const WebOkuyucu({this.istek = _agdanGetir});

  final WebIstegi istek;

  /// Saklanan en uzun metin (yaklaşık 25 sayfa).
  static const enUzun = 60000;
  static const _enKisa = 200;

  @override
  Future<SayfaIcerigi> oku(Uri adres) async {
    final site = adres.host.toLowerCase().replaceFirst('www.', '');
    if (site == 'github.com') {
      final yol = adres.pathSegments.where((s) => s.isNotEmpty).toList();
      if (yol.length == 2) {
        final depo = await _githubDeposu(yol[0], yol[1]);
        if (depo != null) return depo;
      }
    }
    final (son, y) = await _getir(adres, 'text/html,text/plain;q=0.9');
    final metin = _metneCevir(y);
    if (y.tur == 'text/plain' || y.tur == 'text/markdown') {
      return _denetle(
        SayfaIcerigi(
          site: son.host,
          baslik: son.pathSegments.lastWhere(
            (s) => s.isNotEmpty,
            orElse: () => son.host,
          ),
          metin: metin.trim(),
        ),
      );
    }
    return _denetle(sayfayiCoz(metin, son.host));
  }

  /// Deponun açıklaması ve README'si. GitHub yanıt vermezse null, o zaman
  /// sayfanın kendisi okunur.
  Future<SayfaIcerigi?> _githubDeposu(String sahip, String ad) async {
    final kok = Uri.https('api.github.com', '/repos/$sahip/$ad');
    try {
      final (_, b) = await _getir(kok, 'application/vnd.github+json');
      final bilgi = jsonDecode(utf8.decode(b.govde)) as Map;
      final (_, o) = await _getir(
        kok.replace(path: '${kok.path}/readme'),
        'application/vnd.github.raw+json',
      );
      final metin = [
        bilgi['description'] as String? ?? '',
        _markdownSadelestir(utf8.decode(o.govde, allowMalformed: true)),
      ].where((s) => s.isNotEmpty).join('\n\n');
      if (metin.length < _enKisa) return null;
      return SayfaIcerigi(
        site: 'GitHub',
        baslik: bilgi['full_name'] as String? ?? '$sahip/$ad',
        metin: _kes(metin),
      );
    } on GeciciHata catch (h) {
      if (h.internetYok) rethrow;
      return null;
    } on KaliciHata {
      return null;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  static SayfaIcerigi _denetle(SayfaIcerigi s) {
    if (s.metin.length < _enKisa) {
      throw const KaliciHata(
        'Sayfada okunacak metin bulunamadı. Giriş istiyor olabilir.',
      );
    }
    return SayfaIcerigi(
      site: s.site.replaceFirst('www.', ''),
      baslik: s.baslik,
      metin: _kes(s.metin),
    );
  }

  static String _kes(String m) =>
      m.length <= enUzun ? m : '${m.substring(0, enUzun)}…';

  Future<(Uri, WebYaniti)> _getir(Uri ilk, String kabul) async {
    var adres = ilk;
    for (var i = 0; i < 6; i++) {
      if (!herkeseAcik(adres)) {
        throw const KaliciHata('Bu adres herkese açık bir site değil.');
      }
      final WebYaniti y;
      try {
        y = await istek(adres, kabul);
      } on SocketException {
        throw const GeciciHata(internetYok: true);
      } on TimeoutException {
        throw const GeciciHata(internetYok: false);
      } on HandshakeException {
        throw const KaliciHata('Sitenin güvenlik sertifikası geçersiz.');
      } on IOException {
        throw const GeciciHata(internetYok: false);
      }
      if (y.kod >= 300 && y.kod < 400 && y.konum != null) {
        adres = adres.resolve(y.konum!);
        continue;
      }
      switch (y.kod) {
        case 200:
          return (adres, _turuDenetle(y));
        case 401 || 402:
          throw const KaliciHata('Sayfa giriş veya abonelik istiyor.');
        case 403:
          throw const KaliciHata('Site otomatik okumaya izin vermiyor.');
        case 404 || 410:
          throw const KaliciHata('Sayfa bulunamadı, silinmiş olabilir.');
        case 408 || 425 || 429 || >= 500:
          throw const GeciciHata(internetYok: false);
        default:
          throw KaliciHata('Sayfa açılamadı (kod ${y.kod}).');
      }
    }
    throw const KaliciHata('Sayfa sürekli başka adrese yönlendiriyor.');
  }

  static WebYaniti _turuDenetle(WebYaniti y) {
    if (y.tur == 'application/pdf') {
      throw const KaliciHata('Bu bir PDF dosyası, henüz okunamıyor.');
    }
    final metin =
        y.tur.isEmpty ||
        y.tur.startsWith('text/') ||
        y.tur.contains('html') ||
        y.tur.contains('json');
    if (!metin) {
      throw const KaliciHata('Bu bir web sayfası değil, okunamıyor.');
    }
    return y;
  }

  static String _metneCevir(WebYaniti y) {
    final bas = latin1.decode(
      y.govde.sublist(0, y.govde.length < 2048 ? y.govde.length : 2048),
    );
    final kume =
        (y.karakterKumesi ??
                RegExp(
                  r'''charset=["']?([\w-]+)''',
                  caseSensitive: false,
                ).firstMatch(bas)?[1] ??
                'utf-8')
            .toLowerCase();
    return switch (kume) {
      'windows-1254' || 'iso-8859-9' || 'latin5' => _turkceTekBayt(y.govde),
      'iso-8859-1' || 'windows-1252' || 'latin1' => latin1.decode(y.govde),
      _ => utf8.decode(y.govde, allowMalformed: true),
    };
  }

  /// Eski Türkçe siteler. Latin-1'den farkı bu altı harf.
  static String _turkceTekBayt(Uint8List baytlar) {
    const farklar = {
      0xD0: 'Ğ', 0xDD: 'İ', 0xDE: 'Ş', 0xF0: 'ğ', 0xFD: 'ı', 0xFE: 'ş', //
    };
    return [for (final b in baytlar) farklar[b] ?? String.fromCharCode(b)]
        .join();
  }
}

/// HTML'den başlığı ve asıl metni çıkarır.
SayfaIcerigi sayfayiCoz(String kaynak, String host) {
  final belge = html.parse(kaynak);
  String meta(String ad) =>
      belge
          .querySelector('meta[property="$ad"], meta[name="$ad"]')
          ?.attributes['content']
          ?.trim() ??
      '';

  final baslik = [
    meta('og:title'),
    belge.querySelector('title')?.text.trim() ?? '',
    belge.querySelector('h1')?.text.trim() ?? '',
    host,
  ].firstWhere((s) => s.isNotEmpty).replaceAll(RegExp(r'\s+'), ' ');
  final site = meta('og:site_name');

  for (final e in belge.querySelectorAll(
    'script, style, noscript, template, svg, iframe, nav, footer, aside, form, '
    'button, select, dialog, [hidden], [aria-hidden="true"], '
    '[role="navigation"], [role="banner"], [role="contentinfo"], '
    '[role="complementary"], [role="dialog"]',
  )) {
    e.remove();
  }
  for (final e in belge.querySelectorAll('header')) {
    // Yazının kendi başlığı kalır, sitenin üst bölümü gider.
    var ust = e.parent;
    while (ust != null && ust.localName != 'article') {
      ust = ust.parent;
    }
    if (ust == null) e.remove();
  }

  final adaylar = [
    for (final secici in const ['article', 'main', '[role="main"]', 'body'])
      belge
          .querySelectorAll(secici)
          .map(_duzMetin)
          .fold('', (a, b) => b.length > a.length ? b : a),
  ];
  // İlk yeterince uzun bölüm asıl yazıdır; yoksa en uzunu alınır.
  var metin = adaylar.firstWhere(
    (m) => m.length >= 500,
    orElse: () => adaylar.fold('', (a, b) => b.length > a.length ? b : a),
  );
  final aciklama = [
    meta('og:description'),
    meta('description'),
  ].firstWhere((s) => s.isNotEmpty, orElse: () => '');
  if (aciklama.length >= 60 && !metin.contains(aciklama)) {
    metin = '$aciklama\n\n$metin'.trim();
  }
  return SayfaIcerigi(
    site: site.isNotEmpty && site.length <= 40 ? site : host,
    baslik: baslik.length > 200 ? '${baslik.substring(0, 200)}…' : baslik,
    metin: metin,
  );
}

const _bloklar = {
  'address', 'article', 'blockquote', 'br', 'dd', 'div', 'dl', 'dt', //
  'figcaption', 'figure', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'hr', 'li',
  'main', 'ol', 'p', 'pre', 'section', 'table', 'tr', 'ul',
};

String _duzMetin(Element kok) {
  final yazi = StringBuffer();
  void gez(Node n, {required bool kod}) {
    if (n is Text) {
      yazi.write(kod ? n.text : n.text.replaceAll(RegExp(r'\s+'), ' '));
      return;
    }
    if (n is! Element) return;
    final ad = n.localName;
    final blok = _bloklar.contains(ad);
    if (blok) yazi.write('\n');
    if (ad == 'li') yazi.write('• ');
    if (ad == 'td' || ad == 'th') yazi.write(' ');
    for (final c in n.nodes) {
      gez(c, kod: kod || ad == 'pre');
    }
    if (blok) yazi.write('\n');
  }

  gez(kok, kod: false);
  return yazi
      .toString()
      .split('\n')
      .map((s) => s.trimRight().replaceFirst(RegExp('^ (?! )'), ''))
      .join('\n')
      // Maddenin yazısı alt satıra düşmüşse işaretin yanına alınır.
      .replaceAll(RegExp(r'•\s+'), '• ')
      .replaceAll(RegExp(r'(• )+'), '• ')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

/// README'deki rozetleri, resimleri, HTML etiketlerini ve başlık işaretlerini
/// atar.
String _markdownSadelestir(String m) => m
    .replaceAll('\r', '')
    .replaceAll(RegExp(r'<!--[\s\S]*?-->'), '')
    .replaceAll(RegExp(r'\[!\[[^\]]*\]\([^)]*\)\]\([^)]*\)'), '')
    .replaceAll(RegExp(r'!\[[^\]]*\](\([^)]*\)|\[[^\]]*\])'), '')
    .replaceAll(RegExp(r'</?[a-zA-Z][^>\n]*>'), '')
    .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]*\)'), (x) => x[1]!)
    .replaceAll(RegExp(r'^\[[^\]]+\]:.*$', multiLine: true), '')
    .replaceAll(RegExp(r'^#{1,6}[ \t]+', multiLine: true), '')
    .replaceAll(RegExp(r'^[ \t]*([-*_])\1{2,}[ \t]*$', multiLine: true), '')
    .replaceAll(RegExp(r'[ \t]+$', multiLine: true), '')
    .replaceAll(RegExp(r'\n{3,}'), '\n\n')
    .trim();

Future<WebYaniti> _agdanGetir(Uri adres, String kabul) async {
  const enFazla = 4 * 1024 * 1024;
  final istemci = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15)
    ..userAgent = 'link-notu/1.0';
  try {
    return await () async {
      final istek = await istemci.getUrl(adres);
      istek
        // Yönlendirilen adres de denetlensin diye elle izlenir.
        ..followRedirects = false
        ..headers.set('Accept', kabul)
        ..headers.set('Accept-Language', 'tr,en;q=0.8');
      final yanit = await istek.close();
      final govde = BytesBuilder(copy: false);
      await for (final p in yanit) {
        govde.add(p);
        if (govde.length > enFazla) break;
      }
      return (
        kod: yanit.statusCode,
        tur: yanit.headers.contentType?.mimeType ?? '',
        karakterKumesi: yanit.headers.contentType?.charset,
        konum: yanit.headers.value(HttpHeaders.locationHeader),
        govde: govde.takeBytes(),
      );
    }().timeout(const Duration(seconds: 40));
  } finally {
    istemci.close(force: true);
  }
}
