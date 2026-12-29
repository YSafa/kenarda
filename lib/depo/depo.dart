import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../okuma/icerik.dart';
import '../okuma/link.dart';
import '../okuma/sohbet.dart';
import '../okuma/tweet.dart';
import '../okuma/video.dart';
import '../simgeler.dart';
import '../tema.dart';
import '../yorum/hassas.dart';
import '../yorum/yorum.dart';
import 'modeller.dart';

/// `ad` değerleri veritabanına yazılır, değiştirilmemeli.
enum Ayar {
  ilgiAlani,

  /// Google anahtarı reddetti. Yeni anahtar kaydedilince silinir.
  anahtarGecersiz,

  /// Günlük Gemini sınırının dolduğu gün.
  sinirGunu,

  /// Ayrıntılı özet modelinin sınırının dolduğu gün.
  ayrintiliSinirGunu,

  /// "Kayıtlı tweetler özetlensin mi?" sorusu cevaplandı.
  eskilerSoruldu,

  /// Bugün özetletilen toplu aktarılmış not sayısı, "gün sayı" biçiminde.
  topluSayaci,

  /// Bugün özetletilen video süresi, "gün saniye" biçiminde.
  videoKotasi,

  /// Önemli kayıtlarının son parolalı yedeği, milisaniye. Kayıtların kendisi
  /// burada değil, kasadadır.
  onemliYedek,

  /// Hatırlatma saati, gece yarısından dakika ("1140") veya "kapali".
  hatirlatma,

  /// Yeni notların hatırlatma günleri, "3" veya "3,7". Boşsa hatırlatılmaz.
  hatirlatmaGunleri,

  /// Son silinenler kaç gün saklanır: "30" veya "90".
  saklamaGunu,

  /// Bildirim izni bir kez açıklanıp soruldu.
  hatirlatmaSoruldu,
}

/// Sohbetten aktarılanların girdiği konu. Yapay zekâya önerilmez.
const topluKonuAdi = "WhatsApp'tan";

/// Saniye. Buna kadar olan videolar sormadan özetlenir.
const sormadanVideo = 60 * 60;

/// Saniye. Bundan uzun video özetlenmez.
const enUzunVideo = 3 * 60 * 60;

/// [Depo.iceAktar] sonucu.
typedef AktarmaSonucu = ({int notSayisi, int konuSayisi, int zatenVar});

/// [Depo.ekle] sonucu.
typedef Kayit = ({
  int notId,
  bool zatenVar,
  bool yaziEklendi,

  /// Son silinenler'deydi, geri getirildi.
  bool geriGeldi,
});

/// Notlar ve konular. Her yazmadan sonra listeler veritabanından yenilenir.
class Depo extends ChangeNotifier {
  Depo._(this._db, this.simdi);

  static Future<Depo> ac(
    Database db, {
    DateTime Function() simdi = DateTime.now,
  }) async {
    final depo = Depo._(db, simdi);
    await depo._yenile();
    return depo;
  }

  final Database _db;

  /// Testlerde saat değiştirilebilsin diye dışarıdan verilir.
  final DateTime Function() simdi;

  /// Okunacak yeni bir tweet olunca çağrılır (bkz. OkumaServisi).
  void Function()? okumaIstendi;

  /// Özetlenecek tweet olunca çağrılır (bkz. YorumServisi).
  void Function()? yorumIstendi;

  var _ayarlar = const <String, String>{};

  String? ayar(Ayar ayar) => _ayarlar[ayar.name];

  List<Konu> konular = const [];
  List<Not> notlar = const [];

  Future<void> kapat() => _db.close();

  /// Arka planda okunan tweetleri ekrana getirir.
  Future<void> yenile() => _yenile();

  Future<void> _yenile() async {
    konular = [
      for (final s in await _db.query('konular', orderBy: 'sira, id'))
        Konu.satirdan(s),
    ];
    final notunKonulari = <int, Set<int>>{};
    for (final s in await _db.query('not_konu')) {
      (notunKonulari[s['not_id']! as int] ??= {}).add(s['konu_id']! as int);
    }
    final okumalar = {
      for (final s in await _db.query('okumalar')) s['not_id']: _okuma(s),
    };
    _ayarlar = {
      for (final s in await _db.query('ayarlar'))
        s['ad']! as String: s['deger']! as String,
    };
    final yorumlar = {
      for (final s in await _db.query('yorumlar')) s['not_id']: _yorum(s),
    };
    final yorumIsleri = {
      for (final s in await _db.query('yorum_isleri'))
        s['not_id']: YorumIsi(
          durum: YorumDurumu.values.byName(s['durum']! as String),
          neden: s['neden']! as String,
          deneme: s['deneme']! as int,
          ayrintili: s['ayrintili'] == 1,
          islem: s['islem'] as String?,
        ),
    };
    final ekler = <Object?, List<Ek>>{};
    for (final s in await _db.query('ekler', orderBy: 'id')) {
      (ekler[s['not_id']] ??= []).add(Ek.haritadan(s));
    }
    DateTime tarih(Object? ms) =>
        DateTime.fromMillisecondsSinceEpoch(ms! as int);
    final hepsi = [
      for (final s in await _db.query('notlar'))
        Not(
          id: s['id']! as int,
          baslik: s['baslik']! as String,
          metin: s['metin']! as String,
          durum: Durum.values.byName(s['durum']! as String),
          olusturma: tarih(s['olusturma']),
          durumTarihi: tarih(s['durum_tarihi']),
          toplu: s['toplu']! as int,
          silindi: s['silindi'] == 0 ? null : tarih(s['silindi']),
          hatirlatma: gunleriOku(s['hatirlatma']! as String),
          hatirlatmaTarihi: tarih(s['hatirlatma_tarihi']),
          acildi: s['acildi'] == 1,
          tur: Tur.values.byName(s['tur']! as String),
          link: s['link'] as String?,
          anahtar: s['anahtar'] as String?,
          okuma: okumalar[s['id']],
          yorum: yorumlar[s['id']],
          yorumIsi: yorumIsleri[s['id']],
          ekler: ekler[s['id']] ?? const [],
          konular: [
            for (final k in konular)
              if (notunKonulari[s['id']]?.contains(k.id) ?? false) k,
          ],
        ),
    ];
    notlar = [...hepsi.where((n) => n.silindi == null)];
    silinenler = [...hepsi.where((n) => n.silindi != null)]
      ..sort((a, b) => b.silindi!.compareTo(a.silindi!));
    notifyListeners();
  }

