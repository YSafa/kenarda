import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'depo/depo.dart';
import 'depo/modeller.dart';
import 'simgeler.dart';
import 'tema.dart';

/// Kayan gövde ve altta sabit duran düğmeler.
class Sayfa extends StatelessWidget {
  const Sayfa({
    super.key,
    required this.govde,
    this.ogeler = const [],
    this.alt = const [],
    this.ust,
    this.ustRenk = Renkler.zemin,
    this.ustAralik = 22,
  });

  final List<Widget> govde;

  /// Gövdenin altındaki uzun liste, yalnızca görünen kısmı çizilir.
  final List<Widget> ogeler;
  final List<Widget> alt;

  /// Ekranın kenarlarına kadar uzanan üst bölüm (Not ekranı).
  final Widget? ust;

  /// Saat ve pil çubuğunun arkası. Kayan yazılar çubuğun altına girmez.
  final Color ustRenk;

  /// [ust] ile gövde arasındaki boşluk.
  final double ustAralik;

  @override
  Widget build(BuildContext context) {
    // Klavye açıkken alttaki sistem çubuğu payı kalkar.
    final guvenli = MediaQuery.paddingOf(context);
    // Açık renkli konularda saat ve pil yazısı koyu olur.
    final cubuk = okunurYaziRengi(ustRenk) == Renkler.beyaz
        ? SystemUiOverlayStyle.light
        : SystemUiOverlayStyle.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: cubuk.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: Scaffold(
        body: Column(
          children: [
            Container(height: guvenli.top, color: ustRenk),
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.zero,
                children: [
                  ?ust,
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      kenarBoslugu,
                      ust == null ? ustBosluk(context) : ustAralik,
                      kenarBoslugu,
                      ogeler.isEmpty ? 20 : 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: govde,
                    ),
                  ),
                  for (final o in ogeler)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        kenarBoslugu,
                        0,
                        kenarBoslugu,
                        10,
                      ),
                      child: o,
                    ),
                ],
              ),
            ),
            if (alt.isNotEmpty)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  kenarBoslugu,
                  12,
                  kenarBoslugu,
                  math.max(24, guvenli.bottom + 12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: alt,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Tasarımdaki 32 piksel üst boşluğun çubuktan sonra kalan kısmı.
  static double ustBosluk(BuildContext context) =>
      math.max(12, 32 - MediaQuery.paddingOf(context).top);
}

/// Renkli, köşeleri yuvarlak ve basılabilen yüzey.
class Yuzey extends StatelessWidget {
  const Yuzey({
    super.key,
    required this.renk,
    required this.child,
    this.onTap,
    this.kose = koseYaricapi,
    this.dolgu = EdgeInsets.zero,
    this.etiket,
    this.secili,
  });

  final Color renk;
  final Widget child;
  final VoidCallback? onTap;
  final double kose;
  final EdgeInsets dolgu;

  /// Ekran okuyucu için; yazısı olmayan düğmelerde gerekir.
  final String? etiket;
  final bool? secili;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: onTap != null ? true : null,
    label: etiket,
    selected: secili,
    child: Material(
      color: renk,
      borderRadius: BorderRadius.circular(kose),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: dolgu, child: child),
      ),
    ),
  );
}

class YuvarlakDugme extends StatelessWidget {
  const YuvarlakDugme({
    super.key,
    required this.simge,
    required this.etiket,
    required this.onTap,
    this.acik = false,
  });

  final Simge simge;
  final String etiket;
  final VoidCallback onTap;
  final bool acik;

  @override
  Widget build(BuildContext context) => Yuzey(
    etiket: etiket,
    renk: acik ? Renkler.beyaz : Renkler.kart,
    onTap: onTap,
    child: SizedBox.square(
      dimension: dokunmaAlani,
      child: Center(
        child: SimgeCizimi(
          simge,
          boyut: simge == Simge.kapat ? 20 : 22,
          kalinlik: switch (simge) {
            Simge.ara => 2.2,
            Simge.ucNokta => 3.2,
            _ => 2.4,
          },
          renk: acik ? Renkler.koyuMetin : Renkler.metin,
        ),
      ),
    ),
  );
}

/// Tam genişlikte düğme. Yazı büyütülürse yüksekliği artar.
class GenisDugme extends StatelessWidget {
  const GenisDugme(
    this.yazi, {
    super.key,
    required this.onTap,
    this.simge,
    this.koyu = false,
  });

  final String yazi;
  final VoidCallback onTap;
  final Simge? simge;
  final bool koyu;

