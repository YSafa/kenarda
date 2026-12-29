package com.ysafa.kenarda

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.database.DatabaseErrorHandler
import android.database.DatabaseUtils
import android.database.sqlite.SQLiteDatabase
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import android.provider.OpenableColumns
import android.util.AtomicFile
import android.util.Base64
import android.util.Log
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.io.InputStream
import java.security.MessageDigest
import kotlin.concurrent.thread

/**
 * Kullanıcının bir kez seçtiği yedek dosyası, ör. Drive'da. Kenarda yalnızca bu
 * dosyaya erişir. Drive'daysa internete yüklemeyi Drive uygulaması yapar.
 *
 * Not değişince [planla] çağrılır, Kenarda'dan çıkılınca [hemen]. İkisi de
 * internet varken [YedekIsi]'ni çalıştırır. Uygulama kapalı olabilir, bu yüzden
 * kopyayı da burası hazırlar.
 */
object YedekYeri {
    /** Pencerede seçilen yeni dosyayı kalıcı izinle saklar, eskisini bırakır. */
    fun sakla(baglam: Context, adres: Uri) {
        val eski = adresi(baglam)
        baglam.contentResolver.takePersistableUriPermission(adres, IZIN)
        ayar(baglam).edit().clear().putString(ADRES, adres.toString()).commit()
        if (eski != null && eski != adres) birak(baglam, eski)
    }

    /**
     * Değişiklikten en az bir dakika sonraya planlar. Android sıradan işleri
     * toplu çalıştırdığı için yarım saate kadar gecikebilir.
     */
    fun planla(baglam: Context) {
        if (adresi(baglam) == null) return
        val simdi = SystemClock.elapsedRealtime()
        // Android dakikada 250'den fazla kuruluma izin vermez.
        if (sonPlan != 0L && simdi - sonPlan < 2_000) return
        sonPlan = simdi
        val ayar = ayar(baglam)
        if (!ayar.contains(BEKLIYOR)) {
            ayar.edit().putLong(BEKLIYOR, System.currentTimeMillis()).apply()
        }
        val zamanlayici = baglam.getSystemService(JobScheduler::class.java)
        zamanlayici.schedule(
            isi(baglam, IS).setMinimumLatency(60_000)
                .setBackoffCriteria(5 * 60_000, JobInfo.BACKOFF_POLICY_EXPONENTIAL)
                .build(),
        )
        // Uygulama kapalıyken gelen özetler için günde bir kez de bakılır.
        if (zamanlayici.getPendingJob(GUNLUK_IS) == null) {
            zamanlayici.schedule(isi(baglam, GUNLUK_IS).setPeriodic(24 * 60 * 60_000L).build())
        }
    }

    /** Bekleyen değişiklik varsa öncelikli iş kurar, birkaç saniyede çalışır. */
    fun hemen(baglam: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        if (adresi(baglam) == null || !ayar(baglam).contains(BEKLIYOR)) return
        // Günlük hakkı dolduysa Android reddeder, sıradan iş zaten kurulu.
        baglam.getSystemService(JobScheduler::class.java)
            .schedule(isi(baglam, HEMEN_IS).setExpedited(true).build())
    }

    private fun isi(baglam: Context, no: Int) =
        JobInfo.Builder(no, ComponentName(baglam, YedekIsi::class.java))
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
            .setPersisted(true)

    fun kapat(baglam: Context) {
        baglam.getSystemService(JobScheduler::class.java).run {
            cancel(IS)
            cancel(GUNLUK_IS)
            cancel(HEMEN_IS)
        }
        adresi(baglam)?.let { birak(baglam, it) }
        ayar(baglam).edit().clear().commit()
    }

    /** Yer seçilmediyse null. */
    fun durum(baglam: Context): Map<String, Any?>? {
        val adres = adresi(baglam) ?: return null
        val ayar = ayar(baglam)
        return mapOf(
            "drive" to (adres.authority?.startsWith("com.google.android.apps.docs") == true),
            "izin" to baglam.contentResolver.persistedUriPermissions.any {
                it.uri == adres && it.isWritePermission
            },
            "son" to ayar.getLong(SON, 0),
            "notSayisi" to ayar.getInt(NOT_SAYISI, 0),
            "bekliyor" to ayar.getLong(BEKLIYOR, 0),
            "azaldi" to ayar.getBoolean(AZALDI, false),
        )
    }

