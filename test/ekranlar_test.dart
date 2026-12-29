import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kenarda/depo/depo.dart';
import 'package:kenarda/depo/kasa.dart';
import 'package:kenarda/depo/modeller.dart';
import 'package:kenarda/ekranlar/arama.dart';
import 'package:kenarda/ekranlar/ayarlar.dart';
import 'package:kenarda/ekranlar/bekleyenler.dart';
import 'package:kenarda/ekranlar/konu_bekleyenler.dart';
import 'package:kenarda/ekranlar/konu_notlari.dart';
import 'package:kenarda/ekranlar/konu_sec.dart';
import 'package:kenarda/ekranlar/konular.dart';
import 'package:kenarda/ekranlar/linkli_metin.dart';
import 'package:kenarda/ekranlar/not.dart';
import 'package:kenarda/ekranlar/not_duzenle.dart';
import 'package:kenarda/ekranlar/onemli.dart';
import 'package:kenarda/main.dart';
import 'package:kenarda/okuma/link.dart';
import 'package:kenarda/okuma/okuma_servisi.dart';
import 'package:kenarda/okuma/sayfa.dart';
import 'package:kenarda/okuma/tweet.dart';
import 'package:kenarda/okuma/tweet_okuyucu.dart';
import 'package:kenarda/okuma/video.dart';
import 'package:kenarda/parcalar.dart';
import 'package:kenarda/tema.dart';
import 'package:kenarda/yorum/anahtar.dart';
import 'package:kenarda/yorum/gemini.dart';
import 'package:kenarda/yorum/yorum.dart';
import 'package:material_ui/material_ui.dart';

import 'yardimci.dart';

