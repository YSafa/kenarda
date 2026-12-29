import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../depo/kasa.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../tema.dart';
import 'konu_secici.dart' show Uyari;
import 'onemli.dart';

/// Önemli kaydı ekleme ve düzenleme. Uygulama arka plana geçip kilitlenirse
/// yazılanlar durur, kilit açılınca kalınan yerden sürer.
class OnemliDuzenleEkrani extends StatefulWidget {
  const OnemliDuzenleEkrani({super.key, this.kayit});

  /// Boşsa yeni kayıt eklenir.
  final OnemliKayit? kayit;

  @override
  State<OnemliDuzenleEkrani> createState() => _OnemliDuzenleEkraniState();
}

class _OnemliDuzenleEkraniState extends State<OnemliDuzenleEkrani> {
  late final _baslik = TextEditingController(text: widget.kayit?.baslik);
  late final _metin = TextEditingController(text: widget.kayit?.metin);
  var _mesgul = false;
  String? _uyari;

  bool get _degisti =>
      _baslik.text != (widget.kayit?.baslik ?? '') ||
      _metin.text != (widget.kayit?.metin ?? '');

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

  /// Yazılırsa ekranı kapatır, yazılamazsa nedenini gösterir.
  Future<void> _calistir(Future<void> Function(Kasa) islem) async {
    if (_mesgul) return;
    _mesgul = true;
    final gezgin = Navigator.of(context);
    try {
      await islem(KasaKapsami.oku(context));
      gezgin.pop();
    } on KasaHatasi {
      if (mounted) setState(() => _uyari = 'Kaydedilemedi, yeniden dene.');
    } finally {
      _mesgul = false;
    }
  }

  Future<void> _kaydet() async {
    final (baslik, metin) = (_baslik.text.trim(), _metin.text.trim());
    if (baslik.isEmpty || metin.isEmpty) {
      setState(
        () => _uyari = baslik.isEmpty
            ? 'Bir başlık yaz, kayıt gizliyken yalnızca o görünür.'
            : 'Saklanacak bilgiyi yaz.',
      );
      return;
    }
    await _calistir(
      (kasa) => switch (widget.kayit) {
        final k? => kasa.duzenle(k.id, baslik: baslik, metin: metin),
        null => kasa.ekle(baslik: baslik, metin: metin),
      },
    );
  }

  Future<void> _sil() async {
    final onay = await onaySor(
      context,
      baslik: 'Kayıt silinsin mi?',
      aciklama:
          '${DepoKapsami.oku(context).saklamaGunu} gün boyunca Önemli\'deki Son '
          'silinenler\'den geri getirebilirsin.',
      onay: 'Kaydı sil',
    );
    if (onay) await _calistir((kasa) => kasa.sil(widget.kayit!.id));
  }

  @override
  Widget build(BuildContext context) {
    final acik = KasaKapsami.of(context).acik;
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
                  widget.kayit == null ? 'Önemli not ekle' : 'Kaydı düzenle',
                  style: baslikYazisi(30, 38, kalinlik: 700),
                ),
              ),
              YuvarlakDugme(simge: Simge.kapat, etiket: 'Kapat', onTap: _kapat),
            ],
          ),
          const SizedBox(height: 20),
          if (!acik)
            const KilitliAlan()
          else
            Yuzey(
              renk: Renkler.kart,
              dolgu: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Column(
                children: [
                  TextField(
                    controller: _baslik,
                    autofocus: widget.kayit == null,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.next,
                    style: baslikYazisi(22, 27),
                    decoration: _alan('Başlık, ör. Hesap bilgisi'),
                  ),
                  TextField(
                    controller: _metin,
                    minLines: 4,
                    maxLines: null,
                    keyboardType: TextInputType.multiline,
                    // Klavye bu yazıyı öğrenmesin.
                    enableSuggestions: false,
                    autocorrect: false,
                    enableIMEPersonalizedLearning: false,
                    style: metinYazisi(17, 25),
                    decoration: _alan('Saklanacak bilgi'),
                  ),
                ],
              ),
            ),
        ],
        alt: [
          if (acik) ...[
            if (_uyari case final uyari?) Uyari(uyari),
            GenisDugme('Kaydet', onTap: _kaydet),
            if (widget.kayit != null) ...[
              const SizedBox(height: 10),
              GenisDugme('Sil', koyu: true, onTap: _sil),
            ],
          ],
        ],
      ),
    );
  }

  static InputDecoration _alan(String ipucu) => InputDecoration(
    hintText: ipucu,
    hintMaxLines: 2,
    hintStyle: const TextStyle(color: Renkler.ikincil),
    border: InputBorder.none,
    contentPadding: const EdgeInsets.symmetric(vertical: 12),
  );
}
