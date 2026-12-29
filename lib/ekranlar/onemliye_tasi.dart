import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/kasa.dart';
import '../depo/modeller.dart';
import '../parcalar.dart';
import '../tema.dart';
import '../yorum/hassas.dart';
import '../yorum/yorum.dart';
import 'onemli.dart';

/// Notta görülen hassas bilginin adı, ör. "IBAN". Yoksa null.
String? nottakiHassasBilgi(Not not) =>
    hassasBilgi('${not.baslik}\n${not.metin}') ??
    (not.yorumIsi?.durum == YorumDurumu.hassas
        ? hassasBilgi(not.okuma?.metin ?? '') ?? 'hassas bilgi'
        : null);

/// Başlık kayıt gizliyken de göründüğü için içinde bilginin kendisi olmaz.
({String baslik, String metin}) onemliKaydi({
  required String baslik,
  required String metin,
}) {
  final aday = baslik.trim().isNotEmpty
      ? baslik.trim()
      : metin.trim().split('\n').first.trim();
  if (aday.isNotEmpty && aday.length <= 60 && hassasBilgi(aday) == null) {
    return (baslik: aday, metin: metin.trim().isEmpty ? aday : metin.trim());
  }
  final tur = hassasBilgi('$baslik\n$metin') ?? 'taşınan not';
  return (
    baslik: tur[0].toUpperCase() + tur.substring(1),
    metin: [
      baslik.trim(),
      metin.trim(),
    ].where((s) => s.isNotEmpty).join('\n\n'),
  );
}

/// Notta hassas bilgi varsa Önemli'ye taşımayı önerir.
class OnemliyeTasi extends StatefulWidget {
  const OnemliyeTasi(this.not, this.tur, {super.key});

  final Not not;
  final String tur;

  @override
  State<OnemliyeTasi> createState() => _OnemliyeTasiState();
}

class _OnemliyeTasiState extends State<OnemliyeTasi> {
  var _mesgul = false;
  String? _uyari;

  Future<void> _tasi() async {
    if (_mesgul) return;
    _mesgul = true;
    final not = widget.not;
    final gezgin = Navigator.of(context);
    final depo = DepoKapsami.oku(context);
    final kasa = KasaKapsami.oku(context);
    try {
      final onay = await onaySor(
        context,
        baslik: 'Önemli\'ye taşınsın mı?',
        aciklama:
            'Şifreli kaydedilir, normal notlarından silinir. Özeti ve konusu '
            'taşınmaz.\n\nDaha önce aldığın yedek dosyalarında eski hali kalır.',
        onay: 'Taşı',
      );
      if (!onay) return;
      await kasa.ac();
      final kayit = onemliKaydi(
        baslik: not.baslik.isEmpty && not.link != null
            ? not.gorunenBaslik
            : not.baslik,
        metin: [
          not.metin,
          ?not.link,
          ?not.okuma?.metin,
        ].where((s) => s.isNotEmpty).join('\n\n'),
      );
      await kasa.ekle(baslik: kayit.baslik, metin: kayit.metin);
      // Önce Önemli'ye yazılır ki yarıda kalırsa not kaybolmasın.
      await depo.izsizSil(not.id);
      await OnemliEkrani.ac(
        gezgin,
        kasa,
        yerine: true,
        bildirim: 'Not buraya taşındı.',
      );
    } on KasaHatasi catch (h) {
      kasa.kilitle();
      if (mounted) {
        setState(() => _uyari = '${h.sorun.yazi} Not olduğu yerde duruyor.');
      }
    } finally {
      _mesgul = false;
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      Text(
        'Burada ${widget.tur} gibi görünen bir şey var. Normal notlar '
        'kilitsiz durur.',
        style: metinYazisi(15, 21).copyWith(color: Renkler.sari),
      ),
      if (_uyari case final uyari?)
        Semantics(
          liveRegion: true,
          child: Text(
            uyari,
            style: metinYazisi(
              15,
              21,
              kalin: true,
            ).copyWith(color: Renkler.sari),
          ),
        ),
      if (widget.not.ekler.isEmpty)
        GenisDugme('Önemli\'ye taşı', koyu: true, onTap: _tasi)
      else
        Text(
          'Önemli yalnızca yazı saklar. Taşımak için önce ekleri kaldır.',
          style: metinYazisi(15, 21).copyWith(color: Renkler.ikincil),
        ),
    ],
  );
}
