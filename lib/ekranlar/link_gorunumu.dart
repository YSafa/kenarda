import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/modeller.dart';
import '../okuma/link.dart';
import '../okuma/sayfa.dart';
import '../okuma/tweet.dart';
import '../okuma/video.dart';
import '../parcalar.dart';
import '../tema.dart';
import 'linkli_metin.dart';

/// Bekleyen veya okunamayan linkin açıklaması.
String okumaYazisi(Okuma o, Tur tur) => switch (o.durum) {
  OkumaDurumu.bekliyor when o.neden.isEmpty => switch (tur) {
    Tur.web => 'Sayfa okunuyor…',
    Tur.youtube => 'Video bilgisi okunuyor…',
    _ => 'Tweet okunuyor…',
  },
  OkumaDurumu.okunamadi => 'Okunamadı: ${o.neden}',
  _ => o.neden,
};

/// Notun içindeki tweet veya web sayfası, ya da neden okunamadığı.
class LinkGorunumu extends StatelessWidget {
  const LinkGorunumu(this.not, {super.key});

  final Not not;

  Future<void> _metinEkle(BuildContext context) async {
    final depo = DepoKapsami.oku(context);
    final metin = await showDialog<String>(
      context: context,
      builder: (_) => _MetinPenceresi(not.okuma?.elleMetin ?? '', not.tur),
    );
    if (metin != null) await depo.metinEkle(not.id, metin);
  }

  @override
  Widget build(BuildContext context) {
    final okuma = not.okuma!;
    final ikincil = metinYazisi(15, 21).copyWith(color: Renkler.ikincil);
    switch (okuma.durum) {
      case OkumaDurumu.bekliyor:
        return Text(okumaYazisi(okuma, not.tur), style: ikincil);
      case OkumaDurumu.okunamadi:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text(switch (not.tur) {
              Tur.web => 'Sayfa okunamadı',
              Tur.youtube => 'Video okunamadı',
              _ => 'Tweet okunamadı',
            }, style: metinYazisi(17, 24, kalin: true)),
            Text(okuma.neden, style: metinYazisi(16, 23)),
            const SizedBox(height: 2),
            GenisDugme(
              'Metni kendin ekle',
              koyu: true,
              onTap: () => _metinEkle(context),
            ),
            GenisDugme(
              'Yeniden dene',
              koyu: true,
              onTap: () => DepoKapsami.oku(context).yenidenOku(not.id),
            ),
          ],
        );
      case OkumaDurumu.elle:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text(
              'Senin eklediğin metin',
              style: metinYazisi(17, 24, kalin: true),
            ),
            LinkliMetin(okuma.elleMetin, stil: metinYazisi(17, 25)),
            GenisDugme(
              'Metni değiştir',
              koyu: true,
              onTap: () => _metinEkle(context),
            ),
          ],
        );
      case OkumaDurumu.okundu:
        if (okuma.sayfa case final sayfa?) return _Sayfa(sayfa);
        if (okuma.video case final video?) return _Video(video);
        final parcalar = okuma.icerik!.parcalar;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            if (parcalar.length > 1)
              Text(
                'Zincir, ${parcalar.length} tweet',
                style: metinYazisi(17, 24, kalin: true),
              ),
            for (final p in parcalar)
              Yuzey(
                renk: Renkler.kart,
                kose: 20,
                dolgu: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                child: _Parca(p),
              ),
          ],
        );
    }
  }
}

class _Sayfa extends StatelessWidget {
  const _Sayfa(this.sayfa);

  final SayfaIcerigi sayfa;

  @override
  Widget build(BuildContext context) => Yuzey(
    renk: Renkler.kart,
    kose: 20,
    dolgu: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          sayfa.site,
          style: metinYazisi(
            15,
            21,
            kalin: true,
          ).copyWith(color: Renkler.ikincil),
        ),
        SelectableText(sayfa.baslik, style: baslikYazisi(19, 24)),
        _UzunMetin(sayfa.metin),
      ],
    ),
  );
}

class _Video extends StatelessWidget {
  const _Video(this.video);

  final VideoIcerigi video;

  @override
  Widget build(BuildContext context) => Yuzey(
    renk: Renkler.kart,
    kose: 20,
    dolgu: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          [
            if (video.kanal.isNotEmpty) video.kanal,
            if (video.sure case final sure?) sureYaz(sure),
          ].join(' · '),
          style: metinYazisi(
            15,
            21,
            kalin: true,
          ).copyWith(color: Renkler.ikincil),
        ),
        SelectableText(video.baslik, style: baslikYazisi(19, 24)),
        if (video.aciklama.isNotEmpty) _UzunMetin(video.aciklama),
      ],
    ),
  );
}

class YazarSatiri extends StatelessWidget {
  const YazarSatiri(this.parca, {super.key});

