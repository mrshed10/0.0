import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

// توقيع الإصدار: ضع ملف keystore.properties (غير مرفوع للمستودع) يحتوي:
// storeFile=/path/release.jks  storePassword=...  keyAlias=...  keyPassword=...
// وإن لم يوجد يُوقَّع الإصدار بمفتاح debug حتى يبقى قابلاً للتثبيت.
val ksFile = rootProject.file("keystore.properties")
val ks = Properties().apply { if (ksFile.exists()) ksFile.inputStream().use { load(it) } }

android {
    namespace = "com.floatremote.tv"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.floatremote.tv"
        minSdk = 22
        // 33 عمداً: على أندرويد 14 تمنع targetSdk 34 قتل عمليات الخلفية للتطبيقات الأخرى (زر التنظيف)
        targetSdk = 33
        versionCode = 1
        versionName = "1.0"
        // لا توجد مكتبات أصلية (native) أصلاً؛ الفلتر يضمن بقاء الحزمة لمعمارية الشاشة فقط
        ndk { abiFilters += "armeabi-v7a" }
    }

    signingConfigs {
        if (ksFile.exists()) {
            create("release") {
                storeFile = file(ks.getProperty("storeFile"))
                storePassword = ks.getProperty("storePassword")
                keyAlias = ks.getProperty("keyAlias")
                keyPassword = ks.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }

    dependenciesInfo {
        includeInApk = false
        includeInBundle = false
    }
    packaging {
        resources { excludes += setOf("kotlin/**", "META-INF/*.version", "META-INF/**/*.kotlin_module", "DebugProbesKt.bin") }
    }
}
