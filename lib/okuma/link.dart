/// `name` değerleri veritabanına yazılır, değiştirilmemeli.
enum Tur {
  not('Not'),
  tweet('Tweet'),
  youtube('YouTube'),
  web('Web');

  const Tur(this.ad);

  final String ad;
}

/// Yazılan veya paylaşılan metnin çözülmüş hâli.
class Ayrik {
  const Ayrik({
    required this.tur,
    required this.metin,
    this.link,
    this.anahtar,
  });

  final Tur tur;

  /// Linkli notta linkin yanındaki yazı, düz notta metnin tamamı.
  final String metin;
  final String? link;

  /// Aynı içeriği tanıtan değer: linkin sonu farklı olsa da değişmez.
  /// Metinde tek link yoksa boştur.
  final String? anahtar;
}

final _linkDeseni = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);

/// Cümle sonundaki noktalama linkten sayılmaz.
String _sonuTemizle(String link) =>
    link.replaceFirst(RegExp(r'''[.,;:!?)\]}'"…]+$'''), '');

/// Yazıdaki linklerin başı ve sonu.
List<(int, int)> linkYerleri(String yazi) => [
  for (final b in _linkDeseni.allMatches(yazi))
    if (Uri.tryParse(_sonuTemizle(b[0]!))?.host.isNotEmpty ?? false)
      (b.start, b.start + _sonuTemizle(b[0]!).length),
];

/// Tek bir link varsa onu yanındaki yazıdan ayırır. Birden fazla link varsa
/// metin düz not olarak kalır.
Ayrik ayir(String yazi) {
  final metin = yazi.trim();
  final bulunan = _linkDeseni.allMatches(metin).toList();
  if (bulunan.length != 1) return Ayrik(tur: Tur.not, metin: metin);

  final link = _sonuTemizle(bulunan.single[0]!);
  final (tur, anahtar) = _tani(link);
  if (tur == Tur.not) return Ayrik(tur: tur, metin: metin, anahtar: anahtar);

  final kalan = metin
      .replaceRange(
        bulunan.single.start,
        bulunan.single.start + link.length,
        '',
      )
      .split('\n')
      .map((s) => s.replaceAll(RegExp('[ \t]+'), ' ').trim())
      .join('\n')
      .trim();
  return Ayrik(tur: tur, metin: kalan, link: link, anahtar: anahtar);
}

/// Linkin türü ve aynı içeriği tanıtan değer.
(Tur, String?) linkiTani(String link) => _tani(link);

(Tur, String?) _tani(String link) {
  final u = Uri.tryParse(link);
  if (u == null || u.host.isEmpty) return (Tur.not, null);
  final site = u.host.toLowerCase().replaceFirst(
    RegExp(r'^(www|m|mobile|music)\.'),
    '',
  );
  final yol = u.pathSegments.where((s) => s.isNotEmpty).toList();

  if (const {
    'x.com',
    'twitter.com',
    'fxtwitter.com',
    'vxtwitter.com',
    'fixupx.com',
  }.contains(site)) {
    final i = yol.indexWhere((s) => s == 'status' || s == 'statuses');
    final id = i >= 0 && i + 1 < yol.length ? yol[i + 1] : '';
    if (RegExp(r'^\d{2,20}$').hasMatch(id)) return (Tur.tweet, 'tweet:$id');
  }

  if (site == 'youtu.be' || site == 'youtube.com') {
    final id = switch (yol) {
      [final id, ...] when site == 'youtu.be' => id,
      ['shorts' || 'live' || 'embed', final id, ...] => id,
      ['watch', ...] => u.queryParameters['v'] ?? '',
      _ => '',
    };
    if (RegExp(r'^[\w-]{11}$').hasMatch(id)) {
      return (Tur.youtube, 'youtube:$id');
    }
  }
  // X ve YouTube'un diğer sayfaları (profil, arama) okunamıyor.
  if (site == 'x.com' ||
      site == 'twitter.com' ||
      site == 'youtube.com' ||
      site == 'youtu.be') {
    return (Tur.not, _webAnahtari(u));
  }
  return (herkeseAcik(u) ? Tur.web : Tur.not, _webAnahtari(u));
}

/// Aynı sayfanın takip ekleri farklı linkleri tek sayılır.
String _webAnahtari(Uri u) {
  final sorgu = [
    for (final MapEntry(:key, value: degerler) in u.queryParametersAll.entries)
      if (!RegExp(r'^(utm_.*|fbclid|gclid|igshid|mc_[ce]id|si|ref_src)$')
          .hasMatch(key))
        for (final d in degerler) '$key=$d',
  ]..sort();
  final site = u.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
  final kapi = u.hasPort && u.port != 80 && u.port != 443 ? ':${u.port}' : '';
  final yol = u.path.replaceFirst(RegExp(r'/+$'), '');
  return 'link:$site$kapi$yol${sorgu.isEmpty ? '' : '?${sorgu.join('&')}'}';
}

/// Videoyu verilen saniyeden açan link.
String videoAniLinki(String link, int saniye) {
  final anahtar = _tani(link).$2 ?? '';
  if (!anahtar.startsWith('youtube:')) return link;
  return 'https://www.youtube.com/watch'
      '?v=${anahtar.replaceFirst('youtube:', '')}&t=${saniye}s';
}

/// Ev ağındaki adresler (modem, yazıcı) okunmaz.
bool herkeseAcik(Uri u) {
  if (u.scheme != 'https' && u.scheme != 'http') return false;
  final h = u.host.toLowerCase();
  if (!h.contains('.') || h.contains(':')) return false;
  if (h.endsWith('.local') || h.endsWith('.internal') || h.endsWith('.lan')) {
    return false;
  }
  return !RegExp(r'^(0|10|127|169\.254|192\.168|172\.(1[6-9]|2\d|3[01]))\.')
      .hasMatch(h);
}
