import 'package:material_ui/material_ui.dart';

import '../okuma/icerik.dart';
import '../okuma/link.dart';
import '../okuma/sayfa.dart';
import '../okuma/tweet.dart';
import '../okuma/video.dart';
import '../simgeler.dart';
import '../tema.dart';
import '../yorum/yorum.dart';

/// `name` değerleri veritabanına yazılır, değiştirilmemeli.
enum Durum {
  bakilacak('Bakılacak'),
  denendi('Denendi'),
  arsiv('Arşiv');

  const Durum(this.ad);

  final String ad;
}

class Konu {
  const Konu({
    required this.id,
    required this.ad,
    required this.renk,
    required this.simge,
  });

  Konu.satirdan(Map<String, Object?> s)
    : id = s['id']! as int,
      ad = s['ad']! as String,
      renk = Color(s['renk']! as int),
      simge = Simge.values.asNameMap()[s['simge']] ?? Simge.etiket;

  final int id;
  final String ad;
  final Color renk;
  final Simge simge;

  Color get yaziRengi => okunurYaziRengi(renk);
}

/// `name` değerleri veritabanına yazılır, değiştirilmemeli.
enum OkumaDurumu { bekliyor, okundu, okunamadi, elle }

/// Linkin okunma durumu. Düz notta yoktur.
class Okuma {
  const Okuma({
    required this.durum,
    this.neden = '',
    this.deneme = 0,
    this.okunan,
    this.elleMetin = '',
  });

  final OkumaDurumu durum;

  /// Kullanıcıya gösterilen açıklama: neden beklediği veya okunamadığı.
  final String neden;

  /// İnternet varken başarısız olan deneme sayısı.
  final int deneme;
  final Icerik? okunan;

  /// Okunan şey tweetse.
  TweetIcerigi? get icerik => switch (okunan) {
    final TweetIcerigi t => t,
    _ => null,
  };

  /// Okunan şey web sayfasıysa.
  SayfaIcerigi? get sayfa => switch (okunan) {
    final SayfaIcerigi s => s,
    _ => null,
  };

  /// Okunan şey YouTube videosuysa.
  VideoIcerigi? get video => switch (okunan) {
    final VideoIcerigi v => v,
    _ => null,
  };

  /// Okunamayan link için kullanıcının eklediği metin.
  final String elleMetin;

  String get metin => okunan?.butunMetin ?? elleMetin;
}

/// Önerilen konu yerine başkasının seçildiği not: özetin başlığı ve seçilen
/// konuların adları.
typedef KonuDuzeltmesi = ({String baslik, List<String> konular});

/// Nota eklenen görüntü veya dosya.
class Ek {
  const Ek({
    this.id = 0,
    required this.dosya,
    required this.ad,
    required this.tur,
    required this.boyut,
  });

  Ek.haritadan(Map<Object?, Object?> m)
    : id = m['id'] as int? ?? 0,
      dosya = m['dosya']! as String,
      ad = m['ad']! as String,
      tur = m['tur']! as String,
      boyut = m['boyut']! as int;

  /// Henüz nota bağlanmadıysa 0.
  final int id;

  /// Ekler klasöründeki ad, telefonun verdiği benzersiz değer.
  final String dosya;

  /// Kullanıcının gördüğü ad.
  final String ad;
  final String tur;
  final int boyut;

  bool get gorsel => tur.startsWith('image/') && tur != 'image/svg+xml';
}

class Not {
  const Not({
    required this.id,
    required this.baslik,
    required this.metin,
    required this.durum,
    required this.olusturma,
    required this.durumTarihi,
    this.toplu = 0,
    this.ekler = const [],
    this.silindi,
    this.hatirlatma = const [],
    this._hatirlatmaTarihi,
    required this.acildi,
    required this.konular,
    this.tur = Tur.not,
    this.link,
    this.anahtar,
    this.okuma,
    this.yorum,
    this.yorumIsi,
  });