  static Okuma _okuma(Map<String, Object?> s) {
    final durum = OkumaDurumu.values.byName(s['durum']! as String);
    final icerik = s['icerik'] as String?;
    return Okuma(
      durum: durum,
      neden: s['neden']! as String,
      deneme: s['deneme']! as int,
      okunan: durum == OkumaDurumu.okundu && icerik != null
          ? Icerik.jsondan((jsonDecode(icerik) as Map).cast())
          : null,
      elleMetin: durum == OkumaDurumu.elle ? icerik ?? '' : '',
    );
  }

  static Yorum _yorum(Map<String, Object?> s) {
    final oneriler = jsonDecode(s['oneriler']! as String) as Map;
    return Yorum(
      baslik: s['baslik']! as String,
      ozet: s['ozet']! as String,
      ayrinti: (jsonDecode(s['ayrinti']! as String) as List).cast(),
      fayda: s['fayda']! as String,
      dikkat: s['dikkat']! as String,
      eskiKonular: (oneriler['eski'] as List).cast(),
      yeniKonular: (oneriler['yeni'] as List).cast(),
      anlar: [
        for (final a in jsonDecode(s['anlar']! as String) as List)
          ((a as List)[0] as int, a[1] as String),
      ],
      model: s['model']! as String,
    );
  }

