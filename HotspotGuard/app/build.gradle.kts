import java.util.Properties
import javax.inject.Inject

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("com.google.devtools.ksp")
    id("app.cash.paparazzi")
}

// ABIs for which the root helper binary (hgsniff) is compiled.
// arm64-v8a = the phone; x86_64 = emulator. Clang target triple per ABI.
val snifferAbis = mapOf(
    "arm64-v8a" to "aarch64-linux-android26",
    "x86_64" to "x86_64-linux-android26",
)

val keystoreProps = Properties().apply {
    val f = rootProject.file("keystore.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

android {
    namespace = "com.hotspotguard"
    compileSdk = 35
    ndkVersion = "27.2.12479018"

    defaultConfig {
        applicationId = "com.hotspotguard"
        minSdk = 26
        targetSdk = 35
        versionCode = 2
        versionName = "1.1.0"
        ndk { abiFilters += snifferAbis.keys }
    }

    signingConfigs {
        if (keystoreProps.isNotEmpty()) {
            create("release") {
                storeFile = rootProject.file(keystoreProps.getProperty("storeFile"))
                storePassword = keystoreProps.getProperty("storePassword")
                keyAlias = keystoreProps.getProperty("keyAlias")
                keyPassword = keystoreProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // Personal sideloaded app: fall back to the debug key so the release APK is installable.
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    testOptions {
        // android.util.Log etc. return defaults in JVM unit tests.
        unitTests.isReturnDefaultValues = true
        unitTests.all { t ->
            // Opt-in root/netns integration test (see tools/netns-integration-test.sh).
            t.environment("HG_NETNS_IT", System.getenv("HG_NETNS_IT") ?: "")
            t.testLogging {
                events("passed", "skipped", "failed", "standardOut")
                showStandardStreams = true
                exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL
            }
        }
    }
    packaging {
        // The helper is shipped as lib/<abi>/libhgsniff.so and must be extracted on disk
        // (nativeLibraryDir) so it can be exec'd by su.
        jniLibs.useLegacyPackaging = true
    }
    sourceSets["main"].jniLibs.srcDir(layout.buildDirectory.dir("generated/hgsniff/jniLibs"))
}

ksp {
    arg("room.schemaLocation", "$projectDir/schemas")
}

/** Compiles the standalone root helper executable with the NDK's clang for every ABI. */
abstract class BuildSnifferTask @Inject constructor(
    private val execOps: ExecOperations,
) : DefaultTask() {
    @get:InputFile
    abstract val source: RegularFileProperty

    @get:Internal
    abstract val sdkPath: Property<String>

    @get:Input
    abstract val ndkVersion: Property<String>

    @get:Input
    abstract val abis: MapProperty<String, String>

    @get:OutputDirectory
    abstract val outputDir: DirectoryProperty

    @TaskAction
    fun build() {
        val os = System.getProperty("os.name").lowercase()
        val host = when {
            os.contains("mac") -> "darwin-x86_64"
            os.contains("win") -> "windows-x86_64"
            else -> "linux-x86_64"
        }
        val exe = if (os.contains("win")) "clang.exe" else "clang"
        val ndkDir = File(sdkPath.get(), "ndk/${ndkVersion.get()}")
        val clang = File(ndkDir, "toolchains/llvm/prebuilt/$host/bin/$exe")
        if (!clang.exists()) {
            // AGP only auto-installs the NDK for CMake/ndk-build; do the same for this task.
            val sdkmanager = File(sdkPath.get(), "cmdline-tools/latest/bin/" + if (os.contains("win")) "sdkmanager.bat" else "sdkmanager")
            require(sdkmanager.exists()) {
                "NDK ${ndkVersion.get()} missing and sdkmanager not found. Install it with: sdkmanager \"ndk;${ndkVersion.get()}\""
            }
            logger.lifecycle("Installing NDK ${ndkVersion.get()} …")
            execOps.exec { commandLine(sdkmanager.absolutePath, "--install", "ndk;${ndkVersion.get()}") }
        }
        require(clang.exists()) { "NDK clang not found at $clang" }
        abis.get().forEach { (abi, triple) ->
            val out = outputDir.get().dir(abi).file("libhgsniff.so").asFile
            out.parentFile.mkdirs()
            execOps.exec {
                commandLine(
                    clang.absolutePath, "--target=$triple",
                    "-O2", "-fPIE", "-pie", "-Wall", "-Wextra", "-Werror", "-s",
                    "-o", out.absolutePath, source.get().asFile.absolutePath,
                )
            }
        }
    }
}

val buildSniffer = tasks.register<BuildSnifferTask>("buildSniffer") {
    source.set(layout.projectDirectory.file("src/main/native/hgsniff.c"))
    sdkPath.set(provider { android.sdkDirectory.absolutePath })
    ndkVersion.set(android.ndkVersion)
    abis.set(snifferAbis)
    outputDir.set(layout.buildDirectory.dir("generated/hgsniff/jniLibs"))
}
tasks.named("preBuild") { dependsOn(buildSniffer) }

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2024.12.01")
    implementation(composeBom)
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.activity:activity-compose:1.9.3")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.8.7")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.8.7")
    implementation("androidx.lifecycle:lifecycle-service:2.8.7")
    implementation("androidx.navigation:navigation-compose:2.8.5")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.compose.ui:ui-tooling-preview")
    debugImplementation("androidx.compose.ui:ui-tooling")

    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")

    val room = "2.6.1"
    implementation("androidx.room:room-runtime:$room")
    implementation("androidx.room:room-ktx:$room")
    ksp("androidx.room:room-compiler:$room")

    // Watchdog that restarts the guard service if the system ever kills it.
    implementation("androidx.work:work-runtime-ktx:2.10.0")

    testImplementation("junit:junit:4.13.2")
}
