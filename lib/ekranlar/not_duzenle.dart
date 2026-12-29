import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/kasa.dart';
import '../depo/modeller.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../tema.dart';
import '../yorum/hassas.dart';
import 'ekler.dart';
import 'hatirlatma_bolumu.dart';
import 'hatirlatma_secici.dart';
import 'konu_secici.dart';
import 'not.dart';
import 'onemli.dart';
import 'onemliye_tasi.dart';

/// Yeni not ekleme ve var olan notu düzenleme.
class NotDuzenleEkrani extends StatefulWidget {
  const NotDuzenleEkrani({super.key, this.not, this.konuId});

  /// Boşsa yeni not eklenir.
  final Not? not;

  /// Yeni notta önceden seçili gelen konu.
  final int? konuId;

  @override
  State<NotDuzenleEkrani> createState() => _NotDuzenleEkraniState();
}

class _NotDuzenleEkraniState extends State<NotDuzenleEkrani> {
  late final _baslik = TextEditingController(text: widget.not?.baslik);
  late final _metin = TextEditingController(text: widget.not?.metin);
  late final Set<int> _ilkKonular = {
    ...?widget.not?.konular.map((k) => k.id),
    ?widget.konuId,
  };
  late final _secim = KonuSecimi(_ilkKonular);
  var _kaydediliyor = false;

  /// Kullanıcı değiştirmediyse boş.
  List<int>? _gunler;
  String? _uyari;

  /// Kaydedilince nota bağlanacak ekler. Vazgeçilirse dosyaları sonra silinir.
  final _ekler = <Ek>[];

  /// Tweet ve videoda yazı alanı kullanıcının kendi notudur, boş olabilir.
  bool get _linkli => widget.not?.link != null;

  bool get _degisti =>
      _ekler.isNotEmpty ||
      _baslik.text != (widget.not?.baslik ?? '') ||
      _metin.text != (widget.not?.metin ?? '') ||
      // Yeni notta yalnızca konu seçmek kaybedilecek bir iş değil.
      (widget.not != null &&
          (_secim.yeniler.isNotEmpty || !setEquals(_secim.idler, _ilkKonular)));

  @override
  void dispose() {
    _baslik.dispose();
    _metin.dispose();
    super.dispose();
  }

  Future<void> _kapat() async {
    final gezgin = Navigator.of(context);
    if (_degisti &&
        !await onaySor(
          context,
          baslik: 'Kaydetmeden çıkılsın mı?',
          aciklama: 'Yazdıkların kaybolur.',
          onay: 'Çık',
        )) {
      return;
    }
    gezgin.pop();
  }

  /// Hassas bilgi görünürse nereye kaydedileceğini sorar.
  /// Önemli seçilirse true, normal not seçilirse false, vazgeçilirse null.
  Future<bool?> _onemliMi() async {
    // Önemli yalnızca yazı saklar.
    final ekli = _ekler.isNotEmpty || (widget.not?.ekler.isNotEmpty ?? false);
    final tur = _linkli || !_degisti || ekli
        ? null
        : hassasBilgi('${_baslik.text}\n${_metin.text}');
    if (tur == null) return false;
    return alttanSec<bool>(
      context,
      baslik: 'Önemli\'ye koyayım mı?',
      aciklama:
          'Burada $tur gibi görünen bir şey var. Normal notlar kilitsiz '
          'durur, Önemli parmak iziyle açılır.',
      secenekler: (sec) => [
        GenisDugme('Önemli\'ye koy', onTap: () => sec(true)),
        GenisDugme('Normal nota kaydet', koyu: true, onTap: () => sec(false)),
      ],
    );
  }

  Future<void> _onemliyeKoy() async {
    final depo = DepoKapsami.oku(context);
    final kasa = KasaKapsami.oku(context);
    final gezgin = Navigator.of(context);
    final kayit = onemliKaydi(baslik: _baslik.text, metin: _metin.text);
    try {
      await kasa.ac();
      await kasa.ekle(baslik: kayit.baslik, metin: kayit.metin);
    } on KasaHatasi catch (h) {
      kasa.kilitle();
      if (mounted) setState(() => _uyari = h.sorun.yazi);
      return;
    }
    if (widget.not case final not?) {
      await depo.izsizSil(not.id);
      // Altta duran not ekranının yerini Önemli alır.
      gezgin.pop();
    }
    await OnemliEkrani.ac(
      gezgin,
      kasa,
      yerine: true,
      bildirim: 'Buraya kaydedildi.',
    );
  }

  Future<void> _ekSec() async {
    String? uyari;
    try {
      final alinan = await ekSectir(context);
      if (alinan == null) return;
      _ekler.addAll(alinan.ekler);
      uyari = atlananYazisi(alinan.atlanan);
    } on PlatformException {
      uyari = 'Dosya alınamadı, yeniden dene.';
    }
    if (mounted) setState(() => _uyari = uyari);
  }