  final int id;

  /// Kullanıcının yazdığı başlık, boş olabilir. Ekranda [gorunenBaslik] yazar.
  final String baslik;

  /// Düz notta notun kendisi, linkli notta kullanıcının kendi notu.
  final String metin;
  final Durum durum;
  final DateTime olusturma;

  /// Sohbetten toplu aktarıldıysa aktarma anı (milisaniye), değilse 0.
  final int toplu;

  final List<Ek> ekler;

  /// Son silinenler'e atıldığı an, silinmediyse boş.
  final DateTime? silindi;

  /// Hatırlatmalar [hatirlatmaTarihi]'nden kaç gün sonra, küçükten büyüğe.
  final List<int> hatirlatma;
  final DateTime? _hatirlatmaTarihi;
  DateTime get hatirlatmaTarihi => _hatirlatmaTarihi ?? durumTarihi;

  /// Hatırlatma günlerinin tarihleri, saatsiz.
  List<DateTime> get hatirlatmaGunleri => [
    for (final g in hatirlatma)
      DateTime(
        hatirlatmaTarihi.year,
        hatirlatmaTarihi.month,
        hatirlatmaTarihi.day + g,
      ),
  ];

  /// Şimdiki duruma geçtiği an. Bekleme süresi buradan sayılır.
  final DateTime durumTarihi;
  final bool acildi;

  /// Konular ekranındaki sırayla. Yalnızca paylaşılıp konusu henüz
  /// seçilmemiş notta boştur.
  final List<Konu> konular;
  final Tur tur;
  final String? link;
  final String? anahtar;
  final Okuma? okuma;
  final Yorum? yorum;

  /// Özetin hazırlanma durumu. Özet hiç istenmemişse boş.
  final YorumIsi? yorumIsi;

  /// Linkin metni elde var, özetlenebilir.
  bool get ozetlenebilir =>
      okuma?.durum == OkumaDurumu.okundu || okuma?.durum == OkumaDurumu.elle;

  bool get konuBekliyor => konular.isEmpty;

  bool get yeni => durum == Durum.bakilacak && !acildi;

  /// İçinde tek bir tweet veya site linki olan düz not, okunmuş nota
  /// çevrilebilir.
  Ayrik? get okunabilirLink {
    if (tur != Tur.not) return null;
    final a = ayir(metin);
    return a.tur == Tur.tweet || a.tur == Tur.web ? a : null;
  }

  (String, String) get _bolunmus {
    if (tur != Tur.not) {
      return (_linkBasligi, metin.isNotEmpty ? metin : yorum?.ozet ?? _kimden);
    }
    if (baslik.isNotEmpty) return (baslik, metin);
    final satirSonu = metin.indexOf('\n');
    return satirSonu < 0
        ? (metin, '')
        : (
            metin.substring(0, satirSonu).trim(),
            metin.substring(satirSonu).trim(),
          );
  }

  String get _linkBasligi {
    if (baslik.isNotEmpty) return baslik;
    if (yorum case final yorum?) return yorum.baslik;
    final ana = okuma?.icerik?.ana;
    for (final aday in [
      ana?.gorunenMetin,
      ana?.makaleBasligi,
      ana?.alinti?.gorunenMetin,
      okuma?.sayfa?.baslik,
      okuma?.video?.baslik,
      okuma?.elleMetin,
    ]) {
      final satir = (aday ?? '')
          .split('\n')
          .map((s) => s.trim())
          .firstWhere((s) => s.isNotEmpty, orElse: () => '');
      if (satir.isNotEmpty) return _kisalt(satir, 90);
    }
    if (tur == Tur.web) return _site;
    if (tur == Tur.youtube) return 'YouTube videosu';
    return okuma?.durum == OkumaDurumu.okunamadi
        ? 'Okunamayan tweet'
        : 'Okunmayı bekleyen tweet';
  }