  @override
  Widget build(BuildContext context) {
    final renk = koyu ? Renkler.metin : Renkler.koyuMetin;
    final yukseklik = koyu ? 52.0 : 56.0;
    return Yuzey(
      renk: koyu ? Renkler.kart : Renkler.beyaz,
      kose: yukseklik / 2,
      onTap: onTap,
      dolgu: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: yukseklik - 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (simge != null) ...[
              SimgeCizimi(simge!, boyut: 20, kalinlik: 2.6, renk: renk),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Text(
                yazi,
                textAlign: TextAlign.center,
                style: metinYazisi(17, 24, kalin: true).copyWith(color: renk),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Renkli zeminde seçilen yazı görünsün diye seçim, yazının renginde olur.
class RenkliSecim extends StatelessWidget {
  const RenkliSecim(this.yaziRengi, {super.key, required this.child});

  final Color yaziRengi;
  final Widget child;

  @override
  Widget build(BuildContext context) => TextSelectionTheme(
    data: TextSelectionThemeData(
      selectionColor: yaziRengi.withValues(alpha: 0.3),
      selectionHandleColor: yaziRengi,
    ),
    child: DefaultTextStyle.merge(
      style: TextStyle(color: yaziRengi),
      child: child,
    ),
  );
}

/// Konu renginde, ekranın üstünü kaplayan başlık bölümü.
class RenkliBaslik extends StatelessWidget {
  const RenkliBaslik({
    super.key,
    required this.konu,
    required this.sag,
    required this.children,
    this.aralik = 22,
    this.altBosluk = 26,
  });

  final Konu konu;

  /// Geri düğmesinin karşısında duran parça.
  final Widget sag;
  final List<Widget> children;
  final double aralik;
  final double altBosluk;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(
      kenarBoslugu,
      Sayfa.ustBosluk(context),
      kenarBoslugu,
      altBosluk,
    ),
    decoration: BoxDecoration(
      color: konu.renk,
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
    ),
    child: RenkliSecim(
      konu.yaziRengi,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 12,
            children: [
              YuvarlakDugme(
                simge: Simge.geri,
                etiket: 'Geri',
                acik: true,
                onTap: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: Align(alignment: Alignment.centerRight, child: sag),
              ),
            ],
          ),
          SizedBox(height: aralik),
          ...children,
        ],
      ),
    ),
  );
}

/// Bakılacak / Denendi / Arşiv sekmeleri.
class DurumSecici extends StatelessWidget {
  const DurumSecici(this.secili, {super.key, required this.onSec});

  final Durum secili;
  final ValueChanged<Durum> onSec;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5),
    decoration: BoxDecoration(
      color: Renkler.kart,
      borderRadius: BorderRadius.circular(28),
    ),
    child: Row(
      spacing: 6,
      children: [
        for (final d in Durum.values)
          Expanded(
            child: Semantics(
              container: true,
              button: true,
              selected: d == secili,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSec(d),
                // Dokunma alanı 56, görünen kısım 46.
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: d == secili ? Renkler.beyaz : Renkler.kart,
                      borderRadius: BorderRadius.circular(23),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        d.ad,
                        style: metinYazisi(15, 21, kalin: true).copyWith(
                          color: d == secili
                              ? Renkler.koyuMetin
                              : Renkler.metin,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Listelerdeki not kartı.
class NotKarti extends StatelessWidget {
  const NotKarti(
    this.not, {
    super.key,
    required this.onTap,
    this.ekBilgi = const [],
  });

  final Not not;
  final VoidCallback onTap;

  /// Aramada notun konusu ve durumu.
  final List<String> ekBilgi;

  @override
  Widget build(BuildContext context) {
    final simdi = DepoKapsami.of(context).simdi();
    final gecikti = not.gecikti(simdi);
    return Yuzey(
      renk: Renkler.kart,
      onTap: onTap,
      dolgu: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Text(
            not.gorunenBaslik,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: baslikYazisi(18, 23),
          ),
          if (not.gorunenMetin.isNotEmpty)
            Text(
              not.gorunenMetin.replaceAll(RegExp(r'\s+'), ' '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: metinYazisi(15, 21).copyWith(color: Renkler.kartIkincil),
            ),
          Text(
            [not.altBilgi(simdi), ...ekBilgi].join(' · '),
            style: metinYazisi(
              14,
              20,
              kalin: gecikti,
            ).copyWith(color: gecikti ? Renkler.sari : Renkler.ikincil),
          ),
        ],
      ),
    );
  }
}

/// Liste boşken ne yapılacağını söyleyen yazı.
class BosYazi extends StatelessWidget {
  const BosYazi(this.baslik, this.aciklama, {super.key});

  final String baslik;
  final String aciklama;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 28),
    child: Column(
      spacing: 6,
      children: [
        Text(baslik, textAlign: TextAlign.center, style: baslikYazisi(20, 26)),
        Text(
          aciklama,
          textAlign: TextAlign.center,
          style: metinYazisi(16, 23).copyWith(color: Renkler.ikincil),
        ),
      ],
    ),
  );
}

Future<T?> ekranAc<T>(BuildContext context, Widget ekran) =>
    Navigator.of(context).push(MaterialPageRoute<T>(builder: (_) => ekran));

/// Geri alınamayan işlerden önce sorar. Yalnızca açık onayda true döner.
Future<bool> onaySor(
  BuildContext context, {
  required String baslik,
  required String aciklama,
  required String onay,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (pencere) => AlertDialog(
        scrollable: true,
        title: Text(baslik),
        content: Text(aciklama),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(pencere).pop(false),
            child: const Text('Vazgeç'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Renkler.sari),
            onPressed: () => Navigator.of(pencere).pop(true),
            child: Text(onay),
          ),
        ],
      ),
    ) ??
    false;

/// Alttan açılan seçenek listesi.
Future<T?> alttanSec<T>(
  BuildContext context, {
  required String baslik,
  String? aciklama,
  required List<Widget> Function(void Function(T) sec) secenekler,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (sayfa) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(kenarBoslugu, 0, kenarBoslugu, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(baslik, style: baslikYazisi(22, 27)),
          if (aciklama != null)
            Text(
              aciklama,
              style: metinYazisi(16, 23).copyWith(color: Renkler.ikincil),
            ),
          const SizedBox(height: 2),
          ...secenekler((deger) => Navigator.of(sayfa).pop(deger)),
        ],
      ),
    ),
  ),
);

