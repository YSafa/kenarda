# Kenarda

Sonra bakmak için paylaştığın tweet, YouTube videosu ve web sayfalarını Türkçe
özetleyen, konulara ayıran ve unutursan hatırlatan Android uygulaması.

*An Android app that summarizes the tweets, videos and pages you save for
later, in Turkish. The interface is Turkish only.*

| Konular | Konu önerisi | Video özeti | Önemli |
|---|---|---|---|
| <img src="gorseller/konular.png" width="200" alt="Renkli konu kartları"> | <img src="gorseller/konu-sec.png" width="200" alt="Özet ve önerilen konular"> | <img src="gorseller/video.png" width="200" alt="Özet, fayda ve dikkat"> | <img src="gorseller/onemli.png" width="200" alt="Kilitli kayıtlar"> |

Görsellerdeki notlar uydurmadır.

## Neler yapıyor

- **Paylaş menüsünden kayıt:** Link önce kaydedilir, sonra okunur. İnternet
  yoksa bekler.
- **Özet:** Ne anlattığı, sana faydası, dikkat edilecek reklam veya iddia,
  adımlar ve komutlar. Videolarda dokununca o saniyeden açılan önemli anlar.
- **Konu önerisi:** Var olan üç konu ve üç yeni öneri. Seçimlerinden öğrenir.
- **Ayrıntılı özet:** İstediğin notta daha iyi ama yavaş modele sorar.
- **Görüntü ve dosya:** Nota fotoğraf, ekran görüntüsü veya dosya (en fazla 20 MB)
  eklenir, paylaş menüsünden de gelir. Yapay zekâya gönderilmez.
- **Hatırlatma:** Her notun günlerini kendin seçersin, günde en fazla bir
  bildirim gelir.
- **Son silinenler:** Silinen not 30 veya 90 gün geri getirilebilir.
- **Önemli:** Parmak izi veya PIN ile açılan şifreli kayıtlar.
- **Yedek:** Seçtiğin dosyaya (örneğin Google Drive'da) otomatik yedek, dosyaya
  aktarma ve geri yükleme. Ekler ayrı bir dosyaya, yalnızca Wi-Fi'da
  yedeklenir.
- **WhatsApp'tan aktarma:** Dışa aktarılan sohbetten yalnızca linkleri alır.

## Bilmen gerekenler

- Kişisel kullanım için yazıldı. Mağazada değil, destek veya güncelleme sözü
  yok.
- **Tweetler resmî olmayan bir hizmetten okunur**
  ([FxTwitter](https://github.com/FxEmbed/FxEmbed)). Çalışmayı bırakabilir.
  X, YouTube, WhatsApp, Google ve Anthropic ile bağlantısı yoktur; kullandığın
  hizmetlerin koşullarına uymak sana aittir.
- **Özetler için kendi Gemini API anahtarın gerekir.** Para ödememek için
  anahtarı [Google AI Studio](https://aistudio.google.com/apikey)'da
  faturalandırması kapalı bir projeden al. Ücretsiz kullanımın günlük sınırı,
  ülke ve yaş koşulları vardır:
  [Gemini API koşulları](https://ai.google.dev/gemini-api/terms).
- Özetleri yapay zekâ yazar, yanlış olabilir.

## Gizlilik

Sunucusu, hesabı ve izleme kodu yoktur. Notlar telefonda durur.

- **Google'a gider:** Kaydettiğin tweetin metni ve görselleri, sayfanın metni,
  videonun linki ve bilgisi, konu adların, ilgi alanı yazın ve konusunu
  değiştirdiğin son 15 notun özet başlığı. Google, ücretsiz kullanımda
  gönderilenleri ürünlerini geliştirmek için kullanabilir.
- **Gitmez:** Düz notların, kendi notların, eklediğin görüntü ve dosyalar ve
  Önemli kayıtların. İçinde IBAN, kart numarası veya şifre gibi görünen bir
  şey varsa istek atılmaz. Bu denetim her şeyi yakalayamaz.
- API anahtarı telefonun güvenli deposunda durur, yedeğe girmez.
- Yedek dosyasında normal notlar ve ekler **şifresizdir**. Önemli kayıtları
  yedeğe yalnızca sen istersen, belirlediğin parolayla şifrelenip girer.
- Önemli kayıtları, ekran kilidi kapatılırsa Android tarafından açılamaz hale
  getirilir. Tek kurtarma yolu parolalı yedektir.

## Derleme

Gerekenler: Flutter 3.50 veya üstü, Android SDK. Android 7 ve üstünde çalışır,
Önemli bölümü Android 11 ister.

```
flutter pub get
flutter test
flutter build apk --debug
```

`--debug` sürümü "Kenarda deneme" adıyla ayrı bir uygulama olarak kurulur.
Kalıcı sürüm için önce kendi imza anahtarını oluştur (Windows):

```
powershell -ExecutionPolicy Bypass -File araclar/imza-olustur.ps1
flutter build apk --release
```

Anahtarı kaybedersen uygulamayı güncelleyemezsin, yedeğini al. Kendi sürümünü
dağıtacaksan `android/app/build.gradle.kts` içindeki `applicationId` değerini
değiştir.

## Lisans

Kod [MIT](LICENSE) lisanslıdır. Fontlar (Bricolage Grotesque ve Figtree) SIL
Open Font License ile dağıtılır, metinleri `assets/fonts/` içindedir.
