import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kenarda/depo/depo.dart';
import 'package:kenarda/depo/modeller.dart';
import 'package:kenarda/okuma/sayfa.dart';
import 'package:kenarda/okuma/tweet.dart';
import 'package:kenarda/okuma/video.dart';
import 'package:kenarda/yorum/gemini.dart';
import 'package:kenarda/yorum/hassas.dart';
import 'package:kenarda/yorum/yorum.dart';
import 'package:kenarda/yorum/yorum_servisi.dart';

import 'yardimci.dart';

void main() {
  group('hassas bilgi', () {
    for (final (metin, tur) in const [
      ('TR33 0006 1005 1978 6457 8413 26', 'IBAN'),
      ('DE89 3704 0044 0532 0130 00', 'IBAN'),
      ('4242 4242 4242 4242', 'kart numarası'),
      ('ara: 0532 123 45 67', 'telefon numarası'),
      ('+44 7911 123456', 'telefon numarası'),
      ('Şifrem: abc123', 'şifre'),
      ('doğrulama kodunuz 482913', 'doğrulama kodu'),
      ('Your CODE is 1234', 'doğrulama kodu'),
      ('123款游戏 2026 sürüm 5.6', null),
      ('password managers are good', null),
      ('8 GİZLİ CHATGPT KODU', null),
      ('set affinity to only CPU 0', null),
      ('https://x.com/a/status/2100000000000000123', null),
      ('claude mcp add --transport http ornek', null),
      ('50.000 TL, 12.05.2026', null),
    ]) {
      test(metin, () => expect(hassasBilgi(metin), tur));
    }
  });

  group('Gemini', () {
    final konular = [
      for (final (i, ad) in [
        'Claude ve yapay zekâ',
        'Oyun',
        'Site',
        'Ders',
      ].indexed)
        Konu.satirdan({'id': i + 1, 'ad': ad, 'renk': 0, 'simge': 'ev'}),
    ];
    Yanit metinYaniti(Object govde, [int kod = 200]) => (
      kod: kod,
      govde: utf8.encode(govde is String ? govde : jsonEncode(govde)),
      tur: 'application/json',
    );
    Map<String, Object?> cevap(Map<String, Object?> ek) => {
      'status': 'completed',
      'steps': [
        {'type': 'thought'},
        {
          'type': 'model_output',
          'content': [
            {
              'type': 'text',
              'text': jsonEncode({
                'okunabildi': true,
                'okunamama_nedeni': '',
                'baslik': 'Başlık',
                'ozet': 'Özet.',
                'ayrinti': ['a', ' '],
                'fayda': 'Fayda.',
                'dikkat': '',
                'konular': ['Site', 'Oyun', 'Ders'],
                'yeni_konular': [
                  'Yeni bir',
                  'OYUN',
                  'yeni BİR',
                  'İkinci',
                  'Üçüncü',
                  'Dördüncü',
                ],
                ...ek,
              }),
            },
          ],
        },
      ],
    };
    Future<Yorum> yorumla(Istek istek, {List<Uri> gorseller = const []}) =>
        GeminiYorumlayici(istek: istek).yorumla(
          anahtar: 'gizli-anahtar',
          icerik: 'içerik',
          gorseller: gorseller,
          konular: konular,
          ilgiAlani: 'oyun',
        );

    test('istek doğru kuruluyor, 3 eski ve 3 yeni konu çıkıyor', () async {
      late Map<String, Object?> giden;
      late Uri adres;
      late Map<String, String> gidenBasliklar;
      final y = await yorumla(
        (
          u, {
          basliklar = const {},
          govde,
          sil = false,
          sure = Duration.zero,
        }) async {
          final g = govde;
          if (g == null) {
            return u.path.endsWith('bozuk.jpg')
                ? metinYaniti('', 404)
                : (
                    kod: 200,
                    govde: Uint8List.fromList([1, 2]),
                    tur: 'image/jpeg',
                  );
          }
          adres = u;
          gidenBasliklar = basliklar;
          giden = (jsonDecode(g) as Map).cast();
          return metinYaniti(cevap({}));
        },
        gorseller: [
          Uri.parse('https://pbs.twimg.com/media/a.jpg'),
          Uri.parse('https://pbs.twimg.com/media/bozuk.jpg'),
        ],
      );
      expect(y.eskiKonular, [3, 2, 4]);
      expect(y.yeniKonular, ['Yeni bir', 'İkinci', 'Üçüncü']);
      expect(y.ayrinti, ['a']);
      expect(gidenBasliklar['x-goog-api-key'], 'gizli-anahtar');
      expect('$adres', isNot(contains('gizli-anahtar')));
      expect(jsonEncode(giden), isNot(contains('gizli-anahtar')));
      expect(giden['store'], false);
      expect(giden['model'], geminiModeli);
      expect((giden['input']! as List).map((g) => (g as Map)['type']), [
        'text',
        'image',
      ]);
    });

    group('video', () {
      Map<String, Object?> videoCevabi(Object anlar, {int token = 900}) => {
        ...cevap({'onemli_anlar': anlar}),
        'usage': {
          'input_tokens_by_modality': [
            {'modality': 'text', 'tokens': 5},
            if (token > 0) {'modality': 'video', 'tokens': token},
          ],
        },
      };
      Future<Yorum> izle(Istek istek, {int? sure = 100}) =>
          GeminiYorumlayici(istek: istek).yorumla(
            anahtar: 'a',
            icerik: 'içerik',
            gorseller: const [],
            konular: konular,
            ilgiAlani: '',
            video: VideoGirdisi('dQw4w9WgXcQ', sure),
          );

      test('anlar sıralanıyor, süreyi aşan ve bozuk olan atılıyor', () async {
        late Map<String, Object?> giden;
        final y = await izle((
          _, {
          basliklar = const {},
          govde,
          sil = false,
          sure = Duration.zero,
        }) async {
          giden = (jsonDecode(govde!) as Map).cast();
          expect(sure, greaterThan(const Duration(minutes: 3)));
          return metinYaniti(
            videoCevabi([
              {'zaman': '01:20', 'aciklama': 'son'},
              {'zaman': '00:05', 'aciklama': 'ilk'},
              {'zaman': '02:00', 'aciklama': 'taşan'},
              {'zaman': 'baş', 'aciklama': 'bozuk'},
              {'zaman': '00:30', 'aciklama': ''},
            ]),
          );
        });
        expect(y.anlar, [(5, 'ilk'), (80, 'son')]);
        final video = (giden['input']! as List).last as Map;
        expect(video['uri'], 'https://www.youtube.com/watch?v=dQw4w9WgXcQ');
        expect(video['processing'], {'type': 'static'});
      });

      test('uzun videoda az kare isteniyor, saatli zaman okunuyor', () async {
        final y = await izle((
          _, {
          basliklar = const {},
          govde,
          sil = false,
          sure = Duration.zero,
        }) async {
          expect(govde, contains('"fps":0.2'));
          return metinYaniti(
            videoCevabi([
              {'zaman': '1:02:03', 'aciklama': 'an'},
            ]),
          );
        }, sure: 4000);
        expect(y.anlar, [(3723, 'an')]);
      });

      test('video izlenmediyse özet kabul edilmiyor', () {
        expect(
          izle(_hep(metinYaniti(videoCevabi(const <Object>[], token: 0)))),
          throwsA(isA<YorumKalici>()),
        );
      });

      test('ulaşılamayan video anahtar hatası sayılmıyor', () async {
        Istek istek(int anahtarKodu) =>
            (
              u, {
              basliklar = const {},
              govde,
              sil = false,
              sure = Duration.zero,
            }) async => govde == null
            ? metinYaniti('{}', anahtarKodu)
            : metinYaniti('permission_denied', 403);
        await expectLater(
          izle(istek(200)),
          throwsA(
            isA<YorumKalici>().having(
              (h) => h.neden,
              'neden',
              contains('ulaşamıyor'),
            ),
          ),
        );
        await expectLater(izle(istek(403)), throwsA(isA<AnahtarGecersiz>()));
      });
    });

    test('düzeltmeler isteğe ekleniyor, yoksa yer almıyor', () async {
      final govdeler = <String>[];
      Future<void> dene(List<KonuDuzeltmesi> d) =>
          GeminiYorumlayici(
            istek:
                (
                  _, {
                  basliklar = const {},
                  govde,
                  sil = false,
                  sure = Duration.zero,
                }) async {
                  final g = jsonDecode(govde!) as Map;
                  govdeler.add(
                    ((g['input'] as List).first as Map)['text'] as String,
                  );
                  return metinYaniti(cevap({}));
                },
          ).yorumla(
            anahtar: 'a',
            icerik: 'x',
            gorseller: const [],
            konular: konular,
            ilgiAlani: '',
            duzeltmeler: d,
          );
      await dene(const []);
      await dene(const [
        (baslik: 'Oyun "ayarı"', konular: ['İzle ve oyna', 'Günlük hayat']),
      ]);
      expect(govdeler.first, isNot(contains('duzeltmeler')));
      expect(
        govdeler.last,
        contains(r'- "Oyun \"ayarı\"" -> İzle ve oyna, Günlük hayat'),
      );
    });

    test(
      'tanımadığı ürüne "kurgusal" demesi atılıyor, uyarılar kalıyor',
      () async {
        const yanlis =
            'Yazıda Opus 5.6, Astra, Gemini 4 Neon gibi gerçekte var olmayan '
            'kurgusal yapay zeka model isimleri geçmektedir.';
        const dogru = 'Yazar kendi kursunu tanıtıyor.';
        expect(bilgisizUyarisiz(yanlis), isEmpty);
        expect(bilgisizUyarisiz('$dogru $yanlis'), dogru);
        for (final kalan in [
          dogru,
          '"En iyi model" iddiası kanıtsızdır.',
          'Kurgusal bir hikâye anlatıyor.',
          'Yazılımcıya gerek kalmadığı iddiası abartılı.',
        ]) {
          expect(bilgisizUyarisiz(kalan), kalan);
        }
        final y = await yorumla(_hep(metinYaniti(cevap({'dikkat': yanlis}))));
        expect(y.dikkat, isEmpty);
      },
    );

    test('dayanağı olmayan fayda yazılmıyor', () async {
      Future<String> fayda(String dayanak) async => (await yorumla(
        _hep(
          metinYaniti(cevap({'fayda': 'Uydurma.', 'fayda_dayanagi': dayanak})),
        ),
      )).fayda;
      expect(await fayda(' '), 'Doğrudan faydası yok.');
      expect(await fayda('komut'), 'Uydurma.');
    });

    group('ayrıntılı iş', () {
      late List<String> istekler;
      Istek sunucu(List<Yanit> yanitlar) =>
          (
            adres, {
            basliklar = const {},
            govde,
            sil = false,
            sure = Duration.zero,
          }) async {
            final tur = sil ? 'DELETE' : (govde == null ? 'GET' : 'POST');
            istekler.add('$tur ${adres.pathSegments.last}');
            if (sil) return metinYaniti('{}');
            if (govde != null) {
              final g = jsonDecode(govde) as Map;
              expect(g['model'], ayrintiliModel);
              expect((g['background'], g['store']), (true, true));
            }
            return yanitlar.removeAt(0);
          };
      Future<Yorum?> sonuc(List<Yanit> yanitlar) =>
          GeminiYorumlayici(istek: sunucu(yanitlar))
              .ayrintiliSonuc(anahtar: 'a', islem: 'is-1', konular: konular);
      setUp(() => istekler = []);

      test('başlatılıyor, sonucu alınınca Google\'dan sildiriliyor', () async {
        final g = GeminiYorumlayici(
          istek: sunucu([
            metinYaniti({'id': 'is-1', 'status': 'in_progress'}),
          ]),
        );
        expect(
          await g.ayrintiliBaslat(
            anahtar: 'a',
            icerik: 'x',
            gorseller: const [],
            konular: konular,
            ilgiAlani: '',
          ),
          'is-1',
        );
        expect(
          await sonuc([
            metinYaniti({'status': 'in_progress'}),
          ]),
          isNull,
        );
        final y = await sonuc([metinYaniti(cevap({}))]);
        expect(y!.model, ayrintiliModel);
        expect(istekler, [
          'POST interactions',
          'GET is-1',
          'GET is-1',
          'DELETE is-1',
        ]);
      });

      test('hatalar', () async {
        Yanit basarisiz(String mesaj) => metinYaniti({
          'status': 'failed',
          'error': {'code': 'resource_exhausted', 'message': mesaj},
        });
        await expectLater(
          sonuc([basarisiz('Quota per day exceeded')]),
          throwsA(isA<GunlukSinirDoldu>()),
        );
        await expectLater(
          sonuc([basarisiz('overloaded')]),
          throwsA(isA<YorumGecici>()),
        );
        // Kayıt silinmişse baştan başlatılır, sunucu yoğunsa beklenir.
        await expectLater(
          sonuc([metinYaniti('', 404)]),
          throwsA(isA<YorumGecici>()),
        );
        expect(await sonuc([metinYaniti('', 503)]), isNull);
        // Başka hesabın işi: anahtar sağlamsa anahtar hatası sayılmaz.
        await expectLater(
          sonuc([metinYaniti('', 403), metinYaniti('{}')]),
          throwsA(isA<YorumGecici>()),
        );
        await expectLater(
          sonuc([metinYaniti('', 403), metinYaniti('', 403)]),
          throwsA(isA<AnahtarGecersiz>()),
        );
      });
    });

    for (final (ad, yanit, beklenen) in <(String, Yanit, Matcher)>[
      (
        'günlük sınır',
        metinYaniti('Quota GenerateRequestsPerDayPerProject', 429),
        isA<GunlukSinirDoldu>(),
      ),
      ('dakikalık sınır', metinYaniti('PerMinute', 429), isA<YorumGecici>()),
      ('yoğun', metinYaniti('', 503), isA<YorumGecici>()),
      (
        'geçersiz anahtar',
        metinYaniti('API key not valid', 400),
        isA<AnahtarGecersiz>(),
      ),
      ('yetkisiz', metinYaniti('', 403), isA<AnahtarGecersiz>()),
      ('başka hata', metinYaniti('', 404), isA<YorumKalici>()),
      ('bozuk JSON', metinYaniti('{', 200), isA<YorumGecici>()),
      (
        'okunamadı',
        metinYaniti(cevap({'okunabildi': false, 'okunamama_nedeni': 'boş'})),
        isA<YorumKalici>(),
      ),
      ('boş özet', metinYaniti(cevap({'ozet': ''})), isA<YorumGecici>()),
    ]) {
      test(ad, () => expect(yorumla(_hep(yanit)), throwsA(beklenen)));
    }

    test('internet yok', () {
      expect(
        yorumla(
          (
            _, {
            basliklar = const {},
            govde,
            sil = false,
            sure = Duration.zero,
          }) => throw const SocketException('x'),
        ),
        throwsA(
          isA<YorumGecici>().having(
            (h) => h.internetYok,
            'internetYok',
            isTrue,
          ),
        ),
      );
    });

    test('görsel adresi yalnızca Twitter sunucusundan, orta boy', () {
      final g = tweetGorselleri(
        const Okuma(
          durum: OkumaDurumu.okundu,
          okunan: TweetIcerigi([
            TweetParcasi(
              kullanici: 'a',
              ad: 'A',
              metin: '',
              gorseller: [
                'https://pbs.twimg.com/media/a.jpg?name=orig',
                'https://baska.com/b.jpg',
                'http://pbs.twimg.com/c.jpg',
              ],
            ),
          ]),
        ),
      );
      expect(g.map((u) => '$u'), [
        'https://pbs.twimg.com/media/a.jpg?name=medium',
      ]);
    });
  });

  group('özet sırası', () {
    late Depo depo;
    late int id;
    late DateTime saat;
    Future<int> tweet(int no, String metin, {String not = ''}) async {
      final id = (await depo.ekle(
        metin: '$not https://x.com/a/status/$no',
        konuIdleri: {1},
      )).notId;
      await depo.okundu(id, ornekTweet(metin));
      return id;
    }

    setUp(() async {
      saat = ornekSaat;
      depo = await bosDepo(simdi: () => saat);
      id = await tweet(55, 'tweet metni', not: 'gizli kendi notum');
    });
    YorumServisi servis(
      SahteYorumlayici y, {
      String? anahtar = 'a',
      bool arkaPlan = false,
    }) => YorumServisi(
      depo,
      y,
      SahteAnahtarDeposu(anahtar),
      arkaPlan: arkaPlan,
      ara: Duration.zero,
      sormaArasi: Duration.zero,
    );
    YorumIsi isi([int? no]) => depo.not(no ?? id)!.yorumIsi!;

    test('yalnızca tweet gidiyor, kendi not ve düz not gitmiyor', () async {
      await depo.ekle(metin: 'düz not', konuIdleri: {1});
      await depo.ayarYaz(Ayar.ilgiAlani, 'oyun');
      final y = SahteYorumlayici([ornekYorum]);
      expect(await servis(y).hepsiniYorumla(), isTrue);
      expect(y.icerikler.single, contains('tweet metni'));
      expect(y.icerikler.single, isNot(contains('gizli')));
      expect(y.ilgiAlanlari, ['oyun']);
      expect(isi().durum, YorumDurumu.tamam);
      expect(depo.not(id)!.gorunenBaslik, 'Yapay zekâ başlığı');
      expect(depo.ara('belgeleme'), isEmpty);
      expect(depo.ara('npm install'), hasLength(1));
    });

    test('hassas bilgi varsa istek atılmıyor', () async {
      final no = await tweet(56, 'IBAN: TR33 0006 1005 1978 6457 8413 26');
      final y = SahteYorumlayici([ornekYorum]);
      expect(await servis(y).hepsiniYorumla(), isTrue);
      expect(y.icerikler, hasLength(1));
      expect(isi(no).durum, YorumDurumu.hassas);
      expect(isi(no).neden, contains('IBAN'));
    });

    test(
      'web sayfasında telefon silinip gönderiliyor, IBAN durduruyor',
      () async {
        Future<int> sayfa(int no, String metin) async {
          final id = (await depo.ekle(
            metin: 'https://ornek.com/gizli-yol/$no',
            konuIdleri: {1},
          )).notId;
          await depo.okundu(
            id,
            SayfaIcerigi(site: 'ornek.com', baslik: 'Başlık', metin: metin),
          );
          return id;
        }

        await depo.notSil(id);
        final telefonlu = await sayfa(
          1,
          'Yazı. Bize ulaşın: 0532 123 45 67 veya +90 (532) 123 45 67',
        );
        final ibanli = await sayfa(2, 'TR33 0006 1005 1978 6457 8413 26');
        final y = SahteYorumlayici([ornekYorum]);
        expect(await servis(y).hepsiniYorumla(), isTrue);
        expect(y.icerikler.single, contains('Yazı. Bize ulaşın: [numara]'));
        expect(y.icerikler.single, isNot(contains('45 67')));
        expect(y.icerikler.single, isNot(contains('gizli-yol')));
        expect(isi(telefonlu).durum, YorumDurumu.tamam);
        expect(isi(ibanli).durum, YorumDurumu.hassas);
        // Tweette kural değişmedi.
        final t = await tweet(57, 'ara 0532 123 45 67');
        await servis(y).hepsiniYorumla();
        expect(isi(t).durum, YorumDurumu.hassas);
      },
    );

    group('video', () {
      var no = 0;
      Future<int> video(
        int? sure, {
        bool canli = false,
        String aciklama = '',
      }) async {
        final id = (await depo.ekle(
          metin: 'https://youtu.be/${'${no++}'.padLeft(11, 'a')}',
          konuIdleri: {1},
        )).notId;
        await depo.okundu(
          id,
          VideoIcerigi(
            baslik: 'Video',
            kanal: 'Kanal',
            sure: sure,
            canli: canli,
            aciklama: aciklama,
          ),
        );
        return id;
      }

      setUp(() async => depo.notSil(id));

      test('süreye göre özetleniyor, soruluyor veya reddediliyor', () async {
        for (final (sure, canli, durum) in const [
          (45, false, YorumDurumu.bekliyor),
          (3600, false, YorumDurumu.bekliyor),
          (3601, false, YorumDurumu.onayBekliyor),
          (null, false, YorumDurumu.onayBekliyor),
          (10801, false, YorumDurumu.yapilamadi),
          (60, true, YorumDurumu.yapilamadi),
        ]) {
          expect(
            isi(await video(sure, canli: canli)).durum,
            durum,
            reason: '$sure',
          );
        }
        final uzun = await video(7000);
        expect(isi(uzun).neden, contains('1 sa 57 dk'));
        await depo.yorumIste([uzun]);
        expect(isi(uzun).durum, YorumDurumu.bekliyor);
      });

      test(
        'günlük 8 saat dolunca video ertesi güne kalıyor, tweet sürüyor',
        () async {
          for (var i = 0; i < 9; i++) {
            await video(3600);
          }
          final t = await tweet(70, 'metin');
          final y = SahteYorumlayici(List.filled(12, ornekYorum));
          final s = servis(y);
          expect(await s.hepsiniYorumla(), isFalse);
          expect(y.videolar.nonNulls, hasLength(7));
          expect(isi(t).durum, YorumDurumu.tamam);
          expect(
            isi(depo.yorumlanacaklar.first.id).neden,
            contains('8 saatlik'),
          );
          saat = saat.add(const Duration(days: 1));
          expect(await s.hepsiniYorumla(), isTrue);
          expect(y.videolar.nonNulls, hasLength(9));
        },
      );

      test(
        'telefon geçen açıklama gönderilmiyor, video yine özetleniyor',
        () async {
          final no = await video(60, aciklama: 'İletişim: 0532 123 45 67');
          final y = SahteYorumlayici([ornekYorum]);
          await servis(y).hepsiniYorumla();
          expect(y.icerikler.single, isNot(contains('0532')));
          expect(y.icerikler.single, contains('Video başlığı: Video'));
          expect(isi(no).durum, YorumDurumu.tamam);
        },
      );
    });

    test('konu düzeltmeleri örnek olarak gidiyor', () async {
      // ornekYorum ilk olarak 2 numaralı konuyu öneriyor.
      Future<int> not(int no, Set<int> konular, {String yazi = ''}) async {
        saat = saat.add(const Duration(minutes: 1));
        final yeni = await tweet(no, 'x', not: yazi);
        await depo.yorumYaz(
          yeni,
          Yorum(
            baslik: 'Başlık $no',
            ozet: 'Ö',
            fayda: '',
            eskiKonular: ornekYorum.eskiKonular,
          ),
        );
        await depo.konuSec(yeni, konular);
        return yeni;
      }

      await not(60, {6}, yazi: 'gizli yazım');
      await not(61, {2, 6}); // Öneri kabul edildi, düzeltme değil.
      final son = await not(62, {3, 5});
      await depo.ekle(metin: 'düz not', konuIdleri: {4});
      final y = SahteYorumlayici([ornekYorum]);
      await servis(y).hepsiniYorumla();
      expect(y.duzeltmeler.single.map((d) => '${d.baslik}: ${d.konular}'), [
        'Başlık 62: [Site ve tasarım, Ders ve kariyer]',
        'Başlık 60: [İzle ve oyna]',
      ]);
      expect(depo.konuDuzeltmeleri(haric: son).map((d) => d.baslik), [
        'Başlık 60',
        ornekYorum.baslik,
      ]);

      for (var i = 0; i < 20; i++) {
        await not(100 + i, {7});
      }
      expect(depo.konuDuzeltmeleri(), hasLength(15));
      expect(depo.konuDuzeltmeleri().first.baslik, 'Başlık 119');
      // Önerilen konu silinince karşılaştıracak bir şey kalmaz.
      await depo.konuSil(2, tasinacak: 1);
      expect(depo.konuDuzeltmeleri(), isEmpty);
    });

    group('ayrıntılı', () {
      const iyi = Yorum(
        baslik: 'B',
        ozet: 'İyi özet',
        fayda: '',
        model: ayrintiliModel,
      );

      test('hazır özet yenisi gelene kadar duruyor, sonra değişiyor', () async {
        await servis(SahteYorumlayici([ornekYorum])).hepsiniYorumla();
        await depo.yorumIste([id], ayrintili: true);
        expect(depo.not(id)!.yorum!.ozet, ornekYorum.ozet);
        final y = SahteYorumlayici(['sürüyor', 'sürüyor', iyi]);
        expect(await servis(y).hepsiniYorumla(), isTrue);
        expect(y.baslatilan, ['is-1']);
        expect(y.sorulan, ['is-1', 'is-1', 'is-1']);
        expect(depo.not(id)!.yorum!.ozet, 'İyi özet');
        expect(isi().durum, YorumDurumu.tamam);
      });

      test('uzun süren ayrıntılı özet yeni paylaşımı bekletmiyor', () async {
        await servis(SahteYorumlayici([ornekYorum])).hepsiniYorumla();
        await depo.yorumIste([id], ayrintili: true);
        final y = _BekleyenYorumlayici();
        final s = servis(y);
        final ilk = s.hepsiniYorumla();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        final yeni = await tweet(56, 'yeni');
        final ikinci = s.hepsiniYorumla();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(isi(yeni).durum, YorumDurumu.tamam);
        expect(isi().durum, YorumDurumu.bekliyor);
        y.bitir.complete(iyi);
        expect(await ilk, isTrue);
        expect(await ikinci, isTrue);
        expect(depo.not(id)!.yorum!.ozet, 'İyi özet');
      });

      test('günlük hakkı ayrı, dolunca hızlı özet sürüyor', () async {
        await depo.yorumIste([id], ayrintili: true);
        final yeni = await tweet(57, 'yeni');
        final y = SahteYorumlayici([ornekYorum, const GunlukSinirDoldu()]);
        expect(await servis(y).hepsiniYorumla(), isFalse);
        expect(isi(yeni).durum, YorumDurumu.tamam);
        expect(sinirDolu(depo), isFalse);
        expect(sinirDolu(depo, ayrintili: true), isTrue);
        // Aynı gün yeniden istek atılmaz.
        expect(await servis(SahteYorumlayici()).hepsiniYorumla(), isFalse);
        saat = saat.add(const Duration(days: 1));
        expect(await servis(SahteYorumlayici([iyi])).hepsiniYorumla(), isTrue);
      });

      test(
        'kapanıp açılınca aynı işin sonucu alınıyor, yeniden başlatılmıyor',
        () async {
          await depo.yorumIste([id], ayrintili: true);
          // İnternet gitti: iş Google'da sürüyor.
          const kopuk = YorumGecici(internetYok: true);
          final once = SahteYorumlayici(['sürüyor', kopuk, kopuk, kopuk]);
          expect(await servis(once).hepsiniYorumla(), isFalse);
          expect(isi().islem, 'is-1');
          final sonra = SahteYorumlayici([iyi]);
          expect(await servis(sonra).hepsiniYorumla(), isTrue);
          expect(sonra.baslatilan, isEmpty);
          expect(sonra.sorulan, ['is-1']);
        },
      );

      test('tek kopma beklemeyi bozmuyor', () async {
        await depo.yorumIste([id], ayrintili: true);
        final y = SahteYorumlayici([
          'sürüyor',
          const YorumGecici(internetYok: true),
          iyi,
        ]);
        expect(await servis(y).hepsiniYorumla(), isTrue);
        expect(y.baslatilan, ['is-1']);
      });

      test('iş Google\'da başarısız olursa baştan başlatılıyor', () async {
        await depo.yorumIste([id], ayrintili: true);
        final y = SahteYorumlayici([
          'sürüyor',
          const YorumGecici(internetYok: false),
          iyi,
        ]);
        expect(await servis(y).hepsiniYorumla(), isFalse);
        expect(isi().islem, isNull);
        expect(await servis(y).hepsiniYorumla(), isTrue);
        expect(y.baslatilan, ['is-1', 'is-2']);
      });

      test('sonucu arka plan işi aldıysa hata sayılmıyor', () async {
        await depo.yorumIste([id], ayrintili: true);
        final y = _BaskasiAlan(() => depo.yorumYaz(id, iyi));
        expect(await servis(y).hepsiniYorumla(), isTrue);
        expect(isi().durum, YorumDurumu.tamam);
        expect(depo.not(id)!.yorum!.ozet, 'İyi özet');
      });

      test('beş hatadan sonra vazgeçiyor, hazır özet duruyor', () async {
        await servis(SahteYorumlayici([ornekYorum])).hepsiniYorumla();
        await depo.yorumIste([id], ayrintili: true);
        for (var i = 0; i < 5; i++) {
          await servis(
            SahteYorumlayici([const YorumGecici(internetYok: false)]),
          ).hepsiniYorumla();
        }
        expect(isi().durum, YorumDurumu.yapilamadi);
        expect(isi().ayrintili, isTrue);
        expect(depo.not(id)!.yorum!.ozet, ornekYorum.ozet);
      });
    });

    test('anahtar yoksa bekliyor, istek atılmıyor', () async {
      final y = SahteYorumlayici();
      expect(await servis(y, anahtar: null).hepsiniYorumla(), isTrue);
      expect(y.icerikler, isEmpty);
      expect(isi().durum, YorumDurumu.bekliyor);
    });

    test('günlük sınır dolunca ertesi güne kadar istek atılmıyor', () async {
      await tweet(56, 'ikinci');
      final y = SahteYorumlayici([
        const GunlukSinirDoldu(),
        ornekYorum,
        ornekYorum,
      ]);
      final s = servis(y);
      expect(await s.hepsiniYorumla(), isFalse);
      expect(await s.hepsiniYorumla(), isFalse);
      expect(y.icerikler, hasLength(1));
      expect(sinirDolu(depo), isTrue);
      expect(isi().deneme, 0);
      saat = saat.add(const Duration(days: 1));
      expect(sinirDolu(depo), isFalse);
      expect(await s.hepsiniYorumla(), isTrue);
      expect(depo.yorumlanacaklar, isEmpty);
    });

    test('anahtar reddedilince duruyor', () async {
      final y = SahteYorumlayici([const AnahtarGecersiz(), ornekYorum]);
      final s = servis(y);
      await s.hepsiniYorumla();
      expect(await s.hepsiniYorumla(), isTrue);
      expect(y.icerikler, hasLength(1));
      await depo.ayarYaz(Ayar.anahtarGecersiz, null);
      expect(await s.hepsiniYorumla(), isTrue);
      expect(isi().durum, YorumDurumu.tamam);
    });

    test('geçici hatada bekliyor, çok denemede vazgeçiyor', () async {
      final s = servis(
        SahteYorumlayici(
          List.filled(30, const YorumGecici(internetYok: false)),
        ),
        arkaPlan: true,
      );
      expect(await s.hepsiniYorumla(), isFalse);
      expect(isi().neden, contains('yoğun'));
      for (var i = 2; i <= YorumServisi.enFazlaDeneme; i++) {
        await s.hepsiniYorumla();
      }
      expect(isi().durum, YorumDurumu.yapilamadi);
      await depo.yorumIste([id]);
      expect(isi().deneme, 0);
    });

    test('uygulama ve arka plan aynı tweeti iki kez özetletmiyor', () async {
      expect(await depo.yorumuSahiplen(id), isTrue);
      final y = SahteYorumlayici([ornekYorum]);
      expect(await servis(y, arkaPlan: true).hepsiniYorumla(), isFalse);
      expect(y.icerikler, isEmpty);
      // İlk iş yarıda kaldıysa altı dakika sonra başkası alabilir.
      saat = saat.add(const Duration(minutes: 7));
      expect(await servis(y, arkaPlan: true).hepsiniYorumla(), isTrue);
    });

    test('metni kullanıcı ekleyince o özetleniyor', () async {
      await depo.yorumYaz(id, ornekYorum);
      await depo.metinEkle(id, 'elle eklenen');
      expect(depo.not(id)!.yorum, isNull);
      final y = SahteYorumlayici([ornekYorum]);
      await servis(y).hepsiniYorumla();
      expect(y.icerikler.single, 'elle eklenen');
    });
  });
}