  final TweetParcasi parca;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: parca.ad,
      style: metinYazisi(15, 21, kalin: true),
      children: [
        TextSpan(
          text: ' @${parca.kullanici}',
          style: metinYazisi(15, 21).copyWith(color: Renkler.ikincil),
        ),
      ],
    ),
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
  );
}

class _Parca extends StatelessWidget {
  const _Parca(this.parca);

  final TweetParcasi parca;

  String get _medya => [
    if (parca.gorseller.isNotEmpty) '${parca.gorseller.length} görsel',
    if (parca.videoSayisi > 0) '${parca.videoSayisi} video',
  ].join(' ve ');

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      YazarSatiri(parca),
      if (parca.gorunenMetin.isNotEmpty)
        LinkliMetin(parca.gorunenMetin, stil: metinYazisi(17, 25)),
      if (parca.ceviri.isNotEmpty) _Orijinal(parca.metin),
      if (parca.makaleBasligi.isNotEmpty)
        SelectableText(parca.makaleBasligi, style: baslikYazisi(19, 24)),
      if (parca.makale.isNotEmpty) _UzunMetin(parca.makale),
      if (_medya.isNotEmpty)
        Text(
          '$_medya var',
          style: metinYazisi(14, 20).copyWith(color: Renkler.ikincil),
        ),
      if (parca.alinti case final alinti?)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: Renkler.kesikCizgi),
            borderRadius: BorderRadius.circular(16),
          ),
          child: _Parca(alinti),
        ),
    ],
  );
}

/// Türkçe çevirinin altında, istenince açılan asıl metin.
class _Orijinal extends StatefulWidget {
  const _Orijinal(this.metin);

  final String metin;

  @override
  State<_Orijinal> createState() => _OrijinalState();
}

class _OrijinalState extends State<_Orijinal> {
  var _acik = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _AcKapa(
        _acik ? 'Orijinalini gizle' : 'Orijinalini göster',
        onTap: () => setState(() => _acik = !_acik),
      ),
      if (_acik)
        LinkliMetin(
          widget.metin,
          stil: metinYazisi(16, 23).copyWith(color: Renkler.kartIkincil),
        ),
    ],
  );
}

class _AcKapa extends StatelessWidget {
  const _AcKapa(this.yazi, {required this.onTap});

  final String yazi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      padding: EdgeInsets.zero,
      foregroundColor: Renkler.sari,
    ),
    onPressed: onTap,
    child: Text(yazi),
  );
}

/// Uzun makalenin veya sayfanın başı görünür, kalanı istenince açılır.
class _UzunMetin extends StatefulWidget {
  const _UzunMetin(this.metin);

  final String metin;

  @override
  State<_UzunMetin> createState() => _UzunMetinState();
}

class _UzunMetinState extends State<_UzunMetin> {
  static const _kisa = 500;

  /// Yarım kalan link yanlış yere gider, linkin öncesinden kesilir.
  int get _kesim =>
      linkYerleri(widget.metin)
          .where((y) => y.$1 < _kisa && y.$2 > _kisa)
          .firstOrNull
          ?.$1 ??
      _kisa;
  var _acik = false;

  @override
  Widget build(BuildContext context) {
    final uzun = widget.metin.length > _kisa + 100;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LinkliMetin(
          uzun && !_acik
              ? '${widget.metin.substring(0, _kesim).trimRight()}…'
              : widget.metin,
          stil: metinYazisi(16, 23),
        ),
        if (uzun)
          _AcKapa(
            _acik ? 'Kısalt' : 'Devamını göster',
            onTap: () => setState(() => _acik = !_acik),
          ),
      ],
    );
  }
}

class _MetinPenceresi extends StatefulWidget {
  const _MetinPenceresi(this.ilk, this.tur);

  final String ilk;
  final Tur tur;

  @override
  State<_MetinPenceresi> createState() => _MetinPenceresiState();
}

class _MetinPenceresiState extends State<_MetinPenceresi> {
  late final _yazi = TextEditingController(text: widget.ilk);

  @override
  void dispose() {
    _yazi.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(switch (widget.tur) {
      Tur.web => 'Sayfanın metni',
      Tur.youtube => 'Videoda ne anlatılıyor?',
      _ => 'Tweetin metni',
    }),
    content: TextField(
      controller: _yazi,
      autofocus: true,
      minLines: 4,
      maxLines: 10,
      keyboardType: TextInputType.multiline,
      style: metinYazisi(17, 25),
      decoration: const InputDecoration(hintText: 'Metni buraya yapıştır'),
      onChanged: (_) => setState(() {}),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Vazgeç'),
      ),
      TextButton(
        style: TextButton.styleFrom(foregroundColor: Renkler.sari),
        onPressed: _yazi.text.trim().isEmpty
            ? null
            : () => Navigator.of(context).pop(_yazi.text.trim()),
        child: const Text('Ekle'),
      ),
    ],
  );
}
