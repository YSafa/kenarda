import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/modeller.dart';
import '../okuma/link.dart';
import '../okuma/video.dart';
import '../parcalar.dart';
import '../sistem.dart';
import '../tema.dart';
import '../yorum/anahtar.dart';
import '../yorum/gemini.dart';
import '../yorum/yorum.dart';
import '../yorum/yorum_servisi.dart';
import 'ayarlar.dart';
import 'linkli_metin.dart';

/// Hazır olmayan özetin açıklaması. Özet hiç istenmemişse null.
String? ozetYazisi(BuildContext context, Not not) {
  final isi = not.yorumIsi;
  if (isi == null || isi.durum == YorumDurumu.tamam) return null;
  if (isi.durum == YorumDurumu.onayBekliyor) {
    return isi.neden.isEmpty ? null : isi.neden;
  }
  if (isi.durum != YorumDurumu.bekliyor) return isi.neden;
  final depo = DepoKapsami.of(context);
  if (!AnahtarKapsami.of(context).kayitli) {
    return "Özet için Ayarlar'dan API anahtarını gir.";
  }
  if (depo.ayar(Ayar.anahtarGecersiz) != null) {
    return "Google API anahtarını kabul etmiyor. Ayarlar'dan yenile.";
  }
  if (sinirDolu(depo)) {
    return 'Bugünkü ücretsiz Gemini hakkı doldu, özet yarın kendiliğinden hazırlanacak.';
  }
  return isi.neden.isEmpty ? 'Özet hazırlanıyor…' : isi.neden;
}

/// Nottaki özet, fayda, dikkat ve ayrıntı; hazır değilse neden beklediği.
class OzetGorunumu extends StatelessWidget {
  const OzetGorunumu(this.not, {super.key});

  final Not not;

  @override
  Widget build(BuildContext context) {
    final baslik = metinYazisi(17, 24, kalin: true);
    if (not.yorum case final yorum?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Özet', style: baslik),
          const SizedBox(height: 6),
          SelectableText(yorum.ozet, style: metinYazisi(17, 25)),
          if (yorum.fayda.isNotEmpty) ...[
            const SizedBox(height: 20),
            FaydaKutusu(yorum.fayda, buyuk: true),
          ],
          if (yorum.dikkat.isNotEmpty) ...[
            const SizedBox(height: 12),
            _DikkatKutusu(yorum.dikkat),
          ],
          if (yorum.anlar.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Önemli anlar', style: baslik),
            const SizedBox(height: 6),
            OnemliAnlar(yorum.anlar, link: not.link),
          ],
          if (yorum.ayrinti.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Ayrıntı', style: baslik),
            const SizedBox(height: 6),
            for (final a in yorum.ayrinti)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    Text(
                      '•',
                      style: metinYazisi(17, 25).copyWith(color: Renkler.sari),
                    ),
                    Expanded(child: LinkliMetin(a, stil: metinYazisi(17, 25))),
                  ],
                ),
              ),
          ],
          _AyrintiliOzet(not, yorum),
        ],
      );
    }

    final depo = DepoKapsami.of(context);
    final isi = not.yorumIsi;
    final anahtarSorunu =
        !AnahtarKapsami.of(context).kayitli ||
        depo.ayar(Ayar.anahtarGecersiz) != null;
    final video = not.okuma?.video;
    final (dugme, islem) = switch (isi?.durum) {
      null ||
      YorumDurumu.onayBekliyor => ('Özetle', () => depo.yorumIste([not.id])),
      // Yayın bitmiş olabilir, süresi yeniden okunur.
      YorumDurumu.yapilamadi when video != null && video.canli => (
        'Yeniden dene',
        () => depo.yenidenOku(not.id),
      ),
      YorumDurumu.yapilamadi when (video?.sure ?? 0) > enUzunVideo => (
        null,
        null,
      ),
      YorumDurumu.yapilamadi => (
        'Özeti yeniden dene',
        () => depo.yorumIste([not.id]),
      ),
      YorumDurumu.bekliyor when anahtarSorunu => (
        'Ayarlar\'ı aç',
        () => ekranAc<void>(context, const AyarlarEkrani()),
      ),
      _ => (null, null),
    };
    final yazi = ozetYazisi(context, not);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (yazi != null)
          Text(
            yazi,
            style: metinYazisi(15, 21).copyWith(color: Renkler.ikincil),
          ),
        if (dugme != null) GenisDugme(dugme, koyu: true, onTap: islem!),
      ],
    );
  }
}

/// Hazır özetin altında: ayrıntılısını iste, bekle veya yeniden dene.
class _AyrintiliOzet extends StatelessWidget {
  const _AyrintiliOzet(this.not, this.yorum);

