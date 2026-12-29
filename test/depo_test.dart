import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kenarda/depo/depo.dart';
import 'package:kenarda/depo/modeller.dart';
import 'package:kenarda/depo/veritabani.dart';
import 'package:kenarda/okuma/link.dart';
import 'package:kenarda/okuma/tweet.dart';
import 'package:kenarda/okuma/video.dart';
import 'package:kenarda/tema.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final fabrika = databaseFactoryFfiNoIsolate;
  late Directory klasor;
  late String yol;
  late DateTime saat;
  final acikDepolar = <Database>[];

  setUp(() {
    klasor = Directory.systemTemp.createTempSync('kenarda_test');
    yol = '${klasor.path}/$veritabaniDosyasi';
    saat = DateTime(2026, 12, 27, 20);
  });
  tearDown(() async {
    for (final db in acikDepolar) {
      if (db.isOpen) await db.close();
    }
    acikDepolar.clear();
    klasor.deleteSync(recursive: true);
  });

  Future<Database> ac({Map<int, Gocus>? adimlar}) async {
    final db = await veritabaniAc(fabrika, yol, adimlar: adimlar);
    acikDepolar.add(db);
    return db;
  }

  Future<Depo> depoAc() async => Depo.ac(await ac(), simdi: () => saat);

  Future<int> ekle(
    Depo d, {
    String baslik = '',
    required String metin,
    required Set<int> konuIdleri,
  }) async => (await d.ekle(
    baslik: baslik,
    metin: metin,
    konuIdleri: konuIdleri,
  )).notId;

  int konuId(Depo d, String ad) => d.konular.singleWhere((k) => k.ad == ad).id;

  group('sürümler', () {
    Future<void> eskiDosya(int surum) async {
      final db = await fabrika.openDatabase(yol);
      final sql = File('test/veri/surum$surum.sql')
          .readAsStringSync()
          .replaceAll('\r', '')
          .replaceAll(RegExp(r'^--.*$', multiLine: true), '');
      for (final komut in sql.split(RegExp(r';\s*\n'))) {
        if (komut.trim().isNotEmpty) await db.execute(komut);
      }
      await db.close();
    }

    void eskiNotlarDuruyor(Depo d) {
      expect(d.konular.map((k) => k.ad), [
        'Claude ve yapay zekâ',
        'Proje fikirleri',
        'Kendi konum',
      ]);
      final n = d.not(1)!;
      expect(n.baslik, 'Başlıklı not');
      expect(n.metin, 'Işık ve gölge\nikinci satır');
      expect(n.konular.map((k) => k.id), [1, 4]);
      expect(n.olusturma.millisecondsSinceEpoch, 1798300000000);
      expect(d.not(2)!.metin, 'https://x.com/ornek/status/1');
      expect(d.not(2)!.durum, Durum.denendi);
      expect(d.not(5)!.durum, Durum.arsiv);
      expect(d.not(5)!.acildi, isFalse);
      expect(d.notlar.where((n) => n.id <= 5), hasLength(3));
      // Eski notlar kendiliğinden tweete çevrilmez.
      expect(
        d.notlar.where((n) => n.id <= 5).map((n) => n.tur),
        everyElement(Tur.not),
      );
    }

    for (var surum = 1; surum <= gocusler.length; surum++) {
      test(
        '$surum. sürümün dosyası bugünkü kodla notlar kaybolmadan açılıyor',
        () async {
          await eskiDosya(surum);
          final d = await depoAc();
          eskiNotlarDuruyor(d);
          final sayi = d.notlar.length;
          await d.ekle(metin: 'sonradan', konuIdleri: {1});
          expect(d.notlar, hasLength(sayi + 1));
        },
      );

      test('yayınlanmış $surum. sürümün adımları değiştirilmemiş', () async {
        Future<List<Object?>> sema(Database db) async => [
          for (final s in await db.rawQuery(
            "SELECT sql FROM sqlite_master WHERE sql IS NOT NULL AND name NOT LIKE 'sqlite_%' ORDER BY name",
          ))
            (s['sql']! as String).replaceAll(RegExp(r'\s+'), ''),
        ];
        await eskiDosya(surum);
        final eski = await fabrika.openDatabase(yol);
        final beklenen = await sema(eski);
        await eski.close();
        await fabrika.deleteDatabase(yol);
        final yeni = await ac(
          adimlar: {for (var s = 1; s <= surum; s++) s: gocusler[s]!},
        );
        expect(await sema(yeni), beklenen);
      });
    }

    test('2. sürümdeki tweet ve okunmuş metni korunuyor', () async {
      await eskiDosya(2);
      final d = await depoAc();
      final n = d.not(6)!;
      expect(n.tur, Tur.tweet);
      expect(n.metin, 'kendi yazım');
      expect(n.okuma!.icerik!.ana.metin, 'Tweet metni');
      expect(n.okuma!.icerik!.ana.gorseller, hasLength(1));
      // Çeviriden önce okunmuş tweete bir kez daha bakılacak.
      expect(d.ceviriBekleyenler.single.id, 6);
      expect(d.konuBekleyenler.single.id, 7);
    });

    test('3. sürümdeki özet, öneri ve ayar korunuyor', () async {
      await eskiDosya(3);
      final d = await depoAc();
      final y = d.not(6)!.yorum!;
      expect(y.ozet, 'Hazır özet.');
      expect(y.ayrinti, ['bir', 'iki']);
      expect(y.eskiKonular, [1, 4]);
      expect(y.yeniKonular, ['Yeni ad']);
      expect(d.not(6)!.gorunenBaslik, 'Hazır başlık');
      expect(d.ayar(Ayar.ilgiAlani), 'oyun yapıyorum');
      expect(d.yorumlanacaklar, isEmpty);
    });

    test(
      '2. sürümden gelen okunmuş tweet kendiliğinden özetlenmiyor',
      () async {
        await eskiDosya(2);
        final d = await depoAc();
        expect(d.yorumlanacaklar, isEmpty);
        expect(d.ozetsizler.map((n) => n.id), [6]);
      },
    );

    test(
      '4. sürüme geçince eski videonun bilgisi okunuyor, özeti soruluyor',
      () async {
        await eskiDosya(3);
        final d = await depoAc();
        expect(d.okunacaklar.single.id, 7);
        await d.okundu(
          7,
          const VideoIcerigi(baslik: 'Eski video', kanal: 'K', sure: 120),
        );
        expect(d.not(7)!.gorunenBaslik, 'Eski video');
        expect(d.yorumlanacaklar, isEmpty);
        expect(d.ozetsizler.single.id, 7);
        await d.yorumIste([7]);
        expect(d.yorumlanacaklar.single.id, 7);
      },
    );

    test('4. sürümdeki önemli anlar korunuyor', () async {
      await eskiDosya(4);
      final d = await depoAc();
      expect(d.not(6)!.yorum!.anlar, [(5, 'ilk an'), (65, 'ikinci an')]);
      expect(d.not(7)!.okuma!.video!.sure, 65);
      expect(d.not(6)!.yorumIsi!.ayrintili, isFalse);
      expect(d.okunacaklar, isEmpty);
    });

    test('5. sürümde ayrıntılı isteği korunuyor, hazır özet duruyor', () async {
      await eskiDosya(5);
      final d = await depoAc();
      expect(d.yorumlanacaklar.single.yorumIsi!.ayrintili, isTrue);
      expect(d.not(6)!.yorum!.ozet, 'Hazır özet.');
    });

    test('6. sürümde Google\'da süren iş korunuyor', () async {
      await eskiDosya(6);
      final d = await depoAc();
      expect(d.not(6)!.yorumIsi!.islem, 'is-1');
      expect(await d.islemSuruyor(6, 'is-1'), isTrue);
      expect(await d.islemSuruyor(6, 'is-2'), isFalse);
    });

    test('7. sürümde toplu aktarılan notlar ayırt ediliyor', () async {
      await eskiDosya(7);
      final d = await depoAc();
      expect(d.sonAktarma.single.id, 7);
    });

    test('8. sürüme geçince eski notların hatırlatması aynı kalıyor', () async {
      await eskiDosya(7);
      final d = await depoAc();
      for (final n in d.notlar) {
        expect(n.hatirlatma, [3, 10]);
        expect(n.hatirlatmaTarihi, n.durumTarihi);
      }
      expect(d.silinenler, isEmpty);
    });

    test('8. sürümde silinenler ve hatırlatma günleri korunuyor', () async {
      await eskiDosya(8);
      final d = await depoAc();
      expect(d.not(6)!.hatirlatma, [5, 14]);
      expect(d.not(8), isNull);
      expect(d.silinenler.single.baslik, 'Silinmiş not');
      expect(d.ara('atılan'), isEmpty);
    });

    test('sonraki bir sürüme geçiş notları koruyor', () async {
      await eskiDosya(1);
      final db = await ac(
        adimlar: {
          ...gocusler,
          gocusler.length + 1: (db) =>
              db.execute('ALTER TABLE notlar ADD COLUMN deneme TEXT'),
        },
      );
      expect(await db.getVersion(), gocusler.length + 1);
      eskiNotlarDuruyor(await Depo.ac(db));
    });

    test('yarıda kalan geçiş geri alınıyor, notlar duruyor', () async {
      await eskiDosya(1);
      await expectLater(
        ac(
          adimlar: {
            1: gocusler[1]!,
            2: (db) async {
              await db.execute('DELETE FROM notlar');
              throw StateError('yarıda kaldı');
            },
          },
        ),
        throwsStateError,
      );
      eskiNotlarDuruyor(await depoAc());
    });

    test('daha yeni sürümün dosyasına dokunulmuyor', () async {
      await eskiDosya(1);
      final db = await fabrika.openDatabase(yol);
      await db.setVersion(99);
      await db.close();
      await expectLater(ac(), throwsStateError);
      final sonra = await fabrika.openDatabase(yol);
      acikDepolar.add(sonra);
      expect(await sonra.getVersion(), 99);
      expect(await sonra.query('notlar'), hasLength(3));
    });
  });

  test('7 konuyla ve notsuz başlıyor', () async {
    final d = await depoAc();
    expect(d.konular.map((k) => k.ad), [
      'Claude ve yapay zekâ',
      'Oyun geliştirme',
      'Site ve tasarım',
      'Proje fikirleri',
      'Ders ve kariyer',
      'İzle ve oyna',
      'Günlük hayat',
    ]);
    expect(d.konular.map((k) => k.renk), konuRenkleri.take(7));
    expect(
      [for (final k in d.konular) k.yaziRengi == Renkler.beyaz],
      [true, false, false, false, true, false, false],
    );
    expect(d.notlar, isEmpty);
  });

  test('not kapatıp açınca duruyor, link aynen saklanıyor', () async {
    var d = await depoAc();
    const link = 'https://youtu.be/abc?t=5&x=ığüşöç';
    await ekle(d, metin: link, konuIdleri: {1, 3});
    await acikDepolar.single.close();
    d = await depoAc();
    expect(d.konular, hasLength(7));
    expect(d.notlar.single.metin, link);
    expect(d.notlar.single.konular.map((k) => k.id), [1, 3]);
    expect(d.konununNotlari(1), hasLength(1));
    expect(d.konununNotlari(3), hasLength(1));
    expect(d.konununNotlari(2), isEmpty);
  });

  test('başlık yoksa ilk satır başlık olur ve tekrarlanmaz', () async {
    final d = await depoAc();
    await ekle(d, metin: 'İlk satır\n\nDevamı', konuIdleri: {1});
    expect(d.notlar.single.gorunenBaslik, 'İlk satır');
    expect(d.notlar.single.gorunenMetin, 'Devamı');
  });

  test('boş veya konusuz not kaydedilmiyor', () async {
    final d = await depoAc();
    expect(d.ekle(metin: '  ', konuIdleri: {1}), throwsArgumentError);
    expect(d.ekle(metin: 'a', konuIdleri: {}), throwsArgumentError);
    final id = await ekle(d, metin: 'a', konuIdleri: {1});
    expect(
      d.notDuzenle(id, baslik: '', metin: 'a', konuIdleri: {}),
      throwsArgumentError,
    );
  });

  test('sıralama ve bekleme süresi', () async {
    final d = await depoAc();
    final simdi = saat;
    saat = simdi.subtract(const Duration(days: 1));
    final dun = await ekle(d, metin: 'dün', konuIdleri: {1});
    saat = simdi.subtract(const Duration(days: 5));
    final eski = await ekle(d, metin: 'eski', konuIdleri: {1});
    saat = simdi;
    final bugun = await ekle(d, metin: 'bugün', konuIdleri: {1});

    List<int> sira(Durum durum) =>
        d.konununNotlari(1, durum).map((n) => n.id).toList();
    expect(sira(Durum.bakilacak), [eski, dun, bugun]);
    expect(d.not(eski)!.altBilgi(simdi), '5 gündür bekliyor · Not');
    expect(d.not(dun)!.altBilgi(simdi), 'Dün · Not');
    expect(d.not(bugun)!.altBilgi(simdi), 'Bugün · Not');
    expect(d.enUzunBekleyen!.id, eski);

    await d.durumDegistir(eski, Durum.denendi);
    expect(d.enUzunBekleyen, isNull);
    expect(d.not(eski)!.altBilgi(simdi), '27 Aralık · Not');
    await d.durumDegistir(eski, Durum.bakilacak);
    expect(d.not(eski)!.altBilgi(simdi), 'Bugün · Not');
  });

  test('gece yarısı geçince dün sayılıyor, sarı 3. günde başlıyor', () async {
    final d = await depoAc();
    saat = DateTime(2026, 12, 27, 23, 59);
    await ekle(d, metin: 'a', konuIdleri: {1});
    final n = d.notlar.single;
    expect(n.altBilgi(DateTime(2026, 12, 28, 0, 1)), 'Dün · Not');
    expect(n.gecikti(DateTime(2026, 12, 29, 23)), isFalse);
    expect(n.gecikti(DateTime(2026, 12, 30, 0, 1)), isTrue);
  });

  test(
    'arama Türkçe harf ve büyük harf ayırmıyor, arşivi de buluyor',
    () async {
      final d = await depoAc();
      final id = await ekle(
        d,
        baslik: 'IŞIK ayarı',
        metin: 'İnce gölge',
        konuIdleri: {1},
      );
      await d.durumDegistir(id, Durum.arsiv);
      for (final a in ['isik', 'ışık', 'Işık AYARI', 'ince', 'golge isik']) {
        expect(d.ara(a), hasLength(1), reason: a);
      }
      expect(d.ara('yok'), isEmpty);
      expect(d.ara('  '), isEmpty);
    },
  );

  test('not silme diğer notlara ve konulara dokunmuyor', () async {
    final d = await depoAc();
    final a = await ekle(d, metin: 'a', konuIdleri: {1, 2});
    final b = await ekle(d, metin: 'b', konuIdleri: {1});
    await d.kaliciSil([a]);
    expect(d.notlar.single.id, b);
    expect(d.konular, hasLength(7));
    expect(await acikDepolar.single.query('not_konu'), hasLength(1));
  });

  test('yeni konu ekleme ve aynı adı reddetme', () async {
    final d = await depoAc();
    await d.konuEkle(' İşlemci ');
    expect(d.konular.last.ad, 'İşlemci');
    expect(d.konular.last.renk, konuRenkleri[7]);
    expect(d.konuEkle('islemci'), throwsArgumentError);
    expect(d.konuEkle(' '), throwsArgumentError);
    final id = konuId(d, 'İşlemci');
    await d.konuAdiDegistir(id, 'İŞLEMCİ');
    await d.konuRengiDegistir(id, konuRenkleri[10]);
    expect(d.konu(id)!.ad, 'İŞLEMCİ');
    expect(d.konu(id)!.renk, konuRenkleri[10]);
    expect(d.konuAdiDegistir(id, 'günlük hayat'), throwsArgumentError);
  });

  test(
    'birleştirme bütün notları taşıyor, iki konudaki notu çoğaltmıyor',
    () async {
      final d = await depoAc();
      await ekle(d, metin: 'yalnız 1', konuIdleri: {1});
      await ekle(d, metin: 'ikisinde', konuIdleri: {1, 2});
      await ekle(d, metin: 'yalnız 2', konuIdleri: {2});
      await d.konulariBirlestir(kaynak: 1, hedef: 2);
      expect(d.konu(1), isNull);
      expect(d.notlar, hasLength(3));
      expect(d.konununNotlari(2), hasLength(3));
      expect(d.notlar.every((n) => n.konular.length == 1), isTrue);
      expect(d.konulariBirlestir(kaynak: 2, hedef: 2), throwsArgumentError);
    },
  );

  test(
    'konu silme: yalnız kalan notlar için hedef seçilmeden silinmiyor',
    () async {
      final d = await depoAc();
      final yalniz = await ekle(d, metin: 'yalnız', konuIdleri: {1});
      final ortak = await ekle(d, metin: 'ortak', konuIdleri: {1, 2});
      expect(d.yalnizBuKonudakiler(1).single.id, yalniz);

      await expectLater(d.konuSil(1), throwsStateError);
      expect(d.konu(1), isNotNull);
      expect(d.konununNotlari(1), hasLength(2));

      await d.konuSil(1, tasinacak: 3);
      expect(d.konu(1), isNull);
      expect(d.not(yalniz)!.konular.single.id, 3);
      // Zaten başka konusu olan not taşınmaz, yerinde kalır.
      expect(d.not(ortak)!.konular.single.id, 2);

      await d.konuSil(5);
      expect(d.konu(5), isNull);
      expect(d.notlar, hasLength(2));
    },
  );

  group('linkler', () {
    const tweet = 'https://x.com/biri/status/123456?s=46&t=abc';

    test('tweet linkinin yanındaki yazı kendi nota gidiyor', () async {
      final d = await depoAc();
      final k = await d.ekle(metin: 'şuna bak $tweet güzelmiş', paylasim: true);
      final n = d.not(k.notId)!;
      expect(n.tur, Tur.tweet);
      expect(n.link, tweet);
      expect(n.metin, 'şuna bak güzelmiş');
      expect(n.okuma!.durum, OkumaDurumu.bekliyor);
      expect(n.konuBekliyor, isTrue);
      expect(n.yeni, isTrue);
      expect(n.altBilgi(saat), 'Konu bekliyor · Tweet');
      expect(d.enUzunBekleyen, isNull);
    });

    test('paylaşılan not konu seçmeden de kapatıp açınca duruyor', () async {
      var d = await depoAc();
      await d.ekle(metin: 'düz paylaşım', paylasim: true);
      await acikDepolar.single.close();
      d = await depoAc();
      final n = d.konuBekleyenler.single;
      expect(d.ara('paylasim'), hasLength(1));
      expect(d.konuSec(n.id, {}), throwsArgumentError);
      await d.konuSec(n.id, {2, 3});
      expect(d.konuBekleyenler, isEmpty);
      expect(d.konununNotlari(2).single.yeni, isTrue);
    });

    test('birden fazla link düz not kalıyor', () async {
      final d = await depoAc();
      const metin = '$tweet ve https://x.com/b/status/999';
      final id = await ekle(d, metin: metin, konuIdleri: {1});
      expect(d.not(id)!.tur, Tur.not);
      expect(d.not(id)!.metin, metin);
      expect(d.not(id)!.okunabilirLink, isNull);
      // Çok linkli not, içindeki tweetin ayrıca kaydedilmesini engellemez.
      expect((await d.ekle(metin: tweet, konuIdleri: {1})).zatenVar, isFalse);
    });

    test('aynı tweet farklı linkle gelince eski not bulunuyor', () async {
      final d = await depoAc();
      final id = await ekle(d, metin: tweet, konuIdleri: {1});
      var k = await d.ekle(
        metin: 'https://twitter.com/i/status/123456',
        paylasim: true,
      );
      expect(k, (
        notId: id,
        zatenVar: true,
        yaziEklendi: false,
        geriGeldi: false,
      ));

      k = await d.ekle(
        metin: 'ek yazı https://x.com/biri/status/123456',
        konuIdleri: {1, 4},
      );
      expect(k, (
        notId: id,
        zatenVar: true,
        yaziEklendi: true,
        geriGeldi: false,
      ));
      expect(d.notlar, hasLength(1));
      expect(d.not(id)!.metin, 'ek yazı');
      expect(d.not(id)!.konular.map((k) => k.id), [1, 4]);
    });

    test(
      'eski düz not bulunuyor ve yazılanlar kaybolmadan tweete dönüyor',
      () async {
        await (await ac()).insert('notlar', {
          'baslik': 'Başlığım',
          'metin': 'önce\n$tweet\nsonra',
          'durum': 'denendi',
          'olusturma': 1,
          'durum_tarihi': 1,
          'acildi': 1,
        });
        await acikDepolar.single.insert('not_konu', {
          'not_id': 1,
          'konu_id': 2,
        });
        final d = await Depo.ac(acikDepolar.single, simdi: () => saat);
        var istendi = 0;
        d.okumaIstendi = () => istendi++;

        final k = await d.ekle(metin: tweet, paylasim: true);
        expect(k.notId, 1);
        expect(k.zatenVar, isTrue);
        expect(d.not(1)!.tur, Tur.not);
        expect(d.not(1)!.okunabilirLink, isNotNull);

        expect(await d.linkNotunaCevir(1), 1);
        final n = d.not(1)!;
        expect(n.tur, Tur.tweet);
        expect(n.baslik, 'Başlığım');
        expect(n.metin, 'önce\n\nsonra');
        expect(n.durum, Durum.denendi);
        expect(n.konular.single.id, 2);
        expect(n.okuma!.durum, OkumaDurumu.bekliyor);
        expect(istendi, 1);
      },
    );

    test('tweet zaten başka nottaysa düz not çevrilmiyor', () async {
      final d = await depoAc();
      final duz = await ekle(d, metin: 'boş', konuIdleri: {1});
      final asil = await ekle(d, metin: tweet, konuIdleri: {1});
      await d.notDuzenle(
        duz,
        baslik: '',
        metin: 'yazım $tweet',
        konuIdleri: {1},
      );
      expect(await d.linkNotunaCevir(duz), asil);
      expect(d.not(duz)!.metin, 'yazım $tweet');
    });

    test('site linki web notu oluyor, takip ekleri farkı aynı sayılıyor', () async {
      final d = await depoAc();
      final id = await ekle(
        d,
        metin:
            'sonra oku https://www.ornek.com/yazi/?utm_source=x&b=2&a=1#yorum',
        konuIdleri: {1},
      );
      final n = d.not(id)!;
      expect(n.tur, Tur.web);
      expect(n.metin, 'sonra oku');
      expect(n.gorunenBaslik, 'ornek.com');
      expect(d.okunacaklar, hasLength(1));
      final k = await d.ekle(
        metin: 'http://ornek.com/yazi?a=1&b=2&fbclid=9',
        paylasim: true,
      );
      expect(k, (
        notId: id,
        zatenVar: true,
        yaziEklendi: false,
        geriGeldi: false,
      ));
      expect(
        (await d.ekle(
          metin: 'https://ornek.com/yazi?a=2',
          paylasim: true,
        )).zatenVar,
        isFalse,
      );
    });

    test('eski düz site notu bulunuyor ve web notuna dönüyor', () async {
      final d = await depoAc();
      final id = await ekle(d, metin: 'boş', konuIdleri: {1});
      await d.notDuzenle(
        id,
        baslik: '',
        metin: 'bak https://ornek.com/a',
        konuIdleri: {1},
      );
      expect(d.not(id)!.tur, Tur.not);
      expect(
        (await d.ekle(metin: 'https://ornek.com/a/', paylasim: true)).notId,
        id,
      );
      await d.linkNotunaCevir(id);
      expect(d.not(id)!.tur, Tur.web);
      expect(d.not(id)!.metin, 'bak');
    });

    test('YouTube yalnızca link olarak kaydediliyor', () async {
      final d = await depoAc();
      final id = await ekle(
        d,
        metin: 'https://youtu.be/dQw4w9WgXcQ?si=abc',
        konuIdleri: {1},
      );
      expect(d.not(id)!.tur, Tur.youtube);
      expect(d.okunacaklar.single.id, id);
      final k = await d.ekle(
        metin: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=3s',
        paylasim: true,
      );
      expect(k.notId, id);
    });

    test(
      'kullanıcının eklediği metnin üstüne geç gelen okuma yazmıyor',
      () async {
        final d = await depoAc();
        final id = await ekle(d, metin: tweet, konuIdleri: {1});
        await d.okunamadi(id, 'Hesap gizli.');
        expect(d.not(id)!.gorunenBaslik, 'Okunamayan tweet');
        await d.metinEkle(id, 'elle eklenen');
        await d.okundu(
          id,
          const TweetIcerigi([
            TweetParcasi(kullanici: 'a', ad: 'A', metin: 'x'),
          ]),
        );
        expect(d.not(id)!.okuma!.durum, OkumaDurumu.elle);
        expect(d.not(id)!.gorunenBaslik, 'elle eklenen');
        expect(d.ara('eklenen'), hasLength(1));
        await d.kaliciSil([id]);
        expect(await acikDepolar.single.query('okumalar'), isEmpty);
      },
    );
  });
}