  String get _site =>
      Uri.tryParse(link ?? '')?.host.replaceFirst('www.', '') ?? 'Web sayfası';

  String get _kimden {
    if (okuma?.sayfa case final sayfa?) return sayfa.site;
    if (okuma?.video case final video?) return video.kanal;
    final ana = okuma?.icerik?.ana;
    return ana == null ? link ?? '' : '${ana.ad} @${ana.kullanici}'.trim();
  }

  String get gorunenBaslik => _bolunmus.$1;

  /// Başlık olarak gösterilen ilk satır burada tekrarlanmaz.
  String get gorunenMetin => _bolunmus.$2;

  /// Düz notun seçilip kopyalanabilen metni. İlk satır link veya uzunsa
  /// başlıkta kısalabileceği için burada da bütünüyle durur.
  String get secilebilirMetin =>
      baslik.isEmpty &&
          (gorunenBaslik.length > 80 || gorunenBaslik.contains('://'))
      ? metin
      : gorunenMetin;

  /// Aramanın baktığı bütün yazılar.
  String get aranacakMetin => [
    baslik,
    metin,
    ?link,
    ?okuma?.metin,
    ?yorum?.butunMetin,
    for (final e in ekler) e.ad,
  ].join(' ');

  int bekledigiGun(DateTime simdi) => _gunFarki(durumTarihi, simdi);

  bool gecikti(DateTime simdi) =>
      durum == Durum.bakilacak && bekledigiGun(simdi) >= 3;

  /// Listede en altta yazan "3 gündür bekliyor · Not" satırı.
  String altBilgi(DateTime simdi) =>
      '${konuBekliyor ? 'Konu bekliyor' : _zaman(simdi)} · ${tur.ad}$_sure'
      '${ekler.isEmpty ? '' : ', ${ekler.length} ek'}';

  /// Videoda ", 12 dk".
  String get _sure {
    final sure = okuma?.video?.sure;
    return sure == null ? '' : ', ${kisaSure(sure)}';
  }

  String _zaman(DateTime simdi) {
    if (durum != Durum.bakilacak) {
      final yil = durumTarihi.year == simdi.year ? '' : ' ${durumTarihi.year}';
      return '${durumTarihi.day} ${_aylar[durumTarihi.month - 1]}$yil';
    }
    if (yeni) return 'Yeni';
    return switch (bekledigiGun(simdi)) {
      <= 0 => 'Bugün',
      1 => 'Dün',
      2 => '2 gün önce',
      final gun => '$gun gündür bekliyor',
    };
  }
}

/// Kelimeyi bölmeden kısaltır.
String _kisalt(String yazi, int uzunluk) {
  if (yazi.length <= uzunluk) return yazi;
  final kesik = yazi.substring(0, uzunluk);
  final bosluk = kesik.lastIndexOf(' ');
  return '${(bosluk > uzunluk ~/ 2 ? kesik.substring(0, bosluk) : kesik).trimRight()}…';
}

const _aylar = [
  'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', //
  'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
];

/// Saatten bağımsız takvim günü farkı: dün gece eklenen not "Dün" olur.
int _gunFarki(DateTime once, DateTime sonra) => DateTime.utc(
  sonra.year,
  sonra.month,
  sonra.day,
).difference(DateTime.utc(once.year, once.month, once.day)).inDays;

/// Büyük-küçük harf ve Türkçe harf farkını kaldırır: "Işık" ile "isik" eşleşir.
String sade(String yazi) {
  const harfler = {
    'ç': 'c', 'ğ': 'g', 'ı': 'i', 'ö': 'o', 'ş': 's', 'ü': 'u', //
    'â': 'a', 'î': 'i', 'û': 'u',
  };
  return yazi
      .replaceAll('İ', 'i')
      .toLowerCase()
      .replaceAllMapped(RegExp('[çğıöşüâîû]'), (m) => harfler[m[0]]!)
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
