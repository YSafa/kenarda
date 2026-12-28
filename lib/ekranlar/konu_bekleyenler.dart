import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../tema.dart';
import 'konu_sec.dart';

/// Paylaşılıp konusu henüz seçilmemiş notlar.
class KonuBekleyenlerEkrani extends StatelessWidget {
  const KonuBekleyenlerEkrani({super.key});

  @override
  Widget build(BuildContext context) {
    final notlar = DepoKapsami.of(context).konuBekleyenler;
    return Sayfa(
      govde: [
        Row(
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
                'Konu bekleyenler',
                style: baslikYazisi(30, 38, kalinlik: 700),
              ),
            ),
          ],
        ),
        if (notlar.isEmpty)
          const BosYazi('Hepsini yerleştirdin', 'Konu bekleyen not kalmadı.'),
      ],
      ogeler: [
        for (final n in notlar) NotKarti(n, onTap: () => notuAc(context, n)),
      ],
    );
  }
}
