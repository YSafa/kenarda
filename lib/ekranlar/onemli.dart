import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/kasa.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../sistem.dart';
import '../tema.dart';
import 'onemli_duzenle.dart';

/// Tasarımdaki kart renkleri.
const _renkler = [
  Color(0xFFFFD24A),
  Color(0xFFF7A6C4),
  Color(0xFFFF9A3D),
  Color(0xFF8ED6B8),
];

class OnemliEkrani extends StatefulWidget {
  const OnemliEkrani({super.key, this.bildirim});

  final String? bildirim;

  /// Ekranı açar, çıkılınca kilitler. [yerine] açık olan ekranın yerini alır.
  static Future<void> ac(
    NavigatorState gezgin,
    Kasa kasa, {
    String? bildirim,
    bool yerine = false,
  }) async {
    final yol = MaterialPageRoute<void>(
      builder: (_) => OnemliEkrani(bildirim: bildirim),
    );
    await Sistem.gizliEkran(true);
    await (yerine ? gezgin.pushReplacement(yol) : gezgin.push(yol));
    kasa.kilitle();
    await Sistem.gizliEkran(false);
  }

  @override
  State<OnemliEkrani> createState() => _OnemliEkraniState();
}

class _OnemliEkraniState extends State<OnemliEkrani> {
  final _gosterilen = <int>{};
  String? _haber;

  /// Parmak izi yalnızca ekran ilk açılınca kendiliğinden sorulur.
  /// Çıkarken veya arka plandan dönünce düğme beklenir.
  var _acildi = false;

  @override
  Widget build(BuildContext context) {
    final kasa = KasaKapsami.of(context);
    if (kasa.acik) {
      _acildi = true;
    } else {
      _gosterilen.clear();
      _haber = null;
    }
    final baslik = [
      Align(
        alignment: Alignment.centerLeft,
        child: YuvarlakDugme(
          simge: Simge.geri,
          etiket: 'Geri',
          acik: true,
          onTap: () => Navigator.of(context).pop(),
        ),
      ),
      const SizedBox(height: 22),
      Text(
        'Önemli',
        style: baslikYazisi(
          36,
          44,
          kalinlik: 700,
        ).copyWith(color: Renkler.beyaz),
      ),
      const SizedBox(height: 8),
      Text(
        'Parmak izinle açılır. Yapay zekâya gönderilmez, özetlenmez.',
        style: metinYazisi(17, 25).copyWith(color: Renkler.kartIkincil),
      ),
      const SizedBox(height: 22),
    ];
    if (!kasa.acik) {
      return Sayfa(
        govde: [
          ...baslik,
          KilitliAlan(hemenSor: !_acildi),
        ],
      );
    }

    final kayitlar = kasa.kayitlar;
    return Sayfa(
      govde: [
        ...baslik,
        if (_haber ?? widget.bildirim case final yazi?) Bildirim(yazi),
        if (kasa.yedekEksik(DepoKapsami.of(context).ayar(Ayar.onemliYedek)))
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              'Bu kayıtların güncel yedeği yok. Uygulama silinir ya da ekran '
              'kilidin kapanırsa açılamazlar. Ayarlar\'dan parolayla dosyaya '
              'aktar.',
              style: metinYazisi(15, 21).copyWith(color: Renkler.sari),
            ),
          ),
        if (kayitlar.isEmpty)
          const BosYazi(
            'Henüz kayıt yok',
            'IBAN, üyelik kodu, adres gibi bilgileri buraya ekle.',
          ),
      ],
      ogeler: [
        for (final k in kayitlar)
          _Kart(
            k,
            key: ValueKey(k.id),
            acik: _gosterilen.contains(k.id),
            onCevir: () => setState(
              () => _gosterilen.remove(k.id) ? null : _gosterilen.add(k.id),
            ),
            onKopyala: () async {
              await Sistem.gizliKopyala(k.metin);
              if (mounted) setState(() => _haber = 'Kopyalandı.');
            },
          ),
      ],
      alt: [
        GenisDugme(
          'Önemli not ekle',
          onTap: () => ekranAc<void>(context, const OnemliDuzenleEkrani()),
        ),
      ],
    );
  }
}

