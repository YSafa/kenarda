import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import 'depo/depo.dart';
import 'depo/kasa.dart';
import 'depo/veritabani.dart';
import 'ekranlar/bekleyenler.dart';
import 'ekranlar/ekler.dart';
import 'ekranlar/konu_sec.dart';
import 'ekranlar/konular.dart';
import 'ekranlar/not.dart';
import 'hatirlatma.dart';
import 'okuma/link.dart';
import 'okuma/okuma_servisi.dart';
import 'okuma/tweet_okuyucu.dart';
import 'okuma/web_okuyucu.dart';
import 'sistem.dart';
import 'tema.dart';
import 'yorum/anahtar.dart';
import 'yorum/gemini.dart';
import 'yorum/yorum_servisi.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Depo? depo;
  var klasor = '';
  try {
    klasor = await getDatabasesPath();
    depo = await Depo.ac(
      await veritabaniAc(databaseFactory, '$klasor/$veritabaniDosyasi'),
    );
  } catch (hata, iz) {
    FlutterError.reportError(FlutterErrorDetails(exception: hata, stack: iz));
  }
  if (depo == null) return runApp(const _Acilamadi());
  const anahtarDeposu = GuvenliAnahtarDeposu();
  const yorumlayici = GeminiYorumlayici();
  final anahtar = AnahtarYoneticisi(anahtarDeposu, yorumlayici);
  _isleriKur(
    depo,
    anahtar,
    OkumaServisi(depo, const FxTwitterOkuyucu(), const WebOkuyucu()),
    YorumServisi(depo, yorumlayici, anahtarDeposu),
  );
  try {
    await anahtar.yukle();
  } on PlatformException catch (hata, iz) {
    // Güvenli depo okunamazsa anahtar yok sayılır, notlar etkilenmez.
    FlutterError.reportError(FlutterErrorDetails(exception: hata, stack: iz));
  }
  await depo.suresiDolanlariSil();
  await _ekleriHazirla(depo);
  HatirlatmaServisi(depo, klasor, Sistem.hatirlatmaKur).basla();
  depo.addListener(_yedekPlanla);
  _yedekPlanla();
  runApp(KenardaUygulamasi(depo, anahtar));
}

/// Eklerin klasörünü verir, notlarda artık geçmeyen dosyaları sildirir.
Future<void> _ekleriHazirla(Depo depo) async {
  try {
    depo.ekKlasoru = await Sistem.ekKlasoru();
    await Sistem.ekleriTemizle(depo.ekDosyalari);
  } on PlatformException catch (hata, iz) {
    FlutterError.reportError(FlutterErrorDetails(exception: hata, stack: iz));
  }
}

/// Not değişince otomatik yedek planlanır. Kurulamazsa notlar etkilenmez.
Future<void> _yedekPlanla() async {
  try {
    await Sistem.yedekPlanla();
  } on PlatformException catch (hata, iz) {
    FlutterError.reportError(FlutterErrorDetails(exception: hata, stack: iz));
  }
}

/// Tweetler uygulama açıkken hemen okunup özetlenir, kapalıyken Android'in
/// arka plan işi yapar. Arka plan işi önce kurulur ki uygulama kapanırsa
/// iş kaybolmasın.
void _isleriKur(
  Depo depo,
  AnahtarYoneticisi anahtar,
  OkumaServisi okuma,
  YorumServisi yorum,
) {
  final hazir = ArkaPlan.hazirla();
  Future<void> calis() async {
    try {
      await hazir;
      if (depo.okunacaklar.isNotEmpty || depo.yorumlanacaklar.isNotEmpty) {
        await ArkaPlan.planla();
      }
      // Toplu aktarmada okuma uzun sürer, okunanların özeti onu beklemez.
      final okuma_ = okuma.hepsiniOku();
      await yorum.hepsiniYorumla();
      final okundu = await okuma_;
      if (await yorum.hepsiniYorumla() && okundu) await ArkaPlan.iptal();
    } on PlatformException catch (hata, iz) {
      FlutterError.reportError(FlutterErrorDetails(exception: hata, stack: iz));
    }
  }

  depo
    ..okumaIstendi = calis
    ..yorumIstendi = calis;
  anahtar.kaydedildi = () async {
    await depo.ayarYaz(Ayar.anahtarGecersiz, null);
    await depo.ayarYaz(Ayar.sinirGunu, null);
    await depo.ayarYaz(Ayar.ayrintiliSinirGunu, null);
    unawaited(calis());
  };
  ArkaPlan.dinle(depo.yenile);
}

class KenardaUygulamasi extends StatefulWidget {
  KenardaUygulamasi(this.depo, this.anahtar, {super.key, Kasa? kasa})
    : kasa =
          kasa ?? Kasa(simdi: depo.simdi, saklamaGunu: () => depo.saklamaGunu);

  final Depo depo;
  final AnahtarYoneticisi anahtar;
  final Kasa kasa;

  @override
  State<KenardaUygulamasi> createState() => _KenardaUygulamasiState();
}

class _KenardaUygulamasiState extends State<KenardaUygulamasi> {
  final _gezgin = GlobalKey<NavigatorState>();
  late final AppLifecycleListener _yasam;

