import 'icerik.dart';

/// Okunan tweetin saklanan hâli. JSON olarak veritabanında durur.
class TweetIcerigi implements Icerik {
  const TweetIcerigi(this.parcalar, {this.ceviriyeBakildi = true});

  TweetIcerigi.jsondan(Map<String, Object?> j)
    : parcalar = [
        for (final p in j['parcalar']! as List)
          TweetParcasi.jsondan((p as Map).cast()),
      ],
      ceviriyeBakildi = j['ceviriyeBakildi'] == true;

  /// Zincirin tamamı, yazıldığı sırayla. Paylaşılan tweet [TweetParcasi.ana].
  final List<TweetParcasi> parcalar;

  /// Çeviri özelliğinden önce okunan tweetlerde false, bir kez daha bakılır.
  final bool ceviriyeBakildi;

  TweetParcasi get ana =>
      parcalar.firstWhere((p) => p.ana, orElse: () => parcalar.first);

  @override
  Map<String, Object?> toJson() => {
    'parcalar': [for (final p in parcalar) p.toJson()],
    'ceviriyeBakildi': ceviriyeBakildi,
  };

  @override
  String get butunMetin => parcalar.map((p) => p.butunMetin).join('\n');

  /// Orijinaller tekrar sayılmadan okunacak yazı.
  @override
  String get okunacakMetin => parcalar
      .expand((p) => [p, ?p.alinti])
      .map((p) => '${p.gorunenMetin} ${p.makale}')
      .join(' ');

  /// Yeniden okunan tweetin yalnızca çevirilerini alır. Kayıtlı metin, sonradan
  /// silinen zincir parçaları dahil olduğu gibi kalır.
  TweetIcerigi ceviriEkle(TweetIcerigi yeni) => TweetIcerigi([
    for (final p in parcalar) p._ceviriEkle(yeni.parcalar),
  ], ceviriyeBakildi: yeni.ceviriyeBakildi);
}

class TweetParcasi {
  const TweetParcasi({
    required this.kullanici,
    required this.ad,
    required this.metin,
    this.ceviri = '',
    this.ana = false,
    this.makaleBasligi = '',
    this.makale = '',
    this.gorseller = const [],
    this.videoSayisi = 0,
    this.alinti,
  });

  TweetParcasi.jsondan(Map<String, Object?> j)
    : kullanici = j['kullanici']! as String,
      ad = j['ad']! as String,
      metin = j['metin']! as String,
      ceviri = j['ceviri'] as String? ?? '',
      ana = j['ana'] == true,
      makaleBasligi = j['makaleBasligi'] as String? ?? '',
      makale = j['makale'] as String? ?? '',
      gorseller = [...?(j['gorseller'] as List?)?.cast<String>()],
      videoSayisi = j['videoSayisi'] as int? ?? 0,
      alinti = switch (j['alinti']) {
        final Map<dynamic, dynamic> a => TweetParcasi.jsondan(a.cast()),
        _ => null,
      };

  final String kullanici;
  final String ad;
  final String metin;

  /// Türkçe çeviri. Tweet zaten Türkçeyse veya çeviri gelmediyse boş.
  final String ceviri;
  final bool ana;
  final String makaleBasligi;
  final String makale;

  /// Yalnızca adresler; herkese açık tweetlerde özet isteğine eklenir.
  final List<String> gorseller;
  final int videoSayisi;
  final TweetParcasi? alinti;

  Map<String, Object?> toJson() => {
    'kullanici': kullanici,
    'ad': ad,
    'metin': metin,
    if (ceviri.isNotEmpty) 'ceviri': ceviri,
    if (ana) 'ana': true,
    if (makaleBasligi.isNotEmpty) 'makaleBasligi': makaleBasligi,
    if (makale.isNotEmpty) 'makale': makale,
    if (gorseller.isNotEmpty) 'gorseller': gorseller,
    if (videoSayisi > 0) 'videoSayisi': videoSayisi,
    if (alinti != null) 'alinti': alinti!.toJson(),
  };

  /// Ekranda önce gösterilen metin: varsa Türkçesi.
  String get gorunenMetin => ceviri.isNotEmpty ? ceviri : metin;

  TweetParcasi _ceviriEkle(Iterable<TweetParcasi> yeniler) {
    final ayni = yeniler
        .where((y) => y.kullanici == kullanici && y.metin == metin)
        .firstOrNull;
    if (ayni == null) return this;
    return TweetParcasi(
      kullanici: kullanici,
      ad: ad,
      metin: metin,
      ceviri: ayni.ceviri.isNotEmpty ? ayni.ceviri : ceviri,
      ana: ana,
      makaleBasligi: makaleBasligi,
      makale: makale,
      gorseller: gorseller,
      videoSayisi: videoSayisi,
      alinti: alinti?._ceviriEkle([?ayni.alinti]),
    );
  }

  /// Aramanın baktığı yazılar: çeviri de orijinal de içinde.
  String get butunMetin => [
    '@$kullanici $ad',
    ceviri,
    metin,
    makaleBasligi,
    makale,
    ?alinti?.butunMetin,
  ].where((s) => s.trim().isNotEmpty).join('\n');
}
