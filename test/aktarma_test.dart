import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kenarda/depo/aktarma.dart';
import 'package:kenarda/depo/depo.dart';
import 'package:kenarda/depo/kasa.dart';
import 'package:kenarda/depo/modeller.dart';
import 'package:kenarda/depo/veritabani.dart';
import 'package:kenarda/ekranlar/yedek_bolumu.dart';
import 'package:kenarda/main.dart';
import 'package:kenarda/okuma/link.dart';
import 'package:kenarda/parcalar.dart';
import 'package:kenarda/tema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'yardimci.dart';

void main() {
  final fabrika = databaseFactoryFfiNoIsolate;
  late Directory klasor;
  setUp(() => klasor = Directory.systemTemp.createTempSync('kenarda_aktar'));
  tearDown(() => klasor.deleteSync(recursive: true));

  Future<String> aktar(Depo d, [String ad = 'yedek']) async {
    final f = await yedekHazirla(d, klasor.path);
    return f.renameSync('${klasor.path}/$ad').path;
  }

  Future<AktarmaSonucu> yukle(Depo d, String yol, {bool dene = false}) =>
      yedegiAc(fabrika, yol, (k) => d.iceAktar(k, dene: dene));

  Matcher gecersiz(String neden) => throwsA(
    isA<GecersizYedek>().having((h) => h.neden, 'neden', contains(neden)),
  );

  test('boş telefona geri yükleme her şeyi getiriyor', () async {
    final eski = await ornekDepo();
    await eski.konuEkle('Kendi konum');
    await eski.notDuzenle(
      1,
      baslik: 'Düzenli',
      metin: 'metin',
      konuIdleri: {1, 8},
    );
    await eski.ayarYaz(Ayar.ilgiAlani, 'oyun');
    final yeni = await bosDepo();
    // Numaralar iki telefonda farklı olsun.
    await yeni.konuEkle('Başka');
    await yeni.konuSil(1);

    final sonuc = await yukle(yeni, await aktar(eski));
    expect(sonuc, (notSayisi: 9, konuSayisi: 2, zatenVar: 0));
    expect(yeni.ayar(Ayar.ilgiAlani), 'oyun');

    String ozet(Not n) => [
      n.tur.name, n.baslik, n.metin, n.link, n.anahtar, n.durum.name, //
      n.olusturma, n.durumTarihi, n.acildi, n.okuma?.durum, n.okuma?.neden,
      n.okuma?.metin, n.yorum?.butunMetin, n.yorum?.yeniKonular,
      n.yorumIsi?.durum,
      (n.konular.map((k) => k.ad).toList()..sort()).join(','),
    ].join('|');
    expect(yeni.notlar.map(ozet).toSet(), eski.notlar.map(ozet).toSet());
    List<String> onerilen(Depo d) => [
      for (final n in d.notlar)
        for (final id in n.yorum?.eskiKonular ?? const <int>[]) d.konu(id)!.ad,
    ]..sort();
    expect(onerilen(yeni), onerilen(eski));
    expect(yeni.konular.where((k) => k.ad == 'Kendi konum'), hasLength(1));
    expect(yeni.konular.where((k) => k.ad == 'Başka'), hasLength(1));
  });

  test('var olan not değişmiyor, ikinci yükleme bir şey eklemiyor', () async {
    final eski = await ornekDepo();
    final yol = await aktar(eski);
    final yol2 = File(yol).copySync('$yol-2').path;
    final yol3 = File(yol).copySync('$yol-3').path;

    final d = await bosDepo();
    // Aynı tweet telefonda başka notla ve başka konuda.
    final id = (await d.ekle(
      metin: 'benim yazım https://twitter.com/i/status/100',
      konuIdleri: {5},
    )).notId;
    await d.ekle(metin: 'yalnız burada', konuIdleri: {1});
    await d.ayarYaz(Ayar.ilgiAlani, 'benimki');

    final plan = await yukle(d, yol, dene: true);
    expect(plan, (notSayisi: 8, konuSayisi: 0, zatenVar: 1));
    expect(d.notlar, hasLength(2));

    expect(await yukle(d, yol2), plan);
    expect(d.notlar, hasLength(10));
    expect(d.not(id)!.metin, 'benim yazım');
    expect(d.not(id)!.konular.single.id, 5);
    expect(d.ayar(Ayar.ilgiAlani), 'benimki');
    expect(d.konular, hasLength(7));

    expect(await yukle(d, yol3), (notSayisi: 0, konuSayisi: 0, zatenVar: 9));
    expect(d.notlar, hasLength(10));
  });

  test('eski sürümün dosyası da yükleniyor', () async {
    for (var surum = 1; surum <= gocusler.length; surum++) {
      final yol = '${klasor.path}/surum$surum';
      final db = await fabrika.openDatabase(yol);
      final sql = File('test/veri/surum$surum.sql')
          .readAsStringSync()
          .replaceAll('\r', '')
          .replaceAll(RegExp(r'^--.*$', multiLine: true), '');
      for (final komut in sql.split(RegExp(r';\s*\n'))) {
        if (komut.trim().isNotEmpty) await db.execute(komut);
      }
      await db.close();
      final d = await bosDepo();
      final sonuc = await yukle(d, yol);
      expect(sonuc.notSayisi, greaterThanOrEqualTo(3), reason: '$surum');
      expect(d.ara('ışık'), hasLength(1));
      expect(d.konular.map((k) => k.ad), contains('Kendi konum'));
      expect(File(yol).existsSync(), isFalse);
    }
  });

  test('yanlış, bozuk ve daha yeni dosya reddediliyor', () async {
    final d = await ornekDepo();
    final once = d.notlar.length;

    final resim = File('${klasor.path}/a')..writeAsStringSync('PNG değil bu');
    await expectLater(yukle(d, resim.path), gecersiz('Kenarda yedeği değil'));
    final bos = File('${klasor.path}/b')..createSync();
    await expectLater(yukle(d, bos.path), gecersiz('Kenarda yedeği değil'));

    final baska = '${klasor.path}/c';
    final db = await fabrika.openDatabase(baska);
    await db.execute('CREATE TABLE x (a)');
    await db.close();
    await expectLater(yukle(d, baska), gecersiz('Kenarda yedeği değil'));

    final yeni = await aktar(d, 'yeni');
    final y = await fabrika.openDatabase(yeni);
    await y.setVersion(99);
    await y.close();
    await expectLater(yukle(d, yeni), gecersiz('daha yeni'));

    final bozuk = await aktar(d, 'bozuk');
    final baytlar = File(bozuk).readAsBytesSync();
    baytlar.fillRange(4096, baytlar.length, 7);
    File(bozuk).writeAsBytesSync(baytlar);
    await expectLater(yukle(d, bozuk), gecersiz('bozuk'));

    expect(d.notlar, hasLength(once));
    expect(klasor.listSync(), isEmpty);
  });

  test('dosya adı ve boyut yazısı', () async {
    expect(yedekDosyaAdi(DateTime(2027, 1, 5)), 'kenarda-2027-01-05.kenarda');
    expect(boyutYazisi(100), '0,1 MB');
    expect(boyutYazisi(21 * 1024 * 1024 + 300000), '21,3 MB');
    expect(await (await ornekDepo()).boyut(), greaterThan(20000));
  });

  group('ekran', () {
    late SahteSistem sistem;
    late Kasa kasa;
    setUp(() {
      sistem = SahteSistem()..geciciKlasor = klasor.path;
      kasa = Kasa(simdi: () => ornekSaat);
    });

    Future<void> ac(WidgetTester t, Depo d) async {
      await t.pumpWidget(
        DepoKapsami(
          depo: d,
          child: KasaKapsami(
            kasa: kasa,
            child: MaterialApp(
              theme: kenardaTemasi,
              home: Scaffold(
                body: SingleChildScrollView(
                  child: YedekBolumu(fabrika: fabrika),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    Future<void> bas(WidgetTester t, String yazi) async {
      await t.tap(find.text(yazi));
      // Dosya işleri gerçek zamanda ilerler.
      for (var i = 0; i < 10; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('aktar, başka telefonda onaylayıp geri yükle', (t) async {
      final eski = (await t.runAsync(ornekDepo))!;
      await ac(t, eski);
      expect(find.textContaining('0,1 MB yer tutuyor'), findsOneWidget);

      await bas(t, 'Dosyaya aktar');
      expect(find.textContaining('aktarıldı'), findsNothing);
      sistem.kaydetHatasi = true;
      await bas(t, 'Dosyaya aktar');
      expect(find.textContaining('ulaşılamadı'), findsOneWidget);
      sistem
        ..kaydetHatasi = false
        ..kayitYeri = '${klasor.path}/drive';
      await bas(t, 'Dosyaya aktar');
      expect(
        find.text('9 not dosyaya aktarıldı ve kontrol edildi.'),
        findsOneWidget,
      );
      expect(sistem.kaydedilenAd, 'kenarda-2026-12-27.kenarda');
      // Geçici kopya temizlendi.
      expect(klasor.listSync().map((f) => f.uri.pathSegments.last), ['drive']);

      final yeni = (await t.runAsync(bosDepo))!;
      await ac(t, yeni);
      sistem.secilenDosya = File('${klasor.path}/drive')
          .copySync('${klasor.path}/g')
          .path;
      await bas(t, 'Dosyadan geri yükle');
      expect(find.textContaining('9 not eklenecek'), findsOneWidget);
      await bas(t, 'Vazgeç');
      expect(yeni.notlar, isEmpty);

      sistem.secilenDosya = File('${klasor.path}/drive')
          .copySync('${klasor.path}/g')
          .path;
      await bas(t, 'Dosyadan geri yükle');
      await bas(t, 'Geri yükle');
      expect(yeni.notlar, hasLength(9));
      expect(find.text('9 not eklendi.'), findsOneWidget);
      expect(yeni.notlar.where((n) => n.tur == Tur.tweet), hasLength(3));
    });

    testWidgets('Önemli kayıtlar yalnızca parolayla dosyaya giriyor', (
      t,
    ) async {
      final d = (await t.runAsync(ornekDepo))!;
      await t.runAsync(() async {
        await kasa.ac();
        await kasa.ekle(baslik: 'Hesap', metin: 'gizli-bilgi-42');
        kasa.kilitle();
      });
      final dosya = File('${klasor.path}/drive');
      sistem.kayitYeri = dosya.path;
      String icerik() => String.fromCharCodes(dosya.readAsBytesSync());
      await ac(t, d);

      await bas(t, 'Dosyaya aktar');
      await bas(t, 'Yalnızca normal notlar');
      expect(find.textContaining('9 not dosyaya aktarıldı'), findsOneWidget);
      expect(icerik(), isNot(contains('onemli_yedek')));
      expect(d.ayar(Ayar.onemliYedek), isNull);

      await bas(t, 'Dosyaya aktar');
      await bas(t, 'Parolayla ekle');
      final alanlar = find.byType(TextField);
      await t.enterText(alanlar.first, 'kısa');
      await bas(t, 'Tamam');
      expect(find.text('En az 10 karakter olmalı'), findsOneWidget);
      await t.enterText(alanlar.first, 'uzun bir parola');
      await t.enterText(alanlar.last, 'uzun bir parolo');
      await bas(t, 'Tamam');
      expect(find.text('İki parola aynı değil'), findsOneWidget);
      await t.enterText(alanlar.last, 'uzun bir parola');
      await bas(t, 'Tamam');
      expect(
        find.text(
          '9 not ve 1 önemli kayıt dosyaya aktarıldı ve kontrol edildi.',
        ),
        findsOneWidget,
      );
      expect(icerik(), contains('onemli_yedek'));
      expect(icerik(), isNot(contains('gizli-bilgi-42')));
      expect(d.ayar(Ayar.onemliYedek), isNotNull);
      expect(sistem.kasaAcik, isFalse);

      // Başka telefon: kasa boş.
      sistem.kasa = null;
      kasa = Kasa(simdi: () => ornekSaat);
      final yeni = (await t.runAsync(bosDepo))!;
      await ac(t, yeni);
      Future<void> sec() async {
        sistem.secilenDosya = dosya.copySync('${klasor.path}/g').path;
        await bas(t, 'Dosyadan geri yükle');
      }

      await sec();
      await bas(t, 'Geri yükle');
      await t.enterText(find.byType(TextField), 'yanlış parola');
      await bas(t, 'Tamam');
      expect(find.text('Parola yanlış'), findsOneWidget);
      await bas(t, 'Vazgeç');
      expect(
        find.text('9 not eklendi. Önemli kayıtlar yüklenmedi.'),
        findsOneWidget,
      );
      expect(sistem.kasa, isNull);

      await sec();
      await t.enterText(find.byType(TextField), 'uzun bir parola');
      await bas(t, 'Tamam');
      expect(find.textContaining('1 önemli kayıt eklendi.'), findsOneWidget);
      expect(sistem.kasa, contains('gizli-bilgi-42'));
      expect(sistem.kasaAcik, isFalse);

      await sec();
      await t.enterText(find.byType(TextField), 'uzun bir parola');
      await bas(t, 'Tamam');
      expect(
        find.textContaining('Önemli kayıtların hepsi zaten burada.'),
        findsOneWidget,
      );
      expect(klasor.listSync().map((f) => f.uri.pathSegments.last), ['drive']);
    });

    testWidgets('kilit açılmazsa eksik dosya yazılmıyor', (t) async {
      final d = (await t.runAsync(bosDepo))!;
      sistem
        ..kasa = ''
        ..kasaHatasi = 'vazgecildi'
        ..kayitYeri = '${klasor.path}/drive';
      await ac(t, d);
      await bas(t, 'Dosyaya aktar');
      await bas(t, 'Parolayla ekle');
      await t.enterText(find.byType(TextField).first, 'uzun bir parola');
      await t.enterText(find.byType(TextField).last, 'uzun bir parola');
      await bas(t, 'Tamam');
      expect(find.textContaining('Kilit açılmadı.'), findsOneWidget);
      expect(klasor.listSync(), isEmpty);
    });

    testWidgets('Drive yeri seçiliyor, yedekleniyor, kapatılıyor', (t) async {
      final d = (await t.runAsync(ornekDepo))!;
      await ac(t, d);
      sistem.yedekSecilir = false;
      await bas(t, 'Drive\'a otomatik yedekle');
      expect(find.text('Şimdi yedekle'), findsNothing);
      sistem
        ..yedekSecilir = true
        ..kaydetHatasi = true;
      await bas(t, 'Drive\'a otomatik yedekle');
      expect(find.textContaining('ulaşılamadı'), findsOneWidget);
      sistem.kaydetHatasi = false;
      await bas(t, 'Şimdi yedekle');
      expect(find.text('9 not yedeklendi ve kontrol edildi.'), findsOneWidget);
      expect(
        find.textContaining('Son yedek: 27.12 saat 20.00, 9 not.'),
        findsOneWidget,
      );
      expect(find.textContaining('kendiliğinden güncellenir'), findsOneWidget);

      sistem.yedekAzaldi = true;
      await bas(t, 'Şimdi yedekle');
      await bas(t, 'Vazgeç');
      expect(sistem.yedekYeri!['azaldi'], isTrue);
      expect(find.textContaining('otomatik yedek durdu'), findsOneWidget);
      await bas(t, 'Şimdi yedekle');
      await bas(t, 'Üstüne yaz');
      expect(sistem.yedekYeri!['azaldi'], isFalse);

      await bas(t, 'Otomatik yedeği kapat');
      await bas(t, 'Kapat');
      expect(find.text('Drive\'a otomatik yedekle'), findsOneWidget);
    });

    testWidgets('yedek alınamıyorsa ana ekranda uyarı var', (t) async {
      final d = (await t.runAsync(ornekDepo))!;
      Future<void> bak(Map<String, Object?> yer) async {
        sistem.yedekYeri = {
          'drive': true,
          'izin': true,
          'son': 1,
          'notSayisi': 9,
          'bekliyor': 0,
          'azaldi': false,
          ...yer,
        };
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(KenardaUygulamasi(d, await ornekAnahtar()));
        await t.pumpAndSettle();
      }

      int once(Duration s) => ornekSaat.subtract(s).millisecondsSinceEpoch;
      final uyari = find.text('Yedek alınamıyor');
      await bak({'bekliyor': once(const Duration(days: 2, hours: 23))});
      expect(uyari, findsNothing);
      await bak({'bekliyor': once(const Duration(days: 4))});
      expect(find.textContaining('4 gündür yedek alınamıyor'), findsOneWidget);
      await bak({'izin': false});
      expect(find.textContaining('erişim kalkmış'), findsOneWidget);
      await bak({'azaldi': true});
      await t.tap(uyari);
      await t.pumpAndSettle();
      expect(find.text('Ayarlar'), findsOneWidget);
    });

    testWidgets('ekler ayrı dosyaya yedekleniyor, zip geri yükleniyor', (
      t,
    ) async {
      final d = (await t.runAsync(bosDepo))!;
      await ac(t, d);
      // Eki olmayana bu bölüm gösterilmez.
      expect(find.text('Eklerin yedeği'), findsNothing);
      await t.runAsync(
        () => d.ekle(
          baslik: 'Ekli',
          metin: '',
          konuIdleri: {1},
          ekler: const [
            Ek(dosya: 'a.png', ad: 'a.png', tur: 'image/png', boyut: 1),
          ],
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Notlarında 1 ek var'), findsOneWidget);
      Future<void> kaydirBas(String yazi) async {
        await t.ensureVisible(find.text(yazi));
        await t.pumpAndSettle();
        await bas(t, yazi);
      }

      await kaydirBas("Ekleri Drive'a yedekle");
      expect(find.textContaining('Son yedek:'), findsOneWidget);
      expect(find.textContaining('Ekler yedeklendi'), findsOneWidget);

      sistem.secilenDosya = (File(
        '${klasor.path}/z',
      )..writeAsStringSync('PK zip gibi')).path;
      await kaydirBas('Dosyadan geri yükle');
      expect(find.text('1 ek geri yüklendi.'), findsOneWidget);
      expect(File('${klasor.path}/z').existsSync(), isFalse);

      await kaydirBas('Ek yedeğini kapat');
      await bas(t, 'Kapat');
      expect(sistem.ekYedekYeri, isNull);
    });

    testWidgets('yanlış dosyada nedeni yazıyor', (t) async {
      final d = (await t.runAsync(bosDepo))!;
      await ac(t, d);
      sistem.secilenDosya = (File(
        '${klasor.path}/a',
      )..writeAsStringSync('merhaba dünya, bu bir metin')).path;
      await bas(t, 'Dosyadan geri yükle');
      expect(find.text('Bu bir Kenarda yedeği değil.'), findsOneWidget);
      expect(find.byType(GenisDugme), findsNWidgets(3));
    });
  });
}
