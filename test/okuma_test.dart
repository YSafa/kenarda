import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kenarda/depo/depo.dart';
import 'package:kenarda/depo/modeller.dart';
import 'package:kenarda/okuma/link.dart';
import 'package:kenarda/okuma/okuma_servisi.dart';
import 'package:kenarda/okuma/tweet.dart';
import 'package:kenarda/okuma/tweet_okuyucu.dart';

import 'yardimci.dart';

void main() {
  test('yazıdaki linklerin yeri, sondaki noktalama hariç', () {
    const m = 'Bak: https://a.com/x?y=1. (https://b.org/yol) http:// ve son.';
    expect(linkYerleri(m).map((y) => m.substring(y.$1, y.$2)), [
      'https://a.com/x?y=1',
      'https://b.org/yol',
    ]);
    expect(linkYerleri('link yok'), isEmpty);
  });

  group('link tanıma', () {
    for (final (yazi, tur, anahtar, kalan) in const [
      ('https://x.com/a/status/20', Tur.tweet, 'tweet:20', ''),
      ('https://twitter.com/i/status/20?s=46', Tur.tweet, 'tweet:20', ''),
      ('HTTPS://mobile.x.com/a/status/20/photo/1', Tur.tweet, 'tweet:20', ''),
      ('Bak: https://x.com/a/status/20.', Tur.tweet, 'tweet:20', 'Bak: .'),
      ('üst\nhttps://x.com/a/status/20', Tur.tweet, 'tweet:20', 'üst'),
      (
        'https://youtube.com/shorts/aB3dE5fG7hI?si=x',
        Tur.youtube,
        'youtube:aB3dE5fG7hI',
        '',
      ),
      (
        'https://m.youtube.com/watch?app=m&v=aB3dE5fG7hI',
        Tur.youtube,
        'youtube:aB3dE5fG7hI',
        '',
      ),
      (
        'https://x.com/birisi',
        Tur.not,
        'link:x.com/birisi',
        'https://x.com/birisi',
      ),
      ('https://ornek.com/a', Tur.web, 'link:ornek.com/a', ''),
      (
        'http://192.168.1.1/ayar',
        Tur.not,
        'link:192.168.1.1/ayar',
        'http://192.168.1.1/ayar',
      ),
      (
        'http://localhost:8080',
        Tur.not,
        'link:localhost:8080',
        'http://localhost:8080',
      ),
      ('link yok', Tur.not, null, 'link yok'),
    ]) {
      test(yazi.replaceAll('\n', ' '), () {
        final a = ayir(yazi);
        expect((a.tur, a.anahtar, a.metin), (tur, anahtar, kalan));
      });
    }
  });

  group('FxTwitter', () {
    Map<String, Object?> tweet(
      String id,
      String metin, {
      Map<String, Object?> ek = const {},
    }) => {
      'type': 'status',
      'id': id,
      'text': metin,
      'author': {'screen_name': 'yazar', 'name': 'Yazar Adı'},
      'media': <String, Object?>{},
      ...ek,
    };

    Future<TweetIcerigi> oku(Map<String, JsonYanit> yanitlar) =>
        FxTwitterOkuyucu(getir: (u) async => yanitlar[u.path]!).oku('5');

    Map<String, Object?> ceviri(String metin, {String kaynak = 'zh'}) => {
      'translation': {
        'text': metin,
        'source_lang': kaynak,
        'target_lang': 'tr',
      },
    };
    JsonYanit tamam(
      Map<String, Object?> ana, [
      List<Object?> zincir = const [],
    ]) => (kod: 200, govde: {'code': 200, 'status': ana, 'thread': zincir});

    test('ana tweet, alıntı ve zincir Türkçesiyle okunuyor', () async {
      final istekler = <Uri>[];
      final ana = tweet(
        '5',
        '原文',
        ek: {
          'lang': 'zh',
          ...ceviri('asıl'),
          'quote': tweet('9', '引用', ek: {'lang': 'zh', ...ceviri('alıntı')}),
        },
      );
      // Zincirdeki tweetin çevirisi yalnızca tek başına istenince geliyor.
      final eksik = tweet('6', '后续', ek: {'lang': 'zh'});
      final hicYok = tweet('7', 'npm install', ek: {'lang': 'en'});
      final link = tweet('8', 'https://ornek.com', ek: {'lang': 'zxx'});
      final turkce = tweet('10', 'Türkçe', ek: {'lang': 'tr'});
      final t = await FxTwitterOkuyucu(
        getir: (u) async {
          istekler.add(u);
          return switch (u.path) {
            '/2/thread/5' => tamam(ana, [ana, eksik, hicYok, link, turkce]),
            '/2/status/6' => tamam({...eksik, ...ceviri('devamı')}),
            '/2/status/7' => (kod: 500, govde: null),
            _ => throw StateError('$u'),
          };
        },
      ).oku('5');
      expect(istekler.map((u) => u.path), [
        '/2/thread/5',
        '/2/status/6',
        '/2/status/7',
      ]);
      expect(istekler.every((u) => u.queryParameters['lang'] == 'tr'), isTrue);
      expect(t.ceviriyeBakildi, isTrue);
      for (final i in [t, TweetIcerigi.jsondan(t.toJson())]) {
        expect(i.parcalar.map((p) => p.gorunenMetin), [
          'asıl',
          'devamı',
          'npm install',
          'https://ornek.com',
          'Türkçe',
        ]);
        expect(i.ana.metin, '原文');
        expect(i.ana.alinti!.ceviri, 'alıntı');
        expect(i.ana.alinti!.metin, '引用');
      }
    });

    test('çeviri servisi aksarsa tweet orijinaliyle okunuyor', () async {
      final t = await FxTwitterOkuyucu(
        getir: (u) async => u.queryParameters.containsKey('lang')
            ? (kod: 502, govde: null)
            : tamam(tweet('5', 'original', ek: {'lang': 'en'})),
      ).oku('5');
      expect(t.ana.gorunenMetin, 'original');
      expect(t.ceviriyeBakildi, isFalse);
    });

    test('metin, zincir, alıntı, makale ve görsel adresleri', () async {
      final makaleli = tweet(
        '9',
        '',
        ek: {
          'author': {'screen_name': 'baska', 'name': 'Başka'},
          'article': {'title': 'Makale', 'preview_text': 'önizleme'},
        },
      );
      final ana = tweet(
        '5',
        'asıl',
        ek: {
          'media': {
            'photos': [
              {'url': 'https://pbs.twimg.com/1.jpg'},
              {'url': 'https://pbs.twimg.com/2.jpg'},
            ],
            'videos': [<String, Object?>{}],
          },
          'quote': makaleli,
        },
      );
      final t = await oku({
        '/2/thread/5': (
          kod: 200,
          govde: {
            'code': 200,
            'status': ana,
            'thread': [ana, tweet('6', 'devamı')],
          },
        ),
        '/2/status/9': (
          kod: 200,
          govde: {
            'code': 200,
            'status': {
              ...makaleli,
              'article': {
                'title': 'Makale',
                'content': {
                  'blocks': [
                    {'text': 'bir'},
                    {'text': ''},
                    {'text': 'iki'},
                  ],
                },
              },
            },
          },
        ),
      });
      final tekrar = TweetIcerigi.jsondan(t.toJson());
      for (final i in [t, tekrar]) {
        expect(i.parcalar.map((p) => p.metin), ['asıl', 'devamı']);
        expect(i.ana.metin, 'asıl');
        expect(i.ana.kullanici, 'yazar');
        expect(i.ana.gorseller, hasLength(2));
        expect(i.ana.videoSayisi, 1);
        expect(i.ana.alinti!.kullanici, 'baska');
        expect(i.ana.alinti!.makale, 'bir\n\niki');
      }
    });

    for (final (ad, yanit, kalici) in <(String, JsonYanit, bool)>[
      ('404', (kod: 404, govde: {'code': 404, 'status': null}), true),
      ('gizli hesap', (kod: 200, govde: {'code': 401}), true),
      (
        'silinmiş',
        (
          kod: 200,
          govde: {
            'code': 200,
            'status': {'type': 'tombstone', 'reason': 'deleted'},
          },
        ),
        true,
      ),
      (
        'biçim değişmiş',
        (
          kod: 200,
          govde: {
            'code': 200,
            'status': {'type': 'status', 'author': 3},
          },
        ),
        true,
      ),
      ('sunucu hatası', (kod: 502, govde: null), false),
      ('gövdede 500', (kod: 200, govde: {'code': 500}), false),
      ('çok istek', (kod: 429, govde: {'code': 429}), false),
      ('JSON değil', (kod: 200, govde: null), false),
    ]) {
      test('$ad ${kalici ? 'kalıcı' : 'geçici'} sayılıyor', () {
        expect(
          oku({'/2/thread/5': yanit}),
          throwsA(kalici ? isA<KaliciHata>() : isA<GeciciHata>()),
        );
      });
    }

    test('bağlantı hataları geçici', () {
      expect(
        FxTwitterOkuyucu(getir: (_) => throw const SocketException('x'))
            .oku('5'),
        throwsA(
          isA<GeciciHata>().having((h) => h.internetYok, 'internetYok', isTrue),
        ),
      );
      expect(
        FxTwitterOkuyucu(getir: (_) => throw TimeoutException('x')).oku('5'),
        throwsA(
          isA<GeciciHata>().having(
            (h) => h.internetYok,
            'internetYok',
            isFalse,
          ),
        ),
      );
    });
  });

  group('okuma servisi', () {
    late Depo depo;
    late int id;
    setUp(() async {
      depo = await bosDepo();
      id = (await depo.ekle(
        metin: 'https://x.com/a/status/20',
        paylasim: true,
      )).notId;
    });
    Okuma okuma() => depo.not(id)!.okuma!;

    test('internet yokken bekliyor, gelince okuyor', () async {
      final sahte = SahteOkuyucu([
        const GeciciHata(internetYok: true),
        ornekTweet('Merhaba'),
      ]);
      final servis = OkumaServisi(depo, sahte, SahteSayfaOkuyucu());
      expect(await servis.hepsiniOku(), isFalse);
      expect(okuma().durum, OkumaDurumu.bekliyor);
      expect(okuma().neden, 'İnternet gelince kendiliğinden okunacak.');
      expect(okuma().deneme, 0);
      expect(await servis.hepsiniOku(), isTrue);
      expect(depo.not(id)!.gorunenBaslik, 'Merhaba');
      expect(sahte.istenen, ['20', '20']);
    });

    test(
      'kalıcı hatada bir daha denenmiyor, elle yeniden denenebiliyor',
      () async {
        final sahte = SahteOkuyucu([
          const KaliciHata('Hesap gizli.'),
          ornekTweet('Açıldı'),
        ]);
        final servis = OkumaServisi(depo, sahte, SahteSayfaOkuyucu());
        expect(await servis.hepsiniOku(), isTrue);
        expect(await servis.hepsiniOku(), isTrue);
        expect(sahte.istenen, hasLength(1));
        expect(okuma().durum, OkumaDurumu.okunamadi);
        expect(okuma().neden, 'Hesap gizli.');
        await depo.yenidenOku(id);
        expect(await servis.hepsiniOku(), isTrue);
        expect(okuma().durum, OkumaDurumu.okundu);
      },
    );

    test('sunucu uzun süre kapalıysa sonunda vazgeçiliyor', () async {
      final servis = OkumaServisi(
        depo,
        SahteOkuyucu(List.filled(50, const GeciciHata(internetYok: false))),
        SahteSayfaOkuyucu(),
        arkaPlan: true,
      );
      for (var i = 1; i < OkumaServisi.enFazlaDeneme; i++) {
        expect(await servis.hepsiniOku(), isFalse);
        expect(okuma().deneme, i);
      }
      expect(await servis.hepsiniOku(), isTrue);
      expect(okuma().durum, OkumaDurumu.okunamadi);
    });

    test(
      'önceden kaydedilmiş yabancı tweete çeviri ekleniyor, metin değişmiyor',
      () async {
        const eski = TweetIcerigi([
          TweetParcasi(kullanici: 'a', ad: 'A', metin: 'hello', ana: true),
          TweetParcasi(kullanici: 'a', ad: 'A', metin: 'since deleted'),
        ], ceviriyeBakildi: false);
        await depo.okundu(id, eski);
        expect(depo.ceviriBekleyenler, hasLength(1));

        final sahte = SahteOkuyucu([
          const GeciciHata(internetYok: true),
          const TweetIcerigi([
            TweetParcasi(
              kullanici: 'a',
              ad: 'A',
              metin: 'hello',
              ceviri: 'merhaba',
              ana: true,
            ),
          ]),
        ]);
        final servis = OkumaServisi(depo, sahte, SahteSayfaOkuyucu());
        expect(await servis.hepsiniOku(), isTrue);
        expect(depo.ceviriBekleyenler, hasLength(1));
        await servis.hepsiniOku();
        expect(depo.ceviriBekleyenler, isEmpty);
        expect(depo.not(id)!.gorunenBaslik, 'merhaba');
        expect(okuma().icerik!.parcalar.last.metin, 'since deleted');
        for (final aranan in ['merhaba', 'hello', 'deleted']) {
          expect(depo.ara(aranan), hasLength(1), reason: aranan);
        }
        await servis.hepsiniOku();
        expect(sahte.istenen, hasLength(2));
      },
    );

    test('eski tweet artık silinmişse kayıtlı metin duruyor', () async {
      await depo.okundu(
        id,
        const TweetIcerigi([
          TweetParcasi(kullanici: 'a', ad: 'A', metin: 'hello', ana: true),
        ], ceviriyeBakildi: false),
      );
      final servis = OkumaServisi(
        depo,
        SahteOkuyucu([const KaliciHata('Tweet silinmiş.')]),
        SahteSayfaOkuyucu(),
      );
      await servis.hepsiniOku();
      expect(okuma().durum, OkumaDurumu.okundu);
      expect(okuma().icerik!.ana.metin, 'hello');
      expect(depo.ceviriBekleyenler, isEmpty);
    });

    test('okuma sürerken gelen tweet de okunuyor', () async {
      final servis = OkumaServisi(
        depo,
        SahteOkuyucu([ornekTweet('bir'), ornekTweet('iki')]),
        SahteSayfaOkuyucu(),
      );
      final ilk = servis.hepsiniOku();
      await depo.ekle(metin: 'https://x.com/a/status/21', paylasim: true);
      await servis.hepsiniOku();
      await ilk;
      expect(depo.okunacaklar, isEmpty);
    });
  });
}
