plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.compose.compiler)
    alias(libs.plugins.kotlin.serialization)
}

android {
    namespace = "com.duas.fms.core"
    // The checklists, risk limits and options that the web app uses too.
    sourceSets["main"].assets.directories += "../../shared"
}

dependencies {
    api(platform(libs.compose.bom))
    api(libs.compose.material3)
    implementation(libs.serialization.json)
    testImplementation(libs.junit)
}
