import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Kalıcı imza anahtarı proje dışında durur (araclar/imza-olustur.ps1).
// Bu anahtar değişirse telefondaki uygulama güncellenemez.
val imzaDosyasi = File(System.getProperty("user.home"), "Kenarda-imza/imza.properties")
val imza = Properties().apply {
    if (imzaDosyasi.exists()) imzaDosyasi.reader().use { load(it) }
}

gradle.taskGraph.whenReady {
    val yayin = allTasks.any { it.project == project && it.name == "packageRelease" }
    if (yayin && !imzaDosyasi.exists()) {
        throw GradleException("İmza anahtarı yok: $imzaDosyasi. Geçici anahtarla yayın sürümü derlenmez.")
    }
}

android {
    namespace = "com.ysafa.kenarda"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Kalıcı kimlik, asla değişmez.
        applicationId = "com.ysafa.kenarda"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("kalici") {
            if (imzaDosyasi.exists()) {
                storeFile = file(imza.getProperty("storeFile"))
                storePassword = imza.getProperty("parola")
                keyAlias = imza.getProperty("keyAlias")
                keyPassword = imza.getProperty("parola")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("kalici")
        }
        debug {
            // Geliştirme sürümü ayrı uygulama olarak kurulur, gerçek notlara dokunamaz.
            applicationIdSuffix = ".debug"
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
