package com.hotspotguard.ui

import android.app.Application
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.hotspotguard.HotspotGuardApp
import com.hotspotguard.core.EngineStatus
import com.hotspotguard.core.FirewallManager
import com.hotspotguard.data.Access
import com.hotspotguard.data.Device
import com.hotspotguard.data.DomainHit
import com.hotspotguard.data.GuardSettings
import com.hotspotguard.data.LinkState
import com.hotspotguard.root.RootShell
import com.hotspotguard.service.GuardService
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import java.util.Calendar

enum class DurationUnit(val label: String, val calField: Int) {
    MINUTES("دقائق", Calendar.MINUTE),
    HOURS("ساعات", Calendar.HOUR_OF_DAY),
    DAYS("أيام", Calendar.DAY_OF_YEAR),
    WEEKS("أسابيع", Calendar.WEEK_OF_YEAR),
    MONTHS("أشهر", Calendar.MONTH),
}

fun expiryFromNow(amount: Int, unit: DurationUnit): Long =
    Calendar.getInstance().apply { add(unit.calField, amount) }.timeInMillis

class MainViewModel(app: Application) : AndroidViewModel(app) {
    private val ga = app as HotspotGuardApp
    private val engine = ga.engine
    private val db = ga.db

    val devices: StateFlow<List<Device>> =
        db.devices().observeAll().stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyList())
    val settings: StateFlow<GuardSettings> =
        engine.settings.flow.stateIn(viewModelScope, SharingStarted.Eagerly, GuardSettings())
    val status: StateFlow<EngineStatus> = engine.status
    val domainCounts: StateFlow<Map<String, Int>> = db.domains().observeCounts()
        .map { l -> l.associate { it.mac to it.count } }
        .stateIn(viewModelScope, SharingStarted.WhileSubscribed(5_000), emptyMap())

    /** 1 Hz clock for live countdowns. */
    val now: Flow<Long> = flow { while (true) { emit(System.currentTimeMillis()); delay(1_000) } }

    private val _messages = MutableSharedFlow<String>(extraBufferCapacity = 4)
    val messages: SharedFlow<String> = _messages

    init {
        // Opening the app with protection on (re)starts the guard service if it was killed.
        viewModelScope.launch { if (engine.settings.get().protectionEnabled) GuardService.start(getApplication()) }
    }

    fun device(mac: String): Flow<Device?> = db.devices().observe(mac)
    fun domainLog(mac: String, query: String): Flow<List<DomainHit>> =
        db.domains().observeFor(mac, query.trim().lowercase(), 2_000)

    private fun say(msg: String) { _messages.tryEmit(msg) }

    /** Wakes the service (starting it if needed) so a change is enforced within milliseconds. */
    private fun nudge(force: Boolean = false) {
        if (settings.value.protectionEnabled) GuardService.start(getApplication(), force)
        engine.kick(force)
    }

    fun setProtection(on: Boolean) = viewModelScope.launch {
        if (on) {
            if (!RootShell.checkRoot()) {
                say("لم يتم منح صلاحية الروت. افتح Magisk واسمح لتطبيق حارس الشبكة.")
                return@launch
            }
            engine.settings.put(GuardSettings.K_PROTECTION, true)
            GuardService.start(getApplication(), force = true)
            say("تم تفعيل الحماية")
        } else {
            engine.settings.put(GuardSettings.K_PROTECTION, false)
            engine.shutdown()
            GuardService.stop(getApplication())
            say("تم إيقاف الحماية وإزالة سلسلة HOTSPOT_GUARD فقط")
        }
    }

    /** @param approveConnected approve every currently-connected unapproved device first. */
    fun setWhitelist(on: Boolean, approveConnected: Boolean = false) = viewModelScope.launch {
        if (on && approveConnected) {
            devices.value.filter { it.access == Access.PENDING && it.linkState != LinkState.OFFLINE }
                .forEach { db.devices().setAccess(it.mac, Access.ALLOWED, null) }
        }
        engine.settings.put(GuardSettings.K_WHITELIST, on)
        nudge(force = true)
    }

    fun block(mac: String) = viewModelScope.launch {
        engine.setAccess(mac, Access.BLOCKED)
        nudge()
    }

    /** Allow with optional expiry (null = permanent). */
    fun allow(mac: String, expiresAt: Long? = null) = viewModelScope.launch {
        engine.setAccess(mac, Access.ALLOWED, expiresAt)
        nudge()
    }

    fun setTimer(mac: String, amount: Int?, unit: DurationUnit?) =
        allow(mac, if (amount == null || unit == null) null else expiryFromNow(amount, unit))

    fun rename(mac: String, name: String) = viewModelScope.launch {
        db.devices().setNickname(mac, name.trim().take(40))
        say("تم حفظ الاسم")
    }

    fun forget(mac: String) = viewModelScope.launch {
        db.devices().delete(mac)
        db.domains().clearFor(mac)
        nudge()
    }

    fun clearLog(mac: String) = viewModelScope.launch { db.domains().clearFor(mac) }
    fun clearAllLogs() = viewModelScope.launch { db.domains().clearAll(); say("تم مسح كل السجلات") }

    fun setSetting(key: String, value: Any) = viewModelScope.launch {
        var v = value
        if (key == GuardSettings.K_IFACE) {
            val raw = value.toString().split(',', ' ', ';').map { it.trim() }.filter { it.isNotEmpty() }
            val list = GuardSettings.parseIfaces(value.toString())
            if (list.isEmpty() || list.size != raw.distinct().size) { say("اسم واجهة غير صالح"); return@launch }
            v = list.joinToString(",")
        }
        engine.settings.put(key, v)
        nudge(force = true)
    }

    fun reapply() { nudge(force = true); say("جارٍ إعادة تطبيق القواعد…") }

    private val _scanning = kotlinx.coroutines.flow.MutableStateFlow(false)
    val scanning: StateFlow<Boolean> = _scanning

    /** Manual re-scan of connected devices + full rule re-assertion, with a short summary. */
    fun rescan() = viewModelScope.launch {
        if (!settings.value.protectionEnabled) { say("فعّل الحماية أولاً لبدء فحص الأجهزة"); return@launch }
        if (_scanning.value) return@launch
        _scanning.value = true
        try {
            GuardService.start(getApplication())
            engine.cycle(force = true)
            val d = db.devices().all()
            val online = d.count { it.linkState != LinkState.OFFLINE }
            val pending = d.count { it.access == Access.PENDING && it.linkState != LinkState.OFFLINE }
            say(
                "تم الفحص: $online متصل" +
                    if (settings.value.whitelistMode) " • $pending بانتظار الموافقة" else ""
            )
        } finally {
            _scanning.value = false
        }
    }

    suspend fun diagnostics(): String {
        if (RootShell.available != true && !RootShell.checkRoot()) return "لا توجد صلاحية روت"
        val st = engine.status.value
        val ifaces = if (settings.value.autoIface) st.activeIfaces else settings.value.manualIfaces
        return FirewallManager.diagnostics(ifaces)
    }
}
