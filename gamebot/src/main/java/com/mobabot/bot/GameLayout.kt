package com.mobabot.bot

/** نقطة بنسب مئوية من عرض/ارتفاع الشاشة (0..1)، لتعمل على أي دقة. */
data class PctPoint(val x: Float, val y: Float) {
    fun px(w: Int, h: Int) = x * w to y * h
}

/** مستطيل بنسب مئوية من الشاشة. */
data class PctRect(val left: Float, val top: Float, val right: Float, val bottom: Float) {
    fun contains(xPct: Float, yPct: Float) = xPct in left..right && yPct in top..bottom
}

/**
 * مواقع أزرار اللعبة ومناطق المسح — كلها نسب مئوية (الوضع الأفقي).
 * مواقع الأزرار تُضبط من داخل التطبيق (زر "ضبط" في النافذة العائمة) وتُحفظ؛ القيم هنا افتراضية فقط.
 */
data class GameLayout(
    // ------------------------------------------------ الأزرار (قابلة للضبط من الواجهة)
    val joystickCenter: PctPoint = PctPoint(0.20f, 0.78f),
    val attack: PctPoint = PctPoint(0.885f, 0.815f),
    val skill1: PctPoint = PctPoint(0.765f, 0.870f),
    val skill2: PctPoint = PctPoint(0.790f, 0.690f),
    val skill3: PctPoint = PctPoint(0.875f, 0.585f),
    val recall: PctPoint = PctPoint(0.505f, 0.915f),

    // ------------------------------------------------ الثوابت
    val joystickRadius: Float = 0.065f,            // نسبة من عرض الشاشة

    // منطقة البحث عن شريط صحة البطل (فوق رأسه، فوق مركز الشاشة). المطلوب X 46–54% و Y 38–43%،
    // مع هامش لأن الكاميرا تُزيح البطل قليلاً؛ بعدها يُتتبَّع الشريط أفقياً خارج المنطقة لقياس طوله كاملاً.
    val hpSeedRegion: PctRect = PctRect(0.44f, 0.30f, 0.60f, 0.46f),

    // منطقة البحث عن الأعداء والحلفاء (تستثني الخريطة المصغرة وصف الأزرار السفلي)
    val scanRegion: PctRect = PctRect(0.14f, 0.08f, 0.88f, 0.80f),
    // مناطق ظهور أيقونة الشراء السريع
    val buyRegions: List<PctRect> = listOf(
        PctRect(0.01f, 0.22f, 0.13f, 0.50f),
        PctRect(0.87f, 0.12f, 0.99f, 0.40f),
    ),
    // منطقة "عالم اللعبة" التي تُقارن صورتها المصغرة لاكتشاف التعثر بالجدران
    val stuckProbeRegion: PctRect = PctRect(0.20f, 0.12f, 0.80f, 0.32f),

    // دائرة مُتجاهلة حول البطل: 100 بكسل على شاشة عرضها 1920 (تتناسب مع الدقة)
    val selfIgnoreRadius: Float = 100f / 1920f,
    // دائرة أوسع تُتجاهل عند البحث عن أرضية البرج الحمراء (مؤثرات سيف البطل)
    val towerIgnoreRadius: Float = 0.12f,

    // تصنيف أشرطة الصحة الحمراء حسب الطول (نسبة من العرض)
    val minBarLen: Float = 0.012f,       // أقصر من هذا = ليس شريطاً
    val heroBarLen: Float = 0.050f,      // من هذا فأطول = بطل (أو شريط مقسّم لخانات)
    val bossBarLen: Float = 0.110f,      // من هذا فأطول = وحش عملاق (Lord/Turtle) → يُتجاهل
    val maxBarThickness: Float = 0.025f, // نسبة من الارتفاع؛ أسمك من هذا = مؤثر وليس شريطاً

    // المسافة بين شريط الصحة وجسم الوحدة (الشريط فوق الرأس)
    val barToBodyOffset: Float = 0.06f,
    // مسافة "قريب" لبدء كومبو Zilong (نسبة من العرض)
    val closeRange: Float = 0.11f,
)
