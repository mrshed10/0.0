package com.routerremote.web

import com.routerremote.core.PasswordHasher
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.concurrent.ConcurrentHashMap

/**
 * Password login → random 256-bit session token (cookie + bearer). Only SHA-256 of tokens is kept
 * (and persisted, so a service restart doesn't log everyone out). Failed logins are rate-limited
 * per client IP.
 */
class Auth(
    private val passwordHash: () -> String,
    private val load: () -> Set<String>,
    private val save: (Set<String>) -> Unit,
    private val clock: () -> Long = System::currentTimeMillis,
) {
    private val sessions = ConcurrentHashMap<String, Long>() // sha256 hex -> expiry
    private val failures = ConcurrentHashMap<String, Pair<Int, Long>>() // ip -> (count, lockedUntil)

    init {
        for (e in load()) {
            val i = e.lastIndexOf(':')
            if (i > 0) e.substring(i + 1).toLongOrNull()?.let { sessions[e.substring(0, i)] = it }
        }
        prune()
    }

    sealed class LoginResult {
        data class Ok(val token: String) : LoginResult()
        data class Locked(val seconds: Long) : LoginResult()
        object Wrong : LoginResult()
    }

    fun login(password: String, ip: String): LoginResult {
        val now = clock()
        failures[ip]?.let { (_, until) -> if (until > now) return LoginResult.Locked((until - now + 999) / 1000) }
        if (!PasswordHasher.verify(password, passwordHash())) {
            val (count, _) = failures[ip] ?: (0 to 0L)
            val c = count + 1
            // 5 free attempts, then exponential lockout (30s, 60s, … capped at 15 min).
            val lock = if (c >= 5) now + minOf(900_000L, 30_000L shl minOf(c - 5, 5)) else 0L
            failures[ip] = c to lock
            return LoginResult.Wrong
        }
        failures.remove(ip)
        val bytes = ByteArray(32).also { SecureRandom().nextBytes(it) }
        val token = bytes.joinToString("") { "%02x".format(it) }
        sessions[sha(token)] = now + SESSION_MS
        persist()
        return LoginResult.Ok(token)
    }

    fun valid(token: String?): Boolean {
        if (token.isNullOrEmpty() || token.length > 128) return false
        val exp = sessions[sha(token)] ?: return false
        if (exp < clock()) { sessions.remove(sha(token)); return false }
        return true
    }

    fun logout(token: String?) {
        if (token != null && sessions.remove(sha(token)) != null) persist()
    }

    fun logoutAll() { sessions.clear(); persist() }

    val activeSessions: Int get() { prune(); return sessions.size }

    private fun prune() {
        val now = clock()
        sessions.entries.removeIf { it.value < now }
    }

    private fun persist() {
        prune()
        save(sessions.map { "${it.key}:${it.value}" }.toSet())
    }

    companion object {
        const val SESSION_MS = 30L * 24 * 3600 * 1000
        fun sha(s: String): String = MessageDigest.getInstance("SHA-256").digest(s.toByteArray()).joinToString("") { "%02x".format(it) }
    }
}
