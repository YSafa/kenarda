import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'gemini.dart';

/// API anahtarının durduğu yer.
abstract interface class AnahtarDeposu {
  Future<String?> oku();
  Future<void> yaz(String? anahtar);
}

/// Android Keystore ile şifreli saklar. Otomatik yedeğe girmez: yedek
/// yalnızca kenarda.db dosyasını alır (yedek_kurallari.xml).
class GuvenliAnahtarDeposu implements AnahtarDeposu {
  const GuvenliAnahtarDeposu();

  static const _depo = FlutterSecureStorage();
  static const _ad = 'gemini_api_anahtari';

  @override
  Future<String?> oku() => _depo.read(key: _ad);

  @override
  Future<void> yaz(String? anahtar) => anahtar == null
      ? _depo.delete(key: _ad)
      : _depo.write(key: _ad, value: anahtar);
}

/// Ayarlar ekranının kullandığı anahtar durumu. Anahtarın kendisini vermez.
class AnahtarYoneticisi extends ChangeNotifier {
  AnahtarYoneticisi(this._depo, this._yorumlayici);

  final AnahtarDeposu _depo;
  final Yorumlayici _yorumlayici;

  /// Anahtar kaydedilince bekleyen özetleri başlatır.
  Future<void> Function()? kaydedildi;

  var _kayitli = false;
  bool get kayitli => _kayitli;

  Future<void> yukle() async {
    _kayitli = await _depo.oku() != null;
    notifyListeners();
  }

  /// Dener, çalışıyorsa kaydeder. Sorun varsa açıklamasını döndürür.
  Future<String?> kaydet(String anahtar) async {
    final temiz = anahtar.trim();
    if (temiz.isEmpty) return 'Anahtarı yapıştır.';
    try {
      await _yorumlayici.anahtariDene(temiz);
    } on AnahtarGecersiz {
      return 'Google bu anahtarı kabul etmedi. Eksiksiz kopyaladığından emin ol.';
    } on YorumGecici catch (h) {
      return h.internetYok
          ? 'İnternet yok, anahtar denenemedi.'
          : 'Gemini şu an yanıt vermiyor, biraz sonra yeniden dene.';
    } on GunlukSinirDoldu {
      // Anahtar geçerli, yalnızca bugünkü hakkı bitmiş.
    } on YorumKalici catch (h) {
      return h.neden;
    }
    await _depo.yaz(temiz);
    _kayitli = true;
    notifyListeners();
    await kaydedildi?.call();
    return null;
  }

  Future<void> sil() async {
    await _depo.yaz(null);
    _kayitli = false;
    notifyListeners();
  }
}

class AnahtarKapsami extends InheritedNotifier<AnahtarYoneticisi> {
  const AnahtarKapsami({
    super.key,
    required AnahtarYoneticisi yonetici,
    required super.child,
  }) : super(notifier: yonetici);

  static AnahtarYoneticisi of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AnahtarKapsami>()!.notifier!;
}
