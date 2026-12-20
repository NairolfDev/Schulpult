import java.util.Properties
plugins { id("com.android.application"); id("org.jetbrains.kotlin.plugin.compose") }
android {
    namespace = "dev.nairolf.schulpult.nativepreview.wear"
    compileSdk = 36
    defaultConfig {
        applicationId = "dev.nairolf.schulpult"
        minSdk = 30
        targetSdk = 36
        versionCode = project.findProperty("versionCode")?.toString()?.toIntOrNull() ?: 1_000_050_010
        versionName = project.findProperty("versionName")?.toString() ?: "5.0.0"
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
    buildTypes { release { signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug") } }
    buildFeatures { compose = true }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
}
dependencies {
    implementation(platform("androidx.compose:compose-bom:2025.12.00"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.activity:activity-compose:1.8.2")
    implementation("androidx.wear.compose:compose-material:1.4.1")
    implementation("androidx.wear.compose:compose-foundation:1.4.1")
    implementation("androidx.wear.tiles:tiles:1.6.2")
    implementation("androidx.wear.protolayout:protolayout:1.4.2")
    implementation("androidx.wear.watchface:watchface-complications-data-source:1.3.0")
    implementation("androidx.concurrent:concurrent-futures:1.2.0")
    implementation("com.google.android.gms:play-services-wearable:19.0.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20180813")
}
