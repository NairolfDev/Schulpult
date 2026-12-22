import java.util.Properties
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
}
android {
    namespace = "dev.nairolf.schulpult.nativepreview"
    compileSdk = 36
    defaultConfig {
        applicationId = "dev.nairolf.schulpult"
        minSdk = 26
        targetSdk = 36
        versionCode = project.findProperty("versionCode")?.toString()?.toIntOrNull() ?: 50011
        versionName = project.findProperty("versionName")?.toString() ?: "5.0.1"
    }
    val keyProps = Properties()
    val keyFile = rootProject.file("../../android/key.properties")
    if (keyFile.exists()) keyFile.inputStream().use { keyProps.load(it) }
    fun signing(p: String, env: String): String? = keyProps.getProperty(p) ?: System.getenv(env)
    val releaseStore = signing("storeFile", "UNITS_KEYSTORE_PATH")
    signingConfigs {
        if (releaseStore != null) create("release") {
            storeFile = file(releaseStore)
            storePassword = signing("storePassword", "UNITS_KEYSTORE_PASSWORD")
            keyAlias = signing("keyAlias", "UNITS_KEY_ALIAS")
            keyPassword = signing("keyPassword", "UNITS_KEY_PASSWORD")
        }
    }
    buildTypes { release { isMinifyEnabled = true; isShrinkResources = true; proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt")); signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug") } }
    // form.js ist der eine Leser der Testformulare für alle Apps; die Testseite daneben kommt nicht mit.
    sourceSets["main"].assets.srcDir("../../../assets/quiz")
    androidResources { ignoreAssetsPattern = "!.svn:!.git:!.ds_store:!*.scc:.*:!CVS:!thumbs.db:!picasa.ini:!*~:!*.test.html" }
    buildFeatures { compose = true }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
}
dependencies {
    implementation(platform("androidx.compose:compose-bom:2025.12.00"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.activity:activity-compose:1.8.2")
    implementation("androidx.camera:camera-camera2:1.6.1")
    implementation("androidx.camera:camera-lifecycle:1.6.1")
    implementation("androidx.camera:camera-view:1.6.1")
    implementation("com.google.zxing:core:3.5.3")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("com.google.android.gms:play-services-wearable:19.0.0")
    implementation("androidx.work:work-runtime-ktx:2.11.2")
    debugImplementation("androidx.compose.ui:ui-tooling")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20180813")
}
