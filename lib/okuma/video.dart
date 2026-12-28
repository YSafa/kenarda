import 'icerik.dart';

/// YouTube videosunun saklanan bilgisi. Videonun kendisi saklanmaz.
class VideoIcerigi implements Icerik {
  const VideoIcerigi({
    required this.baslik,
    required this.kanal,
    this.sure,
    this.aciklama = '',
    this.canli = false,
  });

  VideoIcerigi.jsondan(Map<String, Object?> j)
    : baslik = j['baslik']! as String,
      kanal = j['kanal']! as String,
      sure = j['sure'] as int?,
      aciklama = j['aciklama'] as String? ?? '',
      canli = j['canli'] == true;

  final String baslik;
  final String kanal;

  /// Saniye. Öğrenilemediyse boş.
  final int? sure;
  final String aciklama;

  /// Okunduğu anda yayındaydı.
  final bool canli;

  @override
  Map<String, Object?> toJson() => {
    'video': {
      'baslik': baslik,
      'kanal': kanal,
      'sure': ?sure,
      if (aciklama.isNotEmpty) 'aciklama': aciklama,
      if (canli) 'canli': true,
    },
  };

  @override
  String get butunMetin => '$baslik\n$kanal\n$aciklama';

  @override
  String get okunacakMetin => '';
}

/// "18:40" veya "1:56:20".
String sureYaz(int saniye) {
  String iki(int n) => '$n'.padLeft(2, '0');
  final saat = saniye ~/ 3600;
  final kalan = '${iki(saniye % 3600 ~/ 60)}:${iki(saniye % 60)}';
  return saat > 0 ? '$saat:$kalan' : kalan;
}

/// Listelerde görünen kısa süre: "12 dk", "1 sa 5 dk", "45 sn".
String kisaSure(int saniye) {
  if (saniye < 60) return '$saniye sn';
  final dk = (saniye / 60).round();
  if (dk < 60) return '$dk dk';
  return dk % 60 == 0 ? '${dk ~/ 60} sa' : '${dk ~/ 60} sa ${dk % 60} dk';
}
