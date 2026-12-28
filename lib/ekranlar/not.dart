import 'package:material_ui/material_ui.dart';

import '../claude.dart';
import '../depo/depo.dart';
import '../depo/modeller.dart';
import '../okuma/link.dart';
import '../parcalar.dart';
import '../sistem.dart';
import '../tema.dart';
import 'not_duzenle.dart';
import 'ozet_gorunumu.dart';
import 'hatirlatma_bolumu.dart';
import 'link_gorunumu.dart';
import 'linkli_metin.dart';
import 'onemliye_tasi.dart';

String zatenKayitliYazisi(Kayit k) => k.yaziEklendi
    ? 'Bunu zaten kaydettin. Yazdığın, nota eklendi.'
    : 'Bunu zaten kaydettin.';

/// Onay sorar, silince açık olan ekranı kapatır.
Future<void> notSil(BuildContext context, Not not) async {
  final depo = DepoKapsami.oku(context);
  final gezgin = Navigator.of(context);
  final onay = await onaySor(
    context,
    baslik: 'Not silinsin mi?',
    aciklama: not.konuBekliyor
        ? 'Geri alınamaz.'
        : 'Bütün konulardan kalkar ve geri alınamaz. '
              "Yalnızca gözünün önünden kalksın istiyorsan Arşiv'i seç.",
    onay: 'Notu sil',
  );
  if (!onay) return;
  gezgin.pop();
  await depo.notSil(not.id);
}

class NotEkrani extends StatefulWidget {
  const NotEkrani(this.notId, {super.key, this.konuId, this.bildirim});

  final int notId;

  /// Not hangi konudan açıldıysa başlık onun renginde olur.
  final int? konuId;

  /// Üstte görünen kısa haber, ör. "Bunu zaten kaydettin".
  final String? bildirim;

  @override
  State<NotEkrani> createState() => _NotEkraniState();
}

class _NotEkraniState extends State<NotEkrani> {
  late var _bildirim = widget.bildirim;

