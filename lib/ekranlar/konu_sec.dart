import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/modeller.dart';
import '../okuma/link.dart';
import '../okuma/video.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../sistem.dart';
import '../tema.dart';
import '../yorum/yorum.dart';
import 'ekler.dart';
import 'hatirlatma_bolumu.dart';
import 'hatirlatma_secici.dart';
import 'konu_secici.dart';
import 'not.dart';
import 'ozet_gorunumu.dart';
import 'link_gorunumu.dart';
import 'onemliye_tasi.dart';

/// Konusu seçilmemiş not, konu seçme ekranında açılır.
Future<void> notuAc(BuildContext context, Not not) => ekranAc<void>(
  context,
  not.konuBekliyor ? KonuSecEkrani(not.id) : NotEkrani(not.id),
);

/// Paylaşılan nota konu seçme ekranı. Not bu ekran açılmadan önce kaydedilir,
/// kapatılırsa "Konu bekliyor" olarak kalır.
class KonuSecEkrani extends StatefulWidget {
  const KonuSecEkrani(
    this.notId, {
    super.key,
    this.paylasimdan = false,
    this.bildirim,
  });

  final int notId;

  /// Kapanınca paylaşılan uygulamaya geri dönülür.
  final bool paylasimdan;
  final String? bildirim;

  @override
  State<KonuSecEkrani> createState() => _KonuSecEkraniState();
}

class _KonuSecEkraniState extends State<KonuSecEkrani> {
  final _secim = KonuSecimi();

  /// Kullanıcı değiştirmediyse boş.
  List<int>? _gunler;

  /// Yalnızca ekli notta: yapay zekâ görüntüye başlık yazmaz.
  TextEditingController? _baslik;
  String? _uyari;

  @override
  void dispose() {
    _baslik?.dispose();
    super.dispose();
  }

  Future<void> _kaydet() async {
    if (_secim.bos) {
      setState(() => _uyari = 'En az bir konu seç.');
      return;
    }
    final gezgin = Navigator.of(context);
    final depo = DepoKapsami.oku(context);
    if (_baslik case final b?) await depo.baslikYaz(widget.notId, b.text);
    await depo.konuSec(
      widget.notId,
      await _secim.kaydet(depo),
      hatirlatma: _gunler ?? depo.varsayilanGunler,
    );
    if (mounted) await hatirlatmaIzniSor(context);
    gezgin.pop();
  }

