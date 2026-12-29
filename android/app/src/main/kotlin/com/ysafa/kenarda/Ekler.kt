package com.ysafa.kenarda

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import java.io.File
import java.io.FileNotFoundException
import java.io.IOException
import java.io.OutputStream
import java.util.UUID
import java.util.zip.Deflater
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream

/**
 * Notlara eklenen görüntü ve dosyalar. `files/ekler` klasöründe durur, hangi
 * nota ait olduğu veritabanındadır. Yapay zekâya ve otomatik yedeğe gitmez.
 */
object Ekler {
    const val EN_BUYUK = 20L * 1024 * 1024
    private const val EN_BUYUK_RESIM = 80L * 1024 * 1024
    private const val EN_UZUN_KENAR = 2600
    private const val OLDUGU_GIBI = 1_500_000L

    /** Dosya adlarını biz veririz; başka biçimdeki ad hiçbir yerde kullanılmaz. */
    private val AD = Regex("[0-9a-f]{32}\\.[a-z0-9]{1,8}")

    fun klasor(baglam: Context) = File(baglam.filesDir, "ekler").apply { mkdirs() }

    fun dosya(baglam: Context, ad: String): File? =
        if (AD.matches(ad)) File(klasor(baglam), ad).takeIf { it.isFile } else null