    /**
     * Notların kopyasını seçilen yere yazar ve yazılanı karşılaştırır. Yavaştır.
     *
     * [otomatik] iken değişmemiş dosya yeniden yazılmaz. Notlar birden
     * azaldıysa sağlam yedek korunur ve "azaldi" döner; [zorla] ile yazılır.
     */
    fun yedekle(baglam: Context, otomatik: Boolean = false, zorla: Boolean = false): String =
        synchronized(yazmaKilidi) { yedekleKilitli(baglam, otomatik, zorla) }

    private fun yedekleKilitli(baglam: Context, otomatik: Boolean, zorla: Boolean): String {
        val adres = adresi(baglam) ?: throw IOException("Yer seçilmedi")
        val ayar = ayar(baglam)
        val kopya = File(baglam.cacheDir, "otomatik-yedek.db")
        try {
            val sayi = kopyala(baglam.getDatabasePath("kenarda.db"), kopya)
            val yedekte = ayar.getInt(NOT_SAYISI, 0)
            if (!zorla && azaldi(yedekte, sayi)) {
                ayar.edit().putBoolean(AZALDI, true).commit()
                return "azaldi"
            }
            onemliyiEkle(baglam, kopya)
            val ozet = kopya.inputStream().use { ozet(it) }
            val yazi = Base64.encodeToString(ozet, Base64.NO_WRAP)
            val ayni = otomatik && ayar.getString(OZET, null) == yazi && dosyaDuruyor(baglam, adres)
            if (!ayni) yaz(baglam, adres, kopya, ozet)
            val kayit = ayar.edit().remove(BEKLIYOR).remove(AZALDI).putString(OZET, yazi)
            if (!ayni) kayit.putLong(SON, System.currentTimeMillis()).putInt(NOT_SAYISI, sayi)
            kayit.commit()
            return "tamam"
        } finally {
            kopya.delete()
            File("${kopya.path}-journal").delete()
        }
    }

    /** Bir iki not silmek olağandır; hepsinin veya yarıdan çoğunun gitmesi değil. */
    private fun azaldi(yedekte: Int, simdi: Int) =
        (yedekte > 0 && simdi == 0) || (yedekte >= 10 && simdi * 2 < yedekte)

