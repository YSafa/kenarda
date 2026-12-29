import 'package:flutter/services.dart';

import 'depo/modeller.dart';

/// Kopyalanmış ekler ve alınamayanların sayısı (çok büyük veya okunamayan).
typedef AlinanEkler = ({List<Ek> ekler, int atlanan});

/// Kullanıcının seçtiği yedek dosyası (YedekYeri.kt).
typedef YedekYeri = ({
  bool drive,

  /// false ise dosyaya erişim kalkmış.
  bool izin,
  DateTime? son,

  /// Son yedekteki not sayısı.
  int notSayisi,

  /// Yedeklenmemiş ilk değişikliğin anı.
  DateTime? bekliyor,

  /// Notlar birden azaldığı için otomatik yedek durdu.
  bool azaldi,
});

/// Android tarafıyla konuşan kanal (MainActivity.kt).
abstract final class Sistem {
  static const _kanal = MethodChannel('kenarda/sistem');

  /// Paylaş menüsünden gelip henüz alınmamış metinler. Her biri bir kez gelir.
  static Future<List<String>> paylasilanlariAl() async =>
      await _kanal.invokeListMethod<String>('paylasilanlariAl') ?? const [];

  /// [paylasim], uygulama açıkken yeni bir paylaşım gelince çağrılır.
  /// [bildirim], uygulama açıkken hatırlatmaya dokunulunca çağrılır.
  static void dinle({
    required Future<void> Function() paylasim,
    required Future<void> Function() bildirim,
  }) => _kanal.setMethodCallHandler(
    (cagri) => switch (cagri.method) {
      'paylasildi' => paylasim(),
      'bildirimAcildi' => bildirim(),
      _ => Future.value(),
    },
  );

  /// Linki kendi uygulamasında (X, YouTube) veya tarayıcıda açar.
  static Future<bool> linkAc(String link) async =>
      await _kanal.invokeMethod<bool>('linkAc', link) ?? false;

  static Future<String> geciciKlasor() async =>
      (await _kanal.invokeMethod<String>('geciciKlasor'))!;

  /// Android'in dosya penceresini açar, [yol] dosyasını seçilen yere yazar ve
  /// yazılanı doğrular. Vazgeçilirse false, yazılamazsa [PlatformException].
  static Future<bool> dosyaKaydet({
    required String ad,
    required String yol,
  }) async =>
      await _kanal.invokeMethod<String>('dosyaKaydet', {
        'ad': ad,
        'yol': yol,
      }) !=
      null;

  /// Seçilen dosyanın geçici kopyasının yolu. Vazgeçilirse null.
  static Future<String?> dosyaSec() => _kanal.invokeMethod<String>('dosyaSec');

  // ---------- Ekler (Ekler.kt, EkYedegi.kt) ----------

  static AlinanEkler _alinan(Map<Object?, Object?> m) => (
    ekler: [for (final e in m['ekler']! as List) Ek.haritadan(e as Map)],
    atlanan: m['atlanan']! as int,
  );

  /// Paylaş menüsünden gelen görüntü ve dosyalar. Bir kez gelir.
  static Future<List<({String metin, AlinanEkler alinan})>>
  paylasilanEkleriAl() async => [
    for (final m
        in await _kanal.invokeListMethod<Map<Object?, Object?>>(
              'paylasilanEkleriAl',
            ) ??
            const <Map<Object?, Object?>>[])
      (metin: m['metin']! as String, alinan: _alinan(m)),
  ];

  static Future<String> ekKlasoru() async =>
      (await _kanal.invokeMethod<String>('ekKlasoru'))!;

  /// Vazgeçilirse null.
  static Future<AlinanEkler?> ekSec({required bool gorsel}) async {
    final m = await _kanal.invokeMapMethod<Object?, Object?>('ekSec', gorsel);
    return m == null ? null : _alinan(m);
  }

  /// Eki başka uygulamada açar. Dosya yoksa veya açacak uygulama yoksa false.
  static Future<bool> ekAc(Ek ek) async =>
      await _kanal.invokeMethod<bool>('ekAc', {
        'dosya': ek.dosya,
        'tur': ek.tur,
      }) ??
      false;

  /// [kullanilan] dışındaki eski ek dosyalarını siler.
  static Future<void> ekleriTemizle(List<String> kullanilan) =>
      _kanal.invokeMethod('ekleriTemizle', kullanilan);

  /// Ek yedeğinden [dosyalar]ın eksik olanlarını geri koyar, sayısını döndürür.
  static Future<int> ekleriGeriYukle(String yol, List<String> dosyalar) async =>
      await _kanal.invokeMethod<int>('ekleriGeriYukle', {
        'yol': yol,
        'dosyalar': dosyalar,
      }) ??
      0;

  static Future<bool> ekYedekYeriSec(String ad) async =>
      await _kanal.invokeMethod<String>('ekYedekYeriSec', ad) != null;

  /// Yer seçilmediyse null. `notSayisi` burada ek sayısıdır.
  static Future<YedekYeri?> ekYedekDurumu() => _yer('ekYedekDurumu');

  static Future<void> ekYedekKapat() => _kanal.invokeMethod('ekYedekKapat');

  /// Bkz. [simdiYedekle].
  static Future<bool> ekleriSimdiYedekle({bool zorla = false}) async =>
      await _kanal.invokeMethod<String>('ekleriSimdiYedekle', zorla) == 'tamam';

  // ---------- Yedek yeri (YedekYeri.kt) ----------

  /// Drive gibi bir yerde yedek dosyası oluşturtur ve kalıcı izin alır.
  /// Vazgeçilirse false.
  static Future<bool> yedekYeriSec(String ad) async =>
      await _kanal.invokeMethod<String>('yedekYeriSec', ad) != null;

