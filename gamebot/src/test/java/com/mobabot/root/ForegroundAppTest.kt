package com.mobabot.root

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ForegroundAppTest {
    @Test fun parsesFocusedPackage() {
        val out = """
  mCurrentFocus=Window{a1b2c3 u0 com.mobile.legends/com.moba.unityplugin.MobaGameUnityActivity}
  mFocusedApp=ActivityRecord{d4e5 u0 com.mobile.legends/com.moba.unityplugin.MobaGameUnityActivity t12}
""".trimIndent()
        assertEquals("com.mobile.legends", ForegroundApp.parse(out))
    }

    @Test fun fallsBackToFocusedApp() {
        val out = "  mCurrentFocus=Window{a1 u0 NotificationShade}\n  mFocusedApp=ActivityRecord{x u0 com.android.launcher3/.Launcher t1}"
        assertEquals("com.android.launcher3", ForegroundApp.parse(out))
    }

    @Test fun nothingParsable() = assertNull(ForegroundApp.parse("mCurrentFocus=null"))
}
