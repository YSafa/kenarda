package com.ysafa.kenarda

import android.app.AlarmManager
import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import org.json.JSONException
import org.json.JSONObject
import java.util.Calendar

/**
 * 3. ve 10. gün bildirimleri.
 *
 * Hangi gün hangi notun hatırlatılacağını Dart hesaplar ve `hatirlatma.json`
 * dosyasına yazar (lib/hatirlatma.dart). Burası yalnızca sıradaki gün için tek
 * bir alarm kurar ve zamanı gelince dosyadaki güncel hali gösterir.
 */
object Hatirlatma {
    private class HatirlatilanNot(val id: Int, val baslik: String, val gun: Int)

    private class Gun(val an: Long, val notlar: List<HatirlatilanNot>)

    /** Uygulama açılışta, dosya değişince ve telefon yeniden başlayınca. */
    @Synchronized
    fun kur(baglam: Context) {
        val simdi = System.currentTimeMillis()
        val ayar = ayar(baglam)
        val sonGun = sonGun(ayar, simdi)
        val kuruluGun = gun(ayar.getLong(KURULU, 0))
        // Saati geçmiş gün ancak alarmı zaten kuruluysa beklenir: geciken
        // bildirim kaybolmaz, eskiden kalan notlar da topluca gelmez.
        val siradaki = oku(baglam)
            .filter { gun(it.an) > sonGun && (it.an > simdi || gun(it.an) == kuruluGun) }
            .minByOrNull { it.an }
        val alarm = baglam.getSystemService(AlarmManager::class.java)
        if (siradaki == null) {
            alarm.cancel(alarmIslemi(baglam))
            ayar.edit().remove(KURULU).apply()
            return
        }
        alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, siradaki.an, alarmIslemi(baglam))
        ayar.edit().putLong(KURULU, siradaki.an).apply()
    }

    /** Alarm çalınca: zamanı gelenleri tek bildirimde gösterir, sıradakini kurar. */
    @Synchronized
    fun goster(baglam: Context) {
        val simdi = System.currentTimeMillis()
        val ayar = ayar(baglam)
        val sonGun = sonGun(ayar, simdi)
        val kuruluGun = gun(ayar.getLong(KURULU, 0))
        // Telefon kapalı kaldıysa birden fazla gün birikmiş olabilir.
        val gelenler = oku(baglam).filter {
            it.an <= simdi && gun(it.an) > sonGun && gun(it.an) >= kuruluGun
        }
        if (gelenler.isNotEmpty()) {
            val notlar = gelenler.sortedByDescending { it.an }.flatMap { it.notlar }.distinctBy { it.id }
            bildir(baglam, notlar)
            // Aynı gün, saat değişse bile ikinci kez bildirilmez.
            ayar.edit().putLong(SON_GUN, gelenler.maxOf { gun(it.an) }).commit()
        }
        kur(baglam)
    }

    fun izinVar(baglam: Context): Boolean {
        val y = baglam.getSystemService(NotificationManager::class.java)
        return y.areNotificationsEnabled() &&
            (Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                y.getNotificationChannel(KANAL)?.importance != NotificationManager.IMPORTANCE_NONE)
    }

    private fun bildir(baglam: Context, notlar: List<HatirlatilanNot>) {
        val yonetici = baglam.getSystemService(NotificationManager::class.java)
        if (!izinVar(baglam)) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            yonetici.createNotificationChannel(
                NotificationChannel(KANAL, "Hatırlatmalar", NotificationManager.IMPORTANCE_DEFAULT),
            )
        }
        // Telefon kilitliyken başlıksız yazılır. Açıkken başlık yazılır ama
        // bildirim kilit ekranına hiç çıkmaz.
        val kilitli = baglam.getSystemService(KeyguardManager::class.java).isKeyguardLocked
        val basliklar = notlar.map { it.baslik }.filter { it.isNotEmpty() }
        val tek = notlar.singleOrNull()
        val (baslik, yazi) = when {
            kilitli || basliklar.isEmpty() ->
                "${notlar.size} not seni bekliyor" to "Bakmak için dokun."
            tek != null -> tek.baslik to "${tek.gun} gündür seni bekliyor."
            else -> "${notlar.size} not seni bekliyor" to basliklar.joinToString("\n")
        }
        val ac = Intent(baglam, MainActivity::class.java)
            .setAction(BILDIRIM_ACILDI)
            .putExtra(NOTLAR, notlar.map { it.id }.toIntArray())
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val kurucu = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(baglam, KANAL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(baglam)
        }
        yonetici.notify(
            BILDIRIM_NO,
            kurucu
                .setSmallIcon(R.drawable.bildirim)
                .setContentTitle(baslik)
                .setContentText(yazi.replace("\n", " · "))
                .setStyle(Notification.BigTextStyle().bigText(yazi))
                .setVisibility(
                    if (kilitli) Notification.VISIBILITY_PUBLIC else Notification.VISIBILITY_SECRET,
                )
                .setAutoCancel(true)
                .setContentIntent(
                    PendingIntent.getActivity(
                        baglam,
                        0,
                        ac,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    ),
                )
                .build(),
        )
    }

    private fun oku(baglam: Context): List<Gun> {
        // Dart'ın getDatabasesPath() klasörü. Yedek izin listesinde değildir.
        val dosya = baglam.getDatabasePath("hatirlatma.json")
        if (!dosya.exists()) return emptyList()
        return try {
            val gunler = JSONObject(dosya.readText()).getJSONArray("gunler")
            List(gunler.length()) { i ->
                val g = gunler.getJSONObject(i)
                val notlar = g.getJSONArray("notlar")
                Gun(
                    g.getLong("an"),
                    List(notlar.length()) { n ->
                        val j = notlar.getJSONObject(n)
                        HatirlatilanNot(j.getInt("id"), j.optString("baslik"), j.getInt("gun"))
                    },
                )
            }
        } catch (_: JSONException) {
            emptyList() // Uygulama açılınca yeniden yazılır.
        }
    }

    /** Son bildirilen gün. Telefonun tarihi geri alındıysa silinir. */
    private fun sonGun(ayar: SharedPreferences, simdi: Long): Long {
        val son = ayar.getLong(SON_GUN, 0)
        if (son <= gun(simdi)) return son
        ayar.edit().remove(SON_GUN).apply()
        return 0
    }

    /** Anın düştüğü takvim günü, 20261228 gibi. Boşsa 0. */
    private fun gun(an: Long): Long {
        if (an == 0L) return 0
        val t = Calendar.getInstance().apply { timeInMillis = an }
        return t.get(Calendar.YEAR) * 10_000L + (t.get(Calendar.MONTH) + 1) * 100 +
            t.get(Calendar.DAY_OF_MONTH)
    }

    private fun ayar(baglam: Context) = baglam.getSharedPreferences("hatirlatma", Context.MODE_PRIVATE)

    private fun alarmIslemi(baglam: Context): PendingIntent = PendingIntent.getBroadcast(
        baglam,
        0,
        Intent(baglam, HatirlatmaAlici::class.java).setAction(ALARM),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    const val ALARM = "com.ysafa.kenarda.HATIRLAT"
    const val BILDIRIM_ACILDI = "com.ysafa.kenarda.BILDIRIM"
    const val NOTLAR = "notlar"
    const val KANAL = "hatirlatma"
    private const val BILDIRIM_NO = 1
    private const val SON_GUN = "sonGun"
    private const val KURULU = "kurulu"
}

/** Alarm, telefonun açılması, saat değişikliği ve uygulama güncellemesi. */
class HatirlatmaAlici : BroadcastReceiver() {
    override fun onReceive(baglam: Context, gelen: Intent) {
        if (gelen.action == Hatirlatma.ALARM) Hatirlatma.goster(baglam) else Hatirlatma.kur(baglam)
    }
}