void main() {
  late SahteSistem sistem;
  setUp(() => sistem = SahteSistem());

  const boyutlar = [
    Size(320, 568),
    Size(384, 832),
    Size(390, 844),
    Size(780, 360),
  ];

  void ekranKur(WidgetTester t, Size boyut) {
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = boyut
      ..padding = const FakeViewPadding(top: 28, bottom: 24)
      ..viewPadding = const FakeViewPadding(top: 28, bottom: 24);
    addTearDown(t.view.reset);
  }

  Future<void> ac(
    WidgetTester t,
    Depo depo,
    Widget ekran, {
    Size boyut = const Size(390, 844),
    double yazi = 1,
    AnahtarYoneticisi? anahtar,
    Kasa? kasa,
  }) async {
    ekranKur(t, boyut);
    await t.pumpWidget(
      AnahtarKapsami(
        yonetici: anahtar ?? await ornekAnahtar(),
        child: KasaKapsami(
          kasa: kasa ?? Kasa(simdi: depo.simdi),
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
      ),
    );
    await t.pump();
  }

  Future<void> bas(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  /// Seçili konu düğmesi ve sayfadaki yazı karışmasın diye pencere içinde arar.
  Finder dugme(String yazi) =>
      find.ancestor(of: find.text(yazi), matching: find.byType(GenisDugme));

  final ekranlar = <String, Widget>{
    'Konular': const KonularEkrani(),
    'Konu notları': const KonuNotlariEkrani(1),
    'Konu notları, boş': const KonuNotlariEkrani(5),
    'Not': const NotEkrani(1),
    'Not, uzun link': const NotEkrani(2),
    'Not ekle': const NotDuzenleEkrani(),
    'Tweet notu': const NotEkrani(tweetNotu),
    'Okunamayan tweet': const NotEkrani(okunamayanNot),
    'Konu seçme': const KonuSecEkrani(
      konusuzTweet,
      bildirim: 'Bunu zaten kaydettin.',
    ),
    'Konu bekleyenler': const KonuBekleyenlerEkrani(),
    'Ayarlar': const AyarlarEkrani(),
    'Arama': const AramaEkrani(),
    'Bekleyenler': const BekleyenlerEkrani([2]),
    'Önemli': const OnemliEkrani(),
  };

  for (final MapEntry(key: ad, value: ekran) in ekranlar.entries) {
    // Taşma olursa Flutter hata fırlatır ve test düşer.
    testWidgets('$ad hiçbir boyutta taşmıyor', (t) async {
      final depo = await ornekDepo();
      for (final boyut in boyutlar) {
        for (final yazi in const [1.0, 1.3, 2.0]) {
          await ac(t, depo, ekran, boyut: boyut, yazi: yazi);
          expect(t.takeException(), isNull, reason: '$ad $boyut x$yazi');
          await t.drag(find.byType(ListView), const Offset(0, -3000));
          await t.pump();
          expect(t.takeException(), isNull, reason: '$ad $boyut x$yazi kaymış');
        }
      }
    });

    testWidgets('$ad dokunma alanları en az 48 ve etiketli', (t) async {
      final anlam = t.ensureSemantics();
      await ac(t, await ornekDepo(), ekran);
      // Tek satırlık seçilebilir yazılar düğme değil, 48 kuralına girmez.
      if (ad != 'Tweet notu') {
        await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      }
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      anlam.dispose();
    });
  }

  testWidgets('Boş uygulama ne yapılacağını söylüyor', (t) async {
    ekranKur(t, const Size(390, 844));
    await t.pumpWidget(
      KenardaUygulamasi(await bosDepo(), await ornekAnahtar()),
    );
    expect(find.text('Henüz not yok'), findsNWidgets(8));
    expect(find.textContaining('Alttaki düğmeye bas'), findsOneWidget);
    await bas(t, find.text('Oyun geliştirme'));
    expect(find.text('Bekleyen not yok'), findsOneWidget);
    await bas(t, find.text('Denendi'));
    expect(find.text('Denediğin not yok'), findsOneWidget);
    await bas(t, find.text('Arşiv'));
    expect(find.text('Arşiv boş'), findsOneWidget);
  });

  testWidgets('Ekleme düğmesi sabit, durum çubuğunun altına yazı girmiyor', (
    t,
  ) async {
    await ac(
      t,
      await ornekDepo(),
      const KonularEkrani(),
      boyut: const Size(360, 640),
    );
    final ekle = find.text('Link ya da not ekle');
    final once = t.getCenter(ekle);
    await t.drag(find.byType(ListView), const Offset(0, -3000));
    await t.pumpAndSettle();
    expect(t.getCenter(ekle), once);
    expect(t.getTopLeft(find.byType(ListView)).dy, 28);
    expect(
      t.getBottomLeft(find.text('Parmak iziyle açılır')).dy,
      lessThan(once.dy),
    );
  });

  testWidgets('Durum çubuğu yazısı konunun rengine göre okunaklı', (t) async {
    for (final (konu, parlaklik) in [
      (1, Brightness.light),
      (2, Brightness.dark),
    ]) {
      await ac(t, await ornekDepo(), KonuNotlariEkrani(konu));
      await t.pumpAndSettle();
      expect(SystemChrome.latestStyle!.statusBarIconBrightness, parlaklik);
    }
  });

  testWidgets('Ekran okuyucu Geri düğmesini başlıktan ayrı görüyor', (t) async {
    final anlam = t.ensureSemantics();
    await ac(t, await ornekDepo(), const NotEkrani(1));
    final geri = t.getSemantics(find.byType(YuvarlakDugme));
    expect(geri.label, 'Geri');
    expect(geri.rect.size, const Size(48, 48));
    anlam.dispose();
  });

  testWidgets('Konudan not ekleme: iki konu ve yeni konu', (t) async {
    final depo = await bosDepo();
    ekranKur(t, const Size(390, 844));
    await t.pumpWidget(KenardaUygulamasi(depo, await ornekAnahtar()));
    await bas(t, find.text('Site ve tasarım'));
    await bas(t, find.text('Link ya da not ekle'));

    await bas(t, find.text('Kaydet'));
    expect(find.text('Önce bir şey yaz.'), findsOneWidget);

    await t.enterText(find.byType(TextField).last, 'https://x.com/a/status/12');
    expect(find.text('Birden fazla seçebilirsin'), findsOneWidget);
    await bas(t, find.text('Oyun geliştirme'));
    expect(find.text('2 konuda da görünecek'), findsOneWidget);

    await bas(t, find.text('Kendim yazayım'));
    await t.enterText(
      find.widgetWithText(TextField, 'Konu adı'),
      'oyun GELİŞTİRME',
    );
    await bas(t, find.text('Tamam'));
    // Var olan konunun adı yazılınca o seçilir, ikinci bir konu açılmaz.
    expect(find.text('2 konuda da görünecek'), findsOneWidget);
    await bas(t, find.text('Kendim yazayım'));
    await t.enterText(find.byType(TextField).last, 'İşlemci');
    await bas(t, find.text('Tamam'));
    expect(find.text('3 konuda da görünecek'), findsOneWidget);

    await bas(t, find.text('Kaydet'));
    expect(depo.notlar.single.link, 'https://x.com/a/status/12');
    expect(depo.notlar.single.tur, Tur.tweet);
    expect(depo.notlar.single.konular.map((k) => k.ad), [
      'Oyun geliştirme',
      'Site ve tasarım',
      'İşlemci',
    ]);
    expect(find.text('https://x.com/a/status/12'), findsOneWidget);
    expect(find.text('Bugün · Tweet'), findsOneWidget);
  });

  testWidgets('Konu seçilmeden kaydedince uyarıyor ve klavye kapanıyor', (
    t,
  ) async {
    await ac(t, await bosDepo(), const NotDuzenleEkrani());
    await t.enterText(find.byType(TextField).last, 'a');
    expect(t.testTextInput.isVisible, isTrue);
    await bas(t, find.text('Kaydet'));
    expect(find.text('En az bir konu seç.'), findsOneWidget);
    expect(t.testTextInput.isVisible, isFalse);
    await bas(t, find.text('Ders ve kariyer'));
    expect(find.text('En az bir konu seç.'), findsNothing);
  });

  testWidgets('Kaydetmeden çıkarken soruyor', (t) async {
    final depo = await bosDepo();
    ekranKur(t, const Size(390, 844));
    await t.pumpWidget(KenardaUygulamasi(depo, await ornekAnahtar()));
    await bas(t, find.text('Link ya da not ekle'));
    await t.enterText(find.byType(TextField).last, 'yarım');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await bas(t, find.text('Vazgeç'));
    expect(find.text('yarım'), findsOneWidget);
    await bas(t, find.bySemanticsLabel('Kapat'));
    await bas(t, find.text('Çık'));
    expect(find.text('Konuların'), findsOneWidget);
    expect(depo.notlar, isEmpty);
  });

  testWidgets('Not: durum, düzenleme ve onaylı silme', (t) async {
    final depo = await ornekDepo();
    ekranKur(t, const Size(390, 844));
    await t.pumpWidget(KenardaUygulamasi(depo, await ornekAnahtar()));
    expect(find.text('5 gündür seni bekliyor'), findsOneWidget);
    await bas(t, find.text("Claude için kendi skill'ini yazma"));

    await bas(t, find.text('Denendi'));
    expect(depo.not(1)!.durum, Durum.denendi);

    await bas(t, find.text('Düzenle'));
    await t.enterText(find.byType(TextField).first, 'Yeni başlık');
    await bas(t, find.text('Kaydet'));
    expect(find.text('Yeni başlık'), findsOneWidget);
    expect(depo.not(1)!.durum, Durum.denendi);

    await bas(t, find.text('Sil'));
    await bas(t, find.text('Vazgeç'));
    expect(depo.not(1), isNotNull);
    await bas(t, find.text('Sil'));
    await bas(t, find.text('Notu sil'));
    expect(depo.not(1), isNull);
    expect(find.text('Konuların'), findsOneWidget);
  });

  testWidgets('Başlıksız linkin tamamı kopyalanabiliyor', (t) async {
    final depo = await ornekDepo();
    await ac(t, depo, const NotEkrani(2));
    expect(
      t
          .widgetList<SelectableText>(find.byType(SelectableText))
          .map((s) => s.data ?? s.textSpan?.toPlainText()),
      contains(depo.not(2)!.link),
    );
    await bas(t, find.text('Videoyu aç'));
    expect(sistem.acilanlar, [depo.not(2)!.link]);
  });

  testWidgets('Arama sonucu nota götürüyor', (t) async {
    final depo = await ornekDepo();
    ekranKur(t, const Size(390, 844));
    await t.pumpWidget(KenardaUygulamasi(depo, await ornekAnahtar()));
    await bas(t, find.bySemanticsLabel('Ara'));
    await t.enterText(find.byType(TextField), 'ESKI model');
    await t.pumpAndSettle();
    expect(find.textContaining('Arşiv'), findsOneWidget);
    await bas(t, find.text('Eski model karşılaştırması'));
    expect(find.text('Düzenle'), findsOneWidget);
    await bas(t, find.bySemanticsLabel('Geri'));
    await t.enterText(find.byType(TextField), 'olmayan');
    await t.pumpAndSettle();
    expect(find.text('Bir şey bulunamadı'), findsOneWidget);
  });

  testWidgets('Konunun adı ve rengi değişiyor', (t) async {
    final depo = await ornekDepo();
    await ac(t, depo, const KonuNotlariEkrani(1));
    await bas(t, find.bySemanticsLabel('Konuyu düzenle'));
    await bas(t, dugme('Adını değiştir'));
    await t.enterText(find.byType(TextField), 'Yapay zekâ');
    await bas(t, find.text('Tamam'));
    expect(depo.konu(1)!.ad, 'Yapay zekâ');
    await bas(t, find.bySemanticsLabel('Konuyu düzenle'));
    await bas(t, dugme('Rengini değiştir'));
    await bas(t, find.bySemanticsLabel('Renk 9'));
    expect(depo.konu(1)!.renk, konuRenkleri[8]);
  });

  testWidgets('Birleştirme onay sormadan yapılmıyor', (t) async {
    final depo = await ornekDepo();
    ekranKur(t, const Size(390, 844));
    await t.pumpWidget(KenardaUygulamasi(depo, await ornekAnahtar()));
    await bas(t, find.text('Claude ve yapay zekâ'));
    final sayi = depo.konununNotlari(1).length;
    final hepsi = {
      for (final k in [1, 2])
        for (final n in depo.konununNotlari(k)) n.id,
    };

    Future<void> birlestir(String cevap) async {
      await bas(t, find.bySemanticsLabel('Konuyu düzenle'));
      await bas(t, dugme('Başka konuyla birleştir'));
      await bas(t, dugme('Oyun geliştirme'));
      expect(
        find.textContaining('$sayi not "Oyun geliştirme"'),
        findsOneWidget,
      );
      await bas(t, find.text(cevap));
    }

    await birlestir('Vazgeç');
    expect(depo.konu(1), isNotNull);
    await birlestir('Birleştir');
    expect(depo.konu(1), isNull);
    expect(depo.konununNotlari(2).map((n) => n.id).toSet(), hepsi);
    expect(find.text('Konuların'), findsOneWidget);
  });

  testWidgets('Konu silerken yalnız kalan notların yeri soruluyor', (t) async {
    final depo = await ornekDepo();
    final notSayisi = depo.notlar.length;
    ekranKur(t, const Size(390, 844));
    await t.pumpWidget(KenardaUygulamasi(depo, await ornekAnahtar()));
    await bas(t, find.text('Claude ve yapay zekâ'));

    await bas(t, find.bySemanticsLabel('Konuyu düzenle'));
    await bas(t, dugme('Konuyu sil'));
    expect(find.text('Notlar nereye taşınsın?'), findsOneWidget);
    // Konu seçmeden kapatınca hiçbir şey silinmez.
    await t.tapAt(const Offset(195, 40));
    await t.pumpAndSettle();
    expect(find.text('Notlar nereye taşınsın?'), findsNothing);
    expect(depo.konu(1), isNotNull);

    await bas(t, find.bySemanticsLabel('Konuyu düzenle'));
    await bas(t, dugme('Konuyu sil'));
    await bas(t, dugme('Günlük hayat'));
    await bas(t, find.text('Konuyu sil'));
    expect(depo.konu(1), isNull);
    expect(depo.notlar, hasLength(notSayisi));
    expect(depo.konununNotlari(7), isNotEmpty);

    // Notu olmayan konu hedef sormadan, yalnızca onayla silinir.
    await bas(t, find.text('Ders ve kariyer'));
    await bas(t, find.bySemanticsLabel('Konuyu düzenle'));
    await bas(t, dugme('Konuyu sil'));
    expect(find.text('Notlar nereye taşınsın?'), findsNothing);
    await bas(t, find.text('Konuyu sil'));
    expect(depo.konu(5), isNull);
  });

  group('özet', () {
    testWidgets('3 var olan, 3 yeni konu ve Kendim yazayım öneriliyor', (
      t,
    ) async {
      final depo = await ornekDepo();
      await ac(t, depo, const KonuSecEkrani(konusuzTweet));
      expect(find.text('Önerilen konular'), findsOneWidget);
      for (final ad in [
        'Oyun geliştirme',
        'Claude ve yapay zekâ',
        'Proje fikirleri',
        '+ Çalışma düzeni',
        '+ Belgeleme',
        '+ Otomasyon',
        'Kendim yazayım',
      ]) {
        expect(find.text(ad), findsOneWidget, reason: ad);
      }
      expect(find.text('Günlük hayat'), findsNothing);
      expect(find.text('Birden fazla seçebilirsin'), findsOneWidget);

      // Var olan bir ad yazılırsa yenisi açılmaz, o seçilir.
      await bas(t, find.text('Kendim yazayım'));
      await t.enterText(find.byType(TextField), 'günlük HAYAT');
      await bas(t, find.text('Tamam'));
      expect(find.text('Günlük hayat'), findsOneWidget);

      await bas(t, find.text('+ Belgeleme'));
      expect(find.text('3 konuda da görünecek'), findsOneWidget);
      expect(depo.konular, hasLength(7));
      await bas(t, find.text('Diğer konular'));
      expect(find.text('Ders ve kariyer'), findsOneWidget);

      await bas(t, find.text('Kaydet'));
      expect(depo.konular.map((k) => k.ad).last, 'Belgeleme');
      expect(depo.konular, hasLength(8));
      expect(depo.not(konusuzTweet)!.konular.map((k) => k.ad), [
        'Oyun geliştirme',
        'Günlük hayat',
        'Belgeleme',
      ]);
    });

    testWidgets('seçim yaptıysan geç gelen öneri değiştirmiyor', (t) async {
      final depo = await bosDepo();
      final id = (await depo.ekle(
        metin: 'https://x.com/a/status/55',
        paylasim: true,
      )).notId;
      await depo.okundu(id, ornekTweet('metin'));
      await ac(t, depo, KonuSecEkrani(id));
      expect(find.text('Özet hazırlanıyor…'), findsOneWidget);
      await bas(t, find.text('Ders ve kariyer'));
      await depo.yorumYaz(id, ornekYorum);
      await t.pumpAndSettle();
      expect(find.text('Yapay zekâ başlığı'), findsOneWidget);
      expect(find.text('Ders ve kariyer'), findsOneWidget);
      await bas(t, find.text('Kaydet'));
      expect(depo.not(id)!.konular.map((k) => k.ad), ['Ders ve kariyer']);
      expect(depo.konular, hasLength(7));
    });

    testWidgets('notta özet, fayda, dikkat ve ayrıntı görünüyor', (t) async {
      await ac(t, await ornekDepo(), const NotEkrani(tweetNotu));
      for (final yazi in [
        'Yapay zekâ başlığı',
        'Özet',
        'Sana faydası',
        'Dikkat',
        'Ayrıntı',
        'npm install ornek',
      ]) {
        expect(find.text(yazi), findsOneWidget, reason: yazi);
      }
    });

    testWidgets('anahtar yoksa ne yapılacağı yazıyor, girince çalışıyor', (
      t,
    ) async {
      final depo = await bosDepo();
      final id = (await depo.ekle(
        metin: 'https://x.com/a/status/55',
        konuIdleri: {1},
      )).notId;
      await depo.okundu(id, ornekTweet('Tweetin kendisi'));
      final sahte = SahteYorumlayici([ornekYorum]);
      final anahtar = AnahtarYoneticisi(SahteAnahtarDeposu(), sahte);
      await ac(t, depo, NotEkrani(id), anahtar: anahtar);
      expect(find.text('Tweetin kendisi'), findsNWidgets(2));
      expect(find.textContaining('API anahtarını gir'), findsOneWidget);

      await bas(t, dugme("Ayarlar'ı aç"));
      sahte.anahtarHatasi = const AnahtarGecersiz();
      await t.enterText(find.byType(TextField).first, 'yanlis');
      await bas(t, find.text('Kaydet ve dene'));
      expect(find.textContaining('kabul etmedi'), findsOneWidget);
      expect(anahtar.kayitli, isFalse);
      sahte.anahtarHatasi = null;
      await bas(t, find.text('Kaydet ve dene'));
      expect(find.text('Anahtar çalışıyor ve kaydedildi.'), findsOneWidget);
      expect(find.text('yanlis'), findsNothing);
    });

    testWidgets('hassas ilgi alanı kaydedilmiyor', (t) async {
      final depo = await bosDepo();
      await ac(t, depo, const AyarlarEkrani());
      await t.enterText(find.byType(TextField).last, 'Numaram 0532 123 45 67');
      await bas(t, find.text('İlgi alanını kaydet'));
      expect(find.textContaining('telefon numarası'), findsOneWidget);
      expect(depo.ayar(Ayar.ilgiAlani), isNull);
      await t.enterText(find.byType(TextField).last, 'Oyun yapıyorum');
      await bas(t, find.text('İlgi alanını kaydet'));
      expect(depo.ayar(Ayar.ilgiAlani), 'Oyun yapıyorum');
    });

    testWidgets('eski tweetler için bir kez soruluyor', (t) async {
      final depo = await bosDepo();
      final id = (await depo.ekle(
        metin: 'https://x.com/a/status/55',
        konuIdleri: {1},
      )).notId;
      await depo.okundu(id, ornekTweet('eski'));
      await depo.yorumIsiniUnut(id);
      ekranKur(t, const Size(390, 844));
      await t.pumpWidget(KenardaUygulamasi(depo, await ornekAnahtar()));
      expect(find.text('Kayıtlı 1 link de özetlensin mi?'), findsOneWidget);
      await bas(t, find.text('Özetle'));
      expect(depo.yorumlanacaklar, hasLength(1));
      expect(find.textContaining('özetlensin mi'), findsNothing);
    });
  });

  group('paylaşım', () {
    const link = 'https://x.com/biri/status/777?s=46';

    Future<Depo> uygulamaAc(
      WidgetTester t, {
      Depo? depo,
      AnahtarYoneticisi? anahtar,
    }) async {
      final d = depo ?? await bosDepo();
      ekranKur(t, const Size(390, 844));
      await t.pumpWidget(KenardaUygulamasi(d, anahtar ?? await ornekAnahtar()));
      await t.pumpAndSettle();
      return d;
    }

    testWidgets('önce kaydediliyor, kapatılsa da Konu bekliyor kalıyor', (
      t,
    ) async {
      sistem.paylasilanlar.add(link);
      final depo = await uygulamaAc(t);
      expect(depo.notlar.single.konuBekliyor, isTrue);
      expect(find.text('Bunu nereye koyalım?'), findsOneWidget);
      expect(find.text('Tweet okunuyor…'), findsOneWidget);

      await bas(t, find.bySemanticsLabel('Kapat'));
      expect(sistem.arkayaGecti, 1);
      expect(find.text('Konu bekliyor, 1 not'), findsOneWidget);

      await bas(t, find.text('Konu bekliyor, 1 not'));
      await bas(t, find.text('Kaydet'));
      expect(find.text('En az bir konu seç.'), findsOneWidget);
      await bas(t, find.text('Oyun geliştirme'));
      await bas(t, find.text('Kaydet'));
      expect(sistem.arkayaGecti, 1);
      expect(depo.konununNotlari(2), hasLength(1));
      expect(find.textContaining('Konu bekliyor'), findsNothing);
      expect(find.text('1 not, 1 yeni'), findsOneWidget);
    });

    testWidgets('uygulama açıkken gelen paylaşım ve okunan metin görünüyor', (
      t,
    ) async {
      final depo = await uygulamaAc(t);
      final servis = OkumaServisi(
        depo,
        SahteOkuyucu([
          const GeciciHata(internetYok: true),
          ornekTweet('Okunan tweetin metni'),
        ]),
        SahteSayfaOkuyucu(),
      );
      await sistem.paylas('kendi yazım $link');
      await t.pumpAndSettle();
      expect(find.text('Kendi notun: kendi yazım'), findsOneWidget);

      await servis.hepsiniOku();
      await t.pumpAndSettle();
      expect(
        find.text('İnternet gelince kendiliğinden okunacak.'),
        findsOneWidget,
      );
      await servis.hepsiniOku();
      await t.pumpAndSettle();
      expect(find.text('Okunan tweetin metni'), findsOneWidget);

      await bas(t, find.text('Site ve tasarım'));
      await bas(t, find.text('Kaydet'));
      expect(sistem.arkayaGecti, 1);
      await bas(t, find.text('Site ve tasarım'));
      await bas(t, find.text('Okunan tweetin metni'));
      expect(find.text('Kendi notum'), findsOneWidget);
      expect(find.text('Özet'), findsNothing);
      expect(find.text('Sana faydası'), findsNothing);
      expect(depo.notlar.single.yeni, isFalse);
      await bas(t, find.text('Tweeti aç'));
      expect(sistem.acilanlar, [link]);
    });

    testWidgets('aynı link eski notu açıyor, düz not tweete dönüyor', (
      t,
    ) async {
      final depo = await uygulamaAc(t);
      // Eski sürümde düz not olarak kaydedilmiş bir link.
      await depo.ekle(metin: 'geçici', konuIdleri: {1});
      await depo.notDuzenle(
        1,
        baslik: '',
        metin: 'eski yazım $link',
        konuIdleri: {1},
      );
      await sistem.paylas('https://twitter.com/biri/status/777');
      await t.pumpAndSettle();
      expect(find.text('Bunu zaten kaydettin.'), findsOneWidget);
      expect(depo.notlar, hasLength(1));

      await bas(t, find.text('Tweeti oku'));
      expect(depo.not(1)!.tur, Tur.tweet);
      expect(find.text('eski yazım'), findsWidgets);
      expect(find.text('Tweeti oku'), findsNothing);
      expect(find.text('Tweet okunuyor…'), findsOneWidget);
    });

    testWidgets(
      'yabancı tweetin önce Türkçesi, istenince orijinali görünüyor',
      (t) async {
        final depo = await ornekDepo();
        await depo.yenidenOku(tweetNotu);
        await depo.okundu(
          tweetNotu,
          const TweetIcerigi([
            TweetParcasi(
              kullanici: 'a',
              ad: 'A',
              metin: '原文内容',
              ceviri: 'Türkçe çevirisi',
              ana: true,
            ),
          ]),
        );
        await ac(t, depo, const NotEkrani(tweetNotu));
        expect(find.text('Türkçe çevirisi'), findsOneWidget);
        expect(find.text('原文内容'), findsNothing);
        await bas(t, find.text('Orijinalini göster'));
        expect(find.text('原文内容'), findsOneWidget);
        await bas(t, find.text('Orijinalini gizle'));
        expect(find.text('原文内容'), findsNothing);
      },
    );

    testWidgets('okunamayan tweete metin eklenebiliyor', (t) async {
      final depo = await ornekDepo();
      await ac(t, depo, const NotEkrani(okunamayanNot));
      expect(find.text('Hesap gizli.'), findsOneWidget);
      await bas(t, dugme('Metni kendin ekle'));
      await t.enterText(find.byType(TextField), 'kopyaladığım metin');
      await t.pump();
      await bas(t, find.text('Ekle'));
      expect(find.text('Senin eklediğin metin'), findsOneWidget);
      expect(depo.not(okunamayanNot)!.okuma!.elleMetin, 'kopyaladığım metin');
    });

    testWidgets('web sitesi paylaşılınca okunup notta görünüyor', (t) async {
      sistem.paylasilanlar.add('https://ornek.com/yazi');
      final depo = await uygulamaAc(t);
      expect(find.text('Sayfa okunuyor…'), findsOneWidget);
      await OkumaServisi(
        depo,
        SahteOkuyucu([]),
        SahteSayfaOkuyucu([
          SayfaIcerigi(
            site: 'Örnek Site',
            baslik: 'Yazının başlığı',
            metin: 'Uzun yazı. ' * 200,
          ),
        ]),
      ).hepsiniOku();
      await t.pumpAndSettle();
      expect(find.text('Yazının başlığı'), findsOneWidget);
      await bas(t, find.text('Ders ve kariyer'));
      await bas(t, find.text('Kaydet'));
      await bas(t, find.text('Ders ve kariyer'));
      await bas(t, find.text('Yazının başlığı'));
      expect(find.text('Örnek Site'), findsOneWidget);
      expect(find.text('Devamını göster'), findsOneWidget);
      await bas(t, find.text('Siteyi aç'));
      expect(sistem.acilanlar, ['https://ornek.com/yazi']);
    });

    testWidgets('YouTube videosu: bilgi, özet ve dokununca açılan anlar', (
      t,
    ) async {
      sistem.paylasilanlar.add('https://youtu.be/dQw4w9WgXcQ?si=x');
      final depo = await uygulamaAc(t);
      expect(find.text('Videoyu nereye koyalım?'), findsOneWidget);
      expect(find.text('Video bilgisi okunuyor…'), findsOneWidget);
      await OkumaServisi(
        depo,
        SahteOkuyucu([]),
        SahteSayfaOkuyucu(),
        videoOkuyucu: SahteVideoOkuyucu([
          const VideoIcerigi(baslik: 'Videonun adı', kanal: 'Kanal', sure: 720),
        ]),
      ).hepsiniOku();
      await t.pumpAndSettle();
      expect(find.text('Videonun adı'), findsOneWidget);
      expect(find.text('Kanal · 12:00'), findsOneWidget);
      expect(find.text('Özet hazırlanıyor…'), findsOneWidget);

      await depo.yorumYaz(
        1,
        const Yorum(
          baslik: 'Özet başlığı',
          ozet: 'Özet.',
          fayda: 'Fayda.',
          eskiKonular: [5, 1, 2],
          yeniKonular: ['A', 'B', 'C'],
          anlar: [(5, 'Giriş'), (400, 'Ortası')],
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('06:40'), findsOneWidget);
      await bas(t, find.text('Kaydet'));
      await bas(t, find.text('Ders ve kariyer'));
      expect(find.text('Yeni · YouTube, 12 dk'), findsOneWidget);
      await bas(t, find.text('Özet başlığı'));
      await bas(t, find.text('Ortası'));
      expect(sistem.acilanlar, [
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=400s',
      ]);
    });

    testWidgets('notun bütün yazıları seçilebiliyor', (t) async {
      final depo = await ornekDepo();
      await ac(t, depo, const NotEkrani(tweetNotu));
      final secilebilir = [
        for (final s in t.widgetList<SelectableText>(
          find.byType(SelectableText, skipOffstage: false),
        ))
          s.data ?? s.textSpan!.toPlainText(),
      ];
      expect(
        secilebilir,
        containsAll([
          ornekYorum.baslik,
          ornekYorum.ozet,
          ornekYorum.fayda,
          ornekYorum.dikkat,
          ...ornekYorum.ayrinti,
        ]),
      );
    });

    testWidgets('tweetin içindeki linke dokununca açılıyor', (t) async {
      final depo = await bosDepo();
      final id = (await depo.ekle(
        metin: 'https://x.com/a/status/77',
        konuIdleri: {1},
      )).notId;
      final uzun = '${'kelime ' * 70}https://uzun.example.com/yol/devam/eden';
      await depo.okundu(
        id,
        TweetIcerigi([
          TweetParcasi(
            kullanici: 'a',
            ad: 'A',
            metin: 'Site burada: https://ornek.com/sayfa. Bak!',
            makaleBasligi: 'Makale',
            makale: '$uzun ${'son ' * 60}',
            ana: true,
          ),
        ]),
      );
      await ac(t, depo, NotEkrani(id));
      final yazi = find.byWidgetPredicate(
        (w) => w is LinkliMetin && w.metin.contains('Site burada'),
      );
      await t.ensureVisible(yazi);
      await t.pumpAndSettle();
      final kutu = t
          .state<EditableTextState>(
            find.descendant(of: yazi, matching: find.byType(EditableText)),
          )
          .renderEditable;
      final yer = kutu.getLocalRectForCaret(const TextPosition(offset: 20));
      await t.tapAt(kutu.localToGlobal(yer.center));
      await t.pumpAndSettle();
      expect(sistem.acilanlar, ['https://ornek.com/sayfa']);
      // Kısaltılan makalede yarım link görünmez.
      expect(find.textContaining('uzun.example'), findsNothing);
    });

    testWidgets('ayrıntılı özet isteniyor, bekliyor, yeniden deneniyor', (
      t,
    ) async {
      final depo = await ornekDepo();
      await ac(t, depo, const NotEkrani(tweetNotu));
      await bas(t, dugme('Ayrıntılı özetle'));
      expect(depo.yorumlanacaklar.single.yorumIsi!.ayrintili, isTrue);
      expect(find.text(ornekYorum.ozet), findsOneWidget);
      expect(
        find.textContaining('Ayrıntılı özet hazırlanıyor'),
        findsOneWidget,
      );
      expect(find.text('Ayrıntılı özetle'), findsNothing);
      await depo.yorumYapilamadi(tweetNotu, 'Model çok yoğun.');
      await t.pumpAndSettle();
      expect(find.text('Model çok yoğun.'), findsOneWidget);
      await bas(t, dugme('Ayrıntılı özeti yeniden dene'));
      await depo.yorumYaz(
        tweetNotu,
        const Yorum(
          baslik: 'B',
          ozet: 'Uzun özet',
          fayda: '',
          model: ayrintiliModel,
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Uzun özet'), findsOneWidget);
      expect(find.textContaining('yrıntılı özet'), findsNothing);
    });

    testWidgets('uzun video sorulmadan özetlenmiyor', (t) async {
      final depo = await bosDepo();
      final id = (await depo.ekle(
        metin: 'https://youtu.be/dQw4w9WgXcQ',
        konuIdleri: {1},
      )).notId;
      await depo.okundu(
        id,
        const VideoIcerigi(baslik: 'Uzun', kanal: 'K', sure: 7000),
      );
      await ac(t, depo, NotEkrani(id));
      expect(find.textContaining('1 sa 57 dk'), findsWidgets);
      expect(depo.yorumlanacaklar, isEmpty);
      await bas(t, dugme('Özetle'));
      expect(depo.yorumlanacaklar, hasLength(1));
      expect(find.text('Özet hazırlanıyor…'), findsOneWidget);
    });
  });
}