  @override
  void initState() {
    super.initState();
    final depo = DepoKapsami.oku(context);
    if (depo.not(widget.notId) case final not? when !not.acildi) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => depo.acildiYap(not.id),
      );
    }
  }

  Future<void> _linkNotunaCevir(Not not) async {
    final gezgin = Navigator.of(context);
    final id = await DepoKapsami.oku(context).linkNotunaCevir(not.id);
    if (id == not.id) return;
    // Aynı tweet başka notta: iki kopya olmasın, bu not olduğu gibi kalır.
    gezgin.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => NotEkrani(
          id,
          bildirim: 'Bu link zaten bu notta. Düz notun da duruyor.',
        ),
      ),
    );
  }

  Future<void> _linkAc(String link) async {
    if (!await Sistem.linkAc(link) && mounted) {
      setState(() => _bildirim = 'Linki açacak uygulama bulunamadı.');
    }
  }

  Future<void> _claudeaGonder(Not not) async {
    final istek = await alttanSec<ClaudeIstegi>(
      context,
      baslik: 'Claude\'dan ne isteyelim?',
      aciklama:
          'Notun özeti, metni, linki ve kendi notun hazır mesaj olarak Claude\'a '
          'aktarılır. Göndermeden önce orada değiştirebilirsin.',
      secenekler: (sec) => [
        for (final i in ClaudeIstegi.values)
          GenisDugme(i.ad, koyu: true, onTap: () => sec(i)),
      ],
    );
    if (istek != null) await Sistem.claudeaGonder(claudeMetni(not, istek));
  }

  @override
  Widget build(BuildContext context) {
    final depo = DepoKapsami.of(context);
    final not = depo.not(widget.notId);
    // Not silinince ekran kapanırken bir an daha çizilir.
    if (not == null || not.konuBekliyor) return const Scaffold();
    final konu =
        not.konular.where((k) => k.id == widget.konuId).firstOrNull ??
        not.konular.first;
    final baskaKonu = not.konular.length - 1;
    final duzNot = not.tur == Tur.not;
    final hassas = nottakiHassasBilgi(not);

    return Sayfa(
      ustRenk: konu.renk,
      ust: RenkliBaslik(
        konu: konu,
        sag: Text(
          baskaKonu > 0 ? '${konu.ad} +$baskaKonu' : konu.ad,
          textAlign: TextAlign.end,
          style: metinYazisi(16, 24, kalin: true),
        ),
        children: [
          Text(
            not.gorunenBaslik,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: baslikYazisi(32, 37, kalinlik: 700),
          ),
        ],
      ),
      govde: [
        if (_bildirim case final yazi?) Bildirim(yazi),
        DurumSecici(not.durum, onSec: (d) => depo.durumDegistir(not.id, d)),
        const SizedBox(height: 20),
        if (duzNot && not.secilebilirMetin.isNotEmpty) ...[
          LinkliMetin(not.secilebilirMetin, stil: metinYazisi(17, 25)),
          const SizedBox(height: 20),
        ],
        if (hassas != null) ...[
          OnemliyeTasi(not, hassas),
          const SizedBox(height: 20),
        ],
        if (not.okunabilirLink case final okunabilir?) ...[
          GenisDugme(
            okunabilir.tur == Tur.web ? 'Sayfayı oku' : 'Tweeti oku',
            koyu: true,
            onTap: () => _linkNotunaCevir(not),
          ),
          const SizedBox(height: 20),
        ],
        if (not.ozetlenebilir) ...[
          OzetGorunumu(not),
          const SizedBox(height: 20),
        ],
        if (!duzNot && not.metin.isNotEmpty) ...[
          Text('Kendi notum', style: metinYazisi(17, 24, kalin: true)),
          const SizedBox(height: 6),
          LinkliMetin(not.metin, stil: metinYazisi(17, 25)),
          const SizedBox(height: 20),
        ],
        if (not.okuma != null) ...[
          if (not.yorum != null) ...[
            Text(switch (not.tur) {
              Tur.web => 'Sayfa',
              Tur.youtube => 'Video',
              _ => 'Tweet',
            }, style: metinYazisi(17, 24, kalin: true)),
            const SizedBox(height: 10),
          ],
          LinkGorunumu(not),
          const SizedBox(height: 20),
        ],
        if (not.link case final link?) ...[
          LinkliMetin(
            link,
            stil: metinYazisi(15, 21).copyWith(color: Renkler.kartIkincil),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          [
            not.altBilgi(depo.simdi()),
            if (baskaKonu > 0) not.konular.map((k) => k.ad).join(', '),
          ].join('\n'),
          style: metinYazisi(15, 22).copyWith(color: Renkler.ikincil),
        ),
        const SizedBox(height: 8),
        HatirlatmaYazisi(not),
        const SizedBox(height: 20),
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: GenisDugme(
                'Düzenle',
                koyu: true,
                onTap: () => ekranAc<void>(context, NotDuzenleEkrani(not: not)),
              ),
            ),
            Expanded(
              child: GenisDugme(
                'Sil',
                koyu: true,
                onTap: () => notSil(context, not),
              ),
            ),
          ],
        ),
      ],
      alt: [
        // Hassas bilgi başka uygulamaya aktarılmaz.
        if (hassas == null)
          GenisDugme('Claude\'a gönder', onTap: () => _claudeaGonder(not)),
        if (hassas == null && not.link != null) const SizedBox(height: 10),
        if (not.link case final link?) ...[
          GenisDugme(
            switch (not.tur) {
              Tur.tweet => 'Tweeti aç',
              Tur.youtube => 'Videoyu aç',
              _ => 'Siteyi aç',
            },
            koyu: hassas == null,
            onTap: () => _linkAc(link),
          ),
        ],
      ],
    );
  }
}
