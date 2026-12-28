import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/kasa.dart';
import '../depo/modeller.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../sistem.dart';
import '../tema.dart';
import '../yorum/anahtar.dart';
import 'arama.dart';
import 'ayarlar.dart';
import 'konu_bekleyenler.dart';
import 'konu_notlari.dart';
import 'konu_sec.dart';
import 'not.dart';
import 'not_duzenle.dart';
import 'onemli.dart';
import 'yedek_bolumu.dart';

class KonularEkrani extends StatelessWidget {
  const KonularEkrani({super.key});

  @override
  Widget build(BuildContext context) {
    final depo = DepoKapsami.of(context);
    final bekleyen = depo.enUzunBekleyen;
    final konusuzlar = depo.konuBekleyenler;
    // Özet özelliğinden önce kaydedilenler için bir kez sorulur.
    final eskiler =
        AnahtarKapsami.of(context).kayitli &&
            depo.ayar(Ayar.eskilerSoruldu) == null
        ? depo.ozetsizler
        : const <Not>[];
    final kartlar = [
      for (final k in depo.konular)
        _KonuKarti(
          ad: k.ad,
          altYazi: konuSayaci(depo.konununNotlari(k.id)),
          renk: k.renk,
          yaziRengi: k.yaziRengi,
          simge: k.simge,
          onTap: () => ekranAc<void>(context, KonuNotlariEkrani(k.id)),
        ),
      _KonuKarti(
        ad: 'Önemli',
        altYazi: 'Parmak iziyle açılır',
        renk: Renkler.kart,
        yaziRengi: Renkler.metin,
        simge: Simge.kilit,
        onTap: () =>
            OnemliEkrani.ac(Navigator.of(context), KasaKapsami.oku(context)),
      ),
    ];

    return Sayfa(
      govde: [
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: Text(
                'Konuların',
                style: baslikYazisi(36, 44, kalinlik: 700),
              ),
            ),
            YuvarlakDugme(
              simge: Simge.ara,
              etiket: 'Ara',
              onTap: () => ekranAc<void>(context, const AramaEkrani()),
            ),
            YuvarlakDugme(
              simge: Simge.ayar,
              etiket: 'Ayarlar',
              onTap: () => ekranAc<void>(context, const AyarlarEkrani()),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (konusuzlar.isNotEmpty) ...[
          _KonuBekliyorKarti(
            konusuzlar,
            onTap: () => ekranAc<void>(
              context,
              konusuzlar.length == 1
                  ? KonuSecEkrani(konusuzlar.single.id)
                  : const KonuBekleyenlerEkrani(),
            ),
          ),
          const SizedBox(height: 18),
        ],
        const _YedekUyarisi(),
        if (eskiler.isNotEmpty) ...[
          _EskileriOzetleKarti(eskiler),
          const SizedBox(height: 18),
        ],
        if (bekleyen != null) ...[
          _BekleyenKarti(
            bekleyen,
            onTap: () => ekranAc<void>(context, NotEkrani(bekleyen.id)),
          ),
          const SizedBox(height: 18),
        ] else if (depo.notlar.isEmpty) ...[
          const _IlkNotKarti(),
          const SizedBox(height: 18),
        ],
        for (var i = 0; i < kartlar.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Expanded(child: kartlar[i]),
                Expanded(
                  child: i + 1 < kartlar.length
                      ? kartlar[i + 1]
                      : const SizedBox(),
                ),
              ],
            ),
          ),
        ],
      ],
      alt: [
        GenisDugme(
          'Link ya da not ekle',
          simge: Simge.arti,
          onTap: () => ekranAc<void>(context, const NotDuzenleEkrani()),
        ),
      ],
    );
  }
}

/// "14 not, 5 yeni"
String konuSayaci(List<Not> notlar) {
  if (notlar.isEmpty) return 'Henüz not yok';
  final yeni = notlar.where((n) => n.yeni).length;
  return yeni > 0 ? '${notlar.length} not, $yeni yeni' : '${notlar.length} not';
}

class _KonuBekliyorKarti extends StatelessWidget {
  const _KonuBekliyorKarti(this.notlar, {required this.onTap});

  final List<Not> notlar;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Yuzey(
    renk: Renkler.kart,
    onTap: onTap,
    dolgu: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          'Konu bekliyor, ${notlar.length} not',
          style: metinYazisi(14, 20, kalin: true).copyWith(color: Renkler.sari),
        ),
        Text(
          notlar.first.gorunenBaslik,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: baslikYazisi(21, 26).copyWith(color: Renkler.beyaz),
        ),
        Text(
          'Nereye koyacağını seç',
          style: metinYazisi(15, 21).copyWith(color: Renkler.kartIkincil),
        ),
      ],
    ),
  );
}

