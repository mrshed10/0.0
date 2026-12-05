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
 * كل أخطاء الاتصال مُترجمة إلى رسالة عربية مفهومة + تلميح للحل.
 * retryable = هل يعيد التطبيق المحاولة تلقائياً أم يحتاج تدخل المستخدم.
 */
sealed class LinkError(val title: String, val hint: String, val retryable: Boolean) {
    data object NoNetwork : LinkError(
        "الهاتف غير متصل بأي شبكة",
        "شغّل Wi-Fi واتصل بنفس شبكة الكمبيوتر، أو استخدم USB / البلوتوث.", true,
    )

    /** ECONNREFUSED: الكمبيوتر موجود ورد فوراً، لكن لا شيء يستمع على المنفذ. */
    data object Refused : LinkError(
        "الكمبيوتر يعمل لكن برنامج LanLink مغلق",
        "الكمبيوتر ردّ برفض الاتصال على هذا المنفذ: شغّل LanLink على الكمبيوتر وتأكد من رقم المنفذ.", true,
    )

    /** لا رد إطلاقاً: جدار حماية يُسقط الحزم، أو عزل الأجهزة، أو الكمبيوتر مطفأ/على شبكة أخرى. */
    data object Timeout : LinkError(
        "لا يوجد رد من الكمبيوتر",
        "غالباً جدار الحماية يحجب المنفذ، أو الراوتر يعزل الأجهزة (AP Isolation)، أو الكمبيوتر مطفأ. اضغط \"تشخيص\".", true,
    )
    data object Unreachable : LinkError(
        "لا يمكن الوصول إلى هذا العنوان",
        "الهاتف والكمبيوتر على شبكتين مختلفتين، أو شبكة ضيوف تعزل الأجهزة.", true,
    )
    data object Interrupted : LinkError(
        "انقطع الاتصال أثناء النقل",
        "سيُعاد الإرسال تلقائياً عند عودة الاتصال.", true,
    )
    data object UsbNotReady : LinkError(
        "الاتصال عبر USB غير جاهز",
        "وصّل الكابل، فعّل \"تصحيح USB\" في الهاتف، وفعّل وضع USB في برنامج الكمبيوتر.", true,
    )
    data object BluetoothOff : LinkError(
        "البلوتوث مطفأ", "شغّل البلوتوث في الهاتف.", true,
    )
    data object BluetoothPermission : LinkError(
        "لا توجد صلاحية البلوتوث", "اسمح للتطبيق بالوصول إلى \"الأجهزة القريبة\" من الإعدادات.", false,
    )
    data object BluetoothFailed : LinkError(
        "تعذّر الاتصال عبر البلوتوث",
        "تأكد أن الجهازين مقترنان، وأن جسر البلوتوث يعمل في برنامج الكمبيوتر (منفذ COM وارد).", true,
    )
    data object OtherServer : LinkError(
        "جهاز آخر يستخدم هذا العنوان",
        "تغيّر عنوان الكمبيوتر على الشبكة. جارٍ البحث عنه تلقائياً…", true,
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
        "أعد الاقتران بمسح رمز QR أو بالرمز المعروض في برنامج الكمبيوتر.", false,
    )
    data object BadPairCode : LinkError(
        "رمز الاقتران غير صحيح",
        "انسخ الرمز المكوّن من 6 أرقام من لوحة برنامج الكمبيوتر، أو امسح رمز QR.", false,
    )
    class Server(val code: String, message: String, retryable: Boolean = false) :
        LinkError(message, "رمز الخطأ: $code", retryable)
    class Unknown(detail: String) : LinkError("خطأ غير متوقع في الاتصال", detail, true)

    val fullText: String get() = "$title — $hint"

    /** نفس الخطأ مفسّراً حسب طريق الاتصال (مثلاً الرفض على 127.0.0.1 يعني أن adb reverse غير مفعّل). */
    fun forRoute(route: Route?): LinkError = when {
        route is Route.Usb && (this == Refused || this == Timeout || this == Unreachable) -> UsbNotReady
        else -> this
    }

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
