import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../sistem.dart';

class OnemliKayit {
  const OnemliKayit({
    required this.id,
    required this.baslik,
    required this.metin,
    required this.tarih,
    this.silindi,
  });

  factory OnemliKayit.jsondan(Map<String, Object?> j) => OnemliKayit(
    id: j['id']! as int,
    baslik: j['baslik']! as String,
    metin: j['metin']! as String,
    tarih: j['tarih']! as int,
    silindi: j['silindi'] as int?,
  );

  final int id;
  final String baslik;
  final String metin;

  /// Eklendiği an, milisaniye.
  final int tarih;

  /// Son silinenler'e atıldığı an, milisaniye. Silinmediyse boş.
  final int? silindi;

  OnemliKayit _silinme(int? an) => OnemliKayit(
    id: id,
    baslik: baslik,
    metin: metin,
    tarih: tarih,
    silindi: an,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'baslik': baslik,
    'metin': metin,
    'tarih': tarih,
    'silindi': ?silindi,
  };
}

/// Android tarafındaki hata kodları (Kasa.kt), adlar değiştirilmemeli.
enum KasaSorunu {
  vazgecildi('Kilit açılmadı.'),
  kilitYok(
    'Telefonunda ekran kilidi yok. Önce telefonun ayarlarından PIN, desen veya '
    'parola koy.',
  ),
  desteklenmiyor('Bu bölüm Android 11 ve üstünde çalışır.'),
  cokDeneme(
    'Çok fazla deneme yapıldı. Telefonunu PIN ile kilitleyip aç, biraz sonra '
    'yeniden dene.',
  ),
  anahtarYok(
    'Kayıtların anahtarı telefondan silinmiş. Android, ekran kilidi kapatılınca '
    'bunu yapar.\n\nÖnce telefonu yeniden başlatıp dene. Yine açılmazsa bu '
    'kayıtlar kurtarılamaz: sıfırla, parolalı yedeğin varsa Ayarlar\'dan geri '
    'yükle.',
  ),
  bozuk(
    'Kayıt dosyası okunamıyor.\n\nÖnce telefonu yeniden başlatıp dene. Yine '
    'açılmazsa sıfırla, parolalı yedeğin varsa Ayarlar\'dan geri yükle.',
  ),
  hata('Kilit açılamadı. Biraz sonra yeniden dene.');

  const KasaSorunu(this.yazi);

  final String yazi;

  /// Kayıtlar bir daha açılamayabilir, sıfırlama önerilir.
  bool get kayip => this == anahtarYok || this == bozuk;
}

class KasaHatasi implements Exception {
  const KasaHatasi(this.sorun);

  final KasaSorunu sorun;
}

/// Önemli kayıtları. Kilit açıkken [kayitlar] doludur, kilitlenince silinir.
/// Şifreleme ve parmak izi Android tarafındadır (Kasa.kt).
class Kasa extends ChangeNotifier {
  Kasa({this.simdi = DateTime.now, this.saklamaGunu});

  final DateTime Function() simdi;

  /// Silinen kayıt kaç gün saklanır, verilmezse 30.
  final int Function()? saklamaGunu;

  List<OnemliKayit>? _kayitlar;
  var _degisti = 0;

  /// Yedek parolasından türetilen anahtar. Kasanın içinde şifreli saklanır,
  /// Drive yedeği kapalıysa null.
  String? _yedekAnahtari;

  /// Şifreli kopya hangi değişikliğe ait, bkz. [yedekGuncel].
  int? _yedekAni;
  Future<void>? _acilis;

  bool get acik => _kayitlar != null;

  /// Kayıtlar parolayla şifrelenip Drive'daki not yedeğine ekleniyor.
  bool get yedekAcik => _yedekAnahtari != null;

  /// Son değişiklik şifreli kopyaya girdi.
  bool get yedekGuncel => _yedekAni == _degisti;

  /// En yeni kayıt üstte.
  List<OnemliKayit> get kayitlar => [
    for (final k in _hepsi.reversed)
      if (k.silindi == null) k,
  ];

  /// Silinip henüz kalıcı gitmemiş kayıtlar. Şifreli dosyada dururlar.
  List<OnemliKayit> get silinenler => [
    for (final k in _hepsi)
      if (k.silindi != null) k,
  ]..sort((a, b) => b.silindi! - a.silindi!);

  List<OnemliKayit> get _hepsi => _kayitlar ?? const [];

