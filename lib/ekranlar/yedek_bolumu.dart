import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import '../depo/aktarma.dart';
import '../depo/depo.dart';
import '../depo/kasa.dart';
import '../parcalar.dart';
import '../sistem.dart';
import '../tema.dart';
import 'parola.dart';

/// Otomatik yedek çalışmıyorsa nedeni, yolundaysa null.
String? yedekSorunu(YedekYeri yer, DateTime simdi) {
  if (!yer.izin) {
    return 'Yedek dosyana erişim kalkmış. Yedek yerini yeniden seç.';
  }
  if (yer.azaldi) {
    return 'Notların birden azaldığı için otomatik yedek durdu, eski yedeğin '
        '(${yer.notSayisi} not) korunuyor. Doğruysa "Şimdi yedekle"ye bas.';
  }
  final gun = yer.bekliyor == null ? 0 : simdi.difference(yer.bekliyor!).inDays;
  if (gun >= 3) {
    return '$gun gündür yedek alınamıyor. İnternetini kontrol et, yedek '
        'dosyan silindiyse yerini yeniden seç.';
  }
  return null;
}

/// Ayarlar'daki yedek bölümü: boyut, dosyaya aktarma, dosyadan geri yükleme.
class YedekBolumu extends StatefulWidget {
  const YedekBolumu({super.key, this.fabrika});

  /// Testlerde verilir, uygulamada telefonun SQLite'ı kullanılır.
  final DatabaseFactory? fabrika;

  @override
  State<YedekBolumu> createState() => _YedekBolumuState();
}

class _YedekBolumuState extends State<YedekBolumu> {
  int? _boyut;
  YedekYeri? _yer;
  YedekYeri? _ekYeri;
  String? _haber;
  var _mesgul = false;

  @override
  void initState() {
    super.initState();
    _boyutuOku();
  }

  Future<void> _boyutuOku() async {
    final boyut = await DepoKapsami.oku(context).boyut();
    final yer = await Sistem.yedekYeriDurumu();
    final ekYeri = await Sistem.ekYedekDurumu();
    if (mounted) {
      setState(() {
        _boyut = boyut;
        _yer = yer;
        _ekYeri = ekYeri;
      });
    }
  }

  /// Dosyayı kullanıcının Drive'ında oluşturur ve ilk yedeği yazar.
  Future<String?> _yerSec() async {
    if (!await Sistem.yedekYeriSec('kenarda-yedek.kenarda')) return null;
    // İlk yazma başarısız olsa da seçilen yer görünsün.
    await _boyutuOku();
    return _yereYaz();
  }

  /// Seçilen yerdeki dosyayı günceller. Notlar birden azaldıysa önce sorar,
  /// sağlam yedeğin üstüne boş dosya yazılmasın.
  Future<String?> _yereYaz() async {
    final sayi = DepoKapsami.oku(context).notlar.length;
    if (!await Sistem.simdiYedekle()) {
      final yer = await Sistem.yedekYeriDurumu();
      if (yer == null || !mounted) return null;
      final onay = await onaySor(
        context,
        baslik: 'Eski yedeğin üstüne yazılsın mı?',
        aciklama:
            'Yedekte ${yer.notSayisi} not var, telefonda $sayi. Emin değilsen '
            'vazgeç, önce dosyadan geri yükle.',
        onay: 'Üstüne yaz',
      );
      if (!onay) {
        await _boyutuOku();
        return null;
      }
      await Sistem.simdiYedekle(zorla: true);
    }
    await _boyutuOku();
    return '$sayi not yedeklendi ve kontrol edildi.';
  }

  Future<String?> _yeriKapat() async {
    final onay = await onaySor(
      context,
      baslik: 'Otomatik yedek kapansın mı?',
      aciklama: 'Yedek dosyan silinmez, ama artık güncellenmez.',
      onay: 'Kapat',
    );
    if (!onay) return null;
    await Sistem.yedekYeriKapat();
    await _boyutuOku();
    return 'Otomatik yedek kapandı.';
  }