class _EskileriOzetleKarti extends StatelessWidget {
  const _EskileriOzetleKarti(this.notlar);

  final List<Not> notlar;

  @override
  Widget build(BuildContext context) {
    final depo = DepoKapsami.of(context);
    return Yuzey(
      renk: Renkler.kart,
      dolgu: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Text(
            'Kayıtlı ${notlar.length} link de özetlensin mi?',
            style: baslikYazisi(21, 26),
          ),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: GenisDugme(
                  'Özetle',
                  onTap: () async {
                    await depo.ayarYaz(Ayar.eskilerSoruldu, 'evet');
                    await depo.yorumIste([for (final n in notlar) n.id]);
                  },
                ),
              ),
              Expanded(
                child: TextButton(
                  onPressed: () => depo.ayarYaz(Ayar.eskilerSoruldu, 'hayir'),
                  child: const Text('Gerek yok'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _IlkNotKarti extends StatelessWidget {
  const _IlkNotKarti();

  @override
  Widget build(BuildContext context) => Yuzey(
    renk: Renkler.kart,
    dolgu: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text('Henüz not yok', style: baslikYazisi(21, 26)),
        Text(
          'Alttaki düğmeye bas, aklındakini yaz ve bir konu seç.',
          style: metinYazisi(15, 21).copyWith(color: Renkler.kartIkincil),
        ),
      ],
    ),
  );
}

/// Otomatik yedek durduysa ana ekranda görünür, dokununca Ayarlar açılır.
class _YedekUyarisi extends StatefulWidget {
  const _YedekUyarisi();

  @override
  State<_YedekUyarisi> createState() => _YedekUyarisiState();
}

class _YedekUyarisiState extends State<_YedekUyarisi> {
  late final AppLifecycleListener _yasam;
  String? _sorun;

  @override
  void initState() {
    super.initState();
    _yasam = AppLifecycleListener(onResume: _bak);
    _bak();
  }

  @override
  void dispose() {
    _yasam.dispose();
    super.dispose();
  }

  Future<void> _bak() async {
    final yer = await Sistem.yedekYeriDurumu();
    if (!mounted) return;
    final sorun = yer == null
        ? null
        : yedekSorunu(yer, DepoKapsami.oku(context).simdi());
    if (sorun != _sorun) setState(() => _sorun = sorun);
  }

  @override
  Widget build(BuildContext context) {
    final sorun = _sorun;
    if (sorun == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Yuzey(
        renk: Renkler.kart,
        onTap: () async {
          await ekranAc<void>(context, const AyarlarEkrani());
          await _bak();
        },
        dolgu: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(
              'Yedek alınamıyor',
              style: baslikYazisi(21, 26).copyWith(color: Renkler.sari),
            ),
            Text(
              sorun,
              style: metinYazisi(15, 21).copyWith(color: Renkler.kartIkincil),
            ),
          ],
        ),
      ),
    );
  }
}

class _BekleyenKarti extends StatelessWidget {
  const _BekleyenKarti(this.not, {required this.onTap});

  final Not not;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Yuzey(
    renk: Renkler.kart,
    onTap: onTap,
    dolgu: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          '${not.bekledigiGun(DepoKapsami.of(context).simdi())} gündür seni bekliyor',
          style: metinYazisi(14, 20, kalin: true).copyWith(color: Renkler.sari),
        ),
        Text(
          not.gorunenBaslik,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: baslikYazisi(21, 26).copyWith(color: Renkler.beyaz),
        ),
        Text(
          'Şimdi bak, ${_okumaDakikasi(not)} dakikada okunur',
          style: metinYazisi(15, 21).copyWith(color: Renkler.kartIkincil),
        ),
      ],
    ),
  );
}

class _KonuKarti extends StatelessWidget {
  const _KonuKarti({
    required this.ad,
    required this.altYazi,
    required this.renk,
    required this.yaziRengi,
    required this.simge,
    required this.onTap,
  });

  final String ad;
  final String altYazi;
  final Color renk;
  final Color yaziRengi;
  final Simge simge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Yuzey(
    renk: renk,
    onTap: onTap,
    dolgu: const EdgeInsets.all(16),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 142 - 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          SimgeCizimi(simge, renk: yaziRengi),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  ad,
                  style: baslikYazisi(19, 23).copyWith(color: yaziRengi),
                ),
                Text(
                  altYazi,
                  style: metinYazisi(14, 20).copyWith(color: yaziRengi),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

int _okumaDakikasi(Not not) =>
    ([
              not.baslik,
              not.metin,
              ?not.okuma?.icerik?.okunacakMetin,
              ?not.okuma?.elleMetin,
            ].join(' ').trim().split(RegExp(r'\s+')).length /
            200)
        .ceil();