  /// Son parolalı yedekten ([yedek], milisaniye) sonra değişiklik oldu.
  bool yedekEksik(String? yedek) =>
      kayitlar.isNotEmpty && _degisti > (int.tryParse(yedek ?? '') ?? -1);

  /// Kilitliyse parmak izi sorar. Açılamazsa [KasaHatasi].
  Future<void> ac() async {
    if (acik) return;
    await (_acilis ??= _ac().whenComplete(() => _acilis = null));
  }

  Future<void> _ac() async {
    final metin = await _dene(Sistem.kasaAc);
    try {
      final j = metin.isEmpty
          ? const <String, Object?>{}
          : (jsonDecode(metin) as Map).cast<String, Object?>();
      _degisti = j['degisti'] as int? ?? 0;
      _yedekAnahtari = j['yedek'] as String?;
      _kayitlar = _listeden(j['kayitlar'] as List? ?? const []);
    } on Object {
      // İçeriğin kendisi hata yazısına girmesin.
      Sistem.kasaKilitle().ignore();
      throw const KasaHatasi(KasaSorunu.bozuk);
    }
    await _suresiDolanlariSil();
    if (yedekAcik) await _yarimYedegiTamamla();
    notifyListeners();
  }

  Future<void> _suresiDolanlariSil() async {
    final sinir = simdi()
        .subtract(Duration(days: saklamaGunu?.call() ?? 30))
        .millisecondsSinceEpoch;
    final kalan = [
      for (final k in _hepsi)
        if ((k.silindi ?? sinir) >= sinir) k,
    ];
    if (kalan.length == _hepsi.length) return;
    try {
      await _yaz(kalan, degisti: _degisti);
    } on KasaHatasi {
      // Yazılamazsa sonraki açılışta yeniden denenir.
    }
  }

  /// Kopya geride kaldıysa (yazılırken uygulama kapandıysa) yeniden yazar.
  Future<void> _yarimYedegiTamamla() async {
    try {
      _yedekAni = await Sistem.onemliYedekAni();
    } on PlatformException {
      _yedekAni = null;
    }
    if (acik && !yedekGuncel) await _kopyayiYaz();
  }

  /// Başarısız olursa kayıtlar etkilenmez, [yedekGuncel] false kalır ve
  /// sonraki açılışta yeniden denenir.
  Future<void> _kopyayiYaz() async {
    final (anahtar, an) = (_yedekAnahtari, _degisti);
    if (anahtar == null || !acik) return;
    try {
      await Sistem.onemliYedekYaz(anahtar, disaVer(), an);
      _yedekAni = an;
    } on PlatformException {
      _yedekAni = null;
    }
  }

  /// Drive yedeğini açar veya parolasını değiştirir. Kopya hazırlanamadıysa
  /// false döner.
  Future<bool> yedekAc(String parola) async {
    final anahtar = await _dene(() => Sistem.yedekAnahtari(parola));
    await ac();
    await _yaz(_acikKayitlar, degisti: _degisti, yedek: (anahtar: anahtar));
    return yedekGuncel;
  }

  Future<void> yedekKapat() async {
    await _yaz(_acikKayitlar, degisti: _degisti, yedek: (anahtar: null));
    await _dene(Sistem.onemliYedekSil);
  }

  void kilitle() {
    if (!acik) return;
    _kayitlar = null;
    _yedekAnahtari = null;
    _yedekAni = null;
    Sistem.kasaKilitle().ignore();
    notifyListeners();
  }

  /// Kilitliyse açar, [is_] bitince yeniden kilitler.
  Future<T> acipYap<T>(Future<T> Function() is_) async {
    final acikti = acik;
    await ac();
    try {
      return await is_();
    } finally {
      if (!acikti) kilitle();
    }
  }

  Future<void> ekle({required String baslik, required String metin}) async =>
      _yaz([..._acikKayitlar, _yeni(_acikKayitlar, baslik, metin)]);

  Future<void> duzenle(
    int id, {
    required String baslik,
    required String metin,
  }) async => _yaz([
    for (final k in _acikKayitlar)
      k.id == id
          ? OnemliKayit(
              id: id,
              baslik: baslik.trim(),
              metin: metin.trim(),
              tarih: k.tarih,
            )
          : k,
  ]);

  /// Son silinenler'e atar.
  Future<void> sil(int id) => _silinmeYaz(id, simdi().millisecondsSinceEpoch);

  Future<void> geriGetir(int id) => _silinmeYaz(id, null);

  Future<void> _silinmeYaz(int id, int? an) async =>
      _yaz([for (final k in _acikKayitlar) k.id == id ? k._silinme(an) : k]);

