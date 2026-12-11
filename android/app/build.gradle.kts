import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.sira.orbit"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.sira.orbit"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            val keystorePropertiesFile = rootProject.file("key.properties")
            if (keystorePropertiesFile.exists()) {
                val keystoreProperties = Properties()
                keystoreProperties.load(FileInputStream(keystorePropertiesFile))
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = keystoreProperties["storeFile"]?.let { file(it) }
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        // Debug/profile builds install next to the real app as "Orbit Dev"
        // (package com.sira.orbit.dev) so dev builds never touch real data.
        debug {
            applicationIdSuffix = ".dev"
        }
        getByName("profile").applicationIdSuffix = ".dev"
        release {
            // Release builds MUST be signed with the Orbit upload key.
            // android/key.properties is gitignored and points at
            // C:/Users/skltn/keys/orbit.jks. If it is missing the build fails
            // before an APK is produced instead of silently falling back to
            // the debug key. The check runs at task-graph time so debug and
            // profile builds do not need the file.
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

// Fail closed only when a release task actually runs: any release task
// (assembleRelease, bundleRelease, packageRelease, installRelease) throws
// before producing an APK when android/key.properties is missing.
val releaseTaskNames = setOf(
    "assembleRelease",
    "bundleRelease",
    "packageRelease",
    "installRelease"
)
gradle.taskGraph.whenReady {
    val needsReleaseKey = allTasks.any { task ->
        task.project == project && task.name in releaseTaskNames
    }
    if (needsReleaseKey && !rootProject.file("key.properties").exists()) {
        throw GradleException(
            "android/key.properties not found - release builds require the Orbit signing key."
        )
    }
}

flutter {
    source = "../.."
}