  /// Aynı anda tek iş yapar, sonucu ekrana yazar. Haber null ise vazgeçilmiştir.
  Future<void> _calistir(Future<String?> Function() islem) async {
    if (_mesgul) return;
    setState(() {
      _mesgul = true;
      _haber = null;
    });
    String? haber;
    try {
      haber = await islem();
    } on GecersizYedek catch (h) {
      haber = h.neden;
    } on KasaHatasi catch (h) {
      haber = '${h.sorun.yazi} İşlem tamamlanmadı.';
    } on PlatformException {
      haber = 'Dosyaya ulaşılamadı. Başka bir yer seçip yeniden dene.';
    } on FileSystemException {
      haber = 'Dosyaya ulaşılamadı. Telefonda yer kalmamış olabilir.';
    } on DatabaseException {
      haber = 'İşlem yapılamadı, notlarına dokunulmadı.';
    } finally {
      if (mounted) {
        setState(() {
          _mesgul = false;
          _haber = haber;
        });
      }
    }
  }

  Future<String?> _aktar() async {
    final depo = DepoKapsami.oku(context);
    final kasa = KasaKapsami.oku(context);
    // Kayıtların okunduğu an: sonraki değişiklik yedeksiz sayılır.
    final an = '${depo.simdi().millisecondsSinceEpoch}';
    ({String kutu, int sayi})? onemli;
    if (await Sistem.kasaVar()) {
      if (!mounted) return null;
      final parolali = await alttanSec<bool>(
        context,
        baslik: 'Önemli kayıtlar da eklensin mi?',
        aciklama:
            'Belirleyeceğin parolayla şifrelenir. Parolayı unutursan bu '
            'kayıtlar dosyadan açılamaz, parolayı kimse sıfırlayamaz.',
        secenekler: (sec) => [
          GenisDugme('Parolayla ekle', onTap: () => sec(true)),
          GenisDugme(
            'Yalnızca normal notlar',
            koyu: true,
            onTap: () => sec(false),
          ),
        ],
      );
      if (parolali == null || !mounted) return null;
      if (parolali) {
        final parola = await yeniParolaSor(context);
        if (parola == null) return null;
        onemli = await kasa.acipYap(() async {
          final sayi = kasa.kayitlar.length;
          if (sayi == 0) return null;
          final kutu = await Sistem.parolaylaSifrele(parola, kasa.disaVer());
          return (kutu: kutu, sayi: sayi);
        });
      }
    }
    final dosya = await yedekHazirla(
      depo,
      await Sistem.geciciKlasor(),
      fabrika: widget.fabrika,
      onemli: onemli?.kutu,
    );
    try {
      final yazildi = await Sistem.dosyaKaydet(
        ad: yedekDosyaAdi(depo.simdi()),
        yol: dosya.path,
      );
      if (!yazildi) return null;
      if (onemli != null) await depo.ayarYaz(Ayar.onemliYedek, an);
      return '${depo.notlar.length} not${onemli == null ? '' : ' ve ${onemli.sayi} önemli kayıt'} '
          'dosyaya aktarıldı ve kontrol edildi.';
    } finally {
      geciciyiSil(dosya.path);
    }
  }

  Future<String?> _geriYukle() async {
    final depo = DepoKapsami.oku(context);
    final yol = await Sistem.dosyaSec();
    if (yol == null) return null;
    if (await zipMi(yol)) return _ekleriGeriYukle(depo, yol);
    return yedegiAc(widget.fabrika ?? databaseFactory, yol, (kaynak) async {
      final haber = await _notlariYukle(depo, kaynak);
      final kutu = await onemliKutusu(kaynak);
      if (haber == null || kutu == null || !mounted) return haber;
      return '$haber ${await _onemlileriYukle(kutu)}';
    });
  }

  Future<String> _ekleriGeriYukle(Depo depo, String yol) async {
    try {
      final sayi = await Sistem.ekleriGeriYukle(yol, depo.ekDosyalari);
      if (sayi > 0) return '$sayi ek geri yüklendi.';
      return depo.ekDosyalari.isEmpty
          ? 'Notlarında ek yok. Önce not yedeğini, sonra ek yedeğini yükle.'
          : 'Dosyadaki eklerin hepsi zaten burada ya da notları yok.';
    } finally {
      geciciyiSil(yol);
    }
  }

  Future<String?> _ekYeriSec() async {
    if (!await Sistem.ekYedekYeriSec('kenarda-ekler.zip')) return null;
    await _boyutuOku();
    return _ekleriYaz();
  }

