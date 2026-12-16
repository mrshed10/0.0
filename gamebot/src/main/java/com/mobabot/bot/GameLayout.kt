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
 * القيم الافتراضية مضبوطة تقريبياً على تخطيط Mobile Legends الافتراضي؛ عدّلها هنا إن غيّرت تخطيط الأزرار.
 */
data class GameLayout(
    // عصا التحكم (أسفل اليسار)
    val joystickCenter: PctPoint = PctPoint(0.135f, 0.745f),
    val joystickRadius: Float = 0.065f,            // نسبة من عرض الشاشة

    // أزرار اليمين
    val attack: PctPoint = PctPoint(0.885f, 0.815f),
    val skill1: PctPoint = PctPoint(0.765f, 0.870f),
    val skill2: PctPoint = PctPoint(0.790f, 0.690f),
    val skill3: PctPoint = PctPoint(0.875f, 0.585f),

    // زر العودة للقاعدة (أسفل المنتصف)
    val recall: PctPoint = PctPoint(0.505f, 0.915f),

    // شريط صحة البطل فوق رأسه (البطل يكون دائماً قرب منتصف الشاشة)
    val hpBarRegion: PctRect = PctRect(0.40f, 0.22f, 0.60f, 0.46f),
    // منطقة تُستثنى من البحث عن الأعداء/الحلفاء (البطل نفسه + شريط المانا الأزرق)
    val selfExclusion: PctRect = PctRect(0.43f, 0.24f, 0.57f, 0.58f),
    // منطقة البحث عن الأعداء والحلفاء حول البطل (تستثني الخريطة المصغرة والأزرار)
    val scanRegion: PctRect = PctRect(0.16f, 0.10f, 0.86f, 0.80f),
    // مناطق ظهور أيقونة الشراء السريع
    val buyRegions: List<PctRect> = listOf(
        PctRect(0.01f, 0.22f, 0.13f, 0.50f),  // يسار الشاشة
        PctRect(0.87f, 0.12f, 0.99f, 0.40f),  // يمين الشاشة
    ),

    // المسافة بين شريط الصحة وجسم الوحدة (الشريط فوق الرأس)
    val barToBodyOffset: Float = 0.06f,     // نسبة من الارتفاع
    // مدى الهجوم: إن كان الهدف أبعد من هذا نقترب أولاً (نسبة من العرض)
    val attackRange: Float = 0.17f,
)
