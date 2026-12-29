import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/modeller.dart';
import '../hatirlatma.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../tema.dart';

/// Bir nota en fazla bu kadar bildirim eklenir.
const enFazlaHatirlatma = 5;

/// "Bildirim ekle" sırayla bunları önerir.
const _oneriler = [3, 7, 14, 30, 60, 90];

/// Hatırlatma günlerini alttan açılan pencerede seçtirir. Vazgeçilirse null.
Future<List<int>?> hatirlatmaSec(
  BuildContext context,
  List<int> gunler, {
  String baslik = 'Ne zaman hatırlatayım?',
  bool tarihli = true,
}) => showModalBottomSheet<List<int>>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _Secici(gunler, baslik, tarihli),
);

class _Secici extends StatefulWidget {
  const _Secici(this.gunler, this.baslik, this.tarihli);

  final List<int> gunler;
  final String baslik;

  /// Ayarlar'da günün tarihi yazılmaz, her not için farklıdır.
  final bool tarihli;

  @override
  State<_Secici> createState() => _SeciciState();
}

class _SeciciState extends State<_Secici> {
  // Gün değişirken satırlar yer değiştirmesin diye sıra kaydederken yapılır.
  late final _gunler = [...widget.gunler];

  /// Aynı güne iki bildirim olmaz, dolu gün atlanır.
  void _kaydir(int i, int yon) {
    var yeni = _gunler[i] + yon;
    while (_gunler.contains(yeni)) {
      yeni += yon;
    }
    if (yeni < 1 || yeni > 365) return;
    setState(() => _gunler[i] = yeni);
  }

  void _ekle() {
    final son = _gunler.fold(0, (a, g) => g > a ? g : a);
    final yeni = _oneriler.where((g) => g > son).firstOrNull ?? son + 30;
    if (yeni <= 365) setState(() => _gunler.add(yeni));
  }

  Future<void> _tarihSec(int i) async {
    final an = DepoKapsami.oku(context).simdi();
    final bugun = DateTime(an.year, an.month, an.day);
    final secilen = await showDatePicker(
      context: context,
      initialDate: DateTime(an.year, an.month, an.day + _gunler[i]),
      firstDate: DateTime(an.year, an.month, an.day + 1),
      lastDate: DateTime(an.year, an.month, an.day + 365),
      helpText: 'Hatırlatma günü',
      cancelText: 'Vazgeç',
      confirmText: 'Tamam',
    );
    if (secilen == null || !mounted) return;
    final gun = (secilen.difference(bugun).inHours / 24).round();
    setState(() {
      _gunler[i] = gun;
      // Başka satır da bu gündeyse tek bildirim kalır.
      for (var j = _gunler.length - 1; j >= 0; j--) {
        if (j != i && _gunler[j] == gun) _gunler.removeAt(j);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final an = DepoKapsami.oku(context).simdi();
    final ikincil = metinYazisi(15, 21).copyWith(color: Renkler.ikincil);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(kenarBoslugu, 0, kenarBoslugu, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Text(widget.baslik, style: baslikYazisi(22, 27)),
            if (_gunler.isEmpty) Text('Bildirim gelmeyecek.', style: ikincil),
            for (final (i, g) in _gunler.indexed)
              Row(
                spacing: 8,
                children: [
                  YuvarlakDugme(
                    simge: Simge.eksi,
                    etiket: 'Bir gün önce',
                    onTap: () => _kaydir(i, -1),
                  ),
                  Expanded(
                    child: Yuzey(
                      renk: Renkler.zemin,
                      kose: 20,
                      onTap: widget.tarihli ? () => _tarihSec(i) : null,
                      dolgu: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: dokunmaAlani - 12,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              gunYazisi(g),
                              textAlign: TextAlign.center,
                              style: metinYazisi(17, 23, kalin: true),
                            ),
                            if (widget.tarihli)
                              Text(
                                tarihYazisi(
                                  DateTime(an.year, an.month, an.day + g),
                                ),
                                textAlign: TextAlign.center,
                                style: metinYazisi(
                                  13,
                                  18,
                                ).copyWith(color: Renkler.ikincil),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  YuvarlakDugme(
                    simge: Simge.arti,
                    etiket: 'Bir gün sonra',
                    onTap: () => _kaydir(i, 1),
                  ),
                  YuvarlakDugme(
                    simge: Simge.kapat,
                    etiket: 'Bu bildirimi kaldır',
                    onTap: () => setState(() => _gunler.removeAt(i)),
                  ),
                ],
              ),
            if (_gunler.length < enFazlaHatirlatma)
              GenisDugme(
                'Bildirim ekle',
                simge: Simge.arti,
                koyu: true,
                onTap: _ekle,
              ),
            GenisDugme(
              'Tamam',
              onTap: () => Navigator.of(context).pop([..._gunler]..sort()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Kaydet düğmesinin üstünde duran satır: ne zaman hatırlatılacağı.
/// Hatırlatma Ayarlar'dan kapalıysa görünmez.
class HatirlatmaSatiri extends StatelessWidget {
  const HatirlatmaSatiri(this.gunler, {super.key, required this.onDegisti});

  final List<int> gunler;
  final ValueChanged<List<int>> onDegisti;

  @override
  Widget build(BuildContext context) {
    if (hatirlatmaSaati(DepoKapsami.of(context)) == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _Satir(
        'Hatırlat',
        gunlerYazisi(gunler),
        onTap: () async {
          final yeni = await hatirlatmaSec(context, gunler);
          if (yeni != null) onDegisti(yeni);
        },
      ),
    );
  }
}

class _Satir extends StatelessWidget {
  const _Satir(this.baslik, this.yazi, {required this.onTap});

  final String baslik;
  final String yazi;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Yuzey(
    renk: Renkler.kart,
    kose: 20,
    onTap: onTap,
    dolgu: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
    child: Row(
      spacing: 12,
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              text: '$baslik: ',
              style: metinYazisi(15, 24).copyWith(color: Renkler.ikincil),
              children: [
                TextSpan(
                  text: yazi,
                  style: metinYazisi(
                    16,
                    24,
                    kalin: true,
                  ).copyWith(color: Renkler.metin),
                ),
              ],
            ),
          ),
        ),
        Text(
          'Değiştir',
          style: metinYazisi(15, 24, kalin: true).copyWith(color: Renkler.sari),
        ),
      ],
    ),
  );
}

/// Kayıtlı notun kalan hatırlatmaları, dokununca değişir.
class NotHatirlatmasi extends StatelessWidget {
  const NotHatirlatmasi(this.not, {super.key});

  final Not not;

  @override
  Widget build(BuildContext context) {
    final depo = DepoKapsami.of(context);
    final an = depo.simdi();
    final bugun = DateTime(an.year, an.month, an.day);
    final kalan = [
      for (final g in not.hatirlatmaGunleri)
        if (g.isAfter(bugun)) g,
    ];
    return _Satir(
      'Hatırlatma',
      kalan.isEmpty ? 'yok' : kalan.map(tarihYazisi).join(', '),
      onTap: () async {
        final yeni = await hatirlatmaSec(context, [
          for (final g in kalan) (g.difference(bugun).inHours / 24).round(),
        ]);
        if (yeni != null) await depo.hatirlatmaAyarla(not.id, yeni);
      },
    );
  }
}
