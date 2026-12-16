package com.routerremote.core

import com.routerremote.web.Auth
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SecurityTest {
    @Test fun passwordHashRoundTrip() {
        val h = PasswordHasher.hash("123456", 1000)
        assertTrue(PasswordHasher.verify("123456", h))
        assertFalse(PasswordHasher.verify("123457", h))
        assertFalse(PasswordHasher.verify("123456", "garbage"))
    }

    @Test fun rootShellRefusesFirewallCommands() {
        for (c in listOf("iptables -F FORWARD", "ip6tables -L", "nft flush ruleset", "iptables-restore < x", "echo HOTSPOT_GUARD")) {
            assertTrue(c, RootShell.isForbidden(c))
        }
        for (c in listOf("svc data disable", "cmd connectivity airplane-mode enable", "monkey -p com.socialgate 1", "input keyevent 224")) {
            assertFalse(c, RootShell.isForbidden(c))
        }
    }

    @Test fun authSessionsAndLockout() {
        var now = 1_000_000L
        var saved: Set<String> = emptySet()
        val hash = PasswordHasher.hash("secret", 1000)
        val auth = Auth({ hash }, { saved }, { saved = it }, { now })
        val ok = auth.login("secret", "1.2.3.4") as Auth.LoginResult.Ok
        assertTrue(auth.valid(ok.token))
        assertFalse(auth.valid("nope"))
        // Persisted sessions survive a restart.
        val auth2 = Auth({ hash }, { saved }, { saved = it }, { now })
        assertTrue(auth2.valid(ok.token))
        repeat(4) { assertEquals(Auth.LoginResult.Wrong, auth.login("x", "5.5.5.5")) }
        auth.login("x", "5.5.5.5")
        assertTrue(auth.login("secret", "5.5.5.5") is Auth.LoginResult.Locked)
        now += 31_000
        assertTrue(auth.login("secret", "5.5.5.5") is Auth.LoginResult.Ok)
        now += Auth.SESSION_MS + 1
        assertFalse(auth.valid(ok.token))
    }
}
