import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/modeller.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../tema.dart';
import 'not.dart';

/// Birden fazla notun hatırlatıldığı bildirimden açılır: önce bildirimdekiler,
/// altında 3 günü geçmiş diğerleri.
class BekleyenlerEkrani extends StatelessWidget {
  const BekleyenlerEkrani(this.hatirlatilanlar, {super.key});

  final List<int> hatirlatilanlar;

  @override
  Widget build(BuildContext context) {
    final depo = DepoKapsami.of(context);
    final once = [
      for (final id in hatirlatilanlar)
        if (depo.not(id) case final n?
            when n.durum == Durum.bakilacak && !n.konuBekliyor)
          n,
    ];
    final diger = [
      for (final n in depo.gecikenler)
        if (!hatirlatilanlar.contains(n.id)) n,
    ];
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
                'Seni bekleyenler',
                style: baslikYazisi(30, 38, kalinlik: 700),
              ),
            ),
          ],
        ),
        if (once.isEmpty && diger.isEmpty)
          const BosYazi('Hepsine baktın', 'Bekleyen not kalmadı.'),
      ],
      ogeler: [
        for (final n in once)
          NotKarti(n, onTap: () => ekranAc<void>(context, NotEkrani(n.id))),
        if (once.isNotEmpty && diger.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Daha önceden kalanlar',
              style: metinYazisi(17, 24, kalin: true),
            ),
          ),
        for (final n in diger)
          NotKarti(n, onTap: () => ekranAc<void>(context, NotEkrani(n.id))),
      ],
    );
  }
}