/// Yeni konu veya konu adı sorar. Aynı adda konu varsa uyarır.
Future<String?> konuAdiSor(
  BuildContext context, {
  required String baslik,
  String ilkDeger = '',
  int? haric,
  bool varOlanOlur = false,
}) => showDialog<String>(
  context: context,
  builder: (_) => _KonuAdiPenceresi(
    baslik,
    ilkDeger,
    haric,
    varOlanOlur ? null : DepoKapsami.oku(context),
  ),
);

class _KonuAdiPenceresi extends StatefulWidget {
  const _KonuAdiPenceresi(this.baslik, this.ilkDeger, this.haric, this.depo);

  final String baslik;
  final String ilkDeger;
  final int? haric;

  /// Verilirse aynı adda konu olup olmadığına bakılır.
  final Depo? depo;

  @override
  State<_KonuAdiPenceresi> createState() => _KonuAdiPenceresiState();
}

class _KonuAdiPenceresiState extends State<_KonuAdiPenceresi> {
  late final _yazi = TextEditingController(text: widget.ilkDeger);
  String? _hata;

  @override
  void dispose() {
    _yazi.dispose();
    super.dispose();
  }

  void _tamam() {
    final ad = _yazi.text.trim();
    if (ad.isEmpty) {
      setState(() => _hata = 'Bir ad yaz');
    } else if (widget.depo?.konuAdiVar(ad, haric: widget.haric) ?? false) {
      setState(() => _hata = 'Bu adda bir konu var');
    } else {
      Navigator.of(context).pop(ad);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.baslik),
    content: TextField(
      controller: _yazi,
      autofocus: true,
      maxLength: 40,
      textCapitalization: TextCapitalization.sentences,
      style: metinYazisi(17, 25),
      decoration: InputDecoration(hintText: 'Konu adı', errorText: _hata),
      onChanged: (_) => setState(() => _hata = null),
      onSubmitted: (_) => _tamam(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Vazgeç'),
      ),
      TextButton(
        style: TextButton.styleFrom(foregroundColor: Renkler.sari),
        onPressed: _tamam,
        child: const Text('Tamam'),
      ),
    ],
  );
}

/// Ekranın üstündeki kısa haber, ör. "Bunu zaten kaydettin".
class Bildirim extends StatelessWidget {
  const Bildirim(this.yazi, {super.key});

  final String yazi;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    decoration: BoxDecoration(
      color: Renkler.sari,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Semantics(
      liveRegion: true,
      child: Text(
        yazi,
        style: metinYazisi(
          16,
          23,
          kalin: true,
        ).copyWith(color: Renkler.koyuMetin),
      ),
    ),
  );
}
