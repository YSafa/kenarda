import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/modeller.dart';
import '../hatirlatma.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../sistem.dart';
import '../tema.dart';

/// "1,4 MB", "320 KB"
String ekBoyutu(int bayt) => bayt < 1024 * 1024
    ? '${(bayt / 1024).ceil()} KB'
    : '${(bayt / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',')} MB';

/// Başlık yazılmadıysa: görüntüde günü, dosyada adı.
String ekBasligi(List<Ek> ekler, DateTime an) {
  if (!ekler.first.gorsel) return ekler.first.ad;
  final gun = tarihYazisi(an).split(' ').take(2).join(' ');
  return ekler.length > 1 ? '${ekler.length} görüntü, $gun' : 'Görüntü, $gun';
}

/// Alınamayan dosya varsa söylenir, yoksa null.
String? atlananYazisi(int sayi) =>
    sayi == 0 ? null : '$sayi dosya alınamadı. Dosya en fazla 20 MB olabilir.';

/// Fotoğraf mı dosya mı diye sorar, seçilenleri kopyalar. Vazgeçilirse null.
Future<AlinanEkler?> ekSectir(BuildContext context) async {
  final gorsel = await alttanSec<bool>(
    context,
    baslik: 'Ne ekleyelim?',
    aciklama: 'Ekler yalnızca telefonunda durur, yapay zekâya gönderilmez.',
    secenekler: (sec) => [
      GenisDugme(
        'Fotoğraf veya ekran görüntüsü',
        koyu: true,
        onTap: () => sec(true),
      ),
      GenisDugme('Dosya', koyu: true, onTap: () => sec(false)),
    ],
  );
  return gorsel == null ? null : Sistem.ekSec(gorsel: gorsel);
}

/// Eklerin küçük görüntüleri ve dosya satırları.
class EkListesi extends StatelessWidget {
  const EkListesi(this.ekler, {super.key, required this.onTap});

  final List<Ek> ekler;
  final ValueChanged<Ek> onTap;

  @override
  Widget build(BuildContext context) {
    final gorseller = ekler.where((e) => e.gorsel).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (gorseller.isNotEmpty)
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final e in gorseller)
                Yuzey(
                  etiket: 'Görüntü: ${e.ad}',
                  renk: Renkler.kart,
                  kose: 16,
                  onTap: () => onTap(e),
                  child: SizedBox.square(
                    dimension: 104,
                    child: EkGorseli(e, genislik: 320),
                  ),
                ),
            ],
          ),
        for (final e in ekler)
          if (!e.gorsel)
            Yuzey(
              renk: Renkler.kart,
              kose: 16,
              onTap: () => onTap(e),
              dolgu: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(e.ad, style: metinYazisi(16, 23, kalin: true)),
                  Text(
                    ekBoyutu(e.boyut),
                    style: metinYazisi(14, 20).copyWith(color: Renkler.ikincil),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

/// Dosya telefonda yoksa (yeni telefon, yalnızca not yedeği) nedenini yazar.
class EkGorseli extends StatelessWidget {
  const EkGorseli(this.ek, {super.key, this.genislik, this.sigdir = false});

  final Ek ek;

  /// Bellekte açılacak en büyük genişlik.
  final int? genislik;
  final bool sigdir;

  @override
  Widget build(BuildContext context) => Image.file(
    File('${DepoKapsami.oku(context).ekKlasoru}/${ek.dosya}'),
    fit: sigdir ? BoxFit.contain : BoxFit.cover,
    cacheWidth: genislik,
    excludeFromSemantics: true,
    errorBuilder: (_, _, _) => Center(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Text(
          'Dosya bu telefonda yok',
          textAlign: TextAlign.center,
          style: metinYazisi(13, 18).copyWith(color: Renkler.ikincil),
        ),
      ),
    ),
  );
}

/// Not ekranındaki ekler bölümü: göster, aç, ekle, kaldır.
class NotEkleri extends StatefulWidget {
  const NotEkleri(this.not, {super.key});

  final Not not;

  @override
  State<NotEkleri> createState() => _NotEkleriState();
}

class _NotEkleriState extends State<NotEkleri> {
  String? _haber;
  var _mesgul = false;

  Future<void> _ekle() async {
    if (_mesgul) return;
    _mesgul = true;
    final depo = DepoKapsami.oku(context);
    String? haber;
    try {
      final alinan = await ekSectir(context);
      if (alinan == null) return;
      haber = atlananYazisi(alinan.atlanan);
      if (alinan.ekler.isNotEmpty) {
        await depo.ekEkle(widget.not.id, alinan.ekler);
      }
    } on PlatformException {
      haber = 'Dosya alınamadı, yeniden dene.';
    } finally {
      _mesgul = false;
      if (mounted) setState(() => _haber = haber);
    }
  }

  Future<void> _ac(Ek ek) async {
    if (ek.gorsel) return ekranAc<void>(context, EkEkrani(ek));
    final secim = await alttanSec<bool>(
      context,
      baslik: ek.ad,
      secenekler: (sec) => [
        GenisDugme('Aç', onTap: () => sec(true)),
        GenisDugme('Nottan kaldır', koyu: true, onTap: () => sec(false)),
      ],
    );
    if (secim == null || !mounted) return;
    if (!secim) {
      await _kaldir(context, ek);
    } else if (!await Sistem.ekAc(ek) && mounted) {
      setState(
        () => _haber = 'Açılamadı. Dosya bu telefonda yok ya da açacak uygulama bulunamadı.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      if (widget.not.ekler.isNotEmpty) ...[
        Text('Ekler', style: metinYazisi(17, 24, kalin: true)),
        EkListesi(widget.not.ekler, onTap: _ac),
      ],
      GenisDugme('Görüntü veya dosya ekle', koyu: true, onTap: _ekle),
      if (_haber case final haber?)
        Semantics(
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
    ],
  );
}

/// Onaylanırsa eki nottan kaldırır.
Future<bool> _kaldir(BuildContext context, Ek ek) async {
  final depo = DepoKapsami.oku(context);
  final onay = await onaySor(
    context,
    baslik: 'Ek kaldırılsın mı?',
    aciklama: 'Yalnızca ek silinir ve geri alınamaz. Not durur.',
    onay: 'Kaldır',
  );
  if (onay) await depo.ekSil(ek.id);
  return onay;
}

/// Görüntüyü tam ekran gösterir, iki parmakla büyütülür.
class EkEkrani extends StatelessWidget {
  const EkEkrani(this.ek, {super.key});

  final Ek ek;

  @override
  Widget build(BuildContext context) {
    final bosluk = MediaQuery.paddingOf(context);
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              kenarBoslugu,
              bosluk.top + 12,
              kenarBoslugu,
              12,
            ),
            child: Row(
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
                    ek.ad,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: metinYazisi(16, 23, kalin: true),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: InteractiveViewer(
              maxScale: 6,
              child: SizedBox.expand(child: EkGorseli(ek, sigdir: true)),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              kenarBoslugu,
              12,
              kenarBoslugu,
              bosluk.bottom + 12,
            ),
            child: Row(
              spacing: 10,
              children: [
                Expanded(
                  child: GenisDugme(
                    'Dışarıda aç',
                    onTap: () => Sistem.ekAc(ek),
                  ),
                ),
                Expanded(
                  child: GenisDugme(
                    'Kaldır',
                    koyu: true,
                    onTap: () async {
                      final gezgin = Navigator.of(context);
                      if (await _kaldir(context, ek)) gezgin.pop();
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