  /// Yer seçilmediyse null.
  static Future<YedekYeri?> yedekYeriDurumu() => _yer('yedekYeriDurumu');

  static Future<YedekYeri?> _yer(String yontem) async {
    final d = await _kanal.invokeMapMethod<String, Object?>(yontem);
    if (d == null) return null;
    DateTime? an(String ad) => switch (d[ad]! as int) {
      0 => null,
      final ms => DateTime.fromMillisecondsSinceEpoch(ms),
    };
    return (
      drive: d['drive']! as bool,
      izin: d['izin']! as bool,
      son: an('son'),
      notSayisi: d['notSayisi']! as int,
      bekliyor: an('bekliyor'),
      azaldi: d['azaldi']! as bool,
    );
  }

  static Future<void> yedekYeriKapat() => _kanal.invokeMethod('yedekYeriKapat');

  /// Yer seçildiyse değişikliğin yedeğini planlar.
  static Future<void> yedekPlanla() => _kanal.invokeMethod('yedekPlanla');

  /// Notları seçilen yere yazar ve karşılaştırır, olmazsa [PlatformException].
  /// Notlar birden azaldıysa yazmaz ve false döner; [zorla] ile yazar.
  static Future<bool> simdiYedekle({bool zorla = false}) async =>
      await _kanal.invokeMethod<String>('simdiYedekle', zorla) == 'tamam';

  // ---------- Hatırlatma (Hatirlatma.kt) ----------

  /// Dokunulan bildirimdeki not numaraları. Bir kez gelir.
  static Future<List<int>> hatirlatilanlariAl() async =>
      await _kanal.invokeListMethod<int>('hatirlatilanlariAl') ?? const [];

  /// `hatirlatma.json` değişince sıradaki alarmı kurar.
  static Future<void> hatirlatmaKur() => _kanal.invokeMethod('hatirlatmaKur');

  static Future<bool> bildirimIzniVar() async =>
      await _kanal.invokeMethod<bool>('bildirimIzniVar') ?? false;

  static Future<bool> bildirimIzniIste() async =>
      await _kanal.invokeMethod<bool>('bildirimIzniIste') ?? false;

  /// Android'in Kenarda için bildirim ayarları sayfası.
  static Future<bool> bildirimAyarlari() async =>
      await _kanal.invokeMethod<bool>('bildirimAyarlari') ?? false;

  /// Claude uygulamasını yazıyla açar. Yüklü değilse paylaş menüsü açılır ve
  /// false döner.
  static Future<bool> claudeaGonder(String metin) async =>
      await _kanal.invokeMethod<bool>('claudeaGonder', metin) ?? false;

  // ---------- Önemli (Kasa.kt) ----------

  static Future<bool> kasaVar() async =>
      await _kanal.invokeMethod<bool>('kasaVar') ?? false;

  /// Parmak izi veya ekran kilidi sorar, kayıtların metnini döndürür.
  /// Açılamazsa [PlatformException], nedeni `code` alanında.
  static Future<String> kasaAc() async =>
      await _kanal.invokeMethod<String>('kasaAc') ?? '';

  static Future<void> kasaYaz(String metin) =>
      _kanal.invokeMethod('kasaYaz', metin);

  static Future<void> kasaKilitle() => _kanal.invokeMethod('kasaKilitle');

  static Future<void> kasaSil() => _kanal.invokeMethod('kasaSil');

  static Future<String> parolaylaSifrele(String parola, String metin) async =>
      (await _kanal.invokeMethod<String>('parolaylaSifrele', {
        'parola': parola,
        'metin': metin,
      }))!;

  /// Yedek parolasından türetilen anahtar, yalnızca kasanın içinde saklanır.
  static Future<String> yedekAnahtari(String parola) async =>
      (await _kanal.invokeMethod<String>('yedekAnahtari', parola))!;

  /// Drive yedeğine eklenecek şifreli kopyayı yeniler. [an] hangi değişikliğe
  /// ait olduğudur.
  static Future<void> onemliYedekYaz(String anahtar, String metin, int an) =>
      _kanal.invokeMethod('onemliYedekYaz', {
        'anahtar': anahtar,
        'metin': metin,
        'an': an,
      });

  static Future<void> onemliYedekSil() => _kanal.invokeMethod('onemliYedekSil');

  /// Kopyanın ait olduğu değişikliğin anı, kopya yoksa null.
  static Future<int?> onemliYedekAni() =>
      _kanal.invokeMethod<int>('onemliYedekAni');

  /// Parola yanlışsa null döner.
  static Future<String?> parolaylaCoz(String parola, String kutu) => _kanal
      .invokeMethod<String>('parolaylaCoz', {'parola': parola, 'kutu': kutu});

  /// Ekran görüntüsünü ve son uygulamalardaki önizlemeyi kapatır.
  static Future<void> gizliEkran(bool gizli) =>
      _kanal.invokeMethod('gizliEkran', gizli);

  static Future<void> gizliKopyala(String metin) =>
      _kanal.invokeMethod('gizliKopyala', metin);

  /// Seçilen dosya .zip ise içindeki sohbet metnini geçici dosyaya çıkarır,
  /// değilse aynı yolu döndürür. Metin değilse [PlatformException].
  static Future<String> sohbetMetni(String yol) async =>
      (await _kanal.invokeMethod<String>('sohbetMetni', yol))!;

  /// Kenarda'yı arkaya alır, paylaşılan uygulamaya geri dönülür.
  static Future<void> arkayaGec() => _kanal.invokeMethod('arkayaGec');
}
