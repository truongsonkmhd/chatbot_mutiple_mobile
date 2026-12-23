package com.truongsonkmhd.chatbot_mutiple_mobile.push

import org.json.JSONException
import org.json.JSONObject

/** Nội dung một thông báo sẽ hiện; [sessionId] null khi không gắn hội thoại. */
internal data class PushNote(
    val title: String,
    val body: String,
    val sessionId: String?,
)

/** Đọc nội dung đẩy của server và chọn chữ tiếng Việt. */
internal object PushText {
    const val PUBLIC_TITLE = "Có tin mới"

    private const val NEW_MESSAGE = " sent a new message."
    private const val REOPENED = " reopened a closed conversation."
    private const val TEST_TITLE = "Test Notification"
    private const val OPEN_HINT = "Chạm để xem"

    private const val MAX_NAME = 60
    private const val MAX_TEXT = 200

    /** null khi nội dung không phải JSON của server. */
    fun read(content: ByteArray): PushNote? {
        val json = parse(content.toString(Charsets.UTF_8)) ?: return null
        val body = json.text("body")
        val sessionId = SessionId.parse(json.text("session_id"))
        val (title, text) = when (parse(json.text("metadata"))?.text("event")) {
            "notify_new_message" -> newMessage(body)
            "notify_chat_transfer" ->
                "Khách đang chờ" to "Có cuộc trò chuyện cần người tiếp nhận"
            "notify_chat_assigned" -> "Bạn được giao một cuộc trò chuyện" to OPEN_HINT
            "notify_new_chat" -> "Cuộc trò chuyện mới" to OPEN_HINT
            else -> if (json.text("title") == TEST_TITLE) {
                "Thông báo thử" to "Máy này nhận được thông báo"
            } else {
                clean(json.text("title"), MAX_TEXT).ifEmpty { "Thông báo mới" } to
                    clean(body, MAX_TEXT)
            }
        }
        return PushNote(title, text, sessionId)
    }

    private fun newMessage(body: String): Pair<String, String> {
        val reopened = body.endsWith(REOPENED)
        val name = when {
            reopened -> body.removeSuffix(REOPENED)
            body.endsWith(NEW_MESSAGE) -> body.removeSuffix(NEW_MESSAGE)
            else -> ""
        }
        val sender = clean(name, MAX_NAME).ifEmpty { "Khách" }
        return (if (reopened) "Khách nhắn lại" else "Tin nhắn mới") to "$sender vừa nhắn tin"
    }

    /**
     * Khách tự đặt tên nên có thể chứa ký tự điều khiển, đảo chiều hoặc vô
     * hình. Trả chuỗi rỗng khi không còn gì nhìn thấy được.
     */
    fun clean(raw: String, max: Int): String {
        val kept = StringBuilder()
        var count = 0
        var visible = false
        var gap = false
        var index = 0
        while (index < raw.length) {
            val code = raw.codePointAt(index)
            index += Character.charCount(code)
            if (isSpace(code)) {
                gap = true
                continue
            }
            if (isRemoved(code)) continue
            if (count >= max) {
                return kept.trimEnd(JOINER, ' ').toString() + "…"
            }
            if (gap && count > 0) {
                kept.append(' ')
                count++
            }
            gap = false
            kept.appendCodePoint(code)
            count++
            visible = visible || !isMark(code)
        }
        return if (visible) kept.toString() else ""
    }

    private fun isSpace(code: Int) = Character.isWhitespace(code) || Character.isSpaceChar(code)

    private fun isRemoved(code: Int) = when (Character.getType(code).toByte()) {
        Character.CONTROL, Character.SURROGATE, Character.UNASSIGNED, Character.PRIVATE_USE -> true
        // Giữ ký tự nối để emoji ghép không bị tách.
        Character.FORMAT -> code != JOINER.code
        else -> code in BLANKS
    }

    /** Dấu đi kèm chữ khác, đứng một mình thì không nhìn thấy. */
    private fun isMark(code: Int) = code == JOINER.code ||
        when (Character.getType(code).toByte()) {
            Character.NON_SPACING_MARK, Character.ENCLOSING_MARK -> true
            else -> false
        }

    private fun parse(raw: String): JSONObject? = try {
        JSONObject(raw)
    } catch (_: JSONException) {
        null
    }

    private fun JSONObject.text(key: String): String = opt(key) as? String ?: ""

    private const val JOINER = '\u200D'

    /** Chữ cái theo Unicode nhưng hiện ra khoảng trống. */
    private val BLANKS = setOf(0x115F, 0x1160, 0x2800, 0x3164, 0xFFA0)
}
