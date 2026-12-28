import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/modeller.dart';
import '../parcalar.dart';
import '../tema.dart';
import '../yorum/yorum.dart';

/// Kullanıcının konu seçimi. Yeni konular ancak [kaydet] ile eklenir.
class KonuSecimi {
  KonuSecimi([Iterable<int> ilk = const []]) : idler = {...ilk};

  final Set<int> idler;

  /// Seçilmiş ama henüz konu olmamış öneriler.
  final yeniler = <String>{};

  /// Kullanıcı bir konuya dokunduysa sonradan gelen öneri seçimi değiştirmez.
  var dokunuldu = false;

  int get sayi => idler.length + yeniler.length;
  bool get bos => sayi == 0;

  /// Seçilen yeni konuları ekler, bütün konu numaralarını döndürür.
  Future<Set<int>> kaydet(Depo depo) async {
    for (final ad in yeniler) {
      final ayni = depo.konular
          .where((k) => sade(k.ad) == sade(ad))
          .firstOrNull;
      idler.add(ayni?.id ?? await depo.konuEkle(ad));
    }
    yeniler.clear();
    return idler;
  }
}

/// Konu düğmeleri. [yorum] verilirse önce 3 var olan ve 3 yeni konu önerilir,
/// kalan konular "Diğer konular" ile açılır.
class KonuSecici extends StatefulWidget {
  const KonuSecici({
    super.key,
    required this.secim,
    required this.onDegisti,
    this.yorum,
  });

  final KonuSecimi secim;
  final VoidCallback onDegisti;
  final Yorum? yorum;

  @override
  State<KonuSecici> createState() => _KonuSeciciState();
}

class _KonuSeciciState extends State<KonuSecici> {
  var _digerleriAcik = false;

  void _degistir(void Function() islem) {
    widget.secim.dokunuldu = true;
    setState(islem);
    widget.onDegisti();
  }

  String get _ipucu => switch (widget.secim.sayi) {
    0 => 'En az bir konu seç',
    1 => 'Birden fazla seçebilirsin',
    final n => '$n konuda da görünecek',
  };

  Future<void> _kendimYazayim() async {
    final ad = await konuAdiSor(
      context,
      baslik: 'Hangi konu?',
      varOlanOlur: true,
    );
    if (ad == null || !mounted) return;
    final ayni = DepoKapsami.oku(context).konular
        .where((k) => sade(k.ad) == sade(ad))
        .firstOrNull;
    _degistir(() {
      if (ayni == null) {
        widget.secim.yeniler.add(ad);
      } else {
        widget.secim.idler.add(ayni.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final konular = DepoKapsami.of(context).konular;
    final secim = widget.secim;
    final onerilen = [
      for (final id in widget.yorum?.eskiKonular ?? const <int>[])
        ?konular.where((k) => k.id == id).firstOrNull,
    ];
    final adlar = {for (final k in konular) sade(k.ad)};
    final yeniler = {
      for (final ad in widget.yorum?.yeniKonular ?? const <String>[])
        if (!adlar.contains(sade(ad))) ad,
      // Kullanıcının kendi yazdığı da düğme olarak görünür.
      ...secim.yeniler,
    };
    final oneriVar = widget.yorum != null;
    final digerleri = [
      for (final k in konular)
        if (!onerilen.contains(k)) k,
    ];

    Widget dugme(Konu k) => _KonuDugmesi(
      ad: k.ad,
      renk: k.renk,
      yaziRengi: k.yaziRengi,
      secili: secim.idler.contains(k.id),
      onTap: () => _degistir(() {
        if (!secim.idler.remove(k.id)) secim.idler.add(k.id);
      }),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          oneriVar ? 'Önerilen konular' : 'Konular',
          style: metinYazisi(17, 24, kalin: true),
        ),
        const SizedBox(height: 2),
        Text(
          _ipucu,
          style: metinYazisi(15, 21).copyWith(color: Renkler.ikincil),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final k in oneriVar ? onerilen : konular) dugme(k),
            for (final ad in yeniler)
              _KonuDugmesi(
                ad: '+ $ad',
                renk: Renkler.beyaz,
                yaziRengi: Renkler.koyuMetin,
                etiket: 'Yeni konu: $ad',
                secili: secim.yeniler.contains(ad),
                onTap: () => _degistir(() {
                  if (!secim.yeniler.remove(ad)) secim.yeniler.add(ad);
                }),
              ),
            _KendimYazayim(onTap: _kendimYazayim),
            // Kapalıyken de seçili olan konu gözden kaybolmaz.
            if (oneriVar)
              for (final k in digerleri)
                if (_digerleriAcik || secim.idler.contains(k.id)) dugme(k),
          ],
        ),
        if (oneriVar && digerleri.isNotEmpty)
          TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              foregroundColor: Renkler.sari,
            ),
            onPressed: () => setState(() => _digerleriAcik = !_digerleriAcik),
            child: Text(_digerleriAcik ? 'Diğerlerini gizle' : 'Diğer konular'),
          ),
      ],
    );
  }
}

/// Kaydet düğmesinin üstünde duran sarı uyarı.
class Uyari extends StatelessWidget {
  const Uyari(this.yazi, {super.key});

  final String yazi;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        yazi,
        textAlign: TextAlign.center,
        style: metinYazisi(15, 21, kalin: true).copyWith(color: Renkler.sari),
      ),
    ),
  );
}

const _dugmeDolgusu = EdgeInsets.symmetric(horizontal: 18, vertical: 12);

class _KonuDugmesi extends StatelessWidget {
  const _KonuDugmesi({
    required this.ad,
    required this.renk,
    required this.yaziRengi,
    required this.secili,
    required this.onTap,
    this.etiket,
  });

  final String ad;
  final Color renk;
  final Color yaziRengi;
  final bool secili;
  final VoidCallback onTap;
  final String? etiket;

  @override
  Widget build(BuildContext context) => Yuzey(
    secili: secili,
    renk: secili ? renk : Renkler.kart,
    onTap: onTap,
    dolgu: _dugmeDolgusu,
    child: Text(
      ad,
      semanticsLabel: etiket,
      style: metinYazisi(
        16,
        24,
        kalin: true,
      ).copyWith(color: secili ? yaziRengi : Renkler.metin),
    ),
  );
}

class _KendimYazayim extends StatelessWidget {
  const _KendimYazayim({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _KesikCerceve(),
    child: Yuzey(
      renk: Colors.transparent,
      onTap: onTap,
      // Tasarımda 2 piksellik çerçeve dolgunun dışında.
      dolgu: _dugmeDolgusu + const EdgeInsets.symmetric(horizontal: 2),
      child: Text('Kendim yazayım', style: metinYazisi(16, 24, kalin: true)),
    ),
  );
}

class _KesikCerceve extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cerceve = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(koseYaricapi - 1),
        ),
      );
    final firca = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Renkler.kesikCizgi;
    for (final PathMetric parca in cerceve.computeMetrics()) {
      final adet = (parca.length / 10).round();
      final adim = parca.length / adet;
      for (var i = 0; i < adet; i++) {
        canvas.drawPath(
          parca.extractPath(i * adim, i * adim + adim * 0.6),
          firca,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_KesikCerceve eski) => false;
}