  Future<String?> _ekleriYaz() async {
    if (!await Sistem.ekleriSimdiYedekle()) {
      final yer = await Sistem.ekYedekDurumu();
      if (yer == null || !mounted) return null;
      final onay = await onaySor(
        context,
        baslik: 'Eski ek yedeğinin üstüne yazılsın mı?',
        aciklama:
            'Yedekte ${yer.notSayisi} ek var, telefonda çok daha az. Emin '
            'değilsen vazgeç, önce dosyadan geri yükle.',
        onay: 'Üstüne yaz',
      );
      if (!onay) {
        await _boyutuOku();
        return null;
      }
      await Sistem.ekleriSimdiYedekle(zorla: true);
    }
    await _boyutuOku();
    return 'Ekler yedeklendi ve kontrol edildi.';
  }

  Future<String?> _ekYeriniKapat() async {
    final onay = await onaySor(
      context,
      baslik: 'Ek yedeği kapansın mı?',
      aciklama: 'Yedek dosyan silinmez, ama artık güncellenmez.',
      onay: 'Kapat',
    );
    if (!onay) return null;
    await Sistem.ekYedekKapat();
    await _boyutuOku();
    return 'Ek yedeği kapandı.';
  }

  Future<String> _onemlileriYukle(String kutu) async {
    const yuklenmedi = 'Önemli kayıtlar yüklenmedi.';
    final kasa = KasaKapsami.oku(context);
    String? kayitlar;
    for (String? hata; kayitlar == null; hata = 'Parola yanlış') {
      if (!mounted) return yuklenmedi;
      final parola = await yedekParolasiSor(context, hata: hata);
      if (parola == null) return yuklenmedi;
      try {
        kayitlar = await Sistem.parolaylaCoz(parola, kutu);
      } on PlatformException {
        return 'Dosyadaki Önemli kayıtlar bozuk, yüklenmedi.';
      }
    }
    try {
      final eklenen = await kasa.acipYap(() => kasa.iceAl(kayitlar!));
      return eklenen == 0
          ? 'Önemli kayıtların hepsi zaten burada.'
          : '$eklenen önemli kayıt eklendi.';
    } on KasaHatasi catch (h) {
      return '${h.sorun.yazi} $yuklenmedi';
    }
  }

  Future<String?> _notlariYukle(Depo depo, Database kaynak) async {
    final plan = await depo.iceAktar(kaynak, dene: true);
    if (plan.notSayisi == 0 && plan.konuSayisi == 0) {
      return 'Dosyadaki notların hepsi zaten burada.';
    }
    if (!mounted) return null;
    final onay = await onaySor(
      context,
      baslik: 'Geri yüklensin mi?',
      aciklama:
          '${_sayim(plan)} eklenecek.'
          '${plan.zatenVar > 0 ? ' ${plan.zatenVar} not zaten burada, atlanacak.' : ''}'
          ' Telefondaki notların silinmez.',
      onay: 'Geri yükle',
    );
    if (!onay) return null;
    final sonuc = await depo.iceAktar(kaynak);
    await _boyutuOku();
    return '${_sayim(sonuc)} eklendi.';
  }

  static String _an(DateTime t) {
    String iki(int n) => '$n'.padLeft(2, '0');
    return '${iki(t.day)}.${iki(t.month)} saat ${iki(t.hour)}.${iki(t.minute)}';
  }

  static String _sayim(AktarmaSonucu s) => [
    if (s.notSayisi > 0) '${s.notSayisi} not',
    if (s.konuSayisi > 0) '${s.konuSayisi} yeni konu',
  ].join(' ve ');

