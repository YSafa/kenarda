import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kenarda/depo/depo.dart';
import 'package:kenarda/depo/kasa.dart';
import 'package:kenarda/depo/modeller.dart';
import 'package:kenarda/ekranlar/not.dart';
import 'package:kenarda/ekranlar/silinenler.dart';
import 'package:kenarda/hatirlatma.dart';
import 'package:kenarda/main.dart';
import 'package:kenarda/okuma/link.dart';
import 'package:kenarda/okuma/sohbet.dart';
import 'package:kenarda/parcalar.dart';
import 'package:material_ui/material_ui.dart';

import 'yardimci.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SahteSistem sistem;
  late DateTime saat;
  late Depo depo;
  setUp(() async {
    sistem = SahteSistem();
    saat = DateTime(2026, 12, 29, 20);
    depo = await bosDepo(simdi: () => saat);
  });

  Future<int> ekle(String metin, {List<int>? gunler}) async => (await depo.ekle(
    metin: metin,
    konuIdleri: {1},
    hatirlatma: gunler,
  )).notId;

  List<String> plan() => [
    for (final g in hatirlatmaPlani(depo)['gunler']! as List)
      tarihYazisi(DateTime.fromMillisecondsSinceEpoch((g as Map)['an'] as int)),
  ];

  group('son silinenler', () {
    test('siliniyor, hiçbir yerde görünmüyor, geri geliyor', () async {
      final id = await ekle('https://x.com/a/status/21');
      await depo.okundu(id, ornekTweet('aranan kelime'));
      await depo.notSil(id);
      expect(depo.notlar, isEmpty);
      expect(depo.silinenler.single.id, id);
      expect(depo.ara('aranan'), isEmpty);
      expect(depo.konununNotlari(1), isEmpty);
      expect(depo.yorumlanacaklar, isEmpty);
      expect(plan(), isEmpty);
      saat = saat.add(const Duration(days: 5));
      await depo.geriGetir(id);
      expect(depo.not(id)!.konular.single.id, 1);
      expect(depo.yorumlanacaklar.single.id, id);
      // Süre geri geldiği günden sayılır.
      expect(plan(), ['6 Ocak Çarşamba']);
    });

    test('30 veya 90 gün sonra kalıcı siliniyor', () async {
      final id = await ekle('not');
      await depo.notSil(id);
      saat = saat.add(const Duration(days: 29));
      await depo.suresiDolanlariSil();
      expect(depo.silinenler, hasLength(1));
      await depo.ayarYaz(Ayar.saklamaGunu, '90');
      saat = saat.add(const Duration(days: 40));
      await depo.suresiDolanlariSil();
      expect(depo.silinenler, hasLength(1));
      saat = saat.add(const Duration(days: 22));
      await depo.suresiDolanlariSil();
      expect(depo.silinenler, isEmpty);
    });

    test('silinen link yeniden paylaşılınca geri geliyor', () async {
      final id = await ekle('https://x.com/a/status/22');
      await depo.notSil(id);
      final k = await depo.ekle(
        metin: 'yeni yazım https://twitter.com/i/status/22',
        paylasim: true,
      );
      expect((k.notId, k.zatenVar, k.geriGeldi), (id, true, true));
      expect(zatenKayitliYazisi(k), contains('silmiştin'));
      expect(depo.not(id)!.metin, 'yeni yazım');
      expect(depo.silinenler, isEmpty);
    });

    test('toplu aktarma silinmiş linki yeniden ekliyor', () async {
      await depo.notSil(await ekle('https://x.com/a/status/23'));
      final sonuc = await depo.topluEkle(const [
        SohbetLinki(
          tur: Tur.tweet,
          link: 'https://x.com/a/status/23',
          anahtar: 'tweet:23',
        ),
      ], durum: Durum.arsiv);
      expect(sonuc.eklenen, 1);
      expect(depo.silinenler, isEmpty);
      await depo.aktarmayiGeriAl();
      expect(depo.silinenler, hasLength(1));
    });

    test('silinen not konunun silinmesini engellemiyor', () async {
      final id = await ekle('not');
      await depo.notSil(id);
      await depo.konuSil(1);
      await depo.geriGetir(id);
      expect(depo.not(id)!.konuBekliyor, isTrue);
    });
  });

  group('hatırlatma', () {
    test('varsayılan 3 gün, seçilen günler ve sonradan değiştirme', () async {
      final a = await ekle('a');
      expect(plan(), ['1 Ocak Cuma']);
      await depo.notSil(a);
      final b = await ekle('b', gunler: [14, 5]);
      expect(plan(), ['3 Ocak Pazar', '12 Ocak Salı']);
      saat = saat.add(const Duration(days: 10));
      await depo.hatirlatmaAyarla(b, [1]);
      expect(plan(), ['9 Ocak Cumartesi']);
      await depo.hatirlatmaAyarla(b, const []);
      expect(plan(), isEmpty);
      await depo.ayarYaz(Ayar.hatirlatmaGunleri, '7,30');
      expect(depo.not(await ekle('c'))!.hatirlatma, [7, 30]);
      await depo.ayarYaz(Ayar.hatirlatmaGunleri, '');
      expect(depo.not(await ekle('d'))!.hatirlatma, isEmpty);
    });

    test('yazılar', () {
      expect(gunlerYazisi(const []), 'Hatırlatma yok');
      expect(gunlerYazisi(const [1]), 'Yarın');
      expect(gunlerYazisi(const [3]), '3 gün sonra');
      expect(gunlerYazisi(const [3, 7, 14]), '3 gün, 1 hafta ve 2 hafta sonra');
      expect(gunleriOku('10,3,x,0,900,3'), [3, 10]);
    });
  });

  test(
    'Önemli kaydı: siliniyor, geri geliyor, süresi dolunca gidiyor',
    () async {
      final kasa = Kasa(simdi: () => saat, saklamaGunu: () => 30);
      await kasa.ac();
      await kasa.ekle(baslik: 'A', metin: 'gizli');
      final yedek = kasa.disaVer();
      await kasa.sil(1);
      expect(kasa.kayitlar, isEmpty);
      expect(kasa.silinenler.single.metin, 'gizli');
      expect(kasa.yedekEksik(null), isFalse);
      expect((jsonDecode(kasa.disaVer()) as Map)['kayitlar'], isEmpty);
      await kasa.geriGetir(1);
      expect(kasa.kayitlar.single.baslik, 'A');
      await kasa.sil(1);
      expect(await kasa.iceAl(yedek), 1);
      expect(kasa.silinenler, isEmpty);
      await kasa.sil(kasa.kayitlar.single.id);
      kasa.kilitle();
      saat = saat.add(const Duration(days: 31));
      await kasa.ac();
      expect(kasa.silinenler, isEmpty);
      expect(sistem.kasa, isNot(contains('gizli')));
    },
  );

  group('ekran', () {
    Future<void> ac(WidgetTester t, {Size boyut = const Size(390, 844)}) async {
      t.view
        ..devicePixelRatio = 1
        ..physicalSize = boyut;
      addTearDown(t.view.reset);
      await t.pumpWidget(KenardaUygulamasi(depo, await ornekAnahtar()));
      await t.pumpAndSettle();
    }

    Future<void> bas(WidgetTester t, Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    testWidgets('kaydederken gün değişiyor, bildirim ekleniyor', (t) async {
      await ac(t);
      await bas(t, find.text('Link ya da not ekle'));
      await t.enterText(find.byType(TextField).last, 'yeni not');
      await bas(t, find.text('Günlük hayat').last);
      expect(find.textContaining('3 gün sonra', findRichText: true), findsOne);
      await bas(t, find.text('Değiştir'));
      expect(find.text('1 Ocak Cuma'), findsOneWidget);
      await bas(t, find.bySemanticsLabel('Bir gün sonra'));
      await bas(t, find.bySemanticsLabel('Bir gün sonra'));
      expect(find.text('5 gün sonra'), findsOneWidget);
      await bas(t, find.text('Bildirim ekle'));
      expect(find.text('1 hafta sonra'), findsOneWidget);
      await bas(t, find.text('Bildirim ekle'));
      expect(find.text('2 hafta sonra'), findsOneWidget);
      // 7'den geri gelince dolu olan 5 atlanır.
      await bas(t, find.bySemanticsLabel('Bir gün önce').at(1));
      await bas(t, find.bySemanticsLabel('Bir gün önce').at(1));
      expect(find.text('4 gün sonra'), findsOneWidget);
      await bas(t, find.bySemanticsLabel('Bu bildirimi kaldır').at(1));
      await bas(t, find.text('Tamam'));
      expect(
        find.textContaining('5 gün ve 2 hafta sonra', findRichText: true),
        findsOneWidget,
      );
      await bas(t, find.widgetWithText(GenisDugme, 'Kaydet'));
      expect(depo.notlar.single.hatirlatma, [5, 14]);
    });

    testWidgets('paylaşımda seçilen gün kaydediliyor, notta değişiyor', (
      t,
    ) async {
      sistem.paylasilanlar.add('https://x.com/a/status/24');
      await ac(t);
      await bas(t, find.text('Değiştir'));
      await bas(t, find.bySemanticsLabel('Bu bildirimi kaldır'));
      expect(find.text('Bildirim gelmeyecek.'), findsOneWidget);
      await bas(t, find.text('Tamam'));
      await bas(t, find.text('Günlük hayat'));
      await bas(t, find.widgetWithText(GenisDugme, 'Kaydet'));
      expect(depo.notlar.single.hatirlatma, isEmpty);

      await sistem.bildirimeDokun([depo.notlar.single.id]);
      await t.pumpAndSettle();
      await bas(t, find.text('Değiştir'));
      await bas(t, find.text('Bildirim ekle'));
      await bas(t, find.text('Tamam'));
      expect(depo.notlar.single.hatirlatma, [3]);
      expect(
        find.textContaining('1 Ocak Cuma', findRichText: true),
        findsOneWidget,
      );
    });

    testWidgets('silinenler ekranı: geri getir, kalıcı sil, 90 gün', (t) async {
      for (final m in ['bir', 'iki', 'üç']) {
        await depo.notSil(await ekle(m));
      }
      await ac(t);
      await bas(t, find.bySemanticsLabel('Ayarlar'));
      await t.scrollUntilVisible(
        find.text('Son silinenleri aç'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await bas(t, find.text('Son silinenleri aç'));
      expect(find.text('30 gün sonra kalıcı silinecek'), findsNWidgets(3));
      await bas(t, find.text('90 gün'));
      expect(find.text('90 gün sonra kalıcı silinecek'), findsNWidgets(3));
      await bas(t, find.text('bir'));
      await bas(t, find.text('Geri getir'));
      expect(depo.notlar.single.metin, 'bir');
      await bas(t, find.text('Hepsini kalıcı sil'));
      await bas(t, find.text('Kalıcı sil'));
      expect(depo.silinenler, isEmpty);
      expect(find.text('Burası boş'), findsOneWidget);
    });

    testWidgets('dar ekranda ve büyük yazıda taşmıyor', (t) async {
      await depo.notSil(await ekle('uzun ' * 30));
      for (final boyut in const [Size(320, 568), Size(780, 360)]) {
        await ac(t, boyut: boyut);
        t.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await t.pumpAndSettle();
        final gezgin = t.state<NavigatorState>(find.byType(Navigator).first);
        gezgin
            .push(
              MaterialPageRoute<void>(builder: (_) => const SilinenlerEkrani()),
            )
            .ignore();
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$boyut');
        gezgin.pop();
        await t.pumpAndSettle();
        await bas(t, find.text('Link ya da not ekle'));
        await bas(t, find.text('Değiştir'));
        await bas(t, find.text('Bildirim ekle'));
        expect(t.takeException(), isNull, reason: '$boyut');
        await t.pumpWidget(const SizedBox());
      }
    });
  });
}