  @override
  void initState() {
    super.initState();
    _yasam = AppLifecycleListener(
      onResume: _onePlana,
      onHide: () => widget.kasa.kilitle(),
    );
    Sistem.dinle(paylasim: _paylasilanlariKaydet, bildirim: _hatirlatilaniAc);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _paylasilanlariKaydet();
      _hatirlatilaniAc();
      _bekleyenleriOku();
    });
  }

  @override
  void dispose() {
    _yasam.dispose();
    super.dispose();
  }

  Future<void> _onePlana() async {
    await widget.depo.yenile();
    await widget.depo.suresiDolanlariSil();
    _bekleyenleriOku();
  }

  void _bekleyenleriOku() {
    final depo = widget.depo;
    if (depo.okunacaklar.isNotEmpty ||
        depo.ceviriBekleyenler.isNotEmpty ||
        depo.yorumlanacaklar.isNotEmpty) {
      depo.okumaIstendi?.call();
    }
  }

  /// Önce kaydeder, sonra konu seçme ekranını açar.
  Future<void> _paylasilanlariKaydet() async {
    Kayit? son;
    for (final metin in await Sistem.paylasilanlariAl()) {
      son = await widget.depo.ekle(metin: metin, paylasim: true);
    }
    String? ekHaberi;
    for (final (:metin, :alinan) in await Sistem.paylasilanEkleriAl()) {
      ekHaberi = atlananYazisi(alinan.atlanan) ?? ekHaberi;
      if (alinan.ekler.isEmpty) continue;
      son = await widget.depo.ekle(
        // Linkli yazıyla gelen görüntü linkin notuna bağlanır.
        baslik: ayir(metin).link == null
            ? ekBasligi(alinan.ekler, widget.depo.simdi())
            : '',
        metin: metin,
        paylasim: true,
        ekler: alinan.ekler,
      );
    }
    final gezgin = _gezgin.currentState;
    if (gezgin == null) return;
    if (son == null) {
      if (ekHaberi != null && gezgin.mounted) {
        await showDialog<void>(
          context: gezgin.context,
          builder: (pencere) => AlertDialog(
            title: const Text('Kaydedilemedi'),
            content: Text(ekHaberi!),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(pencere).pop(),
                child: const Text('Tamam'),
              ),
            ],
          ),
        );
      }
      return;
    }
    final (:notId, :zatenVar, yaziEklendi: _, geriGeldi: _) = son;
    final bildirim = [
      if (zatenVar) zatenKayitliYazisi(son),
      ?ekHaberi,
    ].join(' ');
    gezgin
        .push(
          MaterialPageRoute<void>(
            builder: (_) => widget.depo.not(notId)!.konuBekliyor
                ? KonuSecEkrani(
                    notId,
                    paylasimdan: true,
                    bildirim: bildirim.isEmpty ? null : bildirim,
                  )
                : NotEkrani(
                    notId,
                    bildirim: bildirim.isEmpty ? null : bildirim,
                  ),
          ),
        )
        .ignore();
  }

  /// Dokunulan bildirimdeki notu, birden fazlaysa listeyi açar.
  Future<void> _hatirlatilaniAc() async {
    final idler = await Sistem.hatirlatilanlariAl();
    final gezgin = _gezgin.currentState;
    if (idler.isEmpty || gezgin == null) return;
    final tek = idler.length == 1 ? widget.depo.not(idler.single) : null;
    if (idler.length == 1 && (tek == null || tek.konuBekliyor)) return;
    gezgin
        .push(
          MaterialPageRoute<void>(
            builder: (_) =>
                tek != null ? NotEkrani(tek.id) : BekleyenlerEkrani(idler),
          ),
        )
        .ignore();
  }

  @override
  Widget build(BuildContext context) => DepoKapsami(
    depo: widget.depo,
    child: AnahtarKapsami(
      yonetici: widget.anahtar,
      child: KasaKapsami(
        kasa: widget.kasa,
        child: _Kabuk(const KonularEkrani(), gezgin: _gezgin),
      ),
    ),
  );
}

class _Kabuk extends StatelessWidget {
  const _Kabuk(this.ilkEkran, {this.gezgin});

  final Widget ilkEkran;
  final GlobalKey<NavigatorState>? gezgin;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light.copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ),
    child: MaterialApp(
      title: 'Kenarda',
      navigatorKey: gezgin,
      debugShowCheckedModeBanner: false,
      theme: kenardaTemasi,
      home: ilkEkran,
    ),
  );
}

/// Veritabanı açılamazsa hiçbir şey silinmez, kullanıcı uyarılır.
class _Acilamadi extends StatelessWidget {
  const _Acilamadi();

  @override
  Widget build(BuildContext context) => _Kabuk(
    Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Notların açılamadı ama silinmedi.\n\n'
            'Uygulamayı telefondan kaldırma ve verilerini temizleme. '
            'Önce uygulamayı kapatıp yeniden aç, olmazsa güncel sürümü üstüne kur.',
            textAlign: TextAlign.center,
            style: metinYazisi(17, 25),
          ),
        ),
      ),
    ),
  );
}