Istek _hep(Yanit y) =>
    (
      _, {
      basliklar = const {},
      govde,
      sil = false,
      sure = Duration.zero,
    }) async => y;

/// Ayrıntılı özeti [bitir] tamamlanana kadar bekletir, hızlısını hemen verir.
class _BekleyenYorumlayici extends SahteYorumlayici {
  final bitir = Completer<Yorum>();

  @override
  Future<Yorum> yorumla({
    required String anahtar,
    required String icerik,
    required List<Uri> gorseller,
    required List<Konu> konular,
    required String ilgiAlani,
    List<KonuDuzeltmesi> duzeltmeler = const [],
    VideoGirdisi? video,
  }) async => ornekYorum;

  @override
  Future<String> ayrintiliBaslat({
    required String anahtar,
    required String icerik,
    required List<Uri> gorseller,
    required List<Konu> konular,
    required String ilgiAlani,
    List<KonuDuzeltmesi> duzeltmeler = const [],
    VideoGirdisi? video,
  }) async => 'is';

  @override
  Future<Yorum?> ayrintiliSonuc({
    required String anahtar,
    required String islem,
    required List<Konu> konular,
    VideoGirdisi? video,
  }) => bitir.future;
}

/// Sonuç sorulurken diğer taraf işi bitirip Google'dan sildirmiştir.
class _BaskasiAlan extends SahteYorumlayici {
  _BaskasiAlan(this.bitir) : super([ornekYorum]);

  final Future<void> Function() bitir;

  @override
  Future<Yorum?> ayrintiliSonuc({
    required String anahtar,
    required String islem,
    required List<Konu> konular,
    VideoGirdisi? video,
  }) async {
    await bitir();
    throw const YorumGecici(internetYok: false);
  }
}
