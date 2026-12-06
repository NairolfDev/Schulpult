import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.nairolf.units.wear"
    compileSdk = maxOf(flutter.compileSdkVersion, 36)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Same application ID as the phone app: the Wearable Data Layer only
        // syncs between apps with the same ID and the same signing key, and
        // Google Play ships both under one listing.
        applicationId = "dev.nairolf.schulpult"
        // Wear OS 3 and newer.
        minSdk = 30
        targetSdk = flutter.targetSdkVersion
        // Phone and watch builds share the package, so their version codes
        // must differ: the watch build lives in its own range.
        versionCode = 1_000_000_000 + flutter.versionCode
        versionName = flutter.versionName
    }

    // Same release key as the phone app (see android/app/build.gradle.kts).
    val keyProperties = Properties().apply {
        val file = rootProject.file("key.properties")
        if (file.exists()) file.inputStream().use { load(it) }
    }
    fun signingValue(property: String, env: String): String? =
        keyProperties.getProperty(property) ?: System.getenv(env)
    val releaseStoreFile = signingValue("storeFile", "UNITS_KEYSTORE_PATH")

    signingConfigs {
        if (releaseStoreFile != null) {
            create("release") {
                storeFile = file(releaseStoreFile)
                storePassword = signingValue("storePassword", "UNITS_KEYSTORE_PASSWORD")
                keyAlias = signingValue("keyAlias", "UNITS_KEY_ALIAS")
                keyPassword = signingValue("keyPassword", "UNITS_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (releaseStoreFile != null) {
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
    // Tile "Jetzt & Nächste" and the complication (read the cached payload).
    implementation("androidx.wear.tiles:tiles:1.6.2")
    implementation("androidx.wear.protolayout:protolayout:1.4.2")
    implementation("androidx.wear.watchface:watchface-complications-data-source:1.3.0")
    implementation("androidx.concurrent:concurrent-futures:1.2.0")
    // Receives the phone's data while the app is closed.
    implementation("com.google.android.gms:play-services-wearable:19.0.0")
}
