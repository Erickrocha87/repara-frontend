plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.repara"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.repara"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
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

// Dev only: after a debug/profile build, forward port 8090 of the connected
// device (physical or emulator) to port 8090 of this PC, so the app reaches the
// local backend at http://localhost:8090 (docs/DEVICE_CHECKLIST.md, 11c). The
// forward is lost whenever adb restarts or the cable is reconnected; running it
// on every build re-creates it. Failures (no device, several devices, CI) are
// ignored and never break the build. Release builds do not run it.
val adbReverseBackend = tasks.register<Exec>("adbReverseBackend") {
    description = "adb reverse tcp:8090 tcp:8090 (local backend, dev only)"
    executable = androidComponents.sdkComponents.adb.get().asFile.absolutePath
    args("reverse", "tcp:8090", "tcp:8090")
    isIgnoreExitValue = true
}

tasks.matching { it.name == "assembleDebug" || it.name == "assembleProfile" }
    .configureEach { finalizedBy(adbReverseBackend) }
