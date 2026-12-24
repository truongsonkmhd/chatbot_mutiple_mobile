package com.truongsonkmhd.chatbot_mutiple_mobile.files

import java.io.ByteArrayInputStream
import java.io.InputStream
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test

class LimitedReadTest {
    @Test
    fun `tep nho doc du`() {
        val bytes = ByteArray(200_000) { it.toByte() }
        assertArrayEquals(bytes, readUpTo(ByteArrayInputStream(bytes), 300_000))
        assertEquals(0, readUpTo(ByteArrayInputStream(ByteArray(0)), 10).size)
    }

    @Test
    fun `nguon vo tan dung dung han`() {
        val endless = object : InputStream() {
            override fun read() = 1
        }
        assertEquals(100_001, readUpTo(endless, 100_001).size)
    }
}
