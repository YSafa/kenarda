/// Yapay zekânın bir tweet için yazdıkları.
class Yorum {
  const Yorum({
    required this.baslik,
    required this.ozet,
    required this.fayda,
    this.ayrinti = const [],
    this.dikkat = '',
    this.eskiKonular = const [],
    this.yeniKonular = const [],
    this.anlar = const [],
    this.model = '',
  });

  final String baslik;
  final String ozet;
  final List<String> ayrinti;
  final String fayda;

  /// Reklam veya doğrulanmamış iddia uyarısı, yoksa boş.
  final String dikkat;

  /// Önerilen var olan konuların numaraları, en uygunu başta.
  final List<int> eskiKonular;

  /// Önerilen yeni konu adları. Kullanıcı seçip kaydetmeden konu olmazlar.
  final List<String> yeniKonular;
  final String model;

  /// Videodaki önemli anlar: saniye ve açıklama, zaman sırasıyla.
  final List<(int, String)> anlar;

  String get butunMetin => [
    baslik,
    ozet,
    ...ayrinti,
    fayda,
    dikkat,
    for (final (_, yazi) in anlar) yazi,
  ].join('\n');
}

/// `name` değerleri veritabanına yazılır, değiştirilmemeli.
enum YorumDurumu {
  bekliyor,
  tamam,
  yapilamadi,
  hassas,

  /// Kullanıcı "Özetle" demeden istek atılmaz (uzun ve eski videolar).
  onayBekliyor,
}

/// Özetin hazırlanma durumu.
class YorumIsi {
  const YorumIsi({
    required this.durum,
    this.neden = '',
    this.deneme = 0,
    this.ayrintili = false,
    this.islem,
  });

  final YorumDurumu durum;
  final String neden;
  final int deneme;

  /// Kullanıcı ayrıntılı özet istedi. Hazır özet, yenisi gelene kadar durur.
  final bool ayrintili;

  /// Google'da süren ayrıntılı özetin numarası.
  final String? islem;
}
