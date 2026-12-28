plugins {
    alias(libs.plugins.android.library)
    alias(libs.plugins.compose.compiler)
}

android {
    namespace = "com.duas.fms.planning"
}

dependencies {
    implementation(project(":core"))
}
