import java.io.File
import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Kredensial signing dibaca dari environment (GitHub Actions) lebih dulu,
// lalu dari android/key.properties untuk build lokal.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        FileInputStream(keystorePropertiesFile).use { load(it) }
    }
}

fun envOrNull(name: String): String? =
    System.getenv(name)?.trim()?.takeIf { it.isNotEmpty() }

fun propertyOrNull(name: String): String? =
    keystoreProperties.getProperty(name)?.trim()?.takeIf { it.isNotEmpty() }

val releaseStorePath = envOrNull("KEYSTORE_PATH") ?: propertyOrNull("storeFile")
val releaseStorePassword = envOrNull("KEYSTORE_PASSWORD") ?: propertyOrNull("storePassword")
val releaseKeyAlias = envOrNull("KEY_ALIAS") ?: propertyOrNull("keyAlias")
val releaseKeyPassword = envOrNull("KEY_PASSWORD") ?: propertyOrNull("keyPassword")

val releaseKeystoreFile: File? = releaseStorePath?.let { path ->
    val direct = File(path)
    when {
        direct.isAbsolute -> direct
        rootProject.file(path).exists() -> rootProject.file(path)
        else -> project.file(path)
    }
}

val hasReleaseKeystore = releaseKeystoreFile?.isFile == true
val hasReleaseSigning = hasReleaseKeystore &&
    !releaseStorePassword.isNullOrBlank() &&
    !releaseKeyAlias.isNullOrBlank() &&
    !releaseKeyPassword.isNullOrBlank()

if (hasReleaseSigning) {
    logger.lifecycle("TagZero signing: release memakai keystore permanen (${releaseKeystoreFile?.name}).")
} else {
    val missing = buildList {
        if (!hasReleaseKeystore) add("file keystore (KEYSTORE_PATH / storeFile)")
        if (releaseStorePassword.isNullOrBlank()) add("KEYSTORE_PASSWORD / storePassword")
        if (releaseKeyAlias.isNullOrBlank()) add("KEY_ALIAS / keyAlias")
        if (releaseKeyPassword.isNullOrBlank()) add("KEY_PASSWORD / keyPassword")
    }.joinToString(", ")
    val warning = "PERINGATAN SIGNING: kredensial release belum lengkap ($missing). " +
        "Build release memakai debug keystore sementara. Isi GitHub Secrets " +
        "KEYSTORE_BASE64, KEYSTORE_PASSWORD, KEY_ALIAS, KEY_PASSWORD agar APK ditandatangani " +
        "dengan kunci permanen dan bisa memperbarui instalasi sebelumnya."
    logger.warn(warning)
    println(warning)
}

android {
    namespace = "com.tagzero.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.tagzero.app"
        // flutter_secure_storage v11 memakai cipher modern (RSA OAEP + AES-GCM)
        // dan mensyaratkan API 23+; plugin 11.2.0 sendiri menetapkan minimum 24.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseSigning) {
            create("release") {
                storeFile = releaseKeystoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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

dependencies {
    // FileProvider untuk share backup JSON. compileSdk proyek = 36 dan AGP = 9.3.1,
    // keduanya memenuhi syarat minimum core-ktx 1.16.0 (compileSdk >= 35, AGP >= 8.6.0).
    implementation("androidx.core:core-ktx:1.16.0")
}
