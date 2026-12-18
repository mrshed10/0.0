package com.tgstickers.wa

import com.tgstickers.wa.telegram.StickerLink
import com.tgstickers.wa.telegram.TelegramApi
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class StickerLinkTest {
    @Test fun parsesCommonForms() {
        assertEquals("Cats_by_bot", StickerLink.parseSetName("https://t.me/addstickers/Cats_by_bot"))
        assertEquals("Cats", StickerLink.parseSetName("t.me/addstickers/Cats"))
        assertEquals("Cats", StickerLink.parseSetName("  https://telegram.me/addstickers/Cats?x=1 "))
        assertEquals("Emo", StickerLink.parseSetName("https://t.me/addemoji/Emo"))
        assertEquals("Cats", StickerLink.parseSetName("tg://addstickers?set=Cats"))
        assertEquals("Cats", StickerLink.parseSetName("شوف الحزمة https://t.me/addstickers/Cats"))
        assertEquals("Cats", StickerLink.parseSetName("Cats"))
    }

    @Test fun rejectsInvalid() {
        assertNull(StickerLink.parseSetName("https://example.com/x"))
        assertNull(StickerLink.parseSetName(""))
    }

    @Test fun tokenFormat() {
        assertTrue(TelegramApi.looksLikeToken("123456789:AAHdqTcvCH1vGWJxfSeofSAs0K5PALDsaw"))
        assertFalse(TelegramApi.looksLikeToken("not a token"))
    }
}
