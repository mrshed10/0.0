import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.murshedalsalehi.arabic_pdf_editor"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.murshedalsalehi.arabicpdf"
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

    // Release signing: create android/key.properties (never commit it) with
    // storeFile, storePassword, keyAlias, keyPassword. Without it a release
    // build stops with an error, so a debug-signed file is never published
    // by mistake. For a throwaway test build only, opt in explicitly:
    //   flutter build apk --release --android-project-arg=allowDebugSigning=true
    // (or the environment variable ALLOW_DEBUG_SIGNING=true).
    val keystoreProperties = Properties()
    val keystoreFile = rootProject.file("key.properties")
    if (keystoreFile.exists()) keystoreFile.inputStream().use { keystoreProperties.load(it) }

    signingConfigs {
        if (keystoreFile.exists()) {
            create("release") {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    val allowDebugSigning = (project.findProperty("allowDebugSigning") as String?)?.toBoolean() == true ||
        System.getenv("ALLOW_DEBUG_SIGNING")?.toBoolean() == true

    buildTypes {
        release {
            signingConfig = when {
                keystoreFile.exists() -> signingConfigs.getByName("release")
                allowDebugSigning -> signingConfigs.getByName("debug")
                else -> null
            }
        }
    }

    // Checked when the build runs, not when Gradle configures the project, so
    // debug and profile builds (and IDE sync) work without a key.
    if (!keystoreFile.exists() && !allowDebugSigning) {
        gradle.taskGraph.whenReady {
            val release = allTasks.any { t ->
                t.project == project && t.name.contains("Release") &&
                    (t.name.startsWith("package") || t.name.startsWith("sign") || t.name.startsWith("bundle") || t.name.startsWith("assemble"))
            }
            if (release) {
                throw GradleException(
                    "Release signing key missing: create android/key.properties (storeFile, storePassword, " +
                        "keyAlias, keyPassword). See docs/PLAY_RELEASE.md. For a throwaway test build only, " +
                        "add --android-project-arg=allowDebugSigning=true (never publish that file)."
                )
            }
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
    // Offline OCR (Tesseract 5, Arabic + English). No network, no cloud.
    implementation("com.github.adaptech-cz.Tesseract4Android:tesseract4android:4.8.0")
}
