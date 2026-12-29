import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kenarda/depo/aktarma.dart';
import 'package:kenarda/depo/depo.dart';
import 'package:kenarda/depo/modeller.dart';
import 'package:kenarda/ekranlar/ekler.dart';
import 'package:kenarda/ekranlar/not.dart';
import 'package:kenarda/ekranlar/not_duzenle.dart';
import 'package:kenarda/main.dart';
import 'package:kenarda/parcalar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'yardimci.dart';

const _resim = {
  'dosya': '00000000000000000000000000000001.png',
  'ad': 'ekran.png',
  'tur': 'image/png',
  'boyut': 300000,
};
const _belge = {
  'dosya': '00000000000000000000000000000002.pdf',
  'ad': 'Ders programı.pdf',
  'tur': 'application/pdf',
  'boyut': 1500000,
};
final resim = Ek.haritadan(_resim);
final belge = Ek.haritadan(_belge);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SahteSistem sistem;
  late Depo depo;
  setUp(() async {
    sistem = SahteSistem();
    depo = await bosDepo();
  });

  group('depo', () {
    test('ek nota bağlanıyor, adıyla bulunuyor, kaldırılıyor', () async {
      final id = (await depo.ekle(
        baslik: 'Not',
        metin: '',
        konuIdleri: {1},
        ekler: [resim, belge],
      )).notId;
      expect(depo.not(id)!.ekler.map((e) => e.ad), [
        'ekran.png',
        'Ders programı.pdf',
      ]);
      expect(depo.not(id)!.altBilgi(ornekSaat), contains('2 ek'));
      expect(depo.ara('ders programı').single.id, id);
      await depo.ekSil(depo.not(id)!.ekler.first.id);
      expect(depo.ekDosyalari, [belge.dosya]);
    });

    test('silinen notun ekleri geri gelebilsin diye duruyor', () async {
      final id = (await depo.ekle(
        baslik: 'Not',
        metin: '',
        konuIdleri: {1},
        ekler: [resim],
      )).notId;
      await depo.notSil(id);
      expect(depo.ekDosyalari, [resim.dosya]);
      await depo.geriGetir(id);
      expect(depo.not(id)!.ekler, hasLength(1));
      await depo.kaliciSil([id]);
      expect(depo.ekDosyalari, isEmpty);
    });

    test('kayıtlı linke gelen görüntü o nota ekleniyor', () async {
      const link = 'https://x.com/a/status/20';
      final ilk = await depo.ekle(metin: link, konuIdleri: {1});
      final iki = await depo.ekle(metin: link, paylasim: true, ekler: [resim]);
      expect(iki.notId, ilk.notId);
      expect(depo.not(ilk.notId)!.ekler.single.ad, 'ekran.png');
    });

    test('geri yüklemede ek bilgisi doğru nota geliyor', () async {
      final klasor = Directory.systemTemp.createTempSync('kenarda-ek');
      addTearDown(() => klasor.deleteSync(recursive: true));
      await depo.ekle(baslik: 'Eksiz', metin: '', konuIdleri: {1});
      await depo.ekle(
        baslik: 'Ekli',
        metin: '',
        konuIdleri: {1},
        ekler: [resim],
      );
      final dosya = await yedekHazirla(
        depo,
        klasor.path,
        fabrika: databaseFactoryFfi,
      );
      expect(await zipMi(dosya.path), isFalse);
      final yeni = await bosDepo();
      await yeni.ekle(baslik: 'Buradaki', metin: '', konuIdleri: {1});
      await yedegiAc(databaseFactoryFfi, dosya.path, yeni.iceAktar);
      expect(
        {for (final n in yeni.notlar) n.baslik: n.ekler.length},
        {'Buradaki': 0, 'Eksiz': 0, 'Ekli': 1},
      );
    });
  });

  test('başlık yazılmazsa görüntüde gün, dosyada ad kullanılıyor', () {
    final an = DateTime(2026, 12, 29);
    expect(ekBasligi([resim], an), 'Görüntü, 29 Aralık');
    expect(ekBasligi([resim, resim], an), '2 görüntü, 29 Aralık');
    expect(ekBasligi([belge], an), 'Ders programı.pdf');
    expect(ekBoyutu(belge.boyut), '1,4 MB');
  });

  Future<void> uygulama(WidgetTester t) async {
    t.view
      ..physicalSize = const Size(1080, 2400)
      ..devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    await t.pumpWidget(KenardaUygulamasi(depo, await ornekAnahtar()));
    await t.pumpAndSettle();
  }

  testWidgets('paylaşılan görüntü başlığıyla kaydediliyor', (t) async {
    sistem.paylasilanEkler.add({
      'metin': '',
      'ekler': [_resim],
      'atlanan': 0,
    });
    await uygulama(t);
    final alan = find.widgetWithText(TextField, 'Görüntü, 28 Aralık');
    final baslik = depo.notlar.single.baslik;
    expect(baslik, startsWith('Görüntü, '));
    await t.enterText(
      alan.evaluate().isEmpty ? find.byType(TextField).first : alan,
      'Uçak bileti',
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.text(depo.konular.first.ad).first);
    await t.tap(find.text(depo.konular.first.ad).first);
    await t.pumpAndSettle();
    await t.tap(find.text('Kaydet'));
    await t.pumpAndSettle();
    final not = depo.notlar.single;
    expect(not.baslik, 'Uçak bileti');
    expect(not.konuBekliyor, isFalse);
    expect(not.ekler, hasLength(1));
    // Yapay zekâya giden sıraya hiç girmiyor.
    expect(depo.yorumlanacaklar, isEmpty);
    expect(depo.okunacaklar, isEmpty);
  });

  testWidgets('hiçbir dosya alınamadıysa söyleniyor', (t) async {
    sistem.paylasilanEkler.add({'metin': '', 'ekler': [], 'atlanan': 1});
    await uygulama(t);
    expect(depo.notlar, isEmpty);
    expect(find.textContaining('en fazla 20 MB'), findsOneWidget);
  });

  testWidgets('not ekranında ekleniyor, açılıyor, kaldırılıyor', (t) async {
    final id = (await depo.ekle(
      baslik: 'Not',
      metin: '',
      konuIdleri: {1},
    )).notId;
    await uygulama(t);
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => NotEkrani(id)))
        .ignore();
    await t.pumpAndSettle();
    sistem.secilenEkler = {
      'ekler': [_belge],
      'atlanan': 1,
    };
    await t.ensureVisible(find.text('Görüntü veya dosya ekle'));
    await t.tap(find.text('Görüntü veya dosya ekle'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dosya'));
    await t.pumpAndSettle();
    expect(sistem.ekTuru, isFalse);
    expect(depo.not(id)!.ekler.single.ad, 'Ders programı.pdf');
    expect(find.textContaining('1 dosya alınamadı'), findsOneWidget);

    await t.ensureVisible(find.text('Ders programı.pdf'));
    await t.tap(find.text('Ders programı.pdf'));
    await t.pumpAndSettle();
    await t.tap(find.text('Aç'));
    await t.pumpAndSettle();
    expect(sistem.acilanEkler, [belge.dosya]);

    await t.tap(find.text('Ders programı.pdf'));
    await t.pumpAndSettle();
    await t.tap(find.text('Nottan kaldır'));
    await t.pumpAndSettle();
    await t.tap(find.text('Kaldır'));
    await t.pumpAndSettle();
    expect(depo.not(id)!.ekler, isEmpty);
  });

  testWidgets('yeni not yalnızca ekle de kaydediliyor', (t) async {
    await uygulama(t);
    t
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(
          MaterialPageRoute<void>(
            builder: (_) => const NotDuzenleEkrani(konuId: 1),
          ),
        )
        .ignore();
    await t.pumpAndSettle();
    sistem.secilenEkler = {
      'ekler': [_belge],
      'atlanan': 0,
    };
    await t.ensureVisible(find.text('Görüntü veya dosya ekle'));
    await t.tap(find.text('Görüntü veya dosya ekle'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dosya'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(GenisDugme, 'Kaydet'));
    await t.pumpAndSettle();
    expect(depo.notlar.single.baslik, 'Ders programı.pdf');
    expect(depo.notlar.single.ekler, hasLength(1));
  });
}
