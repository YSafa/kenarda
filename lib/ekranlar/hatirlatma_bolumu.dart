import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/modeller.dart';
import '../hatirlatma.dart';
import '../parcalar.dart';
import '../sistem.dart';
import '../tema.dart';
import 'hatirlatma_secici.dart';

/// Bildirim iznini nedenini yazarak bir kez sorar, not kaydedilince çağrılır.
Future<void> hatirlatmaIzniSor(BuildContext context) async {
  final depo = DepoKapsami.oku(context);
  if (depo.ayar(Ayar.hatirlatmaSoruldu) != null ||
      hatirlatmaSaati(depo) == null ||
      await Sistem.bildirimIzniVar()) {
    return;
  }
  await depo.ayarYaz(Ayar.hatirlatmaSoruldu, '1');
  if (!context.mounted) return;
  final evet = await onaySor(
    context,
    baslik: 'Unutursan hatırlatayım mı?',
    aciklama:
        'Bakmadığın notu seçtiğin günlerde hatırlatırım, sonra susarım. Günde '
        'en fazla bir bildirim gelir. Android bunun için izin ister.',
    onay: 'Hatırlat',
  );
  if (evet) await Sistem.bildirimIzniIste();
}

/// Bildirim izni olup olmadığını çocuklarına verir. Android ayarlarından
/// dönünce yeniden bakar.
class _IzinliYapi extends StatefulWidget {
  const _IzinliYapi(this.yap);

  final Widget Function(bool? izin, Future<void> Function() yenile) yap;

  @override
  State<_IzinliYapi> createState() => _IzinliYapiState();
}

class _IzinliYapiState extends State<_IzinliYapi> {
  late final AppLifecycleListener _yasam;

  /// Henüz bilinmiyorsa null.
  bool? _izin;

  @override
  void initState() {
    super.initState();
    _yasam = AppLifecycleListener(onResume: _bak);
    _bak();
  }

  @override
  void dispose() {
    _yasam.dispose();
    super.dispose();
  }

  Future<void> _bak() async {
    final izin = await Sistem.bildirimIzniVar();
    if (mounted) setState(() => _izin = izin);
  }

  @override
  Widget build(BuildContext context) => widget.yap(_izin, _bak);
}

/// Ayarlar'daki hatırlatma bölümü.
class HatirlatmaBolumu extends StatelessWidget {
  const HatirlatmaBolumu({super.key});

  Future<void> _saatSec(BuildContext context, int dakika) async {
    final depo = DepoKapsami.oku(context);
    final secilen = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: dakika ~/ 60, minute: dakika % 60),
      helpText: 'Hatırlatma saati',
      cancelText: 'Vazgeç',
      confirmText: 'Tamam',
      hourLabelText: 'Saat',
      minuteLabelText: 'Dakika',
      builder: (context, pencere) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: pencere!,
      ),
    );
    if (secilen == null) return;
    await depo.ayarYaz(
      Ayar.hatirlatma,
      '${secilen.hour * 60 + secilen.minute}',
    );
  }

  Future<void> _izinAl(Future<void> Function() yenile) async {
    // Bir kez reddedildiyse Android sormaz, ayarlar sayfası açılır.
    if (!await Sistem.bildirimIzniIste()) await Sistem.bildirimAyarlari();
    await yenile();
  }

  @override
  Widget build(BuildContext context) {
    final depo = DepoKapsami.of(context);
    final dakika = hatirlatmaSaati(depo);
    final ikincil = metinYazisi(15, 21).copyWith(color: Renkler.ikincil);
    return _IzinliYapi(
      (izin, yenile) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text('Hatırlatma', style: metinYazisi(17, 24, kalin: true)),
          Text(
            dakika == null
                ? 'Kapalı. Bakmadığın notlar için bildirim gelmez.'
                : 'Bildirimler saat ${saatYazisi(dakika)} civarında gelir, '
                      'Android bir saat kadar geciktirebilir. Yeni notta '
                      'kendiliğinden seçili gelen: '
                      '${gunlerYazisi(depo.varsayilanGunler).toLowerCase()}. '
                      'Kaydederken değiştirebilirsin.',
            style: ikincil,
          ),
          if (dakika != null) ...[
            if (izin == false) ...[
              Text(
                'Bildirim izni yok, hatırlatamıyorum.',
                style: ikincil.copyWith(color: Renkler.sari),
              ),
              GenisDugme('Bildirim izni ver', onTap: () => _izinAl(yenile)),
            ],
            Text(
              'Samsung, birkaç gün açmadığın uygulamayı uyutup bildirimi '
              'engelleyebilir. Telefonun ayarlarında Pil > Arka plan kullanım '
              'sınırları bölümünden Kenarda\'yı asla uyumayan uygulamalara ekle.',
              style: ikincil,
            ),
            GenisDugme(
              'Seçili gelen günleri değiştir',
              koyu: true,
              onTap: () async {
                final yeni = await hatirlatmaSec(
                  context,
                  depo.varsayilanGunler,
                  baslik: 'Yeni notlarda seçili gelsin',
                  tarihli: false,
                );
                if (yeni == null) return;
                await depo.ayarYaz(Ayar.hatirlatmaGunleri, gunleriYaz(yeni));
              },
            ),
            GenisDugme(
              'Saati değiştir',
              koyu: true,
              onTap: () => _saatSec(context, dakika),
            ),
          ],
          GenisDugme(
            dakika == null ? 'Hatırlatmayı aç' : 'Hatırlatmayı kapat',
            koyu: true,
            onTap: () =>
                depo.ayarYaz(Ayar.hatirlatma, dakika == null ? null : 'kapali'),
          ),
        ],
      ),
    );
  }
}

/// Nottaki hatırlatma satırı; hatırlatılamayacaksa nedeni.
class HatirlatmaYazisi extends StatelessWidget {
  const HatirlatmaYazisi(this.not, {super.key});

  final Not not;

  @override
  Widget build(BuildContext context) {
    final acik = hatirlatmaSaati(DepoKapsami.of(context)) != null;
    return _IzinliYapi((izin, _) {
      final yazi = switch (not.durum) {
        Durum.denendi => 'Denedin, artık hatırlatmam.',
        Durum.arsiv => 'Arşivde duruyor, aramada çıkar.',
        Durum.bakilacak when !acik =>
          'Hatırlatma kapalı, Ayarlar\'dan açabilirsin.',
        Durum.bakilacak when izin == false => 'Bildirim izni olmadığı için hatırlatamam. Ayarlar\'dan verebilirsin.',
        Durum.bakilacak => null,
      };
      return yazi == null
          ? NotHatirlatmasi(not)
          : Text(
              yazi,
              style: metinYazisi(15, 22).copyWith(color: Renkler.ikincil),
            );
    });
  }
}
