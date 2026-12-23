package com.truongsonkmhd.chatbot_mutiple_mobile.push

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test

class PushTextTest {
    private val session = "0b9f6a52-7c1d-4e7e-9a55-3d1f2c4b5a60"

    private fun read(
        event: String?,
        body: String = "",
        title: String = "New message",
        sessionId: String = session,
    ): PushNote? {
        val metadata = JSONObject()
        event?.let { metadata.put("event", it) }
        return PushText.read(
            JSONObject()
                .put("title", title)
                .put("body", body)
                .put("type", "x")
                .put("session_id", sessionId)
                .put("metadata", metadata.toString())
                .toString()
                .toByteArray(),
        )
    }

    @Test
    fun `tin moi lay ten khach`() {
        assertEquals(
            PushNote("Tin nhắn mới", "Lan Anh vừa nhắn tin", session),
            read("notify_new_message", "Lan Anh sent a new message."),
        )
        assertEquals(
            PushNote("Khách nhắn lại", "Lan Anh vừa nhắn tin", session),
            read("notify_new_message", "Lan Anh reopened a closed conversation."),
        )
    }

    @Test
    fun `cau la hoac ten trong thi goi la khach`() {
        for (body in listOf("", "Something else", " sent a new message.", "\u202E\u200B sent a new message.", "\u3164 sent a new message.")) {
            assertEquals("Khách vừa nhắn tin", read("notify_new_message", body)?.body)
        }
    }

    @Test
    fun `thong bao thu hien tieng Viet`() {
        assertEquals(
            PushNote("Thông báo thử", "Máy này nhận được thông báo", null),
            read(null, "This is a test", "Test Notification", sessionId = ""),
        )
    }

    @Test
    fun `cac loai khac`() {
        assertEquals(
            PushNote("Khách đang chờ", "Có cuộc trò chuyện cần người tiếp nhận", session),
            read("notify_chat_transfer", "raw"),
        )
        assertEquals("Bạn được giao một cuộc trò chuyện", read("notify_chat_assigned")?.title)
        assertEquals("Cuộc trò chuyện mới", read("notify_new_chat")?.title)
    }

    @Test
    fun `loai la dung chu goc da lam sach`() {
        assertEquals(PushNote("Test", "Hello you", session), read("gi_do", "Hello\n\u202Eyou", "Test"))
        assertEquals("Thông báo mới", read(null, "Hello", "")?.title)
    }

    @Test
    fun `chi nhan session la UUID`() {
        assertNull(read(null, sessionId = "")?.sessionId)
        assertNull(read(null, sessionId = "../$session")?.sessionId)
        assertEquals(session, read(null, sessionId = session.uppercase())?.sessionId)
    }

    @Test
    fun `du lieu hong`() {
        assertNull(PushText.read(ByteArray(0)))
        assertNull(PushText.read("[]".toByteArray()))
        assertNull(PushText.read(byteArrayOf(-1, 3, 7)))
        assertEquals(
            PushNote("Thông báo mới", "", null),
            PushText.read("""{"title":null,"body":5,"metadata":"{"}""".toByteArray()),
        )
    }

    @Test
    fun `lam sach ten`() {
        assertEquals("An Bình", PushText.clean("  An\r\n\t\u2028Bình\u0000 ", 60))
        assertEquals("abc", PushText.clean("\u2066a\u202Eb\u200Fc\u2069", 60))
        assertEquals("👨‍👩‍👧", PushText.clean("👨‍👩‍👧", 60))
        assertEquals("", PushText.clean("\u200D\u0301", 60))
    }

    @Test
    fun `cat ten dai khong be doi emoji`() {
        assertEquals("a".repeat(60), PushText.clean("a".repeat(60), 60))
        assertEquals("a".repeat(60) + "…", PushText.clean("a".repeat(61), 60))
        val cut = PushText.clean("😀".repeat(100), 60)
        assertEquals("😀".repeat(60) + "…", cut)
        assertFalse(PushText.clean("👨‍👩‍👧", 2).contains('\u200D'))
    }
}