/// Bölüm kilitliyken görünür: neden açılmadığı ve yeniden deneme düğmesi.
class KilitliAlan extends StatefulWidget {
  const KilitliAlan({super.key, this.hemenSor = false});

  /// Düğmeye basmadan parmak izi sorar.
  final bool hemenSor;

  @override
  State<KilitliAlan> createState() => _KilitliAlanState();
}

class _KilitliAlanState extends State<KilitliAlan> {
  KasaSorunu? _sorun;
  var _soruluyor = false;

  @override
  void initState() {
    super.initState();
    if (widget.hemenSor) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _ac());
    }
  }

  Future<void> _ac() async {
    if (_soruluyor || !mounted) return;
    _soruluyor = true;
    try {
      await KasaKapsami.oku(context).ac();
    } on KasaHatasi catch (h) {
      if (mounted) setState(() => _sorun = h.sorun);
    } finally {
      _soruluyor = false;
    }
  }

  Future<void> _sifirla() async {
    final kasa = KasaKapsami.oku(context);
    final onay = await onaySor(
      context,
      baslik: 'Önemli bölümü sıfırlansın mı?',
      aciklama:
          'Açılamayan kayıtlar telefondan kalıcı olarak silinir. Normal '
          'notlarına dokunulmaz.',
      onay: 'Sıfırla',
    );
    if (!onay) return;
    try {
      await kasa.sifirla();
    } on KasaHatasi catch (h) {
      if (mounted) setState(() => _sorun = h.sorun);
      return;
    }
    if (mounted) setState(() => _sorun = null);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      Semantics(
        liveRegion: true,
        child: BosYazi('Kilitli', _sorun?.yazi ?? 'Açmak için doğrula.'),
      ),
      GenisDugme('Kilidi aç', onTap: _ac),
      if (_sorun?.kayip ?? false)
        GenisDugme('Sıfırla', koyu: true, onTap: _sifirla),
    ],
  );
}

class _Kart extends StatelessWidget {
  const _Kart(
    this.kayit, {
    super.key,
    required this.acik,
    required this.onCevir,
    required this.onKopyala,
  });

  final OnemliKayit kayit;
  final bool acik;
  final VoidCallback onCevir;
  final VoidCallback onKopyala;

  @override
  Widget build(BuildContext context) => Yuzey(
    renk: _renkler[kayit.id % _renkler.length],
    dolgu: const EdgeInsets.fromLTRB(20, 16, 14, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    kayit.baslik,
                    style: baslikYazisi(
                      19,
                      24,
                    ).copyWith(color: Renkler.koyuMetin),
                  ),
                  if (!acik)
                    Text(
                      '•••• •••• ••••',
                      semanticsLabel: 'Gizli',
                      maxLines: 1,
                      style: metinYazisi(
                        15,
                        21,
                        kalin: true,
                      ).copyWith(color: Renkler.koyuMetin),
                    ),
                ],
              ),
            ),
            _KartDugmesi(acik ? 'Gizle' : 'Göster', onCevir),
          ],
        ),
        if (acik) ...[
          Text(
            kayit.metin,
            style: metinYazisi(17, 25).copyWith(color: Renkler.koyuMetin),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _KartDugmesi('Kopyala', onKopyala),
              _KartDugmesi(
                'Düzenle',
                () => ekranAc<void>(context, OnemliDuzenleEkrani(kayit: kayit)),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

class _KartDugmesi extends StatelessWidget {
  const _KartDugmesi(this.yazi, this.onTap);

  final String yazi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Yuzey(
    renk: Renkler.koyuMetin,
    onTap: onTap,
    dolgu: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: dokunmaAlani - 24),
      child: Text(
        yazi,
        style: metinYazisi(15, 24, kalin: true).copyWith(color: Renkler.beyaz),
      ),
    ),
  );
}
