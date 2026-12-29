import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/modeller.dart';
import '../okuma/link.dart';
import '../okuma/sohbet.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../sistem.dart';
import '../tema.dart';

/// Seçilen dosyayı tarar. Dosya geçici kopyadır, bitince silinir.
Future<List<SohbetLinki>> sohbetDosyasiniTara(String yol) async {
  final metinYolu = await Sistem.sohbetMetni(yol);
  try {
    // Yıllarca süren sohbet büyük olabilir, ekran donmasın.
    return await Isolate.run(
      () => sohbettekiLinkler(
        utf8.decode(File(metinYolu).readAsBytesSync(), allowMalformed: true),
      ),
    );
  } finally {
    for (final y in {yol, metinYolu}) {
      final f = File(y);
      if (f.existsSync()) f.deleteSync();
    }
  }
}

/// Ayarlar'daki WhatsApp bölümü.
class WhatsappBolumu extends StatefulWidget {
  const WhatsappBolumu({super.key, this.tara = sohbetDosyasiniTara});

  /// Testlerde verilir.
  final Future<List<SohbetLinki>> Function(String yol) tara;

  @override
  State<WhatsappBolumu> createState() => _WhatsappBolumuState();
}

class _WhatsappBolumuState extends State<WhatsappBolumu> {
  var _mesgul = false;
  String? _haber;

  Future<void> _sec() async {
    if (_mesgul) return;
    setState(() {
      _mesgul = true;
      _haber = null;
    });
    String? haber;
    try {
      final yol = await Sistem.dosyaSec();
      if (yol == null) return;
      final linkler = await widget.tara(yol);
      if (!mounted) return;
      if (linkler.isEmpty) {
        haber =
            'Bu dosyada link bulunamadı. Sohbeti medyasız dışa aktardığın '
            'dosyayı seç.';
      } else {
        haber = await ekranAc<String>(context, TopluAktarEkrani(linkler));
      }
    } on PlatformException {
      haber =
          'Dosya okunamadı. WhatsApp\'tan aktarılan .txt veya .zip '
          'dosyasını seç.';
    } on FileSystemException {
      haber = 'Dosya okunamadı. Telefonda yer kalmamış olabilir.';
    } finally {
      if (mounted) {
        setState(() {
          _mesgul = false;
          _haber = haber;
        });
      }
    }
  }

  Future<void> _geriAl(int sayi) async {
    final depo = DepoKapsami.oku(context);
    final onay = await onaySor(
      context,
      baslik: 'Aktarma geri alınsın mı?',
      aciklama:
          'Son aktarmayla gelen $sayi not, sonradan ekledikleriyle '
          'birlikte Son silinenler\'e gider. Diğer notlarına dokunulmaz.',
      onay: '$sayi notu sil',
    );
    if (!onay) return;
    await depo.aktarmayiGeriAl();
    if (mounted) setState(() => _haber = '$sayi not silindi.');
  }

  @override
  Widget build(BuildContext context) {
    final depo = DepoKapsami.of(context);
    final ikincil = metinYazisi(15, 21).copyWith(color: Renkler.ikincil);
    final son = depo.sonAktarma;
    final okunacak = depo.okunacaklar.where((n) => n.toplu != 0).length;
    final ozetlenecek = depo.yorumlanacaklar.where((n) => n.toplu != 0).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Text('WhatsApp\'tan aktar', style: metinYazisi(17, 24, kalin: true)),
        Text(
          'WhatsApp\'ta sohbeti aç, üç nokta menüsünden "Sohbeti dışa aktar"ı '
          'seç ve medyasız olarak telefona kaydet. Kenarda dosyadan yalnızca '
          'linkleri alır; mesajları ve kişileri saklamaz, kimseye göndermez.',
          style: ikincil,
        ),
        if (son.isNotEmpty)
          Text(
            [
              'Son aktarma: ${son.length} not.',
              if (okunacak > 0) '$okunacak link okunacak.',
              if (ozetlenecek > 0) '$ozetlenecek özet sırada.',
            ].join(' '),
            style: ikincil,
          ),
        GenisDugme(
          _mesgul ? 'Dosya taranıyor…' : 'Sohbet dosyası seç',
          koyu: true,
          onTap: _sec,
        ),
        if (son.isNotEmpty)
          GenisDugme(
            'Son aktarmayı geri al',
            koyu: true,
            onTap: () => _geriAl(son.length),
          ),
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
}

/// Bulunan linklerden hangilerinin alınacağı. Sonucu yazı olarak döndürür.
class TopluAktarEkrani extends StatefulWidget {
  const TopluAktarEkrani(this.linkler, {super.key});