  Future<void> ayarYaz(Ayar ayar, String? deger) async {
    if (deger == null) {
      await _db.delete('ayarlar', where: 'ad = ?', whereArgs: [ayar.name]);
    } else {
      await _db.insert('ayarlar', {
        'ad': ayar.name,
        'deger': deger,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await _yenile();
  }

  // ---------- Ekler ----------

  /// Eklerin durduğu klasör, uygulama açılınca verilir.
  String ekKlasoru = '';

  /// Son silinenler'dekiler dahil, notlarda geçen bütün ek dosyaları.
  List<String> get ekDosyalari => [
    for (final n in [...notlar, ...silinenler])
      for (final e in n.ekler) e.dosya,
  ];

  Future<void> ekEkle(int notId, List<Ek> ekler) async {
    await _db.transaction((t) => _ekleriYaz(t, notId, ekler));
    await _yenile();
  }

  static Future<void> _ekleriYaz(Transaction t, int notId, List<Ek> l) async {
    for (final e in l) {
      await t.insert('ekler', {
        'not_id': notId,
        'dosya': e.dosya,
        'ad': e.ad,
        'tur': e.tur,
        'boyut': e.boyut,
      });
    }
  }

  /// Dosyanın kendisini sonraki açılışta Sistem.ekleriTemizle siler.
  Future<void> ekSil(int id) async {
    await _db.delete('ekler', where: 'id = ?', whereArgs: [id]);
    await _yenile();
  }

  Future<void> baslikYaz(int id, String baslik) async {
    if (baslik.trim().isEmpty) return;
    await _db.update(
      'notlar',
      {'baslik': baslik.trim()},
      where: 'id = ?',
      whereArgs: [id],
    );
    await _yenile();
  }

  // ---------- Son silinenler ----------

  /// Silinip henüz kalıcı olarak gitmemiş notlar, en son silinen üstte. Hiçbir
  /// listede, aramada, hatırlatmada ve özet sırasında yer almazlar.
  List<Not> silinenler = const [];

  /// Son silinenler kaç gün saklanır.
  int get saklamaGunu => int.tryParse(ayar(Ayar.saklamaGunu) ?? '') ?? 30;

  Future<void> geriGetir(int id) async {
    final n = silinenler.where((n) => n.id == id).firstOrNull;
    if (n == null) return;
    await _db.update(
      'notlar',
      {
        'silindi': 0,
        // Geçmiş hatırlatmalar geri gelir gelmez çalmasın, süre baştan başlar.
        'hatirlatma_tarihi': simdi().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    await _yenile();
    if (okunacaklar.isNotEmpty || yorumlanacaklar.isNotEmpty) {
      okumaIstendi?.call();
    }
  }

  Future<void> kaliciSil(Iterable<int> idler) async {
    await _db.transaction((t) async {
      for (final id in idler) {
        await t.delete('notlar', where: 'id = ?', whereArgs: [id]);
      }
    });
    await _yenile();
  }

  /// Saklama süresi dolanları kalıcı siler, uygulama açılınca çağrılır.
  Future<void> suresiDolanlariSil() async {
    final sinir = simdi().subtract(Duration(days: saklamaGunu));
    final eski = [
      for (final n in silinenler)
        if (n.silindi!.isBefore(sinir)) n.id,
    ];
    if (eski.isNotEmpty) await kaliciSil(eski);
  }

  Not? _silinenLinkli(String? anahtar) => anahtar == null
      ? null
      : silinenler
            .where((n) => (n.anahtar ?? ayir(n.metin).anahtar) == anahtar)
            .firstOrNull;

  // ---------- Hatırlatma ----------

  /// Yeni nota yazılacak hatırlatma günleri.
  List<int> get varsayilanGunler =>
      gunleriOku(ayar(Ayar.hatirlatmaGunleri) ?? '3');

  /// Günler bugünden sayılır.
  Future<void> hatirlatmaAyarla(int id, List<int> gunler) async {
    await _db.update(
      'notlar',
      _hatirlatma(gunler, simdi()),
      where: 'id = ?',
      whereArgs: [id],
    );
    await _yenile();
  }

  static Map<String, Object?> _hatirlatma(List<int> gunler, DateTime an) => {
    'hatirlatma': gunleriYaz(gunler),
    'hatirlatma_tarihi': an.millisecondsSinceEpoch,
  };

  // ---------- Dosyaya aktarma ----------

  /// Notların telefonda kapladığı yer, bayt.
  Future<int> boyut() async {
    final sayfa = await _db.rawQuery('PRAGMA page_count');
    final sayfaBoyu = await _db.rawQuery('PRAGMA page_size');
    return (sayfa.first.values.first! as int) *
        (sayfaBoyu.first.values.first! as int);
  }

  /// Bütün notların tutarlı bir kopyasını [yol] dosyasına yazar.
  Future<void> kopyala(String yol) =>
      _db.execute("VACUUM INTO '${yol.replaceAll("'", "''")}'");

  /// [kaynak] dosyasındaki eksik notları ve konuları ekler. Var olan hiçbir not
  /// silinmez veya değişmez. [dene] true ise yazmadan yalnızca sayar.
  Future<AktarmaSonucu> iceAktar(Database kaynak, {bool dene = false}) async {
    final kaynakNotlar = await kaynak.query(
      'notlar',
      where: 'silindi = 0',
      orderBy: 'id',
    );
    final varOlanlar = {
      for (final n in [...notlar, ...silinenler])
        _kimlik(n.anahtar, n.baslik, n.metin),
    };
    final eklenecek = [
      for (final s in kaynakNotlar)
        if (varOlanlar.add(
          _kimlik(
            s['anahtar'] as String?,
            s['baslik']! as String,
            s['metin']! as String,
          ),
        ))
          s,
    ];
    final kaynakKonular = await kaynak.query('konular', orderBy: 'sira, id');
    final konuNo = <int, int>{};
    final yeniKonular = <Map<String, Object?>>[];
    for (final s in kaynakKonular) {
      final ayni = konular
          .where((k) => sade(k.ad) == sade(s['ad']! as String))
          .firstOrNull;
      if (ayni == null) {
        yeniKonular.add(s);
      } else {
        konuNo[s['id']! as int] = ayni.id;
      }
    }
    final sonuc = (
      notSayisi: eklenecek.length,
      konuSayisi: yeniKonular.length,
      zatenVar: kaynakNotlar.length - eklenecek.length,
    );
    if (dene) return sonuc;

    Future<Map<Object?, Map<String, Object?>>> tablo(String ad) async => {
      for (final s in await kaynak.query(ad)) s['not_id']: s,
    };
    final baglar = await kaynak.query('not_konu');
    final kaynakEkler = await kaynak.query('ekler', orderBy: 'id');
    final kaynakOkumalar = await tablo('okumalar');
    final kaynakYorumlar = await tablo('yorumlar');
    final kaynakIsler = await tablo('yorum_isleri');
    final kaynakIlgi = await kaynak.query(
      'ayarlar',
      where: 'ad = ?',
      whereArgs: [Ayar.ilgiAlani.name],
    );

    // Tek işlem: yarıda kalırsa hiçbir şey eklenmemiş olur.
    await _db.transaction((t) async {
      var sira =
          Sqflite.firstIntValue(
            await t.rawQuery('SELECT COALESCE(MAX(sira), -1) FROM konular'),
          ) ??
          -1;
      for (final s in yeniKonular) {
        konuNo[s['id']! as int] = await t.insert('konular', {
          ...s,
          'id': null,
          'sira': ++sira,
        });
      }
      for (final s in eklenecek) {
        final eski = s['id'];
        final yeni = await t.insert('notlar', {...s, 'id': null});
        for (final b in baglar) {
          final konu = konuNo[b['konu_id']];
          if (b['not_id'] == eski && konu != null) {
            await t.insert('not_konu', {'not_id': yeni, 'konu_id': konu});
          }
        }
        await _ekleriYaz(t, yeni, [
          for (final e in kaynakEkler)
            if (e['not_id'] == eski) Ek.haritadan(e),
        ]);
        if (kaynakOkumalar[eski] case final o?) {
          await t.insert('okumalar', {...o, 'not_id': yeni});
        }
        if (kaynakIsler[eski] case final i?) {
          await t.insert('yorum_isleri', {
            ...i,
            'not_id': yeni,
            'basladi': null,
            'islem': null,
          });
        }
        if (kaynakYorumlar[eski] case final y?) {
          final oneriler = jsonDecode(y['oneriler']! as String) as Map;
          await t.insert('yorumlar', {
            ...y,
            'not_id': yeni,
            // Konu numaraları bu telefonda farklı olabilir.
            'oneriler': jsonEncode({
              'eski': [for (final id in oneriler['eski'] as List) ?konuNo[id]],
              'yeni': oneriler['yeni'],
            }),
          });
        }
      }
      if (ayar(Ayar.ilgiAlani) == null && kaynakIlgi.isNotEmpty) {
        await t.insert('ayarlar', kaynakIlgi.single);
      }
    });
    await _yenile();
    if (okunacaklar.isNotEmpty || yorumlanacaklar.isNotEmpty) {
      okumaIstendi?.call();
    }
    return sonuc;
  }

  /// Aynı not iki kez eklenmesin diye: linkli notta link, düz notta yazı.
  static String _kimlik(String? anahtar, String baslik, String metin) =>
      anahtar ?? 'yazi:$baslik\n$metin';

  // ---------- Listeler ----------

  Konu? konu(int id) => konular.where((k) => k.id == id).firstOrNull;

  Not? not(int id) => notlar.where((n) => n.id == id).firstOrNull;

  List<Not> konununNotlari(int konuId, [Durum? durum]) => sirala([
    for (final n in notlar)
      if ((durum == null || n.durum == durum) &&
          n.konular.any((k) => k.id == konuId))
        n,
  ]);

  /// Bakılacaklar en uzun bekleyen üstte, diğerleri en son değişen üstte.
  static List<Not> sirala(List<Not> liste) => liste
    ..sort((a, b) {
      if (a.durum != b.durum) return a.durum.index - b.durum.index;
      final fark = a.durumTarihi.compareTo(b.durumTarihi);
      final sira = fark != 0 ? fark : a.id - b.id;
      return a.durum == Durum.bakilacak ? sira : -sira;
    });

  /// 3 gün ve daha uzun süredir bakılmayan notlar, en eski üstte.
  List<Not> get gecikenler => sirala([
    for (final n in notlar)
      if (!n.konuBekliyor && n.gecikti(simdi())) n,
  ]);

  /// Ana ekrandaki "3 gündür seni bekliyor" kartının notu.
  Not? get enUzunBekleyen => gecikenler.firstOrNull;

  /// Paylaşılıp konusu henüz seçilmemiş notlar, en yeni üstte.
  List<Not> get konuBekleyenler => [
    for (final n in notlar)
      if (n.konuBekliyor) n,
  ]..sort((a, b) => b.id - a.id);

  /// Toplu aktarılanlar hep sonda: yeni paylaşılan link onları beklemez.
  static List<Not> _yeniOnce(Iterable<Not> liste) => [
    ...liste.where((n) => n.toplu == 0),
    ...liste.where((n) => n.toplu != 0),
  ];

  List<Not> get okunacaklar =>
      _yeniOnce(notlar.where((n) => n.okuma?.durum == OkumaDurumu.bekliyor));

  /// Çeviri özelliğinden önce okunmuş veya çevirisi alınamamış tweetler.
  List<Not> get ceviriBekleyenler => [
    for (final n in notlar)
      if (n.okuma?.icerik?.ceviriyeBakildi == false) n,
  ];

  List<Not> get yorumlanacaklar => _yeniOnce(
    notlar.where(
      (n) => n.ozetlenebilir && n.yorumIsi?.durum == YorumDurumu.bekliyor,
    ),
  );

  /// Yapay zekânın önerebileceği konular.
  List<Konu> get onerilebilirKonular => [
    for (final k in konular)
      if (sade(k.ad) != sade(topluKonuAdi)) k,
  ];

  /// Gemini'ye örnek olarak giden en fazla düzeltme.
  static const enFazlaDuzeltme = 15;

  /// İlk önerilen konunun seçilmediği son notlar, en yenisi başta. Yalnızca
  /// özetin başlığı alınır; düz notlar ve kullanıcının yazıları girmez.
  List<KonuDuzeltmesi> konuDuzeltmeleri({int? haric}) {
    final uygun = [
      for (final n in notlar)
        if (n.id != haric &&
            // Toplu aktarılanların konusunu kullanıcı seçmedi.
            n.toplu == 0 &&
            !n.konuBekliyor &&
            n.tur != Tur.not)
          if (n.yorum case final y? when y.eskiKonular.isNotEmpty)
            // Önerilen konu sonradan silindiyse düzeltme sayılmaz.
            if (konu(y.eskiKonular.first) != null &&
                n.konular.every((k) => k.id != y.eskiKonular.first) &&
                hassasBilgi(y.baslik) == null)
              n,
    ]..sort((a, b) => b.olusturma.compareTo(a.olusturma));
    return [
      for (final n in uygun.take(enFazlaDuzeltme))
        (
          baslik: n.yorum!.baslik.length > 100
              ? n.yorum!.baslik.substring(0, 100)
              : n.yorum!.baslik,
          konular: [for (final k in n.konular) k.ad],
        ),
    ];
  }

  /// Özet özelliğinden önce kaydedilmiş, hiç özetlenmemiş tweet ve videolar.
  List<Not> get ozetsizler => [
    for (final n in notlar)
      if (n.ozetlenebilir &&
          (n.yorumIsi == null ||
              n.yorumIsi!.durum == YorumDurumu.onayBekliyor &&
                  n.yorumIsi!.neden.isEmpty))
        n,
  ];

  /// Aranan kelimelerin hepsi başlıkta veya metinde geçmeli.
  List<Not> ara(String aranan) {
    final kelimeler = sade(aranan).split(' ').where((k) => k.isNotEmpty);
    if (kelimeler.isEmpty) return const [];
    return sirala([
      for (final n in notlar)
        if (sade(n.aranacakMetin) case final yazi
            when kelimeler.every(yazi.contains))
          n,
    ]);
  }

  bool konuAdiVar(String ad, {int? haric}) =>
      konular.any((k) => k.id != haric && sade(k.ad) == sade(ad));

  /// Bu konudan başka konusu olmayan notlar.
  List<Not> yalnizBuKonudakiler(int konuId) => [
    for (final n in notlar)
      if (n.konular.length == 1 && n.konular.single.id == konuId) n,
  ];

  // ---------- Notlar ----------

  /// Yazılan veya paylaşılan metni kaydeder. İçinde tek bir link varsa o türde
  /// kaydeder, yanındaki yazı kendi notun olur.
  ///
  /// Aynı link zaten kayıtlıysa yenisi açılmaz; yazdıkların ve seçtiğin
  /// konular eski nota eklenir.
  Future<Kayit> ekle({
    String baslik = '',
    required String metin,
    Set<int> konuIdleri = const {},
    bool paylasim = false,
    List<int>? hatirlatma,
    List<Ek> ekler = const [],
  }) async {
    if (baslik.trim().isEmpty && metin.trim().isEmpty) {
      throw ArgumentError('Not boş olamaz.');
    }
    // Paylaşılan not konusu seçilmeden de kaybolmaz.
    if (konuIdleri.isEmpty && !paylasim) {
      throw ArgumentError('Not en az bir konuda olmalı.');
    }
    final ayrik = ayir(metin);
    final silinen = _silinenLinkli(ayrik.anahtar);
    if (silinen != null) await geriGetir(silinen.id);
    if (_ayniLinkliNot(ayrik.anahtar) case final eski?) {
      final eklendi = await _eskiyeEkle(eski, baslik, ayrik, konuIdleri);
      if (ekler.isNotEmpty) await ekEkle(eski.id, ekler);
      return (
        notId: eski.id,
        zatenVar: true,
        yaziEklendi: eklendi,
        geriGeldi: silinen != null,
      );
    }

    final an = simdi().millisecondsSinceEpoch;
    final id = await _db.transaction((t) async {
      final id = await t.insert('notlar', {
        'baslik': baslik.trim(),
        'metin': ayrik.metin,
        'durum': Durum.bakilacak.name,
        'olusturma': an,
        'durum_tarihi': an,
        ..._hatirlatma(hatirlatma ?? varsayilanGunler, simdi()),
        // Uygulama içinde yazılan not yeni sayılmaz.
        'acildi': paylasim ? 0 : 1,
        'tur': ayrik.tur.name,
        'link': ayrik.link,
        'anahtar': ayrik.tur == Tur.not ? null : ayrik.anahtar,
      });
      await _konulariYaz(t, id, konuIdleri);
      await _ekleriYaz(t, id, ekler);
      if (_okunur(ayrik.tur)) await _okumayiBaslat(t, id);
      return id;
    });
    await _yenile();
    if (_okunur(ayrik.tur)) okumaIstendi?.call();
    return (notId: id, zatenVar: false, yaziEklendi: false, geriGeldi: false);
  }

  /// Sohbetten bulunan linkleri tek seferde ekler. Kayıtlı olan atlanır, var
  /// olan notlar değişmez.
  Future<({int eklenen, int zatenVar})> topluEkle(
    List<SohbetLinki> linkler, {
    required Durum durum,
  }) async {
    final varOlan = kayitliAnahtarlar;
    final eklenecek = [
      for (final l in linkler)
        if (varOlan.add(l.anahtar)) l,
    ];
    final sonuc = (
      eklenen: eklenecek.length,
      zatenVar: linkler.length - eklenecek.length,
    );
    if (eklenecek.isEmpty) return sonuc;
    final konuId =
        konular
            .where((k) => sade(k.ad) == sade(topluKonuAdi))
            .firstOrNull
            ?.id ??
        await konuEkle(topluKonuAdi);
    final an = simdi();
    final silinenNo = [
      for (final l in eklenecek) ?_silinenLinkli(l.anahtar)?.id,
    ];
    await _db.transaction((t) async {
      // Aynı link Son silinenler'deyse yerine yenisi gelir.
      for (final id in silinenNo) {
        await t.delete('notlar', where: 'id = ?', whereArgs: [id]);
      }
      for (final l in eklenecek) {
        // Eski mesajın tarihi yazılır ki hatırlatmalar topluca gelmesin.
        final tarih = switch (l.tarih) {
          final m? when m.isBefore(an) => m,
          _ => an,
        }.millisecondsSinceEpoch;
        final id = await t.insert('notlar', {
          'baslik': '',
          'metin': '',
          'durum': durum.name,
          'olusturma': tarih,
          'durum_tarihi': tarih,
          'acildi': 1,
          'tur': l.tur.name,
          'link': l.link,
          'anahtar': l.anahtar,
          'toplu': an.millisecondsSinceEpoch,
          'hatirlatma': gunleriYaz(varsayilanGunler),
          'hatirlatma_tarihi': tarih,
        });
        await _konulariYaz(t, id, {konuId});
        await _okumayiBaslat(t, id);
      }
    });
    await _yenile();
    okumaIstendi?.call();
    return sonuc;
  }

  /// Kayıtlı linkler; düz not olarak kaydedilmiş eski linkler de dahil.
  Set<String> get kayitliAnahtarlar => {
    for (final n in notlar) ?(n.anahtar ?? ayir(n.metin).anahtar),
  };

  /// Son toplu aktarmada gelen ve hâlâ duran notlar.
  List<Not> get sonAktarma {
    final son = notlar.fold(0, (a, n) => n.toplu > a ? n.toplu : a);
    return son == 0 ? const [] : [...notlar.where((n) => n.toplu == son)];
  }

  /// Son toplu aktarmanın notlarını Son silinenler'e atar, boş kalan konusunu kaldırır.
  Future<void> aktarmayiGeriAl() async {
    final silinecek = sonAktarma;
    if (silinecek.isEmpty) return;
    await notlariSil([for (final n in silinecek) n.id]);
    final bos = konular
        .where((k) => sade(k.ad) == sade(topluKonuAdi))
        .where((k) => konununNotlari(k.id).isEmpty)
        .firstOrNull;
    if (bos != null) await konuSil(bos.id);
  }

  static bool _okunur(Tur tur) => tur != Tur.not;

  /// Düz not olarak kaydedilmiş eski linkler de bulunur.
  Not? _ayniLinkliNot(String? anahtar) => anahtar == null
      ? null
      : notlar
            .where((n) => (n.anahtar ?? ayir(n.metin).anahtar) == anahtar)
            .firstOrNull;

  Future<bool> _eskiyeEkle(
    Not eski,
    String baslik,
    Ayrik yeni,
    Set<int> konuIdleri,
  ) async {
    // Düz notta metnin içinde link de var; aynısı zaten kayıtlıysa eklenmez.
    final yazi =
        yeni.link == null && yeni.metin.split(RegExp(r'\s')).length == 1
        ? ''
        : yeni.metin;
    final ekler = [
      if (baslik.trim().isNotEmpty && baslik.trim() != eski.baslik)
        baslik.trim(),
      if (yazi.isNotEmpty && !eski.metin.contains(yazi)) yazi,
    ];
    await _db.transaction((t) async {
      if (ekler.isNotEmpty) {
        await t.update(
          'notlar',
          {
            'metin': [
              if (eski.metin.isNotEmpty) eski.metin,
              ...ekler,
            ].join('\n\n'),
          },
          where: 'id = ?',
          whereArgs: [eski.id],
        );
      }
      await _konulariYaz(t, eski.id, {
        for (final k in konuIdleri)
          if (!eski.konular.any((e) => e.id == k)) k,
      });
    });
    await _yenile();
    return ekler.isNotEmpty;
  }

  /// Düz notu tweet veya web notuna çevirir. Linkin yanındaki yazı kendi notun olur.
  /// Bu link başka bir notta kayıtlıysa çevirmez, o notun numarasını döndürür.
  Future<int> linkNotunaCevir(int id) async {
    final n = not(id);
    final ayrik = n?.okunabilirLink;
    if (n == null || ayrik == null) {
      throw StateError('Notta okunacak tek bir link yok.');
    }
    final baska = notlar.where((b) => b.anahtar == ayrik.anahtar).firstOrNull;
    if (baska != null) return baska.id;
    await _db.transaction((t) async {
      if (_silinenLinkli(ayrik.anahtar) case final s?) {
        await t.delete('notlar', where: 'id = ?', whereArgs: [s.id]);
      }
      await t.update(
        'notlar',
        {
          'metin': ayrik.metin,
          'tur': ayrik.tur.name,
          'link': ayrik.link,
          'anahtar': ayrik.anahtar,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await _okumayiBaslat(t, id);
    });
    await _yenile();
    okumaIstendi?.call();
    return id;
  }

  // ---------- Link okuma ----------

  static Future<void> _okumayiBaslat(DatabaseExecutor db, int id) => db.insert(
    'okumalar',
    {'not_id': id, 'durum': OkumaDurumu.bekliyor.name},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  Future<void> yenidenOku(int id) async {
    await _okumayiBaslat(_db, id);
    await _yenile();
    okumaIstendi?.call();
  }

  Future<void> okundu(int id, Icerik icerik) async {
    final yazildi = await _okumayiYaz(id, {
      'durum': OkumaDurumu.okundu.name,
      'neden': '',
      'icerik': jsonEncode(icerik.toJson()),
    });
    if (!yazildi) return;
    if (icerik is VideoIcerigi) {
      await _videoIsiniAyarla(id, icerik);
    } else {
      await yorumIste([id]);
    }
  }

  /// Kayıtlı tweete yalnızca çevirisini ekler. [yeni] boşsa (tweet artık
  /// okunamıyorsa) metin olduğu gibi kalır, bir daha bakılmaz.
  Future<void> ceviriYaz(int id, TweetIcerigi? yeni) async {
    final eski = not(id)?.okuma?.icerik;
    if (eski == null) return;
    final sonuc = yeni == null
        ? TweetIcerigi(eski.parcalar)
        : eski.ceviriEkle(yeni);
    await _db.update(
      'okumalar',
      {'icerik': jsonEncode(sonuc.toJson())},
      where: "not_id = ? AND durum = 'okundu'",
      whereArgs: [id],
    );
    await _yenile();
  }

  /// [deneme] verilirse sayılan başarısız deneme sayısı da yazılır.
  Future<void> okumaBekliyor(int id, String neden, {int? deneme}) =>
      _okumayiYaz(id, {'neden': neden, 'deneme': ?deneme});

  Future<void> okunamadi(int id, String neden) =>
      _okumayiYaz(id, {'durum': OkumaDurumu.okunamadi.name, 'neden': neden});

  /// Yalnızca hâlâ bekleyen okuma güncellenir: kullanıcı o arada metni kendi
  /// eklediyse veya not arka planda okunduysa üstüne yazılmaz.
  Future<bool> _okumayiYaz(int id, Map<String, Object?> degerler) async {
    final sayi = await _db.update(
      'okumalar',
      degerler,
      where: "not_id = ? AND durum = 'bekliyor'",
      whereArgs: [id],
    );
    await _yenile();
    return sayi > 0;
  }

  /// "Metni kendin ekle".
  Future<void> metinEkle(int id, String metin) async {
    if (metin.trim().isEmpty) throw ArgumentError('Metin boş olamaz.');
    await _db.update(
      'okumalar',
      {'durum': OkumaDurumu.elle.name, 'neden': '', 'icerik': metin.trim()},
      where: 'not_id = ?',
      whereArgs: [id],
    );
    // Eski özet yeni metne ait değil.
    await _db.delete('yorumlar', where: 'not_id = ?', whereArgs: [id]);
    await yorumIste([id]);
  }

  // ---------- Özet ----------

  /// Kısa video hemen sıraya girer. Uzun, süresi bilinmeyen veya bu özellikten
  /// önce kaydedilmiş video için kullanıcının onayı beklenir.
  Future<void> _videoIsiniAyarla(int id, VideoIcerigi v) async {
    final sure = v.sure;
    final (YorumDurumu durum, String neden) = switch (sure) {
      _ when v.canli => (
        YorumDurumu.yapilamadi,
        'Canlı yayın sürerken özetlenemiyor.',
      ),
      null => (YorumDurumu.onayBekliyor, 'Videonun süresi öğrenilemedi.'),
      > enUzunVideo => (
        YorumDurumu.yapilamadi,
        '3 saatten uzun videolar özetlenmiyor.',
      ),
      > sormadanVideo => (
        YorumDurumu.onayBekliyor,
        'Video ${kisaSure(sure)}. Özetlenirse bugünkü 8 saatlik video hakkından '
            'düşer, önemli anlar videonun sonuna kadar gitmeyebilir.',
      ),
      _ when not(id)?.yorumIsi?.durum == YorumDurumu.onayBekliyor => (
        YorumDurumu.onayBekliyor,
        '',
      ),
      _ => (YorumDurumu.bekliyor, ''),
    };
    if (durum == YorumDurumu.bekliyor) return yorumIste([id]);
    await _db.insert('yorum_isleri', {
      'not_id': id,
      'durum': durum.name,
      'neden': neden,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _yenile();
  }

  /// Özeti sıraya koyar. Yapılamamış özet için yeniden denemek de budur.
  /// [ayrintili] olanda hazır özet, yenisi gelene kadar durur.
  Future<void> yorumIste(Iterable<int> idler, {bool ayrintili = false}) async {
    await _db.transaction((t) async {
      for (final id in idler) {
        await t.insert('yorum_isleri', {
          'not_id': id,
          'durum': YorumDurumu.bekliyor.name,
          'ayrintili': ayrintili ? 1 : 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
    await _yenile();
    yorumIstendi?.call();
  }

  @visibleForTesting
  Future<void> yorumIsiniUnut(int id) async {
    await _db.delete('yorum_isleri', where: 'not_id = ?', whereArgs: [id]);
    await _yenile();
  }

  /// Uygulama ile arka plan işi aynı tweeti iki kez özetletmesin diye iş
  /// altı dakikalığına alınır. Google'da süren ayrıntılı özette bu 30
  /// saniyedir, [islemSuruyor] ile uzatılır. Başkası almışsa false döner.
  Future<bool> yorumuSahiplen(int id) async {
    final an = simdi().millisecondsSinceEpoch;
    final sayi = await _db.update(
      'yorum_isleri',
      {'basladi': an},
      where:
          "not_id = ? AND durum = 'bekliyor' "
          'AND (basladi IS NULL OR '
          'basladi < CASE WHEN islem IS NOT NULL THEN ? ELSE ? END)',
      whereArgs: [
        id,
        an - const Duration(seconds: 30).inMilliseconds,
        an - const Duration(minutes: 6).inMilliseconds,
      ],
    );
    return sayi > 0;
  }

  /// Ayrıntılı özet Google'da başladı.
  Future<void> islemYaz(int id, String islem) async {
    await _db.update(
      'yorum_isleri',
      {'islem': islem, 'neden': '', 'basladi': simdi().millisecondsSinceEpoch},
      where: "not_id = ? AND durum = 'bekliyor'",
      whereArgs: [id],
    );
    await _yenile();
  }

  /// Sonucu beklenen iş hâlâ geçerliyse süresini uzatır. Sonucu arka plan işi
  /// aldıysa, not silindiyse veya yeniden istendiyse false döner.
  Future<bool> islemSuruyor(int id, String islem) async {
    final sayi = await _db.update(
      'yorum_isleri',
      {'basladi': simdi().millisecondsSinceEpoch},
      where: "not_id = ? AND islem = ? AND durum = 'bekliyor'",
      whereArgs: [id, islem],
    );
    return sayi > 0;
  }

  Future<void> yorumYaz(int id, Yorum y) async {
    // Not bu arada silinmiş olabilir.
    if (not(id) == null) return;
    await _db.transaction((t) async {
      await t.insert('yorumlar', {
        'not_id': id,
        'baslik': y.baslik,
        'ozet': y.ozet,
        'ayrinti': jsonEncode(y.ayrinti),
        'fayda': y.fayda,
        'dikkat': y.dikkat,
        'oneriler': jsonEncode({'eski': y.eskiKonular, 'yeni': y.yeniKonular}),
        'model': y.model,
        'anlar': jsonEncode([
          for (final (saniye, yazi) in y.anlar) [saniye, yazi],
        ]),
        'tarih': simdi().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      await _yorumIsiYaz(t, id, {'durum': YorumDurumu.tamam.name, 'neden': ''});
      await _topluyuYerlestir(t, id, y);
    });
    await _yenile();
  }

  /// Toplu aktarılan nota en uygun var olan konuyu da ekler. Kullanıcı
  /// konusunu değiştirdiyse dokunmaz.
  Future<void> _topluyuYerlestir(Transaction t, int id, Yorum y) async {
    final n = not(id)!;
    final uygun = y.eskiKonular.where((k) => konu(k) != null).firstOrNull;
    if (n.toplu == 0 || uygun == null) return;
    if (n.konular.length != 1 ||
        sade(n.konular.single.ad) != sade(topluKonuAdi)) {
      return;
    }
    await _konulariYaz(t, id, {uygun});
  }

  /// [islemBitti] ise Google'daki iş sonuçsuz kaldı, baştan başlatılır.
  Future<void> yorumBekliyor(
    int id,
    String neden, {
    int? deneme,
    bool islemBitti = false,
  }) async {
    await _yorumIsiYaz(_db, id, {
      'neden': neden,
      'deneme': ?deneme,
      if (islemBitti) 'islem': null,
    });
    await _yenile();
  }

  Future<void> yorumYapilamadi(
    int id,
    String neden, {
    bool hassas = false,
  }) async {
    await _yorumIsiYaz(_db, id, {
      'durum': (hassas ? YorumDurumu.hassas : YorumDurumu.yapilamadi).name,
      'neden': neden,
    });
    await _yenile();
  }

  static Future<void> _yorumIsiYaz(
    DatabaseExecutor db,
    int id,
    Map<String, Object?> degerler,
  ) => db.update(
    'yorum_isleri',
    {...degerler, 'basladi': null},
    where: 'not_id = ?',
    whereArgs: [id],
  );

  // ---------- Not düzenleme ----------

  /// Paylaşılan nota konu seçer.
  Future<void> konuSec(
    int id,
    Set<int> konuIdleri, {
    List<int>? hatirlatma,
  }) async {
    if (konuIdleri.isEmpty) throw ArgumentError('En az bir konu seçilmeli.');
    await _db.transaction((t) async {
      if (hatirlatma != null) {
        await t.update(
          'notlar',
          _hatirlatma(hatirlatma, simdi()),
          where: 'id = ?',
          whereArgs: [id],
        );
      }
      await t.delete('not_konu', where: 'not_id = ?', whereArgs: [id]);
      await _konulariYaz(t, id, konuIdleri);
    });
    await _yenile();
  }

  Future<void> notDuzenle(
    int id, {
    required String baslik,
    required String metin,
    required Set<int> konuIdleri,
  }) async {
    // Tweet ve videoda kendi notun boş olabilir.
    if (not(id)?.link == null &&
        baslik.trim().isEmpty &&
        metin.trim().isEmpty) {
      throw ArgumentError('Not boş olamaz.');
    }
    if (konuIdleri.isEmpty) throw ArgumentError('Not en az bir konuda olmalı.');
    await _db.transaction((t) async {
      await t.update(
        'notlar',
        {'baslik': baslik.trim(), 'metin': metin.trim()},
        where: 'id = ?',
        whereArgs: [id],
      );
      await t.delete('not_konu', where: 'not_id = ?', whereArgs: [id]);
      await _konulariYaz(t, id, konuIdleri);
    });
    await _yenile();
  }

  static Future<void> _konulariYaz(
    Transaction t,
    int notId,
    Set<int> konuIdleri,
  ) async {
    for (final k in konuIdleri) {
      await t.insert('not_konu', {'not_id': notId, 'konu_id': k});
    }
  }

  /// Durum değişince süre yeniden başlar.
  Future<void> durumDegistir(int id, Durum durum) async {
    await _db.update(
      'notlar',
      {
        'durum': durum.name,
        'durum_tarihi': simdi().millisecondsSinceEpoch,
        'hatirlatma_tarihi': simdi().millisecondsSinceEpoch,
      },
      where: 'id = ? AND durum <> ?',
      whereArgs: [id, durum.name],
    );
    await _yenile();
  }

  Future<void> acildiYap(int id) async {
    await _db.update('notlar', {'acildi': 1}, where: 'id = ?', whereArgs: [id]);
    await _yenile();
  }

  /// Son silinenler'e atar, [saklamaGunu] sonra kalıcı silinir.
  Future<void> notSil(int id) => notlariSil([id]);

  Future<void> notlariSil(Iterable<int> idler) async {
    final an = simdi().millisecondsSinceEpoch;
    await _db.transaction((t) async {
      for (final id in idler) {
        await t.update(
          'notlar',
          {'silindi': an},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    });
    await _yenile();
  }

  /// Önemli'ye taşınan notu siler, Son silinenler'e girmez. SQLite silinen yazıyı dosyada bırakabildiği
  /// için yeri sıfırlanır, yoksa otomatik yedeğe gidebilir.
  Future<void> izsizSil(int id) async {
    await _db.rawQuery('PRAGMA secure_delete = ON');
    await kaliciSil([id]);
    try {
      await _db.execute('VACUUM');
    } on DatabaseException {
      // Arka plan işi dosyayı kullanıyor olabilir. Not yine de silindi.
    }
  }

  // ---------- Konular ----------

  Future<int> konuEkle(String ad) async {
    _konuAdiDenetle(ad);
    final id = await _db.insert('konular', {
      'ad': ad.trim(),
      'renk': _enAzKullanilanRenk().toARGB32(),
      'simge': Simge.etiket.name,
      'sira':
          Sqflite.firstIntValue(
            await _db.rawQuery(
              'SELECT COALESCE(MAX(sira), -1) + 1 FROM konular',
            ),
          ) ??
          0,
    });
    await _yenile();
    return id;
  }

  Color _enAzKullanilanRenk() {
    int sayi(Color r) => konular.where((k) => k.renk == r).length;
    return konuRenkleri.reduce((a, b) => sayi(b) < sayi(a) ? b : a);
  }

  Future<void> konuAdiDegistir(int id, String ad) async {
    _konuAdiDenetle(ad, haric: id);
    await _konuGuncelle(id, {'ad': ad.trim()});
  }

  Future<void> konuRengiDegistir(int id, Color renk) =>
      _konuGuncelle(id, {'renk': renk.toARGB32()});

  Future<void> _konuGuncelle(int id, Map<String, Object?> degerler) async {
    await _db.update('konular', degerler, where: 'id = ?', whereArgs: [id]);
    await _yenile();
  }

  void _konuAdiDenetle(String ad, {int? haric}) {
    if (ad.trim().isEmpty) throw ArgumentError('Konu adı boş olamaz.');
    if (konuAdiVar(ad, haric: haric)) {
      throw ArgumentError('Bu adda bir konu var.');
    }
  }

  /// [kaynak] konusunun bütün notları [hedef] konusuna geçer, kaynak silinir.
  Future<void> konulariBirlestir({
    required int kaynak,
    required int hedef,
  }) async {
    if (kaynak == hedef) {
      throw ArgumentError('Konu kendisiyle birleştirilemez.');
    }
    await _db.transaction((t) async {
      // Not iki konuda da varsa hedefte bir kez kalır.
      await t.rawInsert(
        'INSERT OR IGNORE INTO not_konu (not_id, konu_id) '
        'SELECT not_id, ? FROM not_konu WHERE konu_id = ?',
        [hedef, kaynak],
      );
      await _konuyuKaldir(t, kaynak);
    });
    await _yenile();
  }

  /// Yalnızca bu konuda duran not varsa [tasinacak] verilmeden silinmez.
  Future<void> konuSil(int id, {int? tasinacak}) async {
    if (tasinacak == id) {
      throw ArgumentError('Notlar silinen konuya taşınamaz.');
    }
    await _db.transaction((t) async {
      final yalniz = await t.rawQuery(
        'SELECT not_id FROM not_konu WHERE konu_id = ?1 AND not_id NOT IN '
        '(SELECT not_id FROM not_konu WHERE konu_id <> ?1) '
        // Silinmiş not konusuz kalabilir, geri gelince konusu yeniden sorulur.
        'AND not_id IN (SELECT id FROM notlar WHERE silindi = 0)',
        [id],
      );
      if (yalniz.isNotEmpty && tasinacak == null) {
        throw StateError('Bu konudaki notların taşınacağı konu seçilmedi.');
      }
      for (final s in yalniz) {
        await t.insert('not_konu', {
          'not_id': s['not_id'],
          'konu_id': tasinacak,
        });
      }
      await _konuyuKaldir(t, id);
    });
    await _yenile();
  }

  static Future<void> _konuyuKaldir(Transaction t, int id) async {
    await t.delete('not_konu', where: 'konu_id = ?', whereArgs: [id]);
    await t.delete('konular', where: 'id = ?', whereArgs: [id]);
  }
}

/// "3,7" biçimindeki günler. Bozuk ve sınır dışı değerler atılır.
List<int> gunleriOku(String yazi) => {
  for (final g in yazi.split(','))
    if (int.tryParse(g) case final n? when n >= 1 && n <= 365) n,
}.toList()..sort();

String gunleriYaz(List<int> gunler) =>
    (gunler.toSet().toList()..sort()).join(',');

/// Depoyu bütün ekranlara ulaştırır; depo değişince ekranlar yenilenir.
class DepoKapsami extends InheritedNotifier<Depo> {
  const DepoKapsami({super.key, required Depo depo, required super.child})
    : super(notifier: depo);

  static Depo of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DepoKapsami>()!.notifier!;

  /// Olay işleyicilerde kullanılır, ekranı değişikliklere bağlamaz.
  static Depo oku(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DepoKapsami>()!.notifier!;
}
