import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'depo/depo.dart';
import 'depo/modeller.dart';
import 'yorum/hassas.dart';

/// Bir not kaçıncı günlerinde hatırlatılır.
const hatirlatmaGunleri = [3, 10];

/// Gece yarısından dakika: 19.00.
const varsayilanHatirlatma = 19 * 60;

const hatirlatmaDosyasi = 'hatirlatma.json';

/// Hatırlatma saati, gece yarısından dakika. Kapalıysa null.
int? hatirlatmaSaati(Depo depo) => switch (depo.ayar(Ayar.hatirlatma)) {
  null => varsayilanHatirlatma,
  'kapali' => null,
  final s => int.tryParse(s) ?? varsayilanHatirlatma,
};

String saatYazisi(int dakika) =>
    '${'${dakika ~/ 60}'.padLeft(2, '0')}.${'${dakika % 60}'.padLeft(2, '0')}';

/// Hangi gün hangi notların hatırlatılacağı. Bugün de listededir; saati
/// geçmişse gösterilip gösterilmeyeceğine Hatirlatma.kt karar verir.
Map<String, Object?> hatirlatmaPlani(Depo depo) {
  final dakika = hatirlatmaSaati(depo);
  final simdi = depo.simdi();
  final bugun = DateTime(simdi.year, simdi.month, simdi.day);
  final gunler = <DateTime, List<Map<String, Object?>>>{};
  if (dakika != null) {
    for (final n in depo.notlar) {
      if (n.durum != Durum.bakilacak || n.konuBekliyor) continue;
      final t = n.durumTarihi;
      for (final g in hatirlatmaGunleri) {
        final gun = DateTime(t.year, t.month, t.day + g);
        if (gun.isBefore(bugun)) continue;
        (gunler[gun] ??= []).add({
          'id': n.id,
          'baslik': _bildirimBasligi(n),
          'gun': g,
        });
      }
    }
  }
  final sirali = gunler.keys.toList()..sort();
  return {
    'gunler': [
      for (final g in sirali)
        {
          'an': DateTime(
            g.year,
            g.month,
            g.day,
            dakika! ~/ 60,
            dakika % 60,
          ).millisecondsSinceEpoch,
          'notlar': gunler[g],
        },
    ],
  };
}

/// Hassas bilgi görünen notun başlığı bildirime ve dosyaya yazılmaz.
String _bildirimBasligi(Not n) {
  if (hassasBilgi('${n.baslik}\n${n.metin}\n${n.gorunenBaslik}') != null) {
    return '';
  }
  final b = n.gorunenBaslik;
  return b.length > 120 ? '${b.substring(0, 119)}…' : b;
}

/// Planı [klasor] içine yazar. İçerik aynıysa dokunmaz ve false döner.
Future<bool> hatirlatmaYaz(Depo depo, String klasor) async {
  final dosya = File('$klasor/$hatirlatmaDosyasi');
  final yeni = jsonEncode(hatirlatmaPlani(depo));
  if (dosya.existsSync() && await dosya.readAsString() == yeni) return false;
  // Yarım yazılmış dosya okunmasın diye önce yanına yazılır.
  final gecici = File('${dosya.path}.yeni');
  await gecici.writeAsString(yeni, flush: true);
  await gecici.rename(dosya.path);
  return true;
}

/// Notlar değiştikçe planı yeniler ve alarmı kurdurur. Arka arkaya gelen
/// değişikliklerde yazmalar üst üste binmez.
class HatirlatmaServisi {
  HatirlatmaServisi(this.depo, this.klasor, this.kur);

  final Depo depo;
  final String klasor;
  final Future<void> Function() kur;

  var _calisiyor = false;
  var _yeniden = false;

  void basla() {
    depo.addListener(yenile);
    yenile(hepKur: true);
  }

  Future<void> yenile({bool hepKur = false}) async {
    if (_calisiyor) {
      _yeniden = true;
      return;
    }
    _calisiyor = true;
    try {
      var ilk = hepKur;
      do {
        _yeniden = false;
        if (await hatirlatmaYaz(depo, klasor) || ilk) await kur();
        ilk = false;
      } while (_yeniden);
    } on Exception catch (hata, iz) {
      // Hatırlatma kurulamazsa notlar etkilenmesin.
      FlutterError.reportError(FlutterErrorDetails(exception: hata, stack: iz));
    } finally {
      _calisiyor = false;
    }
  }
}
