plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.compose.compiler)
}

android {
    namespace = "com.duas.fms.maintenance"
}

dependencies {
    implementation(project(":core"))
}
