package com.lanlink.mobile.net

/** نتيجة محاولة TCP مباشرة إلى المنفذ. */
enum class TcpResult { OK, REFUSED, TIMEOUT, UNREACHABLE, NOT_LANLINK, SKIPPED }

/** المدخلات التي يجمعها التشخيص (نقية، بدون Android) ليسهل اختبار الاستنتاج. */
data class DiagInput(
    val wifi: Boolean,
    val cellularOnly: Boolean,
    val phoneIp: String?,
    val prefix: Int?,
    val hostIp: String,
    val port: Int,
    val gatewayReachable: Boolean?,       // null = لم يُفحص/غير معروف
    val udpReplyFrom: List<String>,       // عناوين أجهزة LanLink التي ردّت على البث
    val udpReplySameServer: String?,      // عنوان ردّ منه نفس الكمبيوتر (حسب المعرّف) إن وُجد
    val tcp: TcpResult,
    val authOk: Boolean?,                 // null = لم يُفحص (غير مقترن بعد)
)

data class DiagStep(val label: String, val ok: Boolean?, val detail: String)

data class Diagnosis(val steps: List<DiagStep>, val verdict: String, val fixes: List<String>, val healthy: Boolean)

object Diagnostics {
    fun conclude(i: DiagInput): Diagnosis {
        val same = NetUtils.sameSubnet(i.phoneIp, i.prefix, i.hostIp)
        val sawPc = i.udpReplySameServer != null || i.hostIp in i.udpReplyFrom
        val steps = listOf(
            DiagStep("الهاتف على Wi-Fi", i.wifi && !i.cellularOnly,
                if (i.wifi) "عنوان الهاتف ${i.phoneIp ?: "؟"}" else "الهاتف يستخدم بيانات الجوال أو بلا شبكة"),
            DiagStep("نفس الشبكة الفرعية", same,
                when (same) { true -> "${i.hostIp} ضمن شبكة الهاتف"; false -> "${i.hostIp} خارج شبكة الهاتف (${i.phoneIp})"; null -> "غير معروف" }),
            DiagStep("الراوتر يستجيب", i.gatewayReachable,
                when (i.gatewayReachable) { true -> "شبكة Wi-Fi تعمل"; false -> "الراوتر لا يستجيب"; null -> "لم يُفحص" }),
            DiagStep("الكمبيوتر يرد على الاكتشاف (UDP 8766)", sawPc || i.udpReplyFrom.isNotEmpty(),
                when {
                    i.udpReplySameServer != null && i.udpReplySameServer != i.hostIp -> "ردّ من عنوان جديد: ${i.udpReplySameServer}"
                    sawPc -> "ردّ من ${i.hostIp}"
                    i.udpReplyFrom.isNotEmpty() -> "ردّت أجهزة أخرى: ${i.udpReplyFrom.joinToString()}"
                    else -> "لا رد"
                }),
            DiagStep("الاتصال بالمنفذ TCP ${i.port}", if (i.tcp == TcpResult.SKIPPED) null else i.tcp == TcpResult.OK,
                when (i.tcp) {
                    TcpResult.OK -> "متاح"
                    TcpResult.REFUSED -> "مرفوض (لا يوجد برنامج يستمع)"
                    TcpResult.TIMEOUT -> "لا رد خلال المهلة"
                    TcpResult.UNREACHABLE -> "لا يوجد مسار للعنوان"
                    TcpResult.NOT_LANLINK -> "يرد جهاز ليس LanLink"
                    TcpResult.SKIPPED -> "لم يُفحص"
                }),
            DiagStep("الاقتران صالح", i.authOk,
                when (i.authOk) { true -> "رمز الجهاز مقبول"; false -> "الكمبيوتر رفض رمز الجهاز"; null -> "لم يُفحص" }),
        )

        val usb = "بديل مضمون: وصّل كابل USB واختر \"USB\" (بدون شبكة ولا جدار حماية)."
        val bt = "أو استخدم البلوتوث عند عدم وجود شبكة مشتركة."
        val firewall = "في برنامج الكمبيوتر اضغط \"إصلاح جدار الحماية تلقائياً\"."
        val (verdict, fixes) = when {
            !i.wifi || i.cellularOnly -> "الهاتف غير متصل بشبكة Wi-Fi." to
                listOf("شغّل Wi-Fi واتصل بنفس شبكة الكمبيوتر.", usb)
            i.udpReplySameServer != null && i.udpReplySameServer != i.hostIp ->
                "عنوان الكمبيوتر تغيّر إلى ${i.udpReplySameServer} (الراوتر أعطاه عنواناً جديداً)." to
                    listOf("سيتحوّل التطبيق إلى العنوان الجديد تلقائياً.")
            i.tcp == TcpResult.OK && i.authOk == false -> "الاتصال سليم لكن الاقتران أُلغي من الكمبيوتر." to
                listOf("أعد الاقتران بمسح رمز QR.")
            i.tcp == TcpResult.OK -> "الاتصال سليم ✓" to emptyList()
            i.tcp == TcpResult.NOT_LANLINK -> "العنوان ${i.hostIp}:${i.port} لجهاز آخر وليس برنامج LanLink." to
                listOf("تحقق من العنوان والمنفذ في لوحة الكمبيوتر، أو امسح رمز QR.")
            i.tcp == TcpResult.REFUSED -> "الكمبيوتر موجود على الشبكة، لكن برنامج LanLink مغلق أو يستخدم منفذاً آخر." to
                listOf("شغّل LanLink على الكمبيوتر.", "تأكد أن المنفذ في التطبيق هو نفسه في لوحة الكمبيوتر (${i.port}).")
            sawPc -> "الكمبيوتر يعمل ويرد على الاكتشاف، لكن جدار الحماية يحجب المنفذ TCP ${i.port}." to
                listOf(firewall, usb)
            same == false -> "الهاتف والكمبيوتر على شبكتين مختلفتين." to
                listOf("اتصل بنفس شبكة Wi-Fi (وليس شبكة الضيوف أو 5GHz منفصلة معزولة).",
                    "في لوحة الكمبيوتر اختر العنوان الصحيح للمحول، أو امسح رمز QR من جديد.", usb)
            i.gatewayReachable == false -> "شبكة Wi-Fi نفسها لا تعمل جيداً (الراوتر لا يستجيب)." to
                listOf("أعد الاتصال بشبكة Wi-Fi أو أعد تشغيل الراوتر.", usb, bt)
            else -> "الكمبيوتر لا يرد إطلاقاً على هذه الشبكة." to
                listOf("تأكد أن الكمبيوتر يعمل وأن LanLink مفتوح.", firewall,
                    "إن استمرت المشكلة فالراوتر يعزل الأجهزة (AP Isolation / Client Isolation): عطّله من إعدادات الراوتر، " +
                        "أو شغّل نقطة اتصال (Hotspot) من الكمبيوتر واتصل بها.", usb, bt)
        }
        return Diagnosis(steps, verdict, fixes, healthy = i.tcp == TcpResult.OK && i.authOk != false)
    }
}
