import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/kasa.dart';
import '../depo/modeller.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../tema.dart';
import 'onemli.dart' show KilitliAlan;

/// "12 gün sonra kalıcı silinecek"
String _kalan(DateTime silindi, int saklama, DateTime simdi) {
  final bitis = DateTime(silindi.year, silindi.month, silindi.day + saklama);
  final gun =
      (bitis.difference(DateTime(simdi.year, simdi.month, simdi.day)).inHours /
              24)
          .round();
  return gun <= 0
      ? 'Bugün kalıcı silinecek'
      : '$gun gün sonra kalıcı silinecek';
}

/// Seçilen iş: true geri getir, false kalıcı sil.
Future<bool?> _neYapayim(BuildContext context, String baslik) =>
    alttanSec<bool>(
      context,
      baslik: baslik,
      secenekler: (sec) => [
        GenisDugme('Geri getir', onTap: () => sec(true)),
        GenisDugme('Kalıcı sil', koyu: true, onTap: () => sec(false)),
      ],
    );

Future<bool> _kaliciOnay(BuildContext context, {int sayi = 1}) => onaySor(
  context,
  baslik: sayi == 1 ? 'Kalıcı silinsin mi?' : '$sayi not kalıcı silinsin mi?',
  aciklama: 'Geri alınamaz.',
  onay: 'Kalıcı sil',
);

class _Baslik extends StatelessWidget {
  const _Baslik();

  @override
  Widget build(BuildContext context) => Row(
    spacing: 14,
    children: [
      YuvarlakDugme(
        simge: Simge.geri,
        etiket: 'Geri',
        acik: true,
        onTap: () => Navigator.of(context).pop(),
      ),
      Expanded(
        child: Text(
          'Son silinenler',
          style: baslikYazisi(30, 38, kalinlik: 700),
        ),
      ),
    ],
  );
}

class _Kart extends StatelessWidget {
  const _Kart(this.baslik, this.kalan, {required this.onTap});

  final String baslik;
  final String kalan;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Yuzey(
    renk: Renkler.kart,
    onTap: onTap,
    dolgu: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Text(
          baslik,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: baslikYazisi(18, 23),
        ),
        Text(
          kalan,
          style: metinYazisi(14, 20).copyWith(color: Renkler.ikincil),
        ),
      ],
    ),
  );
}

/// Silinen notlar. Süresi dolan, uygulama açılınca kalıcı silinir.
class SilinenlerEkrani extends StatelessWidget {
  const SilinenlerEkrani({super.key});

  Future<void> _sec(BuildContext context, Not n) async {
    final depo = DepoKapsami.oku(context);
    final secim = await _neYapayim(context, n.gorunenBaslik);
    if (secim == null || !context.mounted) return;
    if (secim) {
      await depo.geriGetir(n.id);
    } else if (await _kaliciOnay(context)) {
      await depo.kaliciSil([n.id]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final depo = DepoKapsami.of(context);
    final silinenler = depo.silinenler;
    return Sayfa(
      govde: [
        const _Baslik(),
        const SizedBox(height: 14),
        Text(
          'Silinen not ${depo.saklamaGunu} gün burada durur, sonra kalıcı '
          'silinir. Önemli\'den silinenler, Önemli\'nin içindedir.',
          style: metinYazisi(15, 21).copyWith(color: Renkler.ikincil),
        ),
        const SizedBox(height: 12),
        Row(
          spacing: 10,
          children: [
            for (final gun in const [30, 90])
              Expanded(
                child: Yuzey(
                  renk: gun == depo.saklamaGunu ? Renkler.beyaz : Renkler.kart,
                  secili: gun == depo.saklamaGunu,
                  onTap: () => depo.ayarYaz(Ayar.saklamaGunu, '$gun'),
                  dolgu: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    '$gun gün',
                    textAlign: TextAlign.center,
                    style: metinYazisi(16, 24, kalin: true).copyWith(
                      color: gun == depo.saklamaGunu
                          ? Renkler.koyuMetin
                          : Renkler.metin,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (silinenler.isEmpty)
          const BosYazi('Burası boş', 'Sildiğin notlar burada görünür.'),
      ],
      ogeler: [
        for (final n in silinenler)
          _Kart(
            n.gorunenBaslik,
            _kalan(n.silindi!, depo.saklamaGunu, depo.simdi()),
            onTap: () => _sec(context, n),
          ),
      ],
      alt: [
        if (silinenler.length > 1)
          GenisDugme(
            'Hepsini kalıcı sil',
            koyu: true,
            onTap: () async {
              if (await _kaliciOnay(context, sayi: silinenler.length)) {
                await depo.kaliciSil([for (final n in silinenler) n.id]);
              }
            },
          ),
      ],
    );
  }
}

/// Önemli'den silinenler. Şifreli dosyada durur, kilit açıkken görünür.
class OnemliSilinenlerEkrani extends StatefulWidget {
  const OnemliSilinenlerEkrani({super.key});

  @override
  State<OnemliSilinenlerEkrani> createState() => _OnemliSilinenlerState();
}

class _OnemliSilinenlerState extends State<OnemliSilinenlerEkrani> {
  String? _haber;

  Future<void> _sec(OnemliKayit k) async {
    final kasa = KasaKapsami.oku(context);
    final secim = await _neYapayim(context, k.baslik);
    if (secim == null || !mounted) return;
    if (!secim && !await _kaliciOnay(context)) return;
    try {
      await (secim ? kasa.geriGetir(k.id) : kasa.kaliciSil(k.id));
      if (mounted) setState(() => _haber = null);
    } on KasaHatasi {
      if (mounted) setState(() => _haber = 'Yapılamadı, yeniden dene.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final kasa = KasaKapsami.of(context);
    final depo = DepoKapsami.of(context);
    if (!kasa.acik) {
      return const Sayfa(
        govde: [_Baslik(), SizedBox(height: 20), KilitliAlan()],
      );
    }
    final silinenler = kasa.silinenler;
    return Sayfa(
      govde: [
        const _Baslik(),
        const SizedBox(height: 14),
        if (_haber case final yazi?) Bildirim(yazi),
        Text(
          'Silinen kayıt ${depo.saklamaGunu} gün şifreli olarak durur, sonra '
          'kalıcı silinir.',
          style: metinYazisi(15, 21).copyWith(color: Renkler.ikincil),
        ),
        if (silinenler.isEmpty)
          const BosYazi('Burası boş', 'Sildiğin kayıtlar burada görünür.'),
      ],
      ogeler: [
        for (final k in silinenler)
          _Kart(
            k.baslik,
            _kalan(
              DateTime.fromMillisecondsSinceEpoch(k.silindi!),
              depo.saklamaGunu,
              depo.simdi(),
            ),
            onTap: () => _sec(k),
          ),
      ],
    );
  }
}
