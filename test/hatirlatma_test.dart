import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kenarda/claude.dart';
import 'package:kenarda/depo/depo.dart';
import 'package:kenarda/depo/modeller.dart';
import 'package:kenarda/ekranlar/bekleyenler.dart';
import 'package:kenarda/ekranlar/not.dart';
import 'package:kenarda/hatirlatma.dart';
import 'package:kenarda/main.dart';
import 'package:kenarda/okuma/video.dart';
import 'package:kenarda/parcalar.dart';
import 'package:kenarda/yorum/yorum.dart';
import 'package:material_ui/material_ui.dart';

import 'yardimci.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SahteSistem sistem;
  late DateTime saat;
  late Depo depo;
  setUp(() async {
    sistem = SahteSistem();
    saat = DateTime(2026, 12, 20, 23, 50);
    depo = await bosDepo(simdi: () => saat);
    await depo.ayarYaz(Ayar.hatirlatmaGunleri, '3,10');
  });

  Future<int> ekle(String metin, {bool paylasim = false}) async =>
      (await depo.ekle(
        metin: metin,
        konuIdleri: paylasim ? const {} : {1},
        paylasim: paylasim,
      )).notId;

  /// "23.12 19.00: 1/3 2/10" biçiminde: gün, sonra not/kaçıncı gün.
  List<String> plan() => [
    for (final g in hatirlatmaPlani(depo)['gunler']! as List)
      () {
        final an = DateTime.fromMillisecondsSinceEpoch((g as Map)['an'] as int);
        final notlar = [
          for (final n in g['notlar'] as List)
            '${(n as Map)['id']}/${n['gun']}',
        ];
        return '${an.day}.${an.month} ${saatYazisi(an.hour * 60 + an.minute)}: '
            '${notlar.join(' ')}';
      }(),
  ];

  group('plan', () {
    test('3. ve 10. takvim günü, aynı gün tek satır', () async {
      final a = await ekle('a');
      expect(plan(), ['23.12 19.00: $a/3', '30.12 19.00: $a/10']);
      saat = DateTime(2026, 12, 27, 8);
      final b = await ekle('b');
      expect(plan(), ['30.12 19.00: $a/10 $b/3', '6.1 19.00: $b/10']);
    });

    test('durum değişince susuyor, geri alınınca baştan sayıyor', () async {
      final a = await ekle('a');
      for (final d in [Durum.denendi, Durum.arsiv]) {
        await depo.durumDegistir(a, d);
        expect(plan(), isEmpty);
      }
      saat = DateTime(2026, 12, 25);
      await depo.durumDegistir(a, Durum.bakilacak);
      expect(plan(), ['28.12 19.00: $a/3', '4.1 19.00: $a/10']);
      await depo.acildiYap(a);
      expect(plan(), hasLength(2));
      await depo.notSil(a);
      expect(plan(), isEmpty);
    });

    test('eski ve konusuz notlar yok, saat değişiyor ve kapanıyor', () async {
      await ekle('konusuz', paylasim: true);
      final a = await ekle('a');
      saat = DateTime(2026, 12, 30, 22);
      // Bugünün saati geçse de listede kalır, kararı Hatirlatma.kt verir.
      expect(plan(), ['30.12 19.00: $a/10']);
      await depo.ayarYaz(Ayar.hatirlatma, '${9 * 60 + 5}');
      expect(plan(), ['30.12 09.05: $a/10']);
      saat = DateTime(2026, 12, 31);
      expect(plan(), isEmpty);
      await ekle('b');
      await depo.ayarYaz(Ayar.hatirlatma, 'kapali');
      expect(plan(), isEmpty);
    });

    test('hassas notun başlığı yazılmıyor', () async {
      await ekle('Wifi şifresi: kedi123');
      await ekle('Wifi sifre: kedi123');
      await ekle('Banka\nTR33 0006 1005 1978 6457 8413 26');
      await ekle('Açık not');
      final yazi = jsonEncode(hatirlatmaPlani(depo));
      expect(yazi, isNot(contains('kedi123')));
      expect(yazi, isNot(contains('Banka')));
      expect(yazi, contains('Açık not'));
    });
  });

  test('dosya yalnızca değişince yazılıyor ve alarm kuruluyor', () async {
    final klasor = Directory.systemTemp.createTempSync('kenarda_hatirlat');
    addTearDown(() => klasor.deleteSync(recursive: true));
    var kuruldu = 0;
    final servis = HatirlatmaServisi(depo, klasor.path, () async => kuruldu++);
    await servis.yenile(hepKur: true);
    expect(kuruldu, 1);
    await servis.yenile();
    expect(kuruldu, 1);
    await ekle('a');
    await Future.wait([servis.yenile(), servis.yenile()]);
    expect(kuruldu, 2);
    expect(klasor.listSync().map((f) => f.uri.pathSegments.last), [
      hatirlatmaDosyasi,
    ]);
    // Uygulama yeniden açılınca dosya aynı olsa da alarm kurulur.
    await HatirlatmaServisi(
      depo,
      klasor.path,
      () async => kuruldu++,
    ).yenile(hepKur: true);
    expect(kuruldu, 3);
  });

  group('Claude metni', () {
    test('özet, kaynak, link ve kendi not giriyor', () async {
      final d = await ornekDepo();
      final m = claudeMetni(d.not(tweetNotu)!, ClaudeIstegi.skill);
      expect(m, startsWith(ClaudeIstegi.skill.istem));
      expect(m, contains('Link: https://x.com/'));
      expect(m, contains('Özet: ${ornekYorum.ozet}'));
      expect(m, contains('- npm install ornek'));
      expect(m, contains('<kaynak>'));
      expect(m, contains('Kendi notum: sonra dene'));
    });

    test(
      'videoda anlar, düz notta yalnızca not; uzun kaynak kesiliyor',
      () async {
        final v = await ekle('https://youtu.be/dQw4w9WgXcQ');
        await depo.okundu(
          v,
          VideoIcerigi(
            baslik: 'V',
            kanal: 'K',
            sure: 700,
            aciklama: 'uzun ' * 20000,
          ),
        );
        await depo.yorumYaz(
          v,
          const Yorum(
            baslik: 'B',
            ozet: 'Ö',
            fayda: '',
            eskiKonular: [],
            yeniKonular: [],
            anlar: [(65, 'an')],
          ),
        );
        final m = claudeMetni(depo.not(v)!, ClaudeIstegi.acikla);
        expect(m, contains('- 01:05 an'));
        expect(m, contains('Videonun açıklaması'));
        expect(m, contains('burada kesildi'));
        expect(m.length, lessThan(enUzunKaynak + 2000));

        final d = claudeMetni(
          depo.not(await ekle('Başlık\ngövde'))!,
          ClaudeIstegi.uygula,
        );
        expect(d, contains('Notum: Başlık\ngövde'));
        expect(d, isNot(contains('<kaynak>')));
        expect(d, isNot(contains('Link:')));
      },
    );
  });

  group('ekran', () {
    Future<void> ac(WidgetTester t) async {
      t.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(390, 844);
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

    Future<void> notEkle(WidgetTester t, String metin) async {
      await bas(t, find.text('Link ya da not ekle'));
      await t.enterText(find.byType(TextField).last, metin);
      await bas(t, find.text('Günlük hayat').last);
      await bas(t, find.widgetWithText(GenisDugme, 'Kaydet'));
    }

    testWidgets('bildirim tek notu, birden fazlaysa listeyi açıyor', (t) async {
      final a = await ekle('Birinci not');
      final b = await ekle('İkinci not');
      await ekle('Üçüncü not');
      saat = DateTime(2026, 12, 23, 19);
      sistem.hatirlatilanlar = [a];
      await ac(t);
      expect(find.byType(NotEkrani), findsOneWidget);
      expect(find.text('Birinci not'), findsWidgets);
      expect(
        find.textContaining('30 Aralık Çarşamba', findRichText: true),
        findsOneWidget,
      );

      await sistem.bildirimeDokun([a, b]);
      await t.pumpAndSettle();
      expect(find.byType(BekleyenlerEkrani), findsOneWidget);
      expect(find.text('Daha önceden kalanlar'), findsOneWidget);
      expect(find.byType(NotKarti), findsNWidgets(3));
      await bas(t, find.text('İkinci not'));
      await bas(t, find.text('Denendi'));
      expect(find.text('Denedin, artık hatırlatmam.'), findsOneWidget);
      await bas(t, find.bySemanticsLabel('Geri'));
      expect(find.byType(NotKarti), findsNWidgets(2));
    });

    testWidgets('silinmiş notun bildirimi ana ekranda bırakıyor', (t) async {
      sistem.hatirlatilanlar = [99];
      await ac(t);
      expect(find.text('Konuların'), findsOneWidget);
    });

    testWidgets('izin ilk notta bir kez soruluyor', (t) async {
      sistem.bildirimIzni = false;
      await ac(t);
      expect(sistem.izinIstendi, 0);
      await notEkle(t, 'ilk');
      expect(find.text('Unutursan hatırlatayım mı?'), findsOneWidget);
      await bas(t, find.text('Hatırlat'));
      expect(sistem.izinIstendi, 1);
      expect(find.text('Konuların'), findsOneWidget);
      sistem.bildirimIzni = false;
      await notEkle(t, 'ikinci');
      expect(find.text('Unutursan hatırlatayım mı?'), findsNothing);
      expect(depo.notlar, hasLength(2));
    });

    testWidgets('Ayarlar: izin, saat, kapatma', (t) async {
      sistem
        ..bildirimIzni = false
        ..izinVerilir = false;
      await ekle('not');
      await ac(t);
      await bas(t, find.bySemanticsLabel('Ayarlar'));
      await bas(t, find.text('Bildirim izni ver'));
      expect(sistem.ayarlarAcildi, 1);
      sistem.izinVerilir = true;
      await bas(t, find.text('Bildirim izni ver'));
      expect(sistem.ayarlarAcildi, 1);
      expect(find.text('Bildirim izni ver'), findsNothing);
      expect(find.textContaining('saat 19.00 civarında'), findsOneWidget);
      await bas(t, find.text('Saati değiştir'));
      expect(t.takeException(), isNull);
      await bas(t, find.text('Tamam'));
      expect(depo.ayar(Ayar.hatirlatma), '1140');
      await bas(t, find.text('Hatırlatmayı kapat'));
      expect(plan(), isEmpty);
      await bas(t, find.text('Hatırlatmayı aç'));
      expect(plan(), hasLength(2));
    });

    testWidgets('Claude\'a gönder istek soruyor, hassas notta yok', (t) async {
      final a = await ekle('Fikir\nbir oyun');
      await ekle('Şifre: kedi123');
      sistem.hatirlatilanlar = [a];
      await ac(t);
      await bas(t, find.text('Claude\'a gönder'));
      expect(sistem.claudeaGiden, isNull);
      await bas(t, find.text('Bana açıkla'));
      expect(sistem.claudeaGiden, contains('bir oyun'));
      expect(sistem.claudeaGiden, startsWith(ClaudeIstegi.acikla.istem));

      await sistem.bildirimeDokun([2]);
      await t.pumpAndSettle();
      expect(find.text('Önemli\'ye taşı'), findsOneWidget);
      expect(find.text('Claude\'a gönder'), findsNothing);
    });
  });
}
