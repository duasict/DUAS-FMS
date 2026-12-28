pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode = RepositoriesMode.FAIL_ON_PROJECT_REPOS
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "duas-fms"

// A module may only depend on core, so one cannot use another's code.
include(":app", ":core", ":planning", ":flight", ":maintenance", ":reports")