  Future<void> kaliciSil(int id) async =>
      _yaz(_acikKayitlar.where((k) => k.id != id).toList());

  /// Yedek dosyasına konacak metin.
  String disaVer() => jsonEncode({
    'surum': 1,
    'kayitlar': [..._acikKayitlar.where((k) => k.silindi == null)],
  }, toEncodable: (k) => (k! as OnemliKayit).toJson());

  /// [disaVer] metnindeki eksik kayıtları ekler, var olana dokunmaz.
  /// Eklenen sayısını döndürür.
  Future<int> iceAl(String metin) async {
    final List<OnemliKayit> gelen;
    try {
      gelen = _listeden((jsonDecode(metin) as Map)['kayitlar']! as List);
    } on Object {
      throw const KasaHatasi(KasaSorunu.bozuk);
    }
    // Dosyadan geri gelen kayıt Son silinenler'de de duruyorsa oradan kalkar.
    final sonuc = [
      for (final k in _acikKayitlar)
        if (k.silindi == null ||
            !gelen.any((g) => g.baslik == k.baslik && g.metin == k.metin))
          k,
    ];
    final once = sonuc.length;
    for (final k in gelen) {
      if (sonuc.any((v) => v.baslik == k.baslik && v.metin == k.metin)) {
        continue;
      }
      sonuc.add(_yeni(sonuc, k.baslik, k.metin, tarih: k.tarih));
    }
    if (sonuc.length > once) {
      // Hepsi dosyadan geldiyse zaten yedeklidir.
      await _yaz(sonuc, degisti: once == 0 ? 0 : null);
    }
    return sonuc.length - once;
  }

  /// Açılamayan kayıtları siler, bölüm boş olarak baştan başlar.
  Future<void> sifirla() async {
    await _dene(Sistem.kasaSil);
    kilitle();
  }

  List<OnemliKayit> get _acikKayitlar =>
      _kayitlar ?? (throw const KasaHatasi(KasaSorunu.vazgecildi));

  OnemliKayit _yeni(
    List<OnemliKayit> liste,
    String baslik,
    String metin, {
    int? tarih,
  }) => OnemliKayit(
    id: liste.fold(0, (a, k) => k.id > a ? k.id : a) + 1,
    baslik: baslik.trim(),
    metin: metin.trim(),
    tarih: tarih ?? simdi().millisecondsSinceEpoch,
  );

  static List<OnemliKayit> _listeden(List<Object?> l) => [
    for (final k in l) OnemliKayit.jsondan((k! as Map).cast()),
  ];

  /// Önce telefona yazar; yazılamazsa ekrandaki liste değişmez.
  /// [yedek] verilirse yedek anahtarını da değiştirir.
  Future<void> _yaz(
    List<OnemliKayit> yeni, {
    int? degisti,
    ({String? anahtar})? yedek,
  }) async {
    final anahtar = yedek == null ? _yedekAnahtari : yedek.anahtar;
    final an = degisti ?? simdi().millisecondsSinceEpoch;
    final metin = jsonEncode({
      'surum': 1,
      'degisti': an,
      'yedek': ?anahtar,
      'kayitlar': yeni,
    }, toEncodable: (k) => (k! as OnemliKayit).toJson());
    await _dene(() => Sistem.kasaYaz(metin));
    // Yazarken kilitlendiyse kilitli kalır.
    if (!acik) return;
    _kayitlar = yeni;
    _degisti = an;
    _yedekAnahtari = anahtar;
    await _kopyayiYaz();
    notifyListeners();
  }

  Future<T> _dene<T>(Future<T> Function() islem) async {
    try {
      return await islem();
    } on PlatformException catch (h) {
      // Android tarafı kilitlendiyse burası da kilitlenir.
      if (h.code == 'kilitli') {
        kilitle();
        throw const KasaHatasi(KasaSorunu.vazgecildi);
      }
      throw KasaHatasi(
        KasaSorunu.values.asNameMap()[h.code] ?? KasaSorunu.hata,
      );
    }
  }
}

class KasaKapsami extends InheritedNotifier<Kasa> {
  const KasaKapsami({super.key, required Kasa kasa, required super.child})
    : super(notifier: kasa);

  static Kasa of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KasaKapsami>()!.notifier!;

  /// Değişiklikleri dinlemeden okur, düğme işlerinde kullanılır.
  static Kasa oku(BuildContext context) =>
      context.getInheritedWidgetOfExactType<KasaKapsami>()!.notifier!;
}