  final Not not;
  final Yorum yorum;

  @override
  Widget build(BuildContext context) {
    final depo = DepoKapsami.of(context);
    final isi = not.yorumIsi;
    final istendi =
        (isi?.ayrintili ?? false) && isi!.durum != YorumDurumu.tamam;
    if (yorum.model == ayrintiliModel && !istendi) {
      return const SizedBox.shrink();
    }
    final bekliyor = istendi && isi.durum == YorumDurumu.bekliyor;
    final yazi = !istendi
        ? 'Daha iyi yazan ama yavaş modele sorar, birkaç dakika '
              'sürer. Günlük hakkı az, yaklaşık 15 özet.'
        : !bekliyor
        ? isi.neden
        : !AnahtarKapsami.of(context).kayitli ||
              depo.ayar(Ayar.anahtarGecersiz) != null
        ? "Ayrıntılı özet için Ayarlar'dan API anahtarını gir."
        : sinirDolu(depo, ayrintili: true)
        ? 'Bugünkü ayrıntılı özet hakkı doldu, yarın kendiliğinden hazırlanacak.'
        : isi.neden.isEmpty
        ? 'Ayrıntılı özet hazırlanıyor, birkaç dakika sürebilir. Beklemen '
              'gerekmez.'
        : isi.neden;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Semantics(
            liveRegion: istendi,
            child: Text(
              yazi,
              style: metinYazisi(15, 21).copyWith(color: Renkler.ikincil),
            ),
          ),
          if (!bekliyor)
            GenisDugme(
              istendi ? 'Ayrıntılı özeti yeniden dene' : 'Ayrıntılı özetle',
              koyu: true,
              onTap: () => depo.yorumIste([not.id], ayrintili: true),
            ),
        ],
      ),
    );
  }
}

/// Videodaki önemli anlar. [link] verilirse dokununca video o saniyeden
/// açılır.
class OnemliAnlar extends StatelessWidget {
  const OnemliAnlar(this.anlar, {super.key, this.link});

  final List<(int, String)> anlar;
  final String? link;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (saniye, yazi) in anlar)
        Yuzey(
          renk: Colors.transparent,
          kose: 12,
          onTap: link == null
              ? null
              : () => Sistem.linkAc(videoAniLinki(link!, saniye)),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: link == null ? 0 : dokunmaAlani,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                spacing: 14,
                children: [
                  SizedBox(
                    width: MediaQuery.textScalerOf(context)
                        .scale(anlar.last.$1 >= 3600 ? 64 : 46),
                    child: Text(
                      sureYaz(saniye),
                      style: metinYazisi(
                        16,
                        23,
                        kalin: true,
                      ).copyWith(color: Renkler.sari),
                    ),
                  ),
                  Expanded(
                    // Dokununca video açılır, basılı tutunca yazı seçilir.
                    child: link == null
                        ? Text(yazi, style: metinYazisi(16, 23))
                        : SelectableText(
                            yazi,
                            style: metinYazisi(16, 23),
                            onTap: () =>
                                Sistem.linkAc(videoAniLinki(link!, saniye)),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

/// Tasarımdaki sarı "Sana faydası" kutusu.
class FaydaKutusu extends StatelessWidget {
  const FaydaKutusu(this.fayda, {super.key, this.buyuk = false});

  final String fayda;

  /// Not ekranındaki daha büyük yazılı hâli.
  final bool buyuk;

  @override
  Widget build(BuildContext context) => Container(
    padding: buyuk
        ? const EdgeInsets.symmetric(horizontal: 18, vertical: 16)
        : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    decoration: BoxDecoration(
      color: Renkler.sari,
      borderRadius: BorderRadius.circular(buyuk ? 20 : 16),
    ),
    child: RenkliSecim(
      Renkler.koyuMetin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Text(
            'Sana faydası',
            style: buyuk
                ? metinYazisi(17, 24, kalin: true)
                : metinYazisi(14, 20, kalin: true),
          ),
          SelectableText(
            fayda,
            style: buyuk ? metinYazisi(17, 25) : metinYazisi(16, 23),
          ),
        ],
      ),
    ),
  );
}

class _DikkatKutusu extends StatelessWidget {
  const _DikkatKutusu(this.dikkat);

  final String dikkat;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    decoration: BoxDecoration(
      border: Border.all(color: Renkler.sari, width: 2),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Text(
          'Dikkat',
          style: metinYazisi(17, 24, kalin: true).copyWith(color: Renkler.sari),
        ),
        LinkliMetin(dikkat, stil: metinYazisi(17, 25)),
      ],
    ),
  );
}
