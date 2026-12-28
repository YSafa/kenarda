import 'sayfa.dart';
import 'tweet.dart';
import 'video.dart';

/// Linkten okunup saklanan içerik: tweet, web sayfası veya video bilgisi.
abstract interface class Icerik {
  Map<String, Object?> toJson();

  /// Aramanın baktığı bütün yazılar.
  String get butunMetin;

  /// Okuma süresi hesabı için, tekrarsız metin.
  String get okunacakMetin;

  static Icerik jsondan(Map<String, Object?> j) => switch (j) {
    {'sayfa': final Map<dynamic, dynamic> s} => SayfaIcerigi.jsondan(s.cast()),
    {'video': final Map<dynamic, dynamic> v} => VideoIcerigi.jsondan(v.cast()),
    _ => TweetIcerigi.jsondan(j),
  };
}
