plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.compose.compiler)
}

android {
    namespace = "com.duas.fms.reports"
}

dependencies {
    implementation(project(":core"))
}