    /** Seçilen veya paylaşılan dosyayı kopyalar. Çok büyükse [IOException]. */
    fun ekle(baglam: Context, adres: Uri): Map<String, Any> {
        // Başka uygulama kendi klasörümüzdeki bir dosyayı bize göstermesin.
        if (adres.scheme != "content" || adres.authority?.startsWith(baglam.packageName) == true) {
            throw IOException("Beklenmeyen adres")
        }
        val c = baglam.contentResolver
        var tur = c.getType(adres) ?: "application/octet-stream"
        val ad = c.query(adres, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
            ?.replace(Regex("[\\p{Cntrl}/\\\\]"), " ")?.trim()?.take(120)
            .orEmpty().ifEmpty { "Dosya" }
        val resim = tur.startsWith("image/") && tur != "image/gif" && tur != "image/svg+xml"
        val gecici = File.createTempFile("ek-gecici", null, baglam.cacheDir)
        try {
            gecici.outputStream().use { cikis ->
                (c.openInputStream(adres) ?: throw IOException("Açılamadı")).use {
                    kopyala(it, cikis, if (resim) EN_BUYUK_RESIM else EN_BUYUK)
                }
            }
            val kucuk = if (resim) kucult(gecici, tur) else null
            if (kucuk != null) tur = "image/jpeg"
            val uzanti = MimeTypeMap.getSingleton().getExtensionFromMimeType(tur)
                ?: ad.substringAfterLast('.', "").lowercase()
            val hedefAd = UUID.randomUUID().toString().replace("-", "") + "." +
                uzanti.takeIf { Regex("[a-z0-9]{1,8}").matches(it) }.orEmpty().ifEmpty { "bin" }
            val hedef = File(klasor(baglam), hedefAd)
            if (kucuk != null) hedef.writeBytes(kucuk) else gecici.copyTo(hedef)
            if (hedef.length() > EN_BUYUK) {
                hedef.delete()
                throw IOException("Dosya çok büyük")
            }
            return mapOf("dosya" to hedefAd, "ad" to ad, "tur" to tur, "boyut" to hedef.length().toInt())
        } finally {
            gecici.delete()
        }
    }

    /**
     * Büyük fotoğrafı küçültüp yeniden yazar; içindeki konum bilgisi de böylece
     * gider. Küçük ekran görüntüsü net kalsın diye olduğu gibi bırakılır (null).
     */
    private fun kucult(dosya: File, tur: String): ByteArray? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.P) return null
        var buyuk = false
        val resim = try {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(dosya)) { cozucu, bilgi, _ ->
                cozucu.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val kenar = maxOf(bilgi.size.width, bilgi.size.height)
                if (kenar > EN_UZUN_KENAR) {
                    buyuk = true
                    cozucu.setTargetSize(
                        maxOf(1, bilgi.size.width * EN_UZUN_KENAR / kenar),
                        maxOf(1, bilgi.size.height * EN_UZUN_KENAR / kenar),
                    )
                }
            }
        } catch (_: IOException) {
            return null // Tanınmayan resim dosya olarak saklanır.
        }
        if (!buyuk && tur == "image/png" && dosya.length() <= OLDUGU_GIBI) return null
        return java.io.ByteArrayOutputStream().also {
            resim.compress(Bitmap.CompressFormat.JPEG, 88, it)
        }.toByteArray()
    }

    /** Hiçbir notta geçmeyen dosyaları siler. Yeni kopyalananlara dokunmaz. */
    fun temizle(baglam: Context, kullanilan: Set<String>) {
        val sinir = System.currentTimeMillis() - 24 * 60 * 60_000L
        klasor(baglam).listFiles()?.forEach {
            if (it.name !in kullanilan && it.lastModified() < sinir) it.delete()
        }
    }

    /** Başka uygulamada, yalnızca bu dosyayı okuma izniyle açar. */
    fun acma(baglam: Context, ad: String, tur: String): Intent? {
        dosya(baglam, ad) ?: return null
        val adres = Uri.Builder().scheme("content").authority("${baglam.packageName}.ekler").appendPath(ad).build()
        return Intent(Intent.ACTION_VIEW).setDataAndType(adres, tur)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    }

    fun hepsi(baglam: Context): List<File> =
        klasor(baglam).listFiles()?.filter { AD.matches(it.name) }?.sortedBy { it.name }.orEmpty()

    fun zipYaz(dosyalar: List<File>, cikis: OutputStream) = ZipOutputStream(cikis.buffered()).use { zip ->
        zip.setLevel(Deflater.NO_COMPRESSION) // Fotoğraflar zaten sıkışıktır.
        for (d in dosyalar) {
            zip.putNextEntry(ZipEntry(d.name))
            d.inputStream().use { it.copyTo(zip) }
            zip.closeEntry()
        }
    }

    /** Yedekteki dosyalardan [istenen]lerin eksik olanını yerine koyar. */
    fun geriYukle(baglam: Context, zipDosyasi: File, istenen: Set<String>): Int {
        var sayi = 0
        ZipInputStream(zipDosyasi.inputStream().buffered()).use { zip ->
            while (true) {
                val girdi = zip.nextEntry ?: break
                // Yol değil yalnızca bizim verdiğimiz adlar kabul edilir.
                if (girdi.name !in istenen || !AD.matches(girdi.name)) continue
                val hedef = File(klasor(baglam), girdi.name)
                if (hedef.exists()) continue
                val gecici = File(baglam.cacheDir, "geri-${girdi.name}")
                try {
                    gecici.outputStream().use { kopyala(zip, it, EN_BUYUK) }
                    gecici.copyTo(hedef)
                    sayi++
                } finally {
                    gecici.delete()
                }
            }
        }
        return sayi
    }

    private fun kopyala(giris: java.io.InputStream, cikis: OutputStream, sinir: Long) {
        val parca = ByteArray(64 * 1024)
        var toplam = 0L
        while (true) {
            val n = giris.read(parca)
            if (n < 0) return
            toplam += n
            if (toplam > sinir) throw IOException("Dosya çok büyük")
            cikis.write(parca, 0, n)
        }
    }
}

/** Eki başka uygulamaya yalnızca okumak için verir. Dışarıya kapalıdır. */
class EkSaglayici : ContentProvider() {
    override fun onCreate() = true

    private fun bul(adres: Uri): File =
        Ekler.dosya(context!!, adres.lastPathSegment.orEmpty()) ?: throw FileNotFoundException()

    override fun openFile(adres: Uri, kip: String): ParcelFileDescriptor {
        if (kip != "r") throw SecurityException("Yalnızca okunur")
        return ParcelFileDescriptor.open(bul(adres), ParcelFileDescriptor.MODE_READ_ONLY)
    }

    override fun getType(adres: Uri): String? =
        MimeTypeMap.getSingleton().getMimeTypeFromExtension(bul(adres).extension)

    override fun query(a: Uri, s: Array<String>?, w: String?, v: Array<String>?, o: String?): Cursor {
        val d = bul(a)
        return MatrixCursor(arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE))
            .apply { addRow(arrayOf<Any>(d.name, d.length())) }
    }

    override fun insert(a: Uri, d: ContentValues?): Uri? = null
    override fun delete(a: Uri, w: String?, v: Array<String>?) = 0
    override fun update(a: Uri, d: ContentValues?, w: String?, v: Array<String>?) = 0
}
