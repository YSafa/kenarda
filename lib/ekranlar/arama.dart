import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/modeller.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../tema.dart';
import 'konu_sec.dart';

class AramaEkrani extends StatefulWidget {
  const AramaEkrani({super.key});

  @override
  State<AramaEkrani> createState() => _AramaEkraniState();
}

class _AramaEkraniState extends State<AramaEkrani> {
  final _aranan = TextEditingController();

  @override
  void dispose() {
    _aranan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final yazi = _aranan.text.trim();
    final sonuclar = DepoKapsami.of(context).ara(yazi);
    return Sayfa(
      govde: [
        Row(
          spacing: 12,
          children: [
            YuvarlakDugme(
              simge: Simge.geri,
              etiket: 'Geri',
              acik: true,
              onTap: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: Yuzey(
                renk: Renkler.kart,
                dolgu: const EdgeInsets.symmetric(horizontal: 18),
                child: TextField(
                  controller: _aranan,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  style: metinYazisi(17, 24),
                  decoration: const InputDecoration(
                    hintText: 'Notlarda ara',
                    hintStyle: TextStyle(color: Renkler.ikincil),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ),
          ],
        ),
        if (yazi.isEmpty)
          const BosYazi(
            'Ne arıyorsun?',
            'Başlıkta ve notun içinde arar. Arşivdekiler de çıkar.',
          )
        else if (sonuclar.isEmpty)
          const BosYazi(
            'Bir şey bulunamadı',
            'Daha kısa yazmayı veya başka bir kelimeyi dene.',
          ),
      ],
      ogeler: [
        for (final n in sonuclar)
          NotKarti(
            n,
            ekBilgi: [
              ?n.konular.firstOrNull?.ad,
              if (n.durum != Durum.bakilacak) n.durum.ad,
            ],
            onTap: () => notuAc(context, n),
          ),
      ],
    );
  }
}
