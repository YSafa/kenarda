import 'link.dart';

/// Sohbet dosyasında bulunan link. Mesajın yazısı ve gönderen alınmaz.
class SohbetLinki {
  const SohbetLinki({
    required this.tur,
    required this.link,
    required this.anahtar,
    this.tarih,
  });

  final Tur tur;
  final String link;
  final String anahtar;

  /// Mesajın tarihi, okunamadıysa boş.
  final DateTime? tarih;
}

// Android "28.12.2026 16:27 - Ad: …", iPhone "[28.12.2026, 16:27:01] Ad: …".
// Başta görünmeyen yön işareti olabilir.
final _mesajBasi = RegExp(
  r'^[\u200e\u200f\u202a]*\[?(\d{1,4})[./-](\d{1,2})[./-](\d{2,4}),?\s+'
  r'(\d{1,2})[:.](\d{2})(?:[:.]\d{2})?\s*([AaPp])?',
);

/// WhatsApp'tan dışa aktarılan sohbetteki linkler, dosyadaki sırayla. Aynı
/// içerik bir kez alınır, ilk paylaşıldığı tarihle.
List<SohbetLinki> sohbettekiLinkler(String metin) {
  final satirlar = metin.split(RegExp(r'\r?\n'));
  final aylarOnce = _aylarOnce(satirlar);
  final sonuc = <String, SohbetLinki>{};
  DateTime? tarih;
  for (final satir in satirlar) {
    if (_mesajBasi.firstMatch(satir) case final m?) {
      tarih = _tarih(m, aylarOnce);
    }
    for (final (bas, bit) in linkYerleri(satir)) {
      final link = satir.substring(bas, bit);
      final (tur, anahtar) = linkiTani(link);
      if (tur == Tur.not || anahtar == null) continue;
      // Grup davetleri okunacak bir şey değil, başkasına ait de olabilir.
      if (Uri.parse(link).host.endsWith('whatsapp.com')) continue;
      sonuc.putIfAbsent(
        anahtar,
        () => SohbetLinki(tur: tur, link: link, anahtar: anahtar, tarih: tarih),
      );
    }
  }
  return sonuc.values.toList();
}

/// Telefon İngilizceyse (ABD) tarih ay/gün/yıl yazılır. İkinci sayısı 12'yi
/// geçen bir tarih varsa dosyanın tamamı öyledir.
bool _aylarOnce(List<String> satirlar) {
  for (final s in satirlar) {
    final m = _mesajBasi.firstMatch(s);
    if (m != null && m[1]!.length <= 2 && int.parse(m[2]!) > 12) return true;
  }
  return false;
}

DateTime? _tarih(RegExpMatch m, bool aylarOnce) {
  final (a, b, c) = (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  final (yil, ay, gun) = m[1]!.length == 4
      ? (a, b, c)
      : aylarOnce
      ? (c, a, b)
      : (c, b, a);
  var saat = int.parse(m[4]!);
  if (m[6]?.toLowerCase() == 'p' && saat < 12) saat += 12;
  if (m[6]?.toLowerCase() == 'a' && saat == 12) saat = 0;
  final tamYil = yil < 100 ? 2000 + yil : yil;
  final t = DateTime(tamYil, ay, gun, saat, int.parse(m[5]!));
  // 45. gün gibi değerler başka aya kaymasın.
  return t.month == ay && t.day == gun ? t : null;
}
