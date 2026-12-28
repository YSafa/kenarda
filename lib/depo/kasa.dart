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
  });

  factory OnemliKayit.jsondan(Map<String, Object?> j) => OnemliKayit(
    id: j['id']! as int,
    baslik: j['baslik']! as String,
    metin: j['metin']! as String,
    tarih: j['tarih']! as int,
  );

  final int id;
  final String baslik;
  final String metin;

  /// Eklendiği an, milisaniye.
  final int tarih;

  Map<String, Object?> toJson() => {
    'id': id,
    'baslik': baslik,
    'metin': metin,
    'tarih': tarih,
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
  Kasa({this.simdi = DateTime.now});

  final DateTime Function() simdi;

  List<OnemliKayit>? _kayitlar;
  var _degisti = 0;
  Future<void>? _acilis;

  bool get acik => _kayitlar != null;

  /// En yeni kayıt üstte.
  List<OnemliKayit> get kayitlar => [...?_kayitlar?.reversed];

  /// Son parolalı yedekten ([yedek], milisaniye) sonra değişiklik oldu.
  bool yedekEksik(String? yedek) =>
      (_kayitlar?.isNotEmpty ?? false) &&
      _degisti > (int.tryParse(yedek ?? '') ?? -1);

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
      _kayitlar = _listeden(j['kayitlar'] as List? ?? const []);
    } on Object {
      // İçeriğin kendisi hata yazısına girmesin.
      Sistem.kasaKilitle().ignore();
      throw const KasaHatasi(KasaSorunu.bozuk);
    }
    notifyListeners();
  }

  void kilitle() {
    if (!acik) return;
    _kayitlar = null;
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

  Future<void> sil(int id) async =>
      _yaz(_acikKayitlar.where((k) => k.id != id).toList());

  /// Yedek dosyasına konacak metin.
  String disaVer() => jsonEncode({
    'surum': 1,
    'kayitlar': _acikKayitlar,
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
    final sonuc = [..._acikKayitlar];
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
  Future<void> _yaz(List<OnemliKayit> yeni, {int? degisti}) async {
    final an = degisti ?? simdi().millisecondsSinceEpoch;
    final metin = jsonEncode({
      'surum': 1,
      'degisti': an,
      'kayitlar': yeni,
    }, toEncodable: (k) => (k! as OnemliKayit).toJson());
    await _dene(() => Sistem.kasaYaz(metin));
    // Yazarken kilitlendiyse kilitli kalır.
    if (!acik) return;
    _kayitlar = yeni;
    _degisti = an;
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