  Future<void> _kaydet() async {
    if (_kaydediliyor) return;
    _kaydediliyor = true;
    try {
      switch (await _onemliMi()) {
        case null:
          return;
        case true:
          return await _onemliyeKoy();
        case false:
      }
    } finally {
      _kaydediliyor = false;
    }
    if (!mounted) return;
    final ekli = _ekler.isNotEmpty || (widget.not?.ekler.isNotEmpty ?? false);
    final yazisiz = _baslik.text.trim().isEmpty && _metin.text.trim().isEmpty;
    final eksik = yazisiz && !_linkli && !(ekli && widget.not == null)
        ? 'Önce bir şey yaz.'
        : _secim.bos
        ? 'En az bir konu seç.'
        : null;
    if (eksik != null) {
      // Eksik olan konuysa klavye kapanır, konular görünür.
      if (_secim.bos) FocusScope.of(context).unfocus();
      setState(() => _uyari = eksik);
      return;
    }
    _kaydediliyor = true;
    final depo = DepoKapsami.oku(context);
    final gezgin = Navigator.of(context);
    try {
      final konular = await _secim.kaydet(depo);
      if (widget.not case final not?) {
        await depo.notDuzenle(
          not.id,
          baslik: _baslik.text,
          metin: _metin.text,
          konuIdleri: konular,
        );
      } else {
        final kayit = await depo.ekle(
          baslik: yazisiz ? ekBasligi(_ekler, depo.simdi()) : _baslik.text,
          ekler: _ekler,
          metin: _metin.text,
          konuIdleri: konular,
          hatirlatma: _gunler,
        );
        if (kayit.zatenVar) {
          gezgin.pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) =>
                  NotEkrani(kayit.notId, bildirim: zatenKayitliYazisi(kayit)),
            ),
          );
          return;
        }
        if (mounted) await hatirlatmaIzniSor(context);
      }
      gezgin.pop();
    } finally {
      _kaydediliyor = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (cikti, _) {
        if (!cikti) _kapat();
      },
      child: Sayfa(
        govde: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Text(
                  widget.not == null ? 'Not ekle' : 'Notu düzenle',
                  style: baslikYazisi(30, 38, kalinlik: 700),
                ),
              ),
              YuvarlakDugme(simge: Simge.kapat, etiket: 'Kapat', onTap: _kapat),
            ],
          ),
          const SizedBox(height: 20),
          Yuzey(
            renk: Renkler.kart,
            dolgu: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Column(
              children: [
                TextField(
                  controller: _baslik,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  style: baslikYazisi(22, 27),
                  decoration: _alan('Başlık (istersen)'),
                ),
                TextField(
                  controller: _metin,
                  onChanged: (_) {
                    if (_uyari != null) setState(() => _uyari = null);
                  },
                  autofocus: widget.not == null,
                  minLines: 4,
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  textCapitalization: TextCapitalization.sentences,
                  style: metinYazisi(17, 25),
                  decoration: _alan(
                    _linkli
                        ? 'Kendi notun (istersen)'
                        : 'Notunu yaz ya da link yapıştır',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // Kayıtlı notun ekleri not ekranından yönetilir.
          if (widget.not == null) ...[
            if (_ekler.isNotEmpty) ...[
              EkListesi(_ekler, onTap: (e) => setState(() => _ekler.remove(e))),
              const SizedBox(height: 6),
              Text(
                'Kaldırmak için eke dokun.',
                style: metinYazisi(14, 20).copyWith(color: Renkler.ikincil),
              ),
              const SizedBox(height: 10),
            ],
            GenisDugme('Görüntü veya dosya ekle', koyu: true, onTap: _ekSec),
            const SizedBox(height: 20),
          ],
          KonuSecici(
            secim: _secim,
            onDegisti: () => setState(() => _uyari = null),
          ),
        ],
        alt: [
          if (_uyari case final uyari?) Uyari(uyari),
          // Kayıtlı notunki not ekranından değişir.
          if (widget.not == null)
            HatirlatmaSatiri(
              _gunler ?? DepoKapsami.of(context).varsayilanGunler,
              onDegisti: (g) => setState(() => _gunler = g),
            ),
          GenisDugme('Kaydet', onTap: _kaydet),
        ],
      ),
    );
  }

  InputDecoration _alan(String ipucu) => InputDecoration(
    hintText: ipucu,
    hintMaxLines: 2,
    hintStyle: const TextStyle(color: Renkler.ikincil),
    border: InputBorder.none,
    contentPadding: const EdgeInsets.symmetric(vertical: 12),
  );
}
