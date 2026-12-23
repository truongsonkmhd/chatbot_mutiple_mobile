package com.truongsonkmhd.chatbot_mutiple_mobile.push

import com.truongsonkmhd.chatbot_mutiple_mobile.push.PermissionRules.Memory
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PushRulesTest {
    private val session = "0b9f6a52-7c1d-4e7e-9a55-3d1f2c4b5a60"
    private val key = "B" + "a_-9".repeat(21) + "xy"

    @Test
    fun `dich chi nhan UUID`() {
        assertEquals(session, SessionId.parse(session))
        assertEquals(session, SessionId.parse(session.uppercase()))
        for (raw in listOf(null, "", "1", "$session/../x", " $session", "$session\n")) {
            assertNull(raw, SessionId.parse(raw))
        }
    }

    @Test
    fun `ma dang ky dung dang server can`() {
        val url = "https://fcm.googleapis.com/fcm/send/abc:DEF_1-2"
        val token = PushToken.build(url, key, "auth_-1")!!
        val json = JSONObject(token.removePrefix("webpush:"))
        assertEquals(url, json.getString("endpoint"))
        assertEquals(key, json.getJSONObject("keys").getString("p256dh"))
        assertEquals("auth_-1", json.getJSONObject("keys").getString("auth"))
    }

    @Test
    fun `tu choi dia chi va khoa la`() {
        for (url in listOf(
            "http://fcm.googleapis.com/fcm/send/a",
            "https://fcm.googleapis.com.example.org/a",
            "https://example.org/fcm.googleapis.com/a",
            "https://fcm.googleapis.com@example.org/a",
            "https://fcm.googleapis.com/a\"b",
            "https://fcm.googleapis.com/" + "a".repeat(2000),
        )) {
            assertNull(url, PushToken.build(url, key, "auth"))
        }
        val good = "https://fcm.googleapis.com/fcm/send/a"
        assertNull(PushToken.build(good, null, "auth"))
        assertNull(PushToken.build(good, key, null))
        assertNull(PushToken.build(good, "a+b", "auth"))
    }

    @Test
    fun `khoa server`() {
        assertEquals(key, PushToken.serverKey(" $key= "))
        assertNull(PushToken.serverKey(null))
        assertNull(PushToken.serverKey("abc"))
        assertNull(PushToken.serverKey(key.dropLast(1) + "+"))
    }

    private fun state(granted: Boolean, rationale: Boolean, memory: Memory) =
        PermissionRules.state(granted, rationale, memory)

    @Test
    fun `tu choi hai lan thi bi chan`() {
        var memory = Memory()
        assertEquals(PermissionState.ASKABLE, state(false, false, memory))
        memory = PermissionRules.observe(false, true, true, memory)
        assertEquals(PermissionState.ASKABLE, state(false, true, memory))
        memory = PermissionRules.observe(false, false, true, memory)
        assertEquals(PermissionState.BLOCKED, state(false, false, memory))
    }

    @Test
    fun `gat hop thoai mot lan van hoi lai duoc`() {
        var memory = PermissionRules.observe(false, false, true, Memory())
        assertEquals(PermissionState.ASKABLE, state(false, false, memory))
        memory = PermissionRules.observe(false, false, false, memory)
        assertEquals(PermissionState.ASKABLE, state(false, false, memory))
        memory = PermissionRules.observe(false, false, true, memory)
        assertEquals(PermissionState.BLOCKED, state(false, false, memory))
    }

    @Test
    fun `duoc cap roi bi tat trong cai dat may thi la bi chan`() {
        val memory = PermissionRules.observe(true, false, false, Memory(false, 1))
        assertEquals(Memory(settled = true), memory)
        assertEquals(PermissionState.GRANTED, state(true, false, Memory(true, 2)))
        assertEquals(PermissionState.BLOCKED, state(false, false, memory))
        assertEquals(PermissionState.ASKABLE, state(false, true, memory))
    }
}
