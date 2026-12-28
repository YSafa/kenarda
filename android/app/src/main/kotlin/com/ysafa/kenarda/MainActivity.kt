package com.ysafa.kenarda

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PersistableBundle
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.zip.ZipInputStream
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private var kanal: MethodChannel? = null

    /** Paylaşılıp Dart tarafının henüz almadığı metinler. */
    private val paylasilanlar = mutableListOf<String>()

    /** Dokunulan hatırlatma bildirimindeki notlar. */
    private var hatirlatilanlar = emptyList<Int>()

    /** Açık olan izin penceresinin cevabını bekleyen çağrı. */
    private var izinSonucu: MethodChannel.Result? = null

    /** Açık olan dosya penceresinin cevabını bekleyen çağrı. */
    private var dosyaSonucu: MethodChannel.Result? = null
    private var kaydedilecek: File? = null
    private val kasa by lazy { Kasa(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Ekran yeniden kurulurken eski paylaşım ikinci kez alınmaz.
        if (savedInstanceState == null) {
            paylasimiAl(intent)
            bildirimiAl(intent)
        }
        super.onCreate(savedInstanceState)
    }

    override fun onStop() {
        kasa.kilitle()
        YedekYeri.hemen(this)
        super.onStop()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (paylasimiAl(intent)) kanal?.invokeMethod("paylasildi", null)
        if (bildirimiAl(intent)) kanal?.invokeMethod("bildirimAcildi", null)
    }

    private fun bildirimiAl(gelen: Intent): Boolean {
        val gecmisten = gelen.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (gelen.action != Hatirlatma.BILDIRIM_ACILDI || gecmisten) return false
        hatirlatilanlar = gelen.getIntArrayExtra(Hatirlatma.NOTLAR)?.toList() ?: emptyList()
        gelen.action = Intent.ACTION_MAIN
        return hatirlatilanlar.isNotEmpty()
    }

    private fun paylasimiAl(gelen: Intent): Boolean {
        // Son uygulamalardan açılınca Android eski paylaşımı tekrar verir.
        val gecmisten = gelen.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (gelen.action != Intent.ACTION_SEND || gecmisten) return false
        val metin = gelen.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
        gelen.action = Intent.ACTION_MAIN
        gelen.removeExtra(Intent.EXTRA_TEXT)
        if (metin.isNullOrBlank()) return false
        paylasilanlar.add(metin)
        return true
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        kanal = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kenarda/sistem").apply {
            setMethodCallHandler { cagri, sonuc ->
                when (cagri.method) {
                    "paylasilanlariAl" -> {
                        sonuc.success(paylasilanlar.toList())
                        paylasilanlar.clear()
                    }
                    "linkAc" -> sonuc.success(linkAc(cagri.arguments as String))
                    "arkayaGec" -> sonuc.success(moveTaskToBack(true))
                    "geciciKlasor" -> sonuc.success(cacheDir.path)
                    "dosyaKaydet" -> {
                        kaydedilecek = File(cagri.argument<String>("yol")!!)
                        val pencere = Intent(Intent.ACTION_CREATE_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("application/octet-stream")
                            .putExtra(Intent.EXTRA_TITLE, cagri.argument<String>("ad"))
                        pencereAc(pencere, KAYDET, sonuc)
                    }
                    "dosyaSec" -> {
                        val pencere = Intent(Intent.ACTION_OPEN_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("*/*")
                        pencereAc(pencere, SEC, sonuc)
                    }
                    "sohbetMetni" -> arkadaYap(sonuc) { sohbetMetni(File(cagri.arguments as String)) }
                    "yedekYeriSec" -> {
                        val pencere = Intent(Intent.ACTION_CREATE_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType("application/octet-stream")
                            .putExtra(Intent.EXTRA_TITLE, cagri.arguments as String)
                        pencereAc(pencere, YEDEK_YERI, sonuc)
                    }
                    "yedekYeriDurumu" -> sonuc.success(YedekYeri.durum(this@MainActivity))
                    "yedekPlanla" -> {
                        YedekYeri.planla(this@MainActivity)
                        sonuc.success(null)
                    }
                    "yedekYeriKapat" -> {
                        YedekYeri.kapat(this@MainActivity)
                        sonuc.success(null)
                    }
                    "simdiYedekle" -> arkadaYap(sonuc) {
                        YedekYeri.yedekle(this@MainActivity, zorla = cagri.arguments as Boolean)
                    }
                    "hatirlatilanlariAl" -> {
                        sonuc.success(hatirlatilanlar)
                        hatirlatilanlar = emptyList()
                    }
                    "hatirlatmaKur" -> {
                        Hatirlatma.kur(this@MainActivity)
                        sonuc.success(null)
                    }
                    "bildirimIzniVar" -> sonuc.success(Hatirlatma.izinVar(this@MainActivity))
                    "bildirimIzniIste" -> izinIste(sonuc)
                    "bildirimAyarlari" -> sonuc.success(bildirimAyarlari())
                    "claudeaGonder" -> sonuc.success(claudeaGonder(cagri.arguments as String))
                    "kasaVar" -> sonuc.success(kasa.varMi())
                    "kasaAc" -> kasa.ac(sonuc)
                    "kasaYaz" -> kasa.kaydet(cagri.arguments as String, sonuc)
                    "kasaKilitle" -> {
                        kasa.kilitle()
                        sonuc.success(null)
                    }
                    "kasaSil" -> {
                        kasa.sil()
                        sonuc.success(null)
                    }
                    "parolaylaSifrele" -> arkadaYap(sonuc) {
                        Kasa.parolaylaSifrele(cagri.argument("parola")!!, cagri.argument("metin")!!)
                    }
                    "parolaylaCoz" -> arkadaYap(sonuc) {
                        Kasa.parolaylaCoz(cagri.argument("parola")!!, cagri.argument("kutu")!!)
                    }
                    "gizliEkran" -> {
                        val gizli = WindowManager.LayoutParams.FLAG_SECURE
                        if (cagri.arguments as Boolean) window.addFlags(gizli) else window.clearFlags(gizli)
                        sonuc.success(null)
                    }
                    "gizliKopyala" -> {
                        gizliKopyala(cagri.arguments as String)
                        sonuc.success(null)
                    }
                    else -> sonuc.notImplemented()
                }
            }
        }
    }

    private fun izinIste(sonuc: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU || Hatirlatma.izinVar(this)) {
            return sonuc.success(Hatirlatma.izinVar(this))
        }
        izinSonucu?.success(false)
        izinSonucu = sonuc
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), IZIN)
    }

    override fun onRequestPermissionsResult(istek: Int, izinler: Array<String>, cevaplar: IntArray) {
        super.onRequestPermissionsResult(istek, izinler, cevaplar)
        if (istek != IZIN) return
        izinSonucu?.success(Hatirlatma.izinVar(this))
        izinSonucu = null
    }

    /** İzin bir kez reddedildiyse Android pencereyi göstermeyebilir. */
    private fun bildirimAyarlari(): Boolean = try {
        val pencere = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
        }
        startActivity(pencere)
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    /** Yazıyı Claude'a aktarır, yüklü değilse paylaş menüsünü açar. */
    private fun claudeaGonder(metin: String): Boolean {
        val gonder = Intent(Intent.ACTION_SEND)
            .setType("text/plain")
            .putExtra(Intent.EXTRA_TEXT, metin)
        return try {
            startActivity(Intent(gonder).setPackage("com.anthropic.claude").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            true
        } catch (_: ActivityNotFoundException) {
            // Kenarda'nın kendisi listede çıkmasın.
            startActivity(
                Intent.createChooser(gonder, null).putExtra(
                    Intent.EXTRA_EXCLUDE_COMPONENTS,
                    arrayOf(ComponentName(this, MainActivity::class.java)),
                ),
            )
            false
        }
    }

    private fun pencereAc(pencere: Intent, istek: Int, sonuc: MethodChannel.Result) {
        dosyaSonucu?.success(null)
        dosyaSonucu = sonuc
        try {
            startActivityForResult(pencere, istek)
        } catch (_: ActivityNotFoundException) {
            dosyaSonucu = null
            sonuc.error("pencere", "Dosya penceresi açılamadı", null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(istek: Int, kod: Int, veri: Intent?) {
        if (istek != KAYDET && istek != SEC && istek != YEDEK_YERI) {
            super.onActivityResult(istek, kod, veri)
            return
        }
        val sonuc = dosyaSonucu ?: return
        dosyaSonucu = null
        val adres = veri?.data
        if (kod != RESULT_OK || adres == null) {
            sonuc.success(null) // Vazgeçildi.
            return
        }
        // Drive gibi yerler yavaş olabilir, ekran donmasın.
        arkadaYap(sonuc) {
            when (istek) {
                KAYDET -> yaz(adres)
                SEC -> oku(adres)
                else -> {
                    YedekYeri.sakla(this, adres)
                    adres.toString()
                }
            }
        }
    }

    private fun arkadaYap(sonuc: MethodChannel.Result, islem: () -> String?) {
        thread {
            val cevap = runCatching(islem)
            Handler(Looper.getMainLooper()).post {
                cevap.fold(
                    { sonuc.success(it) },
                    { sonuc.error("dosya", it.javaClass.simpleName, null) },
                )
            }
        }
    }

    /** Panoya koyar; Android 13 ve sonrası içeriği ekranda göstermez. */
    private fun gizliKopyala(metin: String) {
        val kopya = ClipData.newPlainText("Kenarda", metin)
        kopya.description.extras = PersistableBundle().apply {
            putBoolean("android.content.extra.IS_SENSITIVE", true)
        }
        getSystemService(ClipboardManager::class.java).setPrimaryClip(kopya)
    }

    /** Yazar ve geri okuyup boyutunu karşılaştırır. */
    private fun yaz(adres: Uri): String {
        val kaynak = kaydedilecek ?: throw IOException("Kaydedilecek dosya yok")
        contentResolver.openOutputStream(adres, "wt")?.use { hedef ->
            kaynak.inputStream().use { it.copyTo(hedef) }
        } ?: throw IOException("Dosya açılamadı")
        val yazilan = contentResolver.openInputStream(adres)?.use { akis ->
            var toplam = 0L
            val parca = ByteArray(64 * 1024)
            while (true) {
                val n = akis.read(parca)
                if (n < 0) break
                toplam += n
            }
            toplam
        }
        if (yazilan != kaynak.length()) throw IOException("Dosya eksik yazıldı")
        return adres.toString()
    }

    /** Seçilen dosyayı geçici klasöre kopyalar, asıl dosyaya dokunulmaz. */
    private fun oku(adres: Uri): String {
        val hedef = File(cacheDir, "geri-yukleme.db")
        contentResolver.openInputStream(adres)?.use { akis ->
            hedef.outputStream().use { cikis ->
                val parca = ByteArray(64 * 1024)
                var toplam = 0L
                while (true) {
                    val n = akis.read(parca)
                    if (n < 0) break
                    toplam += n
                    if (toplam > EN_BUYUK) throw IOException("Dosya çok büyük")
                    cikis.write(parca, 0, n)
                }
            }
        } ?: throw IOException("Dosya açılamadı")
        return hedef.path
    }

    /**
     * WhatsApp sohbeti .zip olarak da verebilir; yalnızca içindeki .txt çıkarılır.
     * Çıkan dosyanın adını biz veririz, zip'teki yol kullanılmaz.
     */
    private fun sohbetMetni(dosya: File): String {
        val bas = ByteArray(4)
        val okunan = dosya.inputStream().use { it.read(bas) }
        if (okunan < 4 || bas[0] != 'P'.code.toByte() || bas[1] != 'K'.code.toByte()) {
            // Resim gibi bir dosyada sıfır bayt olur, metinde olmaz.
            val ornek = dosya.inputStream().use { a -> ByteArray(4096).let { it.copyOf(maxOf(0, a.read(it))) } }
            if (ornek.any { it == 0.toByte() }) throw IOException("Metin değil")
            return dosya.path
        }
        ZipInputStream(dosya.inputStream().buffered()).use { zip ->
            while (true) {
                val girdi = zip.nextEntry ?: break
                if (girdi.isDirectory || !girdi.name.endsWith(".txt", ignoreCase = true)) continue
                val hedef = File(cacheDir, "sohbet.txt")
                try {
                    hedef.outputStream().use { cikis ->
                        val parca = ByteArray(64 * 1024)
                        var toplam = 0L
                        while (true) {
                            val n = zip.read(parca)
                            if (n < 0) break
                            toplam += n
                            if (toplam > EN_BUYUK_SOHBET) throw IOException("Dosya çok büyük")
                            cikis.write(parca, 0, n)
                        }
                    }
                } catch (h: IOException) {
                    hedef.delete()
                    throw h
                }
                return hedef.path
            }
        }
        throw IOException("Sohbet metni yok")
    }

    private companion object {
        const val KAYDET = 7101
        const val SEC = 7102
        const val IZIN = 7103
        const val YEDEK_YERI = 7104
        const val EN_BUYUK = 500L * 1024 * 1024
        const val EN_BUYUK_SOHBET = 200L * 1024 * 1024
    }

    private fun linkAc(link: String): Boolean = try {
        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(link)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (_: ActivityNotFoundException) {
        false
    }
}