  @override
  Widget build(BuildContext context) {
    final ikincil = metinYazisi(15, 21).copyWith(color: Renkler.ikincil);
    final boyut = _boyut;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Yedek', style: metinYazisi(17, 24, kalin: true)),
        const SizedBox(height: 4),
        if (boyut != null && boyut >= yedekUyariSiniri)
          Text(
            'Notların ${boyutYazisi(boyut)} oldu. Android 25 MB\'tan sonra '
            'otomatik yedek almaz, arada bir dosyaya aktar.',
            style: ikincil.copyWith(color: Renkler.sari),
          )
        else
          Text(
            '${boyut == null ? '' : 'Notların ${boyutYazisi(boyut)} yer tutuyor. '}'
            'Android otomatik yedek alır, istersen kendin de dosyaya '
            'aktarabilirsin.',
            style: ikincil,
          ),
        const SizedBox(height: 4),
        Text(
          'Dosyada normal notların şifresizdir. Önemli kayıtlar yalnızca senin '
          'parolanla şifrelenip eklenir. Drive\'a da gitsinler istersen '
          'Önemli\'yi açıp "Drive\'a da yedekle"ye bas. API anahtarı dosyada '
          'yoktur.',
          style: ikincil,
        ),
        const SizedBox(height: 12),
        if (_yer case final yer?) ...[
          Text(
            [
              yer.drive ? 'Yedek dosyan Drive\'da.' : 'Yedek dosyan seçildi.',
              if (yer.izin && !yer.azaldi)
                'Not değişince, sen Kenarda\'dan çıkınca ve internet varken '
                    'kendiliğinden güncellenir. Android bazen yarım saat kadar '
                    'geciktirebilir.',
              if (yer.son case final son?)
                'Son yedek: ${_an(son)}, ${yer.notSayisi} not.',
            ].join(' '),
            style: ikincil,
          ),
          if (yedekSorunu(yer, DepoKapsami.oku(context).simdi())
              case final sorun?)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(sorun, style: ikincil.copyWith(color: Renkler.sari)),
            ),
          const SizedBox(height: 10),
          if (yer.izin) ...[
            GenisDugme(
              'Şimdi yedekle',
              koyu: true,
              onTap: () => _calistir(_yereYaz),
            ),
            const SizedBox(height: 10),
          ],
        ],
        GenisDugme(
          _yer == null ? 'Drive\'a otomatik yedekle' : 'Yedek yerini değiştir',
          koyu: true,
          onTap: () => _calistir(_yerSec),
        ),
        const SizedBox(height: 10),
        if (_yer != null) ...[
          GenisDugme(
            'Otomatik yedeği kapat',
            koyu: true,
            onTap: () => _calistir(_yeriKapat),
          ),
          const SizedBox(height: 10),
        ],
        GenisDugme('Dosyaya aktar', koyu: true, onTap: () => _calistir(_aktar)),
        const SizedBox(height: 10),
        GenisDugme(
          'Dosyadan geri yükle',
          koyu: true,
          onTap: () => _calistir(_geriYukle),
        ),
        if (DepoKapsami.of(context).ekDosyalari case final ekler
            when ekler.isNotEmpty || _ekYeri != null) ...[
          const SizedBox(height: 20),
          Text('Eklerin yedeği', style: metinYazisi(17, 24, kalin: true)),
          const SizedBox(height: 4),
          Text(
            [
              'Notlarında ${ekler.length} ek var. Görüntü ve dosyalar not '
                  'yedeğine girmez.',
              if (_ekYeri case final yer?) ...[
                if (yer.izin && !yer.azaldi)
                  'Ayrı bir dosyaya günde bir kez, yalnızca Wi-Fi\'da '
                      'kendiliğinden yazılır.',
                if (yer.son case final son?)
                  'Son yedek: ${_an(son)}, ${yer.notSayisi} ek.',
              ] else
                'Drive\'da bir yer seçersen günde bir kez, Wi-Fi\'da yedeklenir.',
            ].join(' '),
            style: ikincil,
          ),
          if (_ekYeri case final yer? when !yer.izin || yer.azaldi) ...[
            const SizedBox(height: 6),
            Text(
              yer.azaldi
                  ? 'Ekler birden azaldığı için yedek durdu, eskisi korunuyor. '
                        'Doğruysa "Ekleri şimdi yedekle"ye bas.'
                  : 'Ek yedeğine erişim kalkmış, yerini yeniden seç.',
              style: ikincil.copyWith(color: Renkler.sari),
            ),
          ],
          const SizedBox(height: 10),
          if (_ekYeri?.izin ?? false) ...[
            GenisDugme(
              'Ekleri şimdi yedekle',
              koyu: true,
              onTap: () => _calistir(_ekleriYaz),
            ),
            const SizedBox(height: 10),
          ],
          GenisDugme(
            _ekYeri == null
                ? 'Ekleri Drive\'a yedekle'
                : 'Ek yedeğinin yerini değiştir',
            koyu: true,
            onTap: () => _calistir(_ekYeriSec),
          ),
          if (_ekYeri != null) ...[
            const SizedBox(height: 10),
            GenisDugme(
              'Ek yedeğini kapat',
              koyu: true,
              onTap: () => _calistir(_ekYeriniKapat),
            ),
          ],
        ],
        if (_haber case final haber?)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Semantics(
              liveRegion: true,
              child: Text(
                haber,
                style: metinYazisi(
                  15,
                  21,
                  kalin: true,
                ).copyWith(color: Renkler.sari),
              ),
            ),
          ),
      ],
    );
  }
}
