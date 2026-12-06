plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.quiz100.app"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.quiz100.app"
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = "1.0.0"
    }

    // واجهة التطبيق هي نفس ملفات نسخة الكمبيوتر (quiz100/web) بدون نسخ:
    // أي تعديل على الويب يظهر في الأندرويد عند البناء التالي.
    sourceSets["main"].assets.srcDirs("src/main/assets", "../../web")

    buildTypes {
        release {
            isMinifyEnabled = false
            // توقيع تجريبي حتى يمكن تثبيت نسخة release مباشرة
            signingConfig = signingConfigs.getByName("debug")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
}
