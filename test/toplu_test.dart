import 'package:flutter_test/flutter_test.dart';
import 'package:kenarda/depo/depo.dart';
import 'package:kenarda/depo/modeller.dart';
import 'package:kenarda/ekranlar/toplu_aktar.dart';
import 'package:kenarda/main.dart';
import 'package:kenarda/okuma/link.dart';
import 'package:kenarda/okuma/okuma_servisi.dart';
import 'package:kenarda/okuma/sohbet.dart';
import 'package:kenarda/okuma/tweet.dart';
import 'package:kenarda/okuma/tweet_okuyucu.dart';
import 'package:kenarda/parcalar.dart';
import 'package:kenarda/tema.dart';
import 'package:kenarda/yorum/yorum_servisi.dart';
import 'package:material_ui/material_ui.dart';

import 'yardimci.dart';

/// Uydurma sohbet.
const sohbet =
    '05.03.2026 09:12 - Mesajlar uçtan uca şifrelidir.\r\n'
    '05.03.2026 09:13 - Ali: buna bak https://x.com/a/status/11?s=46 çok iyi\r\n'
    '06.03.2026 10:00 - Veli: gizli bir şey yazdım\r\n'
    'ikinci satır https://youtu.be/dQw4w9WgXcQ?si=q, bitti.\r\n'
    '07.03.2026 11:00 - Ali: https://twitter.com/i/status/11\r\n'
    '08.03.2026 12:30 - Ali: https://ornek.com/yazi https://chat.whatsapp.com/Abc\r\n'
    '09.03.2026 08:00 - Veli: http://192.168.1.1/ayar\r\n';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('sohbet', () {
    test('linkler bir kez, ilk tarihiyle; yazı ve davet alınmıyor', () {
      final l = sohbettekiLinkler(sohbet);
      expect(l.map((x) => (x.tur, x.link, x.tarih)), [
        (
          Tur.tweet,
          'https://x.com/a/status/11?s=46',
          DateTime(2026, 3, 5, 9, 13),
        ),
        (
          Tur.youtube,
          'https://youtu.be/dQw4w9WgXcQ?si=q',
          DateTime(2026, 3, 6, 10),
        ),
        (Tur.web, 'https://ornek.com/yazi', DateTime(2026, 3, 8, 12, 30)),
      ]);
      expect(sohbettekiLinkler('merhaba\n\n'), isEmpty);
    });

    test('tarih biçimleri', () {
      DateTime? tarih(String satirlar) =>
          sohbettekiLinkler(satirlar).last.tarih;
      const l = 'https://x.com/a/status/12';
      for (final (satir, beklenen) in [
        ('[28.12.2025, 16:27:01] Ali: $l', DateTime(2025, 12, 28, 16, 27)),
        ('\u200e[5.1.2026 08:05:09] Ali: $l', DateTime(2026, 1, 5, 8, 5)),
        ('28/12/25, 16:27 - Ali: $l', DateTime(2025, 12, 28, 16, 27)),
        ('12/28/25, 4:27 PM - Ali: $l', DateTime(2025, 12, 28, 16, 27)),
        ('12/28/25, 12:05 AM - Ali: $l', DateTime(2025, 12, 28, 0, 5)),
        ('2025-12-28 16:27 - Ali: $l', DateTime(2025, 12, 28, 16, 27)),
        // Dosyanın başka satırı ay/gün sırasını belli ediyor.
        (
          '1/30/26, 09:00 - Ali: selam\n2/3/26, 09:00 - Ali: $l',
          DateTime(2026, 2, 3, 9),
        ),
        ('tarihsiz $l', null),
        ('31.02.2026 09:00 - Ali: $l', null),
      ]) {
        expect(tarih(satir), beklenen, reason: satir);
      }
    });
  });

  group('depo', () {
    late Depo depo;
    late DateTime saat;
    setUp(() async {
      saat = ornekSaat;
      depo = await bosDepo(simdi: () => saat);
    });

    test('ekleniyor, kayıtlı olan atlanıyor, geri alınıyor', () async {
      final eski = (await depo.ekle(
        metin: 'notum https://x.com/z/status/11',
        konuIdleri: {1},
      )).notId;
      final linkler = sohbettekiLinkler(sohbet);
      final sonuc = await depo.topluEkle(linkler, durum: Durum.arsiv);
      expect(sonuc, (eklenen: 2, zatenVar: 1));
      expect(depo.not(eski)!.konular.single.id, 1);
      final gelen = depo.sonAktarma;
      expect(gelen, hasLength(2));
      for (final n in gelen) {
        expect(n.konular.single.ad, topluKonuAdi);
        expect(n.durum, Durum.arsiv);
        expect(n.metin, isEmpty);
        expect(n.olusturma.year, 2026);
        expect(n.olusturma.month, 3);
      }
      expect(depo.gecikenler, isEmpty);
      expect(await depo.topluEkle(linkler, durum: Durum.arsiv), (
        eklenen: 0,
        zatenVar: 3,
      ));

      await depo.aktarmayiGeriAl();
      expect(depo.notlar.single.id, eski);
      expect(depo.konular.map((k) => k.ad), isNot(contains(topluKonuAdi)));
      expect(depo.sonAktarma, isEmpty);
    });

    test('toplu konu önerilmiyor, seçim düzeltme sayılmıyor', () async {
      await depo.topluEkle(sohbettekiLinkler(sohbet), durum: Durum.arsiv);
      expect(depo.konular.map((k) => k.ad), contains(topluKonuAdi));
      expect(
        depo.onerilebilirKonular.map((k) => k.ad),
        isNot(contains(topluKonuAdi)),
      );
      final [a, b, _] = depo.sonAktarma;
      await depo.yorumYaz(a.id, ornekYorum);
      expect(depo.not(a.id)!.konular.map((k) => k.id), contains(2));
      expect(depo.not(a.id)!.konular, hasLength(2));
      expect(depo.konuDuzeltmeleri(), isEmpty);
      // Kullanıcı konuyu kendisi seçtiyse dokunulmaz.
      await depo.konuSec(b.id, {5});
      await depo.yorumYaz(b.id, ornekYorum);
      expect(depo.not(b.id)!.konular.single.id, 5);
      expect(depo.konuDuzeltmeleri(), isEmpty);
    });

    test('yeni paylaşılan link toplu aktarmanın önüne geçiyor', () async {
      await depo.topluEkle([
        for (var i = 0; i < 4; i++)
          SohbetLinki(
            tur: Tur.tweet,
            link: 'https://x.com/a/status/20$i',
            anahtar: 'tweet:20$i',
          ),
      ], durum: Durum.arsiv);
      final okuyucu = _ArayaGiren(() async {
        await depo.ekle(metin: 'https://x.com/a/status/999', konuIdleri: {1});
      });
      final servis = OkumaServisi(
        depo,
        okuyucu,
        SahteSayfaOkuyucu(),
        topluArasi: Duration.zero,
      );
      expect(await servis.hepsiniOku(), isTrue);
      expect(okuyucu.istenen, hasLength(5));
      expect(okuyucu.istenen[1], '999');
      expect(depo.yorumlanacaklar.first.anahtar, 'tweet:999');
    });

    test('günde 300 toplu özet, yeni link sınıra takılmıyor', () async {
      await depo.topluEkle([
        for (var i = 0; i < 3; i++)
          SohbetLinki(
            tur: Tur.tweet,
            link: 'https://x.com/a/status/30$i',
            anahtar: 'tweet:30$i',
          ),
      ], durum: Durum.arsiv);
      for (final n in depo.sonAktarma) {
        await depo.okundu(n.id, ornekTweet('x'));
      }
      YorumServisi servis(SahteYorumlayici y) =>
          YorumServisi(depo, y, SahteAnahtarDeposu('a'), ara: Duration.zero);
      final ilk = SahteYorumlayici([ornekYorum]);
      await depo.ayarYaz(Ayar.topluSayaci, '2026-12-27 299');
      expect(await servis(ilk).hepsiniYorumla(), isFalse);
      expect(ilk.icerikler, hasLength(1));
      expect(depo.ayar(Ayar.topluSayaci), '2026-12-27 300');

      final yeni = (await depo.ekle(
        metin: 'https://x.com/a/status/998',
        konuIdleri: {1},
      )).notId;
      await depo.okundu(yeni, ornekTweet('yeni'));
      await servis(SahteYorumlayici([ornekYorum])).hepsiniYorumla();
      expect(depo.not(yeni)!.yorum, isNotNull);
      saat = saat.add(const Duration(days: 1));
      expect(
        await servis(SahteYorumlayici([ornekYorum, ornekYorum]))
            .hepsiniYorumla(),
        isTrue,
      );
    });
  });

  group('ekran', () {
    late SahteSistem sistem;
    setUp(() => sistem = SahteSistem());

    Future<void> bas(WidgetTester t, Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    testWidgets('dosyadan seçip aktarma ve geri alma', (t) async {
      t.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      final depo = await bosDepo();
      await t.pumpWidget(
        DepoKapsami(
          depo: depo,
          child: MaterialApp(
            theme: kenardaTemasi,
            home: Scaffold(
              body: SingleChildScrollView(
                child: WhatsappBolumu(
                  tara: (yol) async =>
                      yol == 'bos' ? const [] : sohbettekiLinkler(sohbet),
                ),
              ),
            ),
          ),
        ),
      );
      await bas(t, find.text('Sohbet dosyası seç'));
      expect(find.byType(TopluAktarEkrani), findsNothing);
      sistem.secilenDosya = 'bos';
      await bas(t, find.text('Sohbet dosyası seç'));
      expect(find.textContaining('link bulunamadı'), findsOneWidget);

      sistem.secilenDosya = 'sohbet';
      await bas(t, find.text('Sohbet dosyası seç'));
      expect(find.text('3 link bulundu'), findsOneWidget);
      expect(find.text('2 linki aktar'), findsOneWidget);
      await bas(t, find.text('YouTube videoları: 1'));
      expect(find.text('1 linki aktar'), findsOneWidget);
      await bas(t, find.text('Tweetler: 1'));
      await bas(t, find.text('Alınacak link yok'));
      expect(depo.notlar, isEmpty);
      await bas(t, find.text('Diğer siteler: 1'));
      await bas(t, find.text('Tweetler: 1'));
      await bas(t, find.text('2 linki aktar'));
      expect(depo.notlar.map((n) => n.tur).toSet(), {Tur.tweet, Tur.web});
      expect(find.textContaining('2 link eklendi'), findsOneWidget);
      expect(find.textContaining('2 link okunacak'), findsOneWidget);

      await bas(t, find.text('Son aktarmayı geri al'));
      await bas(t, find.text('2 notu sil'));
      expect(depo.notlar, isEmpty);
      expect(find.text('2 not silindi.'), findsOneWidget);
    });

    testWidgets('seçim ekranı hiçbir boyutta taşmıyor', (t) async {
      addTearDown(t.view.reset);
      final depo = await bosDepo();
      for (final boyut in const [Size(320, 568), Size(780, 360)]) {
        for (final yazi in const [1.0, 2.0]) {
          t.view
            ..devicePixelRatio = 1
            ..physicalSize = boyut;
          await t.pumpWidget(
            DepoKapsami(
              depo: depo,
              child: MaterialApp(
                key: UniqueKey(),
                theme: kenardaTemasi,
                home: MediaQuery.withClampedTextScaling(
                  minScaleFactor: yazi,
                  maxScaleFactor: yazi,
                  child: TopluAktarEkrani(sohbettekiLinkler(sohbet)),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          expect(t.takeException(), isNull, reason: '$boyut x$yazi');
        }
      }
    });

    testWidgets('Ayarlar\'da bölüm var', (t) async {
      await t.pumpWidget(
        KenardaUygulamasi(await bosDepo(), await ornekAnahtar()),
      );
      await t.pumpAndSettle();
      await bas(t, find.bySemanticsLabel('Ayarlar'));
      await t.scrollUntilVisible(
        find.text('Sohbet dosyası seç'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.widgetWithText(GenisDugme, 'Sohbet dosyası seç'), findsOne);
    });
  });
}

/// İlk tweeti okurken kullanıcı yeni bir link paylaşır.
class _ArayaGiren implements TweetOkuyucu {
  _ArayaGiren(this.paylas);

  final Future<void> Function() paylas;
  final istenen = <String>[];

  @override
  Future<TweetIcerigi> oku(String id) async {
    istenen.add(id);
    if (istenen.length == 1) await paylas();
    return ornekTweet('metin $id');
  }
}
