import com.android.build.api.dsl.CommonExtension

plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.android.library) apply false
    alias(libs.plugins.compose.compiler) apply false
    alias(libs.plugins.kotlin.serialization) apply false
}

// The same Android settings for every module.
subprojects {
    val configureAndroid = Action<Plugin<*>> {
        extensions.configure<CommonExtension>("android") {
            compileSdk = 36
            buildToolsVersion = "36.1.0"
            defaultConfig.minSdk = 26
            buildFeatures.compose = true
            compileOptions.sourceCompatibility = JavaVersion.VERSION_17
            compileOptions.targetCompatibility = JavaVersion.VERSION_17
            lint.warningsAsErrors = true
            lint.checkDependencies = true
            // New versions come out all the time and should not break a build.
            lint.disable += setOf("GradleDependency", "AndroidGradlePluginVersion", "NewerVersionAvailable", "OldTargetApi")
        }
    }
    plugins.withId("com.android.application", configureAndroid)
    plugins.withId("com.android.library", configureAndroid)
}
