plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "io.github.devmiftah.homecams"
    // gal and wakelock_plus need 37; Flutter's default can still be 36 (see ../build.gradle.kts).
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "io.github.devmiftah.homecams"
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // Releases are signed with the debug key of the Mac that builds them (see
            // docs/development.md): an update installs only over an APK with the same key.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    // TensorFlow Lite for the person check (lib/services/tflite.dart opens its
    // libtensorflowlite_jni.so through the C API).
    implementation("com.google.ai.edge.litert:litert:1.4.0")
}
