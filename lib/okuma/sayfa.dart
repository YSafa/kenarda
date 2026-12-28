import 'icerik.dart';

/// Okunan web sayfasının saklanan hâli.
class SayfaIcerigi implements Icerik {
  const SayfaIcerigi({
    required this.site,
    required this.baslik,
    required this.metin,
  });

  SayfaIcerigi.jsondan(Map<String, Object?> j)
    : site = j['site']! as String,
      baslik = j['baslik']! as String,
      metin = j['metin']! as String;

  final String site;
  final String baslik;
  final String metin;

  @override
  Map<String, Object?> toJson() => {
    'sayfa': {'site': site, 'baslik': baslik, 'metin': metin},
  };

  @override
  String get butunMetin => '$site\n$baslik\n$metin';

  @override
  String get okunacakMetin => metin;
}
