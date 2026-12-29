import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kenarda/depo/depo.dart';
import 'package:kenarda/depo/kasa.dart';
import 'package:kenarda/depo/veritabani.dart';
import 'package:kenarda/ekranlar/not.dart';
import 'package:kenarda/ekranlar/onemli.dart';
import 'package:kenarda/ekranlar/onemli_duzenle.dart';
import 'package:kenarda/ekranlar/onemliye_tasi.dart';
import 'package:kenarda/main.dart';
import 'package:kenarda/parcalar.dart';
import 'package:kenarda/sistem.dart';
import 'package:kenarda/tema.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'yardimci.dart';

const iban = 'TR33 0006 1005 1978 6457 8413 26';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SahteSistem sistem;
  late Kasa kasa;
  var saat = ornekSaat;
  setUp(() {
    saat = ornekSaat;
    sistem = SahteSistem();
    kasa = Kasa(simdi: () => saat);
  });

  Matcher sorun(KasaSorunu s) =>
      throwsA(isA<KasaHatasi>().having((h) => h.sorun, 'sorun', s));

  group('kasa', () {
    test('ekle, düzenle, sil; kilitlenince bellekten siliniyor', () async {
      await kasa.ac();
      await kasa.ekle(baslik: ' A ', metin: ' bir ');
      await kasa.ekle(baslik: 'B', metin: 'iki');
      await kasa.duzenle(1, baslik: 'A2', metin: 'bir2');
      kasa.kilitle();
      expect(kasa.kayitlar, isEmpty);
      expect(sistem.kasaAcik, isFalse);

      final yeni = Kasa();
      await yeni.ac();
      expect(yeni.kayitlar.map((k) => (k.id, k.baslik, k.metin)), [
        (2, 'B', 'iki'),
        (1, 'A2', 'bir2'),
      ]);
      await yeni.sil(1);
      expect(yeni.kayitlar.single.id, 2);
    });

    test(
      'kilitliyken yazılamıyor, yazılamayan kayıt listeye girmiyor',
      () async {
        await expectLater(
          kasa.ekle(baslik: 'A', metin: 'b'),
          sorun(KasaSorunu.vazgecildi),
        );
        await kasa.ac();
        sistem.kasaYazHatasi = true;
        await expectLater(
          kasa.ekle(baslik: 'A', metin: 'b'),
          sorun(KasaSorunu.hata),
        );
        expect(kasa.kayitlar, isEmpty);
        // Android tarafı arka planda kilitlendi.
        sistem
          ..kasaYazHatasi = false
          ..kasaAcik = false;
        await expectLater(
          kasa.ekle(baslik: 'A', metin: 'b'),
          sorun(KasaSorunu.vazgecildi),
        );
        expect(kasa.acik, isFalse);
      },
    );

    test('aynı anda iki kez açılırsa bir kez soruluyor', () async {
      await Future.wait([kasa.ac(), kasa.ac()]);
      expect(sistem.kasaSorulan, 1);
    });

    test(
      'açılamama nedenleri tanınıyor, bozuk içerik kilitli kalıyor',
      () async {
        for (final s in KasaSorunu.values) {
          sistem.kasaHatasi = s.name;
          await expectLater(kasa.ac(), sorun(s));
        }
        sistem
          ..kasaHatasi = null
          ..kasa = '{yarım';
        await expectLater(kasa.ac(), sorun(KasaSorunu.bozuk));
        expect(kasa.acik, isFalse);
        expect(sistem.kasa, '{yarım');
      },
    );

    group('Drive yedeği', () {
      Future<List<String>?> kopyada(String parola) async {
        final metin = await Sistem.parolaylaCoz(
          parola,
          sistem.onemliYedek!.kutu,
        );
        if (metin == null) return null;
        final j = jsonDecode(metin) as Map;
        return [
          for (final k in j['kayitlar'] as List) (k as Map)['baslik'] as String,
        ];
      }

      test(
        'açılınca her değişiklik parolayla şifreli kopyaya giriyor',
        () async {
          await kasa.ac();
          await kasa.ekle(baslik: 'A', metin: 'bir');
          expect(sistem.onemliYedek, isNull);
          expect(await kasa.yedekAc('uzun parola'), isTrue);
          expect(await kopyada('uzun parola'), ['A']);
          expect(await kopyada('yanlış'), isNull);
          saat = saat.add(const Duration(minutes: 1));
          await kasa.ekle(baslik: 'B', metin: 'iki');
          expect(await kopyada('uzun parola'), ['A', 'B']);
          await kasa.sil(1);
          expect(await kopyada('uzun parola'), ['B']);

          // Kilitlenip açılınca ayar duruyor, parola yeniden sorulmuyor.
          kasa.kilitle();
          expect(kasa.yedekAcik, isFalse);
          final yeni = Kasa(simdi: () => saat);
          await yeni.ac();
          expect(yeni.yedekAcik, isTrue);
          saat = saat.add(const Duration(minutes: 1));
          await yeni.ekle(baslik: 'C', metin: 'üç');
          expect(await kopyada('uzun parola'), ['B', 'C']);

          await yeni.yedekAc('başka parola');
          expect(await kopyada('uzun parola'), isNull);
          expect(await kopyada('başka parola'), ['B', 'C']);
        },
      );

      test('kopyaya anahtar girmiyor', () async {
        await kasa.ac();
        await kasa.ekle(baslik: 'A', metin: 'bir');
        await kasa.yedekAc('uzun parola');
        expect(kasa.disaVer(), isNot(contains('anahtar')));
        expect(sistem.kasa, contains('anahtar:'));
      });

      test('kopya yazılamazsa kayıt duruyor, açılınca tamamlanıyor', () async {
        await kasa.ac();
        await kasa.yedekAc('uzun parola');
        saat = saat.add(const Duration(minutes: 1));
        sistem.onemliYedekHatasi = true;
        await kasa.ekle(baslik: 'A', metin: 'bir');
        expect(kasa.kayitlar, hasLength(1));
        expect(kasa.yedekGuncel, isFalse);
        kasa.kilitle();
        sistem.onemliYedekHatasi = false;
        await kasa.ac();
        expect(kasa.yedekGuncel, isTrue);
        expect(await kopyada('uzun parola'), ['A']);
      });

      test('kapatılınca kopya siliniyor, sıfırlanınca duruyor', () async {
        await kasa.ac();
        await kasa.ekle(baslik: 'A', metin: 'bir');
        await kasa.yedekAc('uzun parola');
        await kasa.sifirla();
        // Tek kurtarma yolu bu kopya olabilir.
        expect(await kopyada('uzun parola'), ['A']);
        await kasa.ac();
        expect(kasa.yedekAcik, isFalse);
        await kasa.ekle(baslik: 'Yeni', metin: 'x');
        expect(await kopyada('uzun parola'), ['A']);
        await kasa.yedekAc('uzun parola');
        await kasa.yedekKapat();
        expect(sistem.onemliYedek, isNull);
        expect(kasa.kayitlar, hasLength(1));
        kasa.kilitle();
        await kasa.ac();
        expect(kasa.yedekAcik, isFalse);
      });
    });

    test('yedekten sonra değişen kayıt yedeksiz sayılıyor', () async {
      await kasa.ac();
      expect(kasa.yedekEksik(null), isFalse);
      await kasa.ekle(baslik: 'A', metin: 'b');
      expect(kasa.yedekEksik(null), isTrue);
      final an = '${saat.millisecondsSinceEpoch}';
      expect(kasa.yedekEksik(an), isFalse);
      final dosya = kasa.disaVer();
      saat = saat.add(const Duration(minutes: 1));
      await kasa.ekle(baslik: 'B', metin: 'c');
      expect(kasa.yedekEksik(an), isTrue);

      sistem.kasa = null;
      final baska = Kasa(simdi: () => saat);
      await baska.ac();
      expect(await baska.iceAl(dosya), 1);
      expect(await baska.iceAl(dosya), 0);
      expect(baska.kayitlar.single.metin, 'b');
    });
  });

  test('başlığa hassas bilgi yazılmıyor', () {
    expect(onemliKaydi(baslik: '', metin: iban), (baslik: 'IBAN', metin: iban));
    expect(onemliKaydi(baslik: 'Wifi', metin: 'şifre: abc'), (
      baslik: 'Wifi',
      metin: 'şifre: abc',
    ));
    expect(onemliKaydi(baslik: 'şifre: abc', metin: 'ev'), (
      baslik: 'Şifre',
      metin: 'şifre: abc\n\nev',
    ));
    expect(onemliKaydi(baslik: '', metin: 'Banka\n$iban').baslik, 'Banka');
  });

  test('taşınan notun yazısı dosyada iz bırakmıyor', () async {
    final klasor = Directory.systemTemp.createTempSync('kenarda_iz');
    addTearDown(() => klasor.deleteSync(recursive: true));
    final yol = '${klasor.path}/k.db';
    final db = await veritabaniAc(databaseFactoryFfiNoIsolate, yol);
    final d = await Depo.ac(db);
    final id = (await d.ekle(metin: 'izkalmasin $iban', konuIdleri: {1})).notId;
    await d.ekle(metin: 'öteki not', konuIdleri: {1});
    String icerik() => latin1.decode(File(yol).readAsBytesSync());
    expect(icerik(), contains('izkalmasin'));
    await d.izsizSil(id);
    expect(icerik(), isNot(contains('izkalmasin')));
    expect(d.notlar.single.metin, 'öteki not');
    await db.close();
  });

  group('ekran', () {
    Future<Depo> uygulamaAc(WidgetTester t, {Depo? depo}) async {
      t.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      final d = depo ?? await bosDepo();
      await t.pumpWidget(
        KenardaUygulamasi(d, await ornekAnahtar(), kasa: kasa),
      );
      await t.pumpAndSettle();
      return d;
    }

    Future<void> bas(WidgetTester t, Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    Finder dugme(String yazi) =>
        find.ancestor(of: find.text(yazi), matching: find.byType(GenisDugme));

    Future<void> onemliyiAc(WidgetTester t) async {
      await t.scrollUntilVisible(find.text('Önemli'), 200);
      await bas(t, find.text('Önemli'));
    }

    void arkaPlan(WidgetTester t) {
      for (final s in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
    }

    testWidgets('ekle, göster, kopyala, düzenle, sil', (t) async {
      final depo = await uygulamaAc(t);
      await onemliyiAc(t);
      expect(sistem.kasaSorulan, 1);
      expect(sistem.gizliEkran, isTrue);
      expect(find.text('Henüz kayıt yok'), findsOneWidget);

      await bas(t, dugme('Önemli not ekle'));
      await t.enterText(find.byType(TextField).last, iban);
      await bas(t, dugme('Kaydet'));
      expect(find.textContaining('Bir başlık yaz'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'Hesap bilgisi');
      await bas(t, dugme('Kaydet'));

      expect(find.text('Hesap bilgisi'), findsOneWidget);
      expect(find.text(iban), findsNothing);
      expect(find.textContaining('güncel yedeği yok'), findsOneWidget);
      await bas(t, find.text('Göster'));
      expect(find.text(iban), findsOneWidget);
      await bas(t, find.text('Kopyala'));
      expect(sistem.kopyalanan, iban);
      expect(find.text('Kopyalandı.'), findsOneWidget);

      await bas(t, find.text('Düzenle'));
      await t.enterText(find.byType(TextField).last, 'yeni bilgi');
      await bas(t, dugme('Kaydet'));
      expect(find.text('yeni bilgi'), findsOneWidget);
      await bas(t, find.text('Düzenle'));
      await bas(t, dugme('Sil'));
      await bas(t, find.text('Kaydı sil'));
      expect(find.text('Henüz kayıt yok'), findsOneWidget);
      expect(depo.notlar, isEmpty);

      await bas(t, find.bySemanticsLabel('Geri'));
      expect(kasa.acik, isFalse);
      expect(sistem.kasaAcik, isFalse);
      expect(sistem.gizliEkran, isFalse);
      expect(sistem.kasaSorulan, 1);
    });

    testWidgets('Drive yedeği parolayla açılıyor, kapatılıyor', (t) async {
      await kasa.ac();
      await kasa.ekle(baslik: 'IBAN', metin: iban);
      kasa.kilitle();
      final depo = (await t.runAsync(bosDepo))!;
      Future<void> yenidenAc() async {
        await t.pumpWidget(const SizedBox());
        await uygulamaAc(t, depo: depo);
        await onemliyiAc(t);
      }

      Future<void> yaziyaBas(String yazi) => bas(t, find.text(yazi));

      await yenidenAc();
      await yaziyaBas("Drive'a da yedekle");
      expect(find.textContaining('Önce Ayarlar'), findsOneWidget);
      expect(kasa.yedekAcik, isFalse);

      await Sistem.yedekYeriSec('x');
      await yenidenAc();
      await yaziyaBas("Drive'a da yedekle");
      await t.enterText(find.byType(TextField).first, 'kısa');
      await t.enterText(find.byType(TextField).last, 'kısa');
      await yaziyaBas('Tamam');
      expect(find.textContaining('En az 10 karakter olmalı'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'uzun bir parola');
      await t.enterText(find.byType(TextField).last, 'uzun bir parola');
      await yaziyaBas('Tamam');
      expect(find.textContaining('yedeğe eklendi'), findsOneWidget);
      expect(find.textContaining('güncel yedeği yok'), findsNothing);
      expect(kasa.yedekAcik, isTrue);
      expect(sistem.onemliYedek!.kutu, isNot(contains('IBAN')));

      await yaziyaBas('Drive yedeği açık');
      await yaziyaBas('Drive yedeğini kapat');
      expect(sistem.onemliYedek, isNull);
      expect(find.textContaining('yalnızca bu telefonda'), findsOneWidget);
    });

    testWidgets('hiçbir boyutta taşmıyor, dokunma alanları yeterli', (t) async {
      final anlam = t.ensureSemantics();
      await kasa.ac();
      await kasa.ekle(
        baslik: 'Çok uzun bir başlığı olan üyelik bilgisi kaydı',
        metin: '$iban\n' * 6,
      );
      final depo = await bosDepo();
      addTearDown(t.view.reset);
      for (final ekran in [
        const OnemliEkrani(bildirim: 'Not buraya taşındı.'),
        OnemliDuzenleEkrani(kayit: kasa.kayitlar.single),
      ]) {
        for (final boyut in const [
          Size(320, 568),
          Size(390, 844),
          Size(780, 360),
        ]) {
          for (final yazi in const [1.0, 2.0]) {
            t.view
              ..devicePixelRatio = 1
              ..physicalSize = boyut;
            await t.pumpWidget(
              KasaKapsami(
                kasa: kasa,
                child: DepoKapsami(
                  depo: depo,
                  child: MaterialApp(
                    key: UniqueKey(),
                    theme: kenardaTemasi,
                    home: MediaQuery.withClampedTextScaling(
                      minScaleFactor: yazi,
                      maxScaleFactor: yazi,
                      child: ekran,
                    ),
                  ),
                ),
              ),
            );
            await t.pumpAndSettle();
            if (ekran is OnemliEkrani) {
              await t.scrollUntilVisible(find.text('Göster'), 100);
              await bas(t, find.text('Göster'));
            }
            expect(t.takeException(), isNull, reason: '$boyut x$yazi');
            await expectLater(t, meetsGuideline(androidTapTargetGuideline));
            await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          }
        }
      }
      anlam.dispose();
    });

    testWidgets('arka plana geçince kilitleniyor, yazılan durur', (t) async {
      await uygulamaAc(t);
      await onemliyiAc(t);
      await bas(t, dugme('Önemli not ekle'));
      await t.enterText(find.byType(TextField).first, 'Yarım kalan');
      arkaPlan(t);
      await t.pumpAndSettle();
      expect(kasa.acik, isFalse);
      expect(find.byType(TextField), findsNothing);
      expect(sistem.kasaSorulan, 1);
      await bas(t, dugme('Kilidi aç'));
      expect(find.text('Yarım kalan'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, 'bilgi');
      await bas(t, dugme('Kaydet'));
      expect(kasa.kayitlar.single.baslik, 'Yarım kalan');
    });

    testWidgets('kilit açılamazsa nedeni yazıyor, kayıp sıfırlanabiliyor', (
      t,
    ) async {
      sistem
        ..kasa = 'eski'
        ..kasaHatasi = 'vazgecildi';
      await uygulamaAc(t);
      await onemliyiAc(t);
      expect(find.text('Kilit açılmadı.'), findsOneWidget);
      expect(find.text('Sıfırla'), findsNothing);
      sistem.kasaHatasi = 'anahtarYok';
      await bas(t, dugme('Kilidi aç'));
      expect(find.textContaining('kurtarılamaz'), findsOneWidget);
      await bas(t, dugme('Sıfırla'));
      await bas(t, find.text('Vazgeç'));
      expect(sistem.kasa, 'eski');
      await bas(t, dugme('Sıfırla'));
      await bas(t, find.widgetWithText(TextButton, 'Sıfırla'));
      await bas(t, dugme('Kilidi aç'));
      expect(find.text('Henüz kayıt yok'), findsOneWidget);
    });

    testWidgets('nottaki IBAN Önemli\'ye taşınıyor', (t) async {
      final depo = await bosDepo();
      await depo.ekle(metin: 'Kira\n$iban', konuIdleri: {1});
      await uygulamaAc(t, depo: depo);
      await bas(t, find.text('Claude ve yapay zekâ'));
      await bas(t, find.text('Kira'));
      sistem.kasaHatasi = 'vazgecildi';
      await bas(t, dugme('Önemli\'ye taşı'));
      await bas(t, find.text('Taşı'));
      expect(find.textContaining('Not olduğu yerde duruyor'), findsOneWidget);
      expect(depo.notlar, hasLength(1));

      sistem.kasaHatasi = null;
      await bas(t, dugme('Önemli\'ye taşı'));
      await bas(t, find.text('Taşı'));
      expect(find.byType(OnemliEkrani), findsOneWidget);
      expect(find.text('Not buraya taşındı.'), findsOneWidget);
      expect(depo.notlar, isEmpty);
      expect(kasa.kayitlar.single.baslik, 'Kira');
      expect(kasa.kayitlar.single.metin, contains(iban));
      await bas(t, find.bySemanticsLabel('Geri'));
      expect(find.byType(NotEkrani), findsNothing);
      expect(find.text('Bekleyen not yok'), findsOneWidget);
      expect(kasa.acik, isFalse);
      expect(sistem.gizliEkran, isFalse);
    });

    testWidgets('paylaşılan IBAN konu seçmeden taşınabiliyor', (t) async {
      sistem.paylasilanlar.add(iban);
      final depo = await uygulamaAc(t);
      expect(find.textContaining('Burada IBAN gibi'), findsOneWidget);
      await bas(t, dugme('Önemli\'ye taşı'));
      await bas(t, find.text('Taşı'));
      expect(depo.notlar, isEmpty);
      expect(kasa.kayitlar.single.baslik, 'IBAN');
      expect(sistem.arkayaGecti, 0);
    });

    testWidgets('not kaydederken soruluyor', (t) async {
      final depo = await uygulamaAc(t);
      Future<void> yaz(String metin) async {
        await bas(t, find.text('Link ya da not ekle'));
        await t.enterText(find.byType(TextField).last, metin);
        await bas(t, dugme('Kaydet'));
      }

      await yaz('Wifi şifresi: kedi123');
      expect(find.text('Önemli\'ye koyayım mı?'), findsOneWidget);
      await t.tapAt(const Offset(195, 20));
      await t.pumpAndSettle();
      expect(find.text('Wifi şifresi: kedi123'), findsOneWidget);
      await bas(t, dugme('Kaydet'));
      await bas(t, dugme('Önemli\'ye koy'));
      // Konu seçmek gerekmedi.
      expect(find.text('Buraya kaydedildi.'), findsOneWidget);
      expect(kasa.kayitlar.single.baslik, 'Şifre');
      expect(depo.notlar, isEmpty);
      await bas(t, find.bySemanticsLabel('Geri'));
      expect(find.text('Konuların'), findsOneWidget);

      await yaz('Pin: 1234');
      await bas(t, dugme('Normal nota kaydet'));
      expect(find.text('En az bir konu seç.'), findsOneWidget);
      await bas(t, find.text('Günlük hayat').last);
      await bas(t, dugme('Kaydet'));
      await bas(t, dugme('Normal nota kaydet'));
      expect(depo.notlar.single.metin, 'Pin: 1234');
    });

    testWidgets('düzenlenen not Önemli\'ye konunca eskisi siliniyor', (
      t,
    ) async {
      final depo = await bosDepo();
      await depo.ekle(metin: 'Banka', konuIdleri: {1});
      await uygulamaAc(t, depo: depo);
      await bas(t, find.text('Claude ve yapay zekâ'));
      await bas(t, find.text('Banka'));
      await bas(t, dugme('Düzenle'));
      await t.enterText(find.byType(TextField).last, 'Banka\n$iban');
      await bas(t, dugme('Kaydet'));
      await bas(t, dugme('Önemli\'ye koy'));
      expect(find.byType(OnemliEkrani), findsOneWidget);
      expect(depo.notlar, isEmpty);
      await bas(t, find.bySemanticsLabel('Geri'));
      expect(find.text('Bekleyen not yok'), findsOneWidget);
    });
  });
}
