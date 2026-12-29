import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'depo/depo.dart';
import 'depo/modeller.dart';
import 'yorum/hassas.dart';

/// Gece yarısından dakika: 19.00.
const varsayilanHatirlatma = 19 * 60;

const hatirlatmaDosyasi = 'hatirlatma.json';

/// Hatırlatma saati, gece yarısından dakika. Kapalıysa null.
int? hatirlatmaSaati(Depo depo) => switch (depo.ayar(Ayar.hatirlatma)) {
  null => varsayilanHatirlatma,
  'kapali' => null,
  final s => int.tryParse(s) ?? varsayilanHatirlatma,
};

/// "Yarın", "3 gün sonra", "2 hafta sonra".
String gunYazisi(int gun) => gun == 1
    ? 'Yarın'
    : gun % 7 == 0 && gun <= 28
    ? '${gun ~/ 7} hafta sonra'
    : '$gun gün sonra';

/// "3 gün, 1 hafta ve 2 hafta sonra"; boşsa "Hatırlatma yok".
String gunlerYazisi(List<int> gunler) {
  if (gunler.isEmpty) return 'Hatırlatma yok';
  final yazilar = [for (final g in gunler) gunYazisi(g)];
  if (yazilar.length == 1) return yazilar.single;
  final kisa = [
    for (final y in yazilar.take(yazilar.length - 1))
      y.replaceFirst(' sonra', ''),
  ];
  return '${kisa.join(', ')} ve ${yazilar.last.toLowerCase()}';
}

const _aylar = [
  'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', //
  'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
];
const _gunler = [
  'Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', //
  'Cuma', 'Cumartesi', 'Pazar',
];

/// "1 Ocak Cuma"
String tarihYazisi(DateTime t) =>
    '${t.day} ${_aylar[t.month - 1]} ${_gunler[t.weekday - 1]}';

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
      for (final gun in n.hatirlatmaGunleri) {
        if (gun.isBefore(bugun)) continue;
        (gunler[gun] ??= []).add({
          'id': n.id,
          'baslik': _bildirimBasligi(n),
          'gun': n.bekledigiGun(gun),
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
