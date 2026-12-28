plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.compose.compiler)
}

android {
    namespace = "com.duas.fms"

    defaultConfig {
        applicationId = "com.duas.fms"
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
        }
    }
}

dependencies {
    implementation(project(":core"))
    implementation(project(":planning"))
    implementation(project(":flight"))
    implementation(project(":maintenance"))
    implementation(project(":reports"))
    implementation(libs.activity.compose)
}
