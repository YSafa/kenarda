import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/modeller.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../tema.dart';
import 'konular.dart' show konuSayaci;
import 'not.dart';
import 'not_duzenle.dart';

class KonuNotlariEkrani extends StatefulWidget {
  const KonuNotlariEkrani(this.konuId, {super.key});

  final int konuId;

  @override
  State<KonuNotlariEkrani> createState() => _KonuNotlariEkraniState();
}

class _KonuNotlariEkraniState extends State<KonuNotlariEkrani> {
  var _durum = Durum.bakilacak;

  @override
  Widget build(BuildContext context) {
    final depo = DepoKapsami.of(context);
    final konu = depo.konu(widget.konuId);
    // Konu silinince veya birleşince ekran kapanırken bir an daha çizilir.
    if (konu == null) return const Scaffold();
    final notlar = depo.konununNotlari(konu.id, _durum);

    return Sayfa(
      ustRenk: konu.renk,
      ustAralik: 18,
      ust: RenkliBaslik(
        konu: konu,
        aralik: 18,
        altBosluk: 24,
        sag: YuvarlakDugme(
          simge: Simge.ucNokta,
          etiket: 'Konuyu düzenle',
          acik: true,
          onTap: () => _konuMenusu(context, konu),
        ),
        children: [
          Text(konu.ad, style: baslikYazisi(32, 37, kalinlik: 700)),
          const SizedBox(height: 4),
          Text(
            konuSayaci(depo.konununNotlari(konu.id)),
            style: metinYazisi(16, 23),
          ),
        ],
      ),
      govde: [
        DurumSecici(_durum, onSec: (d) => setState(() => _durum = d)),
        if (notlar.isEmpty)
          switch (_durum) {
            Durum.bakilacak => const BosYazi(
              'Bekleyen not yok',
              'Alttaki düğmeyle bu konuya not ekleyebilirsin.',
            ),
            Durum.denendi => const BosYazi(
              'Denediğin not yok',
              "Bir notu deneyince aç ve Denendi'yi seç, buraya gelir.",
            ),
            Durum.arsiv => const BosYazi(
              'Arşiv boş',
              "İşin biten notu aç ve Arşiv'i seç. Silinmez, aramada çıkar.",
            ),
          },
      ],
      ogeler: [
        for (final n in notlar)
          NotKarti(
            n,
            onTap: () =>
                ekranAc<void>(context, NotEkrani(n.id, konuId: konu.id)),
          ),
      ],
      alt: [
        GenisDugme(
          'Link ya da not ekle',
          simge: Simge.arti,
          onTap: () =>
              ekranAc<void>(context, NotDuzenleEkrani(konuId: konu.id)),
        ),
      ],
    );
  }
}

enum _Islem { ad, renk, birlestir, sil }

Future<void> _konuMenusu(BuildContext context, Konu konu) async {
  final baskaKonuVar = DepoKapsami.oku(context).konular.length > 1;
  final islem = await alttanSec<_Islem>(
    context,
    baslik: konu.ad,
    secenekler: (sec) => [
      GenisDugme('Adını değiştir', koyu: true, onTap: () => sec(_Islem.ad)),
      GenisDugme('Rengini değiştir', koyu: true, onTap: () => sec(_Islem.renk)),
      if (baskaKonuVar) ...[
        GenisDugme(
          'Başka konuyla birleştir',
          koyu: true,
          onTap: () => sec(_Islem.birlestir),
        ),
        GenisDugme('Konuyu sil', koyu: true, onTap: () => sec(_Islem.sil)),
      ],
    ],
  );
  if (islem == null || !context.mounted) return;
  switch (islem) {
    case _Islem.ad:
      await _adDegistir(context, konu);
    case _Islem.renk:
      await _renkDegistir(context, konu);
    case _Islem.birlestir:
      await _birlestir(context, konu);
    case _Islem.sil:
      await _sil(context, konu);
  }
}

Future<void> _adDegistir(BuildContext context, Konu konu) async {
  final depo = DepoKapsami.oku(context);
  final ad = await konuAdiSor(
    context,
    baslik: 'Konunun adı',
    ilkDeger: konu.ad,
    haric: konu.id,
  );
  if (ad != null) await depo.konuAdiDegistir(konu.id, ad);
}

Future<void> _renkDegistir(BuildContext context, Konu konu) async {
  final depo = DepoKapsami.oku(context);
  final renk = await alttanSec<Color>(
    context,
    baslik: 'Rengini seç',
    secenekler: (sec) => [
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final (i, r) in konuRenkleri.indexed)
            Yuzey(
              renk: r,
              etiket: 'Renk ${i + 1}',
              secili: r == konu.renk,
              onTap: () => sec(r),
              child: SizedBox.square(
                dimension: 64,
                child: r == konu.renk
                    ? Center(
                        child: SimgeCizimi(
                          Simge.tik,
                          kalinlik: 2.6,
                          renk: okunurYaziRengi(r),
                        ),
                      )
                    : null,
              ),
            ),
        ],
      ),
    ],
  );
  if (renk != null) await depo.konuRengiDegistir(konu.id, renk);
}

Future<void> _birlestir(BuildContext context, Konu konu) async {
  final depo = DepoKapsami.oku(context);
  final gezgin = Navigator.of(context);
  final hedef = await _konuSec(
    context,
    haric: konu,
    baslik: 'Hangi konuyla birleşsin?',
    aciklama: '"${konu.ad}" içindeki notlar seçtiğin konuya geçer.',
  );
  if (hedef == null || !context.mounted) return;
  final sayi = depo.konununNotlari(konu.id).length;
  final onay = await onaySor(
    context,
    baslik: 'Konular birleşsin mi?',
    aciklama:
        '${sayi == 0 ? 'Taşınacak not yok.' : '$sayi not "${hedef.ad}" konusuna geçecek.'} '
        '"${konu.ad}" konusu silinecek. Geri alınamaz.',
    onay: 'Birleştir',
  );
  if (!onay) return;
  gezgin.pop();
  await depo.konulariBirlestir(kaynak: konu.id, hedef: hedef.id);
}

Future<void> _sil(BuildContext context, Konu konu) async {
  final depo = DepoKapsami.oku(context);
  final gezgin = Navigator.of(context);
  final yalniz = depo.yalnizBuKonudakiler(konu.id).length;
  Konu? hedef;
  if (yalniz > 0) {
    hedef = await _konuSec(
      context,
      haric: konu,
      baslik: 'Notlar nereye taşınsın?',
      aciklama:
          '$yalniz not yalnızca "${konu.ad}" konusunda. '
          'Bir konu seçmeden silinmez.',
    );
    if (hedef == null || !context.mounted) return;
  }
  final onay = await onaySor(
    context,
    baslik: '"${konu.ad}" silinsin mi?',
    aciklama:
        '${hedef == null ? 'Hiçbir not silinmez.' : '$yalniz not "${hedef.ad}" konusuna taşınacak, hiçbir not silinmez.'} '
        'Konu geri getirilemez.',
    onay: 'Konuyu sil',
  );
  if (!onay) return;
  gezgin.pop();
  await depo.konuSil(konu.id, tasinacak: hedef?.id);
}

Future<Konu?> _konuSec(
  BuildContext context, {
  required Konu haric,
  required String baslik,
  required String aciklama,
}) {
  final konular = DepoKapsami.oku(context).konular;
  return alttanSec<Konu>(
    context,
    baslik: baslik,
    aciklama: aciklama,
    secenekler: (sec) => [
      for (final k in konular)
        if (k.id != haric.id) GenisDugme(k.ad, koyu: true, onTap: () => sec(k)),
    ],
  );
}
