package com.ysafa.kenarda

import android.app.Activity
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG
import android.hardware.biometrics.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import android.util.Base64
import androidx.annotation.RequiresApi
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.io.IOException
import java.security.GeneralSecurityException
import java.security.KeyStore
import java.security.SecureRandom
import java.security.UnrecoverableKeyException
import javax.crypto.AEADBadTagException
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/**
 * Önemli kayıtlarının şifreli dosyası.
 *
 * Kayıtlar rastgele bir veri anahtarıyla şifrelenir. O anahtar da telefonun
 * güvenli deposundaki anahtarla sarılıdır ve yalnızca parmak izi veya ekran
 * kilidiyle açılır. Dosya `no_backup` klasöründedir, yedeğe girmez.
 */
class Kasa(private val ekran: Activity) {
    private class Dosya(
        val sarmaIv: ByteArray,
        val sarili: ByteArray,
        val iv: ByteArray,
        val veri: ByteArray,
    )

    private val dosya = AtomicFile(File(ekran.noBackupFilesDir, "onemli.kasa"))

    /** Kilit açıkken bellekte durur, kilitlenince silinir. */
    private var veriAnahtari: ByteArray? = null
    private var sarmaIv = ByteArray(0)
    private var sarili = ByteArray(0)
    private var soruluyor = false

    // Yazma yarıda kaldıysa AtomicFile yedeği ".bak" ile durur.
    fun varMi(): Boolean = dosya.baseFile.exists() || File("${dosya.baseFile.path}.bak").exists()

    fun kilitle() {
        veriAnahtari?.fill(0)
        veriAnahtari = null
    }