  @override
  Widget build(BuildContext context) {
    final not = DepoKapsami.of(context).not(widget.notId);
    // Not silinince ekran kapanırken bir an daha çizilir.
    if (not == null) return const Scaffold();
    // Öneri gelince en uygun konu seçili olur. Kullanıcı seçtiyse dokunulmaz.
    final oneri = not.yorum?.eskiKonular
        .where((id) => DepoKapsami.of(context).konu(id) != null)
        .firstOrNull;
    if (oneri != null && !_secim.dokunuldu && _secim.bos) {
      _secim.idler.add(oneri);
    }
    return PopScope(
      onPopInvokedWithResult: (kapandi, _) {
        if (kapandi && widget.paylasimdan) Sistem.arkayaGec();
      },
      child: Sayfa(
        govde: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Text(
                  not.tur == Tur.youtube
                      ? 'Videoyu nereye koyalım?'
                      : 'Bunu nereye koyalım?',
                  style: baslikYazisi(30, 38, kalinlik: 700),
                ),
              ),
              YuvarlakDugme(
                simge: Simge.kapat,
                etiket: 'Kapat',
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (widget.bildirim case final yazi?) Bildirim(yazi),
          if (not.ekler.isEmpty)
            _Onizleme(not)
          else ...[
            EkListesi(
              not.ekler,
              onTap: (e) => e.gorsel
                  ? ekranAc<void>(context, EkEkrani(e))
                  : Sistem.ekAc(e),
            ),
            const SizedBox(height: 12),
            Yuzey(
              renk: Renkler.kart,
              kose: 20,
              dolgu: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
              child: TextField(
                controller: _baslik ??= TextEditingController(text: not.baslik),
                textCapitalization: TextCapitalization.sentences,
                style: baslikYazisi(20, 25),
                decoration: const InputDecoration(
                  hintText: 'Başlık yaz',
                  hintStyle: TextStyle(color: Renkler.ikincil),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          if (nottakiHassasBilgi(not) case final tur?) ...[
            OnemliyeTasi(not, tur),
            const SizedBox(height: 20),
          ],
          KonuSecici(
            secim: _secim,
            yorum: not.yorum,
            onDegisti: () => setState(() => _uyari = null),
          ),
        ],
        alt: [
          if (_uyari case final uyari?) Uyari(uyari),
          HatirlatmaSatiri(
            _gunler ?? DepoKapsami.of(context).varsayilanGunler,
            onDegisti: (g) => setState(() => _gunler = g),
          ),
          GenisDugme('Kaydet', onTap: _kaydet),
          if (!widget.paylasimdan) ...[
            const SizedBox(height: 10),
            GenisDugme('Sil', koyu: true, onTap: () => notSil(context, not)),
          ],
        ],
      ),
    );
  }
}

class _Onizleme extends StatelessWidget {
  const _Onizleme(this.not);

  final Not not;

  @override
  Widget build(BuildContext context) {
    if (not.yorum case final yorum?) return _OzetliOnizleme(yorum, not.metin);
    final ana = not.okuma?.icerik?.ana;
    final ozet = ozetYazisi(context, not);
    final govde = ana?.gorunenMetin.isNotEmpty ?? false
        ? ana!.gorunenMetin
        : not.okuma?.sayfa?.metin ?? not.okuma?.elleMetin ?? '';
    return Yuzey(
      renk: Renkler.kart,
      dolgu: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (ana != null) YazarSatiri(ana),
          if (not.okuma?.video case final video?) ...[
            Text(video.baslik, style: baslikYazisi(20, 25)),
            Text(
              [
                if (video.kanal.isNotEmpty) video.kanal,
                if (video.sure case final sure?) sureYaz(sure),
              ].join(' · '),
              style: metinYazisi(15, 21).copyWith(color: Renkler.kartIkincil),
            ),
          ],
          if (not.okuma?.sayfa case final sayfa?)
            Text(sayfa.baslik, style: baslikYazisi(20, 25)),
          if (govde.isNotEmpty || not.okuma?.video == null)
            Text(
              govde.isNotEmpty ? govde : not.gorunenBaslik,
              maxLines: 7,
              overflow: TextOverflow.ellipsis,
              style: govde.isNotEmpty
                  ? metinYazisi(16, 23)
                  : baslikYazisi(22, 27),
            ),
          if (ana == null && not.link != null)
            Text(
              not.link!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: metinYazisi(15, 21).copyWith(color: Renkler.kartIkincil),
            ),
          if (not.tur == Tur.not && not.gorunenMetin.isNotEmpty)
            Text(
              not.gorunenMetin,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: metinYazisi(16, 23),
            ),
          if (not.tur != Tur.not && not.metin.isNotEmpty)
            Text(
              'Kendi notun: ${not.metin}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: metinYazisi(15, 21).copyWith(color: Renkler.sari),
            ),
          if (not.okuma case final okuma?
              when okuma.durum == OkumaDurumu.bekliyor ||
                  okuma.durum == OkumaDurumu.okunamadi)
            Text(
              okumaYazisi(okuma, not.tur),
              style: metinYazisi(15, 21).copyWith(color: Renkler.ikincil),
            )
          else if (ozet != null)
            Text(
              ozet,
              style: metinYazisi(15, 21).copyWith(color: Renkler.ikincil),
            ),
        ],
      ),
    );
  }
}

/// Tasarımdaki kart: başlık, özet ve "Sana faydası".
class _OzetliOnizleme extends StatelessWidget {
  const _OzetliOnizleme(this.yorum, this.kendiNotu);

  final Yorum yorum;
  final String kendiNotu;

  @override
  Widget build(BuildContext context) => Yuzey(
    renk: Renkler.kart,
    dolgu: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Text(yorum.baslik, style: baslikYazisi(22, 27)),
        Text(yorum.ozet, style: metinYazisi(16, 23)),
        if (yorum.anlar.isNotEmpty) ...[
          Text('Önemli anlar', style: metinYazisi(15, 21, kalin: true)),
          OnemliAnlar(yorum.anlar.take(4).toList()),
        ],
        if (yorum.fayda.isNotEmpty) FaydaKutusu(yorum.fayda),
        if (yorum.dikkat.isNotEmpty)
          Text(
            'Dikkat: ${yorum.dikkat}',
            style: metinYazisi(15, 21).copyWith(color: Renkler.sari),
          ),
        if (kendiNotu.isNotEmpty)
          Text(
            'Kendi notun: $kendiNotu',
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: metinYazisi(15, 21).copyWith(color: Renkler.ikincil),
          ),
      ],
    ),
  );
}
