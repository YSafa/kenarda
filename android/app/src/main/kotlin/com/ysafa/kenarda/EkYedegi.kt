package com.ysafa.kenarda

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import java.io.IOException
import java.util.zip.ZipInputStream
import kotlin.concurrent.thread

/**
 * Eklerin ayrı yedek dosyası (.zip). Büyük olabildiği için not yedeğinden ayrı,
 * günde en fazla bir kez ve yalnızca Wi-Fi'da güncellenir.
 */
object EkYedegi {
    fun sakla(baglam: Context, adres: Uri) {
        baglam.contentResolver.takePersistableUriPermission(adres, IZIN)
        val eski = adresi(baglam)
        ayar(baglam).edit().clear().putString(ADRES, adres.toString()).commit()
        if (eski != null && eski != adres) birak(baglam, eski)
        planla(baglam)
    }

    fun kapat(baglam: Context) {
        baglam.getSystemService(JobScheduler::class.java).cancel(IS)
        adresi(baglam)?.let { birak(baglam, it) }
        ayar(baglam).edit().clear().commit()
    }

    /** Uygulama açılınca çağrılır; günlük iş zaten kuruluysa dokunmaz. */
    fun planla(baglam: Context) {
        if (adresi(baglam) == null) return
        val z = baglam.getSystemService(JobScheduler::class.java)
        if (z.getPendingJob(IS) != null) return
        z.schedule(
            JobInfo.Builder(IS, ComponentName(baglam, EkYedekIsi::class.java))
                .setRequiredNetworkType(JobInfo.NETWORK_TYPE_UNMETERED)
                .setPersisted(true)
                .setPeriodic(24 * 60 * 60_000L)
                .build(),
        )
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
            "notSayisi" to ayar.getInt(SAYI, 0),
            "bekliyor" to 0L,
            "azaldi" to ayar.getBoolean(AZALDI, false),
        )
    }

    /** Bkz. YedekYeri.yedekle. */
    @Synchronized
    fun yedekle(baglam: Context, otomatik: Boolean = false, zorla: Boolean = false): String {
        val adres = adresi(baglam) ?: throw IOException("Yer seçilmedi")
        val ayar = ayar(baglam)
        val dosyalar = Ekler.hepsi(baglam)
        val once = ayar.getInt(SAYI, 0)
        val azaldi = (once > 0 && dosyalar.isEmpty()) || (once >= 10 && dosyalar.size * 2 < once)
        if (!zorla && azaldi) {
            ayar.edit().putBoolean(AZALDI, true).commit()
            return "azaldi"
        }
        // Dosyalar hiç değişmez, adların listesi içeriği tanıtmaya yeter.
        val liste = dosyalar.joinToString(",") { it.name }.hashCode().toString() + ":" + dosyalar.size
        if (otomatik && ayar.getString(LISTE, null) == liste) return "tamam"
        val c = baglam.contentResolver
        Ekler.zipYaz(dosyalar, c.openOutputStream(adres, "wt") ?: throw IOException("Açılamadı"))
        // Okurken her dosyanın sağlaması da denetlenir.
        var okunan = 0
        ZipInputStream((c.openInputStream(adres) ?: throw IOException("Açılamadı")).buffered()).use { zip ->
            val parca = ByteArray(64 * 1024)
            while (zip.nextEntry != null) {
                while (zip.read(parca) >= 0) Unit
                okunan++
            }
        }
        if (okunan != dosyalar.size) throw IOException("Dosya eksik yazıldı")
        ayar.edit().remove(AZALDI).putString(LISTE, liste).putInt(SAYI, dosyalar.size)
            .putLong(SON, System.currentTimeMillis()).commit()
        return "tamam"
    }

    private fun birak(baglam: Context, adres: Uri) {
        try {
            baglam.contentResolver.releasePersistableUriPermission(adres, IZIN)
        } catch (_: SecurityException) {
            // İzin zaten kalkmış.
        }
    }

    private fun adresi(baglam: Context): Uri? = ayar(baglam).getString(ADRES, null)?.let(Uri::parse)

    private fun ayar(baglam: Context) = baglam.getSharedPreferences("ekYedek", Context.MODE_PRIVATE)

    private const val IZIN =
        Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
    private const val ADRES = "adres"
    private const val SON = "son"
    private const val SAYI = "sayi"
    private const val LISTE = "liste"
    private const val AZALDI = "azaldi"
    private const val IS = 2_000_000_004
}

class EkYedekIsi : JobService() {
    override fun onStartJob(is_: JobParameters): Boolean {
        thread {
            val oldu = runCatching { EkYedegi.yedekle(this, otomatik = true) }
                .onFailure { Log.w("Kenarda", "Ek yedeği olmadı: ${it.javaClass.simpleName}") }
                .isSuccess
            jobFinished(is_, !oldu)
        }
        return true
    }

    override fun onStopJob(is_: JobParameters): Boolean = true
}