    /** Uygulama açıkken de tutarlı kopya alır. Not sayısını döndürür. */
    private fun kopyala(kaynak: File, hedef: File): Int {
        hedef.delete() // VACUUM INTO var olan dosyaya yazmaz.
        val acik = SQLiteDatabase.OPEN_READONLY or SQLiteDatabase.NO_LOCALIZED_COLLATORS
        // Android'in varsayılanı bozuk sandığı veritabanını siler. Burada asla.
        val dokunma = DatabaseErrorHandler { }
        return SQLiteDatabase.openDatabase(kaynak.path, null, acik, dokunma).use { db ->
            db.execSQL("VACUUM INTO '${hedef.path.replace("'", "''")}'")
            // Son silinenler dosyada durur ama not sayısına girmez.
            DatabaseUtils.queryNumEntries(db, "notlar", "silindi = 0").toInt()
        }
    }

    // ---------- Önemli kayıtlarının şifreli kopyası ----------
    // Kasa açıkken hazırlanır, yalnızca kullanıcının parolasıyla açılır.
    // no_backup klasöründedir: Android'in kendi yedeğine girmez.

    fun onemliYaz(baglam: Context, kutu: String, an: Long) {
        synchronized(onemliKilidi) {
            val dosya = onemliDosyasi(baglam)
            val akis = dosya.startWrite()
            try {
                akis.write(JSONObject().put("an", an).put("kutu", kutu).toString().toByteArray())
                dosya.finishWrite(akis)
            } catch (h: IOException) {
                dosya.failWrite(akis)
                throw h
            }
        }
        planla(baglam)
    }

    fun onemliSil(baglam: Context) {
        synchronized(onemliKilidi) { onemliDosyasi(baglam).delete() }
        planla(baglam)
    }

    /** Kopyanın ait olduğu değişikliğin anı, kopya yoksa null. */
    fun onemliAni(baglam: Context): Long? = onemliOku(baglam)?.getLong("an")

    /** Dosya bozuksa hata verir: Drive'daki sağlam yedek Önemli'siz ezilmesin. */
    private fun onemliOku(baglam: Context): JSONObject? = synchronized(onemliKilidi) {
        try {
            JSONObject(String(onemliDosyasi(baglam).readFully()))
        } catch (_: FileNotFoundException) {
            null
        }
    }

    private fun onemliDosyasi(baglam: Context) =
        AtomicFile(File(baglam.noBackupFilesDir, "onemli-yedek.json"))

    /** Tablonun adı ve biçimi "Dosyaya aktar"dakiyle aynıdır (aktarma.dart). */
    private fun onemliyiEkle(baglam: Context, kopya: File) {
        val kutu = onemliOku(baglam)?.getString("kutu") ?: return
        val acik = SQLiteDatabase.OPEN_READWRITE or SQLiteDatabase.NO_LOCALIZED_COLLATORS
        SQLiteDatabase.openDatabase(kopya.path, null, acik, DatabaseErrorHandler { }).use { db ->
            db.execSQL("CREATE TABLE onemli_yedek (kutu TEXT NOT NULL)")
            db.execSQL("INSERT INTO onemli_yedek VALUES (?)", arrayOf(kutu))
        }
    }

    private fun yaz(baglam: Context, adres: Uri, kaynak: File, ozet: ByteArray) {
        val c = baglam.contentResolver
        c.openOutputStream(adres, "wt")?.use { hedef ->
            kaynak.inputStream().use { it.copyTo(hedef) }
        } ?: throw IOException("Dosya açılamadı")
        val ayni = c.openInputStream(adres)?.use { ozet(it) }?.contentEquals(ozet) ?: false
        if (!ayni) throw IOException("Dosya eksik yazıldı")
    }

    private fun dosyaDuruyor(baglam: Context, adres: Uri): Boolean = baglam.contentResolver
        .query(adres, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
        ?.use { it.moveToFirst() } ?: false

    private fun ozet(akis: InputStream): ByteArray {
        val o = MessageDigest.getInstance("SHA-256")
        val parca = ByteArray(64 * 1024)
        while (true) {
            val n = akis.read(parca)
            if (n < 0) return o.digest()
            o.update(parca, 0, n)
        }
    }

    private fun birak(baglam: Context, adres: Uri) {
        try {
            baglam.contentResolver.releasePersistableUriPermission(adres, IZIN)
        } catch (_: SecurityException) {
            // İzin zaten kalkmış.
        }
    }

    private fun adresi(baglam: Context): Uri? = ayar(baglam).getString(ADRES, null)?.let(Uri::parse)

    private fun ayar(baglam: Context) = baglam.getSharedPreferences("yedek", Context.MODE_PRIVATE)

    private const val IZIN =
        Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
    private const val ADRES = "adres"
    private const val SON = "son"
    private const val NOT_SAYISI = "notSayisi"
    private const val OZET = "ozet"

    /** Yedeklenmemiş ilk değişikliğin anı. */
    private const val BEKLIYOR = "bekliyor"
    private const val AZALDI = "azaldi"

    // WorkManager 0'dan başlayan numaralar kullanır, onlarla çakışmasın.
    private const val IS = 2_000_000_001
    private const val GUNLUK_IS = 2_000_000_002
    private const val HEMEN_IS = 2_000_000_003

    private var sonPlan = 0L

    /** Aynı anda tek yazma. [planla] beklemez, ekran donmasın. */
    private val yazmaKilidi = Any()
    private val onemliKilidi = Any()
}

/** Otomatik yedek. Başarısız olursa Android aralığı açarak yeniden dener. */
class YedekIsi : JobService() {
    override fun onStartJob(is_: JobParameters): Boolean {
        thread {
            val oldu = runCatching { YedekYeri.yedekle(this, otomatik = true) }
                .onFailure { Log.w("Kenarda", "Otomatik yedek olmadı: ${it.javaClass.simpleName}") }
                .isSuccess
            jobFinished(is_, !oldu)
        }
        return true
    }

    // İnternet yarıda kesildi, sonra yeniden denenir.
    override fun onStopJob(is_: JobParameters): Boolean = true
}