  final List<SohbetLinki> linkler;

  @override
  State<TopluAktarEkrani> createState() => _TopluAktarEkraniState();
}

class _TopluAktarEkraniState extends State<TopluAktarEkrani> {
  /// Siteler kapalı gelir: sohbette özel veya geçici linkler olabilir.
  final _turler = {Tur.tweet, Tur.youtube};
  var _durum = Durum.arsiv;
  var _mesgul = false;

  Future<void> _aktar(List<SohbetLinki> secilen) async {
    if (_mesgul || secilen.isEmpty) return;
    _mesgul = true;
    final gezgin = Navigator.of(context);
    final sonuc = await DepoKapsami.oku(context)
        .topluEkle(secilen, durum: _durum);
    gezgin.pop(
      '${sonuc.eklenen} link eklendi. Özetler sırayla hazırlanacak, günde en '
      'fazla 300.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final kayitli = DepoKapsami.of(context).kayitliAnahtarlar;
    final yeniler = [
      for (final l in widget.linkler)
        if (!kayitli.contains(l.anahtar)) l,
    ];
    final secilen = [
      for (final l in yeniler)
        if (_turler.contains(l.tur)) l,
    ];
    final zatenVar = widget.linkler.length - yeniler.length;
    final ikincil = metinYazisi(15, 21).copyWith(color: Renkler.ikincil);
    final baslik = metinYazisi(17, 24, kalin: true);
    return Sayfa(
      govde: [
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: Text(
                '${widget.linkler.length} link bulundu',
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
        if (zatenVar > 0) ...[
          const SizedBox(height: 6),
          Text('$zatenVar tanesi zaten kayıtlı, atlanacak.', style: ikincil),
        ],
        const SizedBox(height: 20),
        Text('Hangileri alınsın?', style: baslik),
        const SizedBox(height: 6),
        for (final (tur, ad) in const [
          (Tur.tweet, 'Tweetler'),
          (Tur.youtube, 'YouTube videoları'),
          (Tur.web, 'Diğer siteler'),
        ])
          CheckboxListTile(
            value: _turler.contains(tur),
            onChanged: (_) =>
                setState(() => _turler.remove(tur) ? null : _turler.add(tur)),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: Renkler.sari,
            checkColor: Renkler.koyuMetin,
            title: Text(
              '$ad: ${yeniler.where((l) => l.tur == tur).length}',
              style: metinYazisi(17, 25),
            ),
            subtitle: tur == Tur.web
                ? Text(
                    'Sohbette özel linkler olabilir. Alınanların sayfası '
                    'okunup Gemini\'ye özetletilir.',
                    style: ikincil,
                  )
                : null,
          ),
        const SizedBox(height: 16),
        Text('Nereye girsin?', style: baslik),
        const SizedBox(height: 10),
        DurumSecici(_durum, onSec: (d) => setState(() => _durum = d)),
        const SizedBox(height: 10),
        Text(switch (_durum) {
          Durum.arsiv =>
            'Arşivde durur ve aramada çıkar, ana ekranı doldurmaz.',
          Durum.bakilacak =>
            'Hepsi "bekliyor" olarak listelenir. Eski oldukları için '
                'bildirim gelmez.',
          Durum.denendi => 'Hepsi denenmiş sayılır.',
        }, style: ikincil),
        const SizedBox(height: 16),
        Text(
          'Hepsi "$topluKonuAdi" konusuna girer. Özeti gelen, en uygun var '
          'olan konuna da eklenir. Yeni paylaştığın linkler her zaman öne '
          'geçer.',
          style: ikincil,
        ),
      ],
      alt: [
        GenisDugme(
          secilen.isEmpty
              ? 'Alınacak link yok'
              : '${secilen.length} linki aktar',
          onTap: () => _aktar(secilen),
        ),
      ],
    );
  }
}
