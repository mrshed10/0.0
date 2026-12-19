package com.floatremote.tv

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject

/** ربط زر بإجراء. keyId = "k<keyCode>" أو "s<scanCode>" للأزرار الخاصة التي لا تملك keyCode. */
data class Mapping(
    val keyId: String,
    val label: String,
    val mode: Int,
    val action: String,
    val arg: String = "",
    val argLabel: String = "",
)

/** كل الإعدادات محفوظة محلياً في SharedPreferences واحدة (بدون مكتبات). */
object Prefs {
    const val SINGLE = 0
    const val DOUBLE = 1
    const val LONG = 2
    val MODE_NAMES = arrayOf("ضغطة واحدة", "ضغطتان", "ضغطة مطولة")

    private lateinit var sp: SharedPreferences
    private var cache: List<Mapping>? = null

    fun init(c: Context) {
        if (!::sp.isInitialized) sp = c.applicationContext.getSharedPreferences("cfg", Context.MODE_PRIVATE)
    }

    private fun b(k: String, d: Boolean) = sp.getBoolean(k, d)
    private fun i(k: String, d: Int) = sp.getInt(k, d)
    private fun s(k: String) = sp.getString(k, "") ?: ""
    private fun put(k: String, v: Any) = sp.edit().apply {
        when (v) {
            is Boolean -> putBoolean(k, v)
            is Int -> putInt(k, v)
            else -> putString(k, v.toString())
        }
    }.apply()

    var paused: Boolean get() = b("paused", false); set(v) = put("paused", v)
    var showIcon: Boolean get() = b("showIcon", true); set(v) = put("showIcon", v)
    var fadeSec: Int get() = i("fadeSec", 4); set(v) = put("fadeSec", v)
    var fadeAlpha: Int get() = i("fadeAlpha", 25); set(v) = put("fadeAlpha", v)
    var iconDp: Int get() = i("iconDp", 44); set(v) = put("iconDp", v)
    var dockOnFade: Boolean get() = b("dock", true); set(v) = put("dock", v)
    var allowBaseKeys: Boolean get() = b("allowBase", false); set(v) = put("allowBase", v)
    var liveTvPkg: String get() = s("liveTv"); set(v) = put("liveTv", v)
    var hdmi1: String get() = s("hdmi1"); set(v) = put("hdmi1", v)
    var hdmi2: String get() = s("hdmi2"); set(v) = put("hdmi2", v)
    var iconX: Int get() = i("iconX", -1); set(v) = put("iconX", v)
    var iconY: Int get() = i("iconY", -1); set(v) = put("iconY", v)

    var favorites: List<String>
        get() = s("fav").split(',').filter { it.isNotEmpty() }
        set(v) = put("fav", v.joinToString(","))

    fun toggleFavorite(pkg: String): Boolean {
        val f = favorites.toMutableList()
        val added = if (f.remove(pkg)) false else { f.add(pkg); true }
        favorites = f
        return added
    }

    // ---------- الأزرار ----------
    private val DEFAULTS = listOf(
        Mapping("k183", "الأحمر", SINGLE, "WIFI"),
        Mapping("k186", "الأزرق", SINGLE, "MENU"),
    )

    fun mappings(): List<Mapping> {
        cache?.let { return it }
        val raw = sp.getString("maps", null)
        val list = if (raw == null) DEFAULTS else runCatching {
            val a = JSONArray(raw)
            (0 until a.length()).map { n ->
                val o = a.getJSONObject(n)
                Mapping(o.getString("k"), o.optString("l"), o.getInt("m"), o.getString("a"), o.optString("g"), o.optString("gl"))
            }
        }.getOrDefault(DEFAULTS)
        cache = list
        return list
    }

    private fun save(list: List<Mapping>) {
        val a = JSONArray()
        list.forEach {
            a.put(JSONObject().put("k", it.keyId).put("l", it.label).put("m", it.mode)
                .put("a", it.action).put("g", it.arg).put("gl", it.argLabel))
        }
        sp.edit().putString("maps", a.toString()).apply()
        cache = list
    }

    fun putMapping(m: Mapping) = save(mappings().filterNot { it.keyId == m.keyId && it.mode == m.mode } + m)
    fun removeMapping(m: Mapping) = save(mappings().filterNot { it.keyId == m.keyId && it.mode == m.mode })
    fun find(keyId: String, mode: Int) = mappings().firstOrNull { it.keyId == keyId && it.mode == mode }
    fun hasAny(keyId: String) = mappings().any { it.keyId == keyId }

    fun resetDefaults() {
        sp.edit().clear().apply()
        cache = null
    }
}
