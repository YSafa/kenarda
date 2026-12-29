import 'package:material_ui/material_ui.dart';

import '../depo/depo.dart';
import '../parcalar.dart';
import '../simgeler.dart';
import '../sistem.dart';
import '../tema.dart';
import '../yorum/anahtar.dart';
import '../yorum/hassas.dart';
import 'hatirlatma_bolumu.dart';
import 'silinenler.dart';
import 'toplu_aktar.dart';
import 'yedek_bolumu.dart';

const _anahtarSayfasi = 'https://aistudio.google.com/apikey';

class AyarlarEkrani extends StatefulWidget {
  const AyarlarEkrani({super.key});

  @override
  State<AyarlarEkrani> createState() => _AyarlarEkraniState();
}

class _AyarlarEkraniState extends State<AyarlarEkrani> {
  final _anahtar = TextEditingController();
  late final _ilgi = TextEditingController(
    text: DepoKapsami.oku(context).ayar(Ayar.ilgiAlani),
  );
  var _deneniyor = false;
  String? _anahtarHaberi;
  String? _ilgiHaberi;

  @override
  void dispose() {
    _anahtar.dispose();
    _ilgi.dispose();
    super.dispose();
  }

  Future<void> _anahtariKaydet(AnahtarYoneticisi yonetici) async {
    if (_deneniyor) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _deneniyor = true;
      _anahtarHaberi = 'Anahtar deneniyor…';
    });
    final sorun = await yonetici.kaydet(_anahtar.text);
    if (sorun == null) _anahtar.clear();
    if (!mounted) return;
    setState(() {
      _deneniyor = false;
      _anahtarHaberi = sorun ?? 'Anahtar çalışıyor ve kaydedildi.';
    });
  }

  Future<void> _anahtariSil(AnahtarYoneticisi yonetici) async {
    final onay = await onaySor(
      context,
      baslik: 'Anahtar silinsin mi?',
      aciklama: 'Yeni tweetler özetlenmez. Hazır özetler ve notların durur.',
      onay: 'Anahtarı sil',
    );
    if (!onay) return;
    await yonetici.sil();
    if (mounted) setState(() => _anahtarHaberi = null);
  }

  Future<void> _ilgiyiKaydet() async {
    FocusScope.of(context).unfocus();
    final yazi = _ilgi.text.trim();
    // Bu yazı her istekte Gemini'ye gidiyor.
    if (hassasBilgi(yazi) case final tur?) {
      setState(
        () => _ilgiHaberi =
            'İçinde $tur gibi görünen bir şey var. Bu yazı Gemini\'ye '
            'gönderildiği için kaydedilmedi.',
      );
      return;
    }
    await DepoKapsami.oku(context)
        .ayarYaz(Ayar.ilgiAlani, yazi.isEmpty ? null : yazi);
    if (mounted) setState(() => _ilgiHaberi = 'Kaydedildi.');
  }

  @override
  Widget build(BuildContext context) {
    final yonetici = AnahtarKapsami.of(context);
    final depo = DepoKapsami.of(context);
    final gecersiz = depo.ayar(Ayar.anahtarGecersiz) != null;
    final ikincil = metinYazisi(15, 21).copyWith(color: Renkler.ikincil);
    return Sayfa(
      govde: [
        Row(
          spacing: 14,
          children: [
            YuvarlakDugme(
              simge: Simge.geri,
              etiket: 'Geri',
              acik: true,
              onTap: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: Text(
                'Ayarlar',
                style: baslikYazisi(30, 38, kalinlik: 700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text('Gemini API anahtarı', style: metinYazisi(17, 24, kalin: true)),
        const SizedBox(height: 4),
        Text(
          gecersiz
              ? 'Google kayıtlı anahtarı artık kabul etmiyor. Yenisini gir.'
              : yonetici.kayitli
              ? 'Kayıtlı. Değiştirmek için yenisini yapıştır.'
              : 'Tweet ve sayfaların özetlenmesi için gerekli. Faturalandırması kapalı '
                    'bir projeden al.',
          style: gecersiz ? ikincil.copyWith(color: Renkler.sari) : ikincil,
        ),
        const SizedBox(height: 12),
        _Alan(
          child: TextField(
            controller: _anahtar,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            style: metinYazisi(17, 24),
            decoration: _bezeme('Anahtarı yapıştır'),
            onSubmitted: (_) => _anahtariKaydet(yonetici),
          ),
        ),
        if (_anahtarHaberi case final haber?) _Haber(haber),
        const SizedBox(height: 12),
        GenisDugme('Kaydet ve dene', onTap: () => _anahtariKaydet(yonetici)),
        const SizedBox(height: 10),
        GenisDugme(
          yonetici.kayitli ? 'Anahtarı sil' : 'Anahtar al',
          koyu: true,
          onTap: () => yonetici.kayitli
              ? _anahtariSil(yonetici)
              : Sistem.linkAc(_anahtarSayfasi),
        ),
        const SizedBox(height: 28),
        Text('İlgi alanın', style: metinYazisi(17, 24, kalin: true)),
        const SizedBox(height: 4),
        Text(
          '"Sana faydası" bu yazıya göre hazırlanır. Ne yaptığını ve neleri '
          'takip ettiğini 2-3 cümleyle yaz.',
          style: ikincil,
        ),
        const SizedBox(height: 12),
        _Alan(
          child: TextField(
            controller: _ilgi,
            minLines: 3,
            maxLines: null,
            maxLength: 600,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            style: metinYazisi(17, 25),
            decoration: _bezeme('Ör. Mobil oyun yapıyorum…'),
          ),
        ),
        if (_ilgiHaberi case final haber?) _Haber(haber),
        const SizedBox(height: 12),
        GenisDugme('İlgi alanını kaydet', koyu: true, onTap: _ilgiyiKaydet),
        const SizedBox(height: 28),
        const HatirlatmaBolumu(),
        const SizedBox(height: 28),
        Text('Son silinenler', style: metinYazisi(17, 24, kalin: true)),
        const SizedBox(height: 4),
        Text(
          'Sildiğin notlar ${depo.saklamaGunu} gün saklanır. Şu an '
          '${depo.silinenler.length} not var.',
          style: ikincil,
        ),
        const SizedBox(height: 12),
        GenisDugme(
          'Son silinenleri aç',
          koyu: true,
          onTap: () => ekranAc<void>(context, const SilinenlerEkrani()),
        ),
        const SizedBox(height: 28),
        const YedekBolumu(),
        const SizedBox(height: 28),
        const WhatsappBolumu(),
        const SizedBox(height: 28),
        Text('Gemini\'ye ne gider?', style: metinYazisi(17, 24, kalin: true)),
        const SizedBox(height: 4),
        Text(
          'Paylaştığın tweetin metni ve görselleri, web sayfasının metni, '
          'YouTube videosunun linki, başlığı ve açıklaması, konu '
          'adların, ilgi alanın ve konusunu değiştirdiğin son 15 '
          'notun özet başlığı. Düz notların, kendi notların, ekler ve Önemli kayıtların gitmez. Web '
          'sayfasındaki telefon numaraları silinir. Google, ücretsiz '
          'kullanımda gönderilenleri ürünlerini geliştirmek için kullanabilir. '
          'Ayrıntılı özette Google isteği sonuç hazır olana kadar saklar, '
          'Kenarda sonucu alınca sildirir.',
          style: ikincil,
        ),
      ],
    );
  }

  static InputDecoration _bezeme(String ipucu) => InputDecoration(
    hintText: ipucu,
    hintStyle: const TextStyle(color: Renkler.ikincil),
    border: InputBorder.none,
    contentPadding: const EdgeInsets.symmetric(vertical: 14),
  );
}

class _Alan extends StatelessWidget {
  const _Alan({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Yuzey(
    renk: Renkler.kart,
    kose: 20,
    dolgu: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
    child: child,
  );
}

class _Haber extends StatelessWidget {
  const _Haber(this.yazi);

  final String yazi;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Semantics(
      liveRegion: true,
      child: Text(
        yazi,
        style: metinYazisi(15, 21, kalin: true).copyWith(color: Renkler.sari),
      ),
    ),
  );
}
