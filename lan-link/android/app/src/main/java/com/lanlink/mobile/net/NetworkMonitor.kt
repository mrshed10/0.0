package com.lanlink.mobile.net

import android.content.Context
import android.net.ConnectivityManager
import android.net.LinkProperties
import android.net.Network
import android.net.NetworkCapabilities
import java.net.Inet4Address
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/** حالة شبكة الهاتف الحالية. */
data class NetworkInfo(
    val available: Boolean = false,
    val isLocal: Boolean = false,      // Wi-Fi أو Ethernet (شبكة محلية)
    val isCellularOnly: Boolean = false,
    val phoneIp: String? = null,
    val prefix: Int? = null,
    val gateway: String? = null,       // عنوان الراوتر
) {
    /** تحذير عن الشبكة بالنسبة لعنوان كمبيوتر معيّن، أو null إن كان كل شيء سليماً. */
    fun warningFor(hostIp: String?): String? = when {
        hostIp == "127.0.0.1" -> null
        !available -> "الهاتف غير متصل بأي شبكة. شغّل Wi-Fi."
        isCellularOnly -> "الهاتف يستخدم بيانات الجوال وليس Wi-Fi؛ لن يصل إلى الكمبيوتر على الشبكة المحلية."
        !isLocal -> "الهاتف ليس على شبكة Wi-Fi محلية."
        hostIp != null && NetUtils.sameSubnet(phoneIp, prefix, hostIp) == false ->
            "يبدو أن الكمبيوتر ($hostIp) على شبكة مختلفة عن الهاتف ($phoneIp). اتصل بنفس شبكة Wi-Fi."
        else -> null
    }
}

/** يراقب تغيّر الشبكة (انقطاع/عودة/تبديل Wi-Fi) ليعيد التطبيق المحاولة فوراً. */
class NetworkMonitor(context: Context, private val onChange: (NetworkInfo) -> Unit) {
    private val cm = context.getSystemService(ConnectivityManager::class.java)
    private val _state = MutableStateFlow(read())
    val state: StateFlow<NetworkInfo> = _state.asStateFlow()

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) = update()
        override fun onLost(network: Network) = update()
        override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) = update()
        override fun onLinkPropertiesChanged(network: Network, lp: LinkProperties) = update()
    }

    fun start() {
        runCatching { cm.registerDefaultNetworkCallback(callback) }
        update()
    }

    fun stop() {
        runCatching { cm.unregisterNetworkCallback(callback) }
    }

    private fun update() {
        val info = read()
        if (info != _state.value) {
            _state.value = info
            onChange(info)
        }
    }

    private fun read(): NetworkInfo {
        val net = cm.activeNetwork ?: return NetworkInfo()
        val caps = cm.getNetworkCapabilities(net) ?: return NetworkInfo()
        val local = caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
            caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
        val cellular = caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) && !local
        val lp = cm.getLinkProperties(net)
        val addr = lp?.linkAddresses?.firstOrNull { it.address is Inet4Address }
        val gw = lp?.routes?.firstOrNull { it.isDefaultRoute && it.gateway is Inet4Address }?.gateway?.hostAddress
        return NetworkInfo(
            available = true, isLocal = local, isCellularOnly = cellular,
            phoneIp = addr?.address?.hostAddress, prefix = addr?.prefixLength, gateway = gw,
        )
    }
}
