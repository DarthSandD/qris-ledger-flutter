import java.util.Properties

// Standard Flutter template: read local.properties for the version that
// `flutter build` writes from pubspec.yaml.
val localProperties = Properties()
val localPropertiesFile = rootProject.file("local.properties")
if (localPropertiesFile.exists()) {
    localPropertiesFile.inputStream().use { localProperties.load(it) }
}

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.darren.qrisledger"
    compileSdk = 36
    ndkVersion = "27.0.12077973"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.darren.qrisledger"
        minSdk = 24
        targetSdk = 34
        // Version comes from pubspec.yaml via local.properties (written by
        // `flutter build`). Fallbacks only; never hardcode the release version.
        versionCode = (localProperties.getProperty("flutter.versionCode")?.toIntOrNull() ?: 1)
        versionName = localProperties.getProperty("flutter.versionName") ?: "1.0"
    }

    // Pinned release signing (2026-12-13): CI decodes the release
    // keystore from GitHub secrets and exports these env vars. Before
    // this, release used the debug config, so every CI run generated a
    // fresh debug key and Android refused install-over updates
    // (INSTALL_FAILED_UPDATE_INCOMPATIBLE, v2.4.0 over v2.3.1).
    // No keystore or password is committed in this public repo.
    // Local builds without the env vars fall back to debug signing.
    val releaseKeystorePath = System.getenv("SAKU_KEYSTORE_PATH")
    signingConfigs {
        if (!releaseKeystorePath.isNullOrBlank()) {
            create("release") {
                storeFile = file(releaseKeystorePath)
                storePassword = System.getenv("SAKU_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("SAKU_KEY_ALIAS") ?: "saku"
                keyPassword = System.getenv("SAKU_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (!releaseKeystorePath.isNullOrBlank()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            // App ProGuard rules (see proguard-rules.pro): the Flutter Gradle
            // plugin enables R8 for release builds; these keeps preserve the
            // Pigeon-JNI surface that R8 would otherwise rename and break
            // (shared_preferences_android 2.5.0, NoSuchMethodError on
            // SharedPreferencesApiRegistrar.getAll, 2026-10-18).
            proguardFiles("proguard-rules.pro")
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    // OverlayActivity extends AppCompatActivity; appcompat was never declared,
    // so the import was unresolved on the compile classpath.
    implementation("androidx.appcompat:appcompat:1.7.1")
}
