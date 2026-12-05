package com.lanlink.mobile.net

import java.io.EOFException
import java.io.IOException
import java.net.ConnectException
import java.net.NoRouteToHostException
import java.net.PortUnreachableException
import java.net.SocketException
import java.net.SocketTimeoutException
import java.net.UnknownHostException

/**
 * كل أخطاء الشبكة مُترجمة إلى رسالة عربية مفهومة + تلميح للحل.
 * retryable = هل يعيد التطبيق المحاولة تلقائياً أم يحتاج تدخل المستخدم.
 */
sealed class LinkError(val title: String, val hint: String, val retryable: Boolean) {
    data object NoNetwork : LinkError(
        "الهاتف غير متصل بأي شبكة",
        "شغّل Wi-Fi واتصل بنفس الشبكة الموجود عليها الكمبيوتر.", true,
    )
    data object Refused : LinkError(
        "الكمبيوتر رفض الاتصال",
        "برنامج LanLink غير مشغّل على الكمبيوتر، أو رقم المنفذ خاطئ.", true,
    )
    data object Timeout : LinkError(
        "لا يوجد رد من الكمبيوتر",
        "تأكد أن الجهازين على نفس شبكة Wi-Fi، وأن جدار الحماية (Firewall) يسمح للبرنامج.", true,
    )
    data object Unreachable : LinkError(
        "لا يمكن الوصول إلى هذا العنوان",
        "غالباً الهاتف والكمبيوتر على شبكتين مختلفتين (أو شبكة ضيوف تعزل الأجهزة).", true,
    )
    data object Interrupted : LinkError(
        "انقطع الاتصال أثناء النقل",
        "سيُعاد الإرسال تلقائياً عند عودة الاتصال.", true,
    )
    data object BadAddress : LinkError(
        "عنوان IP غير صالح",
        "اكتب العنوان كما يظهر في برنامج الكمبيوتر، مثل 192.168.1.20", false,
    )
    data object NotLanLink : LinkError(
        "الجهاز في هذا العنوان ليس برنامج LanLink",
        "تحقق من عنوان IP ورقم المنفذ المعروضين في برنامج الكمبيوتر.", false,
    )
    data object Unauthorized : LinkError(
        "أُلغي اقتران هذا الهاتف",
        "أعد الاقتران باستخدام الرمز المعروض في برنامج الكمبيوتر.", false,
    )
    data object BadPairCode : LinkError(
        "رمز الاقتران غير صحيح",
        "انسخ الرمز المكوّن من 6 أرقام من لوحة برنامج الكمبيوتر.", false,
    )
    class Server(val code: String, message: String, retryable: Boolean = false) :
        LinkError(message, "رمز الخطأ: $code", retryable)
    class Unknown(detail: String) : LinkError("خطأ غير متوقع في الشبكة", detail, true)

    val fullText: String get() = "$title — $hint"

    companion object {
        /** تحويل أي استثناء شبكي إلى LinkError. دالة نقية قابلة للاختبار على JVM. */
        fun from(t: Throwable): LinkError {
            if (t is LinkException) return t.error
            val msg = (t.message ?: "") + " " + (t.cause?.message ?: "")
            return when {
                t is UnknownHostException || t is IllegalArgumentException -> BadAddress
                t is SocketTimeoutException || "ETIMEDOUT" in msg -> Timeout
                t is NoRouteToHostException || t is PortUnreachableException ||
                    "EHOSTUNREACH" in msg || "ENETUNREACH" in msg -> Unreachable
                "ECONNREFUSED" in msg || (t is ConnectException && "refused" in msg.lowercase()) -> Refused
                t is ConnectException -> Unreachable
                t is EOFException || "ECONNRESET" in msg || "EPIPE" in msg ||
                    "reset" in msg.lowercase() || "broken pipe" in msg.lowercase() ||
                    "unexpected end of stream" in msg.lowercase() -> Interrupted
                t is SocketException || t is IOException -> Interrupted
                else -> Unknown(t.javaClass.simpleName + (t.message?.let { ": $it" } ?: ""))
            }
        }

        /** تحويل رد HTTP غير ناجح من الخادم إلى LinkError. */
        fun fromHttp(status: Int, code: String?, message: String?): LinkError = when {
            status == 401 -> Unauthorized
            code == "BAD_PAIR_CODE" -> BadPairCode
            code != null -> Server(code, message ?: "خطأ من الكمبيوتر ($status)", retryable = status >= 500)
            else -> NotLanLink
        }
    }
}

class LinkException(val error: LinkError) : IOException(error.title)