    /** Parmak izi veya ekran kilidi sorar, kayıtların metnini döndürür. */
    fun ac(sonuc: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            return sonuc.error("desteklenmiyor", null, null)
        }
        if (soruluyor) return sonuc.error("vazgecildi", null, null)
        when (ekran.getSystemService(BiometricManager::class.java).canAuthenticate(IZINLI)) {
            BiometricManager.BIOMETRIC_SUCCESS -> {}
            BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED -> return sonuc.error("kilitYok", null, null)
            else -> return sonuc.error("hata", null, null)
        }
        try {
            if (varMi()) {
                val d = oku()
                val anahtar = depo().getKey(TAKMA_AD, null) as SecretKey?
                    ?: return sonuc.error("anahtarYok", null, null)
                val sifre = Cipher.getInstance(YONTEM)
                sifre.init(Cipher.DECRYPT_MODE, anahtar, GCMParameterSpec(ETIKET, d.sarmaIv))
                sor(sifre, sonuc) {
                    val acilan = it.doFinal(d.sarili)
                    val metin = coz(acilan, d.iv, d.veri)
                    veriAnahtari = acilan
                    sarmaIv = d.sarmaIv
                    sarili = d.sarili
                    String(metin, Charsets.UTF_8)
                }
            } else {
                val sifre = Cipher.getInstance(YONTEM)
                sifre.init(Cipher.ENCRYPT_MODE, anahtarOlustur())
                sor(sifre, sonuc) {
                    val yeni = rastgele(32)
                    sarili = it.doFinal(yeni)
                    sarmaIv = it.iv
                    veriAnahtari = yeni
                    yaz("")
                    ""
                }
            }
        } catch (_: KeyPermanentlyInvalidatedException) {
            sonuc.error("anahtarYok", null, null)
        } catch (_: UnrecoverableKeyException) {
            sonuc.error("anahtarYok", null, null)
        } catch (h: GeneralSecurityException) {
            sonuc.error("hata", h.javaClass.simpleName, null)
        } catch (h: IOException) {
            sonuc.error("bozuk", h.javaClass.simpleName, null)
        } catch (h: RuntimeException) {
            sonuc.error("hata", h.javaClass.simpleName, null)
        }
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun sor(sifre: Cipher, sonuc: MethodChannel.Result, islem: (Cipher) -> String) {
        soruluyor = true
        BiometricPrompt.Builder(ekran)
            .setTitle("Önemli bölümünü aç")
            .setAllowedAuthenticators(IZINLI)
            .setConfirmationRequired(false)
            .build()
            .authenticate(
                BiometricPrompt.CryptoObject(sifre),
                CancellationSignal(),
                ekran.mainExecutor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(cevap: BiometricPrompt.AuthenticationResult) {
                        soruluyor = false
                        try {
                            sonuc.success(islem(cevap.cryptoObject!!.cipher!!))
                        } catch (_: AEADBadTagException) {
                            kilitle()
                            sonuc.error("bozuk", null, null)
                        } catch (h: Exception) {
                            kilitle()
                            sonuc.error("hata", h.javaClass.simpleName, null)
                        }
                    }

                    override fun onAuthenticationError(kod: Int, yazi: CharSequence?) {
                        soruluyor = false
                        val ad = when (kod) {
                            BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED,
                            BiometricPrompt.BIOMETRIC_ERROR_CANCELED,
                            BiometricPrompt.BIOMETRIC_ERROR_TIMEOUT -> "vazgecildi"
                            BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT,
                            BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT_PERMANENT -> "cokDeneme"
                            else -> "hata"
                        }
                        sonuc.error(ad, yazi?.toString(), null)
                    }
                },
            )
    }

    /** Kilit açıkken yazar, yazılanı geri okuyup karşılaştırır. */
    fun kaydet(metin: String, sonuc: MethodChannel.Result) {
        if (veriAnahtari == null) return sonuc.error("kilitli", null, null)
        try {
            yaz(metin)
            sonuc.success(null)
        } catch (h: Exception) {
            sonuc.error("hata", h.javaClass.simpleName, null)
        }
    }

    /** Anahtarı kaybolmuş dosyayı siler. Kullanıcı onaylamadan çağrılmaz. */
    fun sil() {
        kilitle()
        dosya.delete()
        depo().deleteEntry(TAKMA_AD)
    }

    private fun yaz(metin: String) {
        val anahtar = veriAnahtari!!
        val (iv, veri) = sifrele(anahtar, metin.toByteArray(Charsets.UTF_8))
        val cikti = ByteArrayOutputStream()
        DataOutputStream(cikti).run {
            writeByte(SURUM)
            for (parca in listOf(sarmaIv, sarili, iv, veri)) {
                writeInt(parca.size)
                write(parca)
            }
        }
        val akis = dosya.startWrite()
        try {
            akis.write(cikti.toByteArray())
            dosya.finishWrite(akis)
        } catch (h: IOException) {
            dosya.failWrite(akis)
            throw h
        }
        val d = oku()
        if (String(coz(anahtar, d.iv, d.veri), Charsets.UTF_8) != metin) {
            throw IOException("Yazılan okunamadı")
        }
    }

    private fun oku(): Dosya {
        val baytlar = dosya.readFully()
        return DataInputStream(ByteArrayInputStream(baytlar)).run {
            if (readUnsignedByte() != SURUM) throw IOException("Bilinmeyen sürüm")
            fun parca(): ByteArray {
                val boy = readInt()
                if (boy < 0 || boy > baytlar.size) throw IOException("Bozuk dosya")
                return ByteArray(boy).also { readFully(it) }
            }
            Dosya(parca(), parca(), parca(), parca())
        }
    }

    @RequiresApi(Build.VERSION_CODES.R)
    private fun anahtarOlustur(): SecretKey =
        KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, DEPO).run {
            init(
                KeyGenParameterSpec.Builder(
                    TAKMA_AD,
                    KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
                )
                    .setKeySize(256)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setUserAuthenticationRequired(true)
                    // 0: her açılışta yeniden sorulur.
                    .setUserAuthenticationParameters(
                        0,
                        KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL,
                    )
                    // Yeni parmak eklenince kayıtlar kaybolmasın.
                    .setInvalidatedByBiometricEnrollment(false)
                    .build(),
            )
            generateKey()
        }

    companion object {
        private const val IZINLI = BIOMETRIC_STRONG or DEVICE_CREDENTIAL
        private const val DEPO = "AndroidKeyStore"
        private const val TAKMA_AD = "kenarda_onemli"
        private const val YONTEM = "AES/GCM/NoPadding"
        private const val ETIKET = 128
        private const val SURUM = 1
        private const val TUR = 600_000

        private fun depo(): KeyStore = KeyStore.getInstance(DEPO).apply { load(null) }

        private fun rastgele(boy: Int) = ByteArray(boy).also { SecureRandom().nextBytes(it) }

        private fun sifrele(anahtar: ByteArray, veri: ByteArray): Pair<ByteArray, ByteArray> {
            val iv = rastgele(12)
            val sifre = Cipher.getInstance(YONTEM)
            sifre.init(Cipher.ENCRYPT_MODE, SecretKeySpec(anahtar, "AES"), GCMParameterSpec(ETIKET, iv))
            return iv to sifre.doFinal(veri)
        }

        private fun coz(anahtar: ByteArray, iv: ByteArray, veri: ByteArray): ByteArray {
            val sifre = Cipher.getInstance(YONTEM)
            sifre.init(Cipher.DECRYPT_MODE, SecretKeySpec(anahtar, "AES"), GCMParameterSpec(ETIKET, iv))
            return sifre.doFinal(veri)
        }

        private fun paroladanAnahtar(parola: String, tuz: ByteArray, tur: Int): ByteArray =
            SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
                .generateSecret(PBEKeySpec(parola.toCharArray(), tuz, tur, 256))
                .encoded

        private fun yazi(b: ByteArray) = Base64.encodeToString(b, Base64.NO_WRAP)

        /** Yedek dosyasına konacak, yalnızca parolayla açılan metin. Yavaştır. */
        fun parolaylaSifrele(parola: String, metin: String): String =
            anahtarlaSifrele(yedekAnahtari(parola), metin)

        /**
         * Paroladan türetilen anahtar. Yalnızca kasanın içinde saklanır; parola
         * yeniden sorulmadan yedek kutusu bununla yenilenir. Yavaştır.
         */
        fun yedekAnahtari(parola: String): String {
            val tuz = rastgele(16)
            return JSONObject()
                .put("tur", TUR)
                .put("tuz", yazi(tuz))
                .put("anahtar", yazi(paroladanAnahtar(parola, tuz, TUR)))
                .toString()
        }

        /** [parolaylaCoz] ile açılan kutu. Anahtarın kendisi kutuya girmez. */
        fun anahtarlaSifrele(yedekAnahtari: String, metin: String): String {
            val j = JSONObject(yedekAnahtari)
            val anahtar = Base64.decode(j.getString("anahtar"), Base64.NO_WRAP)
            val duz = metin.toByteArray(Charsets.UTF_8)
            val (iv, veri) = sifrele(anahtar, duz)
            check(coz(anahtar, iv, veri).contentEquals(duz))
            return JSONObject()
                .put("surum", 1)
                .put("tur", j.getInt("tur"))
                .put("tuz", j.getString("tuz"))
                .put("iv", yazi(iv))
                .put("veri", yazi(veri))
                .toString()
        }

        /** Parola yanlışsa null döner. Yavaştır. */
        fun parolaylaCoz(parola: String, kutu: String): String? {
            val j = JSONObject(kutu)
            val tur = j.getInt("tur")
            if (j.getInt("surum") != 1 || tur !in 1..5_000_000) throw IOException("Bilinmeyen sürüm")
            fun alan(ad: String) = Base64.decode(j.getString(ad), Base64.NO_WRAP)
            return try {
                String(
                    coz(paroladanAnahtar(parola, alan("tuz"), tur), alan("iv"), alan("veri")),
                    Charsets.UTF_8,
                )
            } catch (_: AEADBadTagException) {
                null
            }
        }
    }
}
