package com.truongsonkmhd.chatbot_mutiple_mobile.push

import java.util.Locale

internal object SessionId {
    private val UUID = Regex("[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}")

    fun parse(raw: String?): String? = raw?.lowercase(Locale.ROOT)?.takeIf(UUID::matches)
}

/** Mã đăng ký gửi server. */
internal object PushToken {
    private const val MAX_LENGTH = 2000

    private val ENDPOINT = Regex("https://fcm\\.googleapis\\.com/[A-Za-z0-9_:/.%~-]+")
    private val KEY = Regex("[A-Za-z0-9_-]+")
    private val SERVER_KEY = Regex("[A-Za-z0-9_-]{87}")

    /** null khi server sẽ không nhận mã này. */
    fun build(endpoint: String, p256dh: String?, auth: String?): String? {
        if (p256dh == null || auth == null) return null
        if (!ENDPOINT.matches(endpoint) || !KEY.matches(p256dh) || !KEY.matches(auth)) return null
        // Ký tự đã được lọc ở trên nên ghép thẳng, không cần thoát chuỗi.
        val token =
            """webpush:{"endpoint":"$endpoint","keys":{"p256dh":"$p256dh","auth":"$auth"}}"""
        return token.takeIf { it.length <= MAX_LENGTH }
    }

    /** Khoá VAPID công khai dạng base64url không đệm; null khi sai dạng. */
    fun serverKey(raw: String?): String? =
        raw?.trim()?.trimEnd('=')?.takeIf(SERVER_KEY::matches)
}

internal enum class PermissionState(val wire: String) {
    GRANTED("granted"),
    ASKABLE("askable"),
    BLOCKED("blocked"),
}

/**
 * Android không cho biết hộp thoại xin quyền còn hiện được không. Dấu hiệu là
 * [Memory.settled]: từng được cấp, hoặc từng bị từ chối (máy báo "nên giải
 * thích"), mà nay không còn cả hai, tức là đã tắt trong cài đặt máy hoặc từ chối
 * hẳn. Gạt hộp thoại đi thì không để lại dấu, nên đếm số lần.
 */
internal object PermissionRules {
    data class Memory(val settled: Boolean = false, val fruitless: Int = 0)

    private const val MAX_FRUITLESS = 2

    fun state(granted: Boolean, rationale: Boolean, memory: Memory): PermissionState = when {
        granted -> PermissionState.GRANTED
        rationale -> PermissionState.ASKABLE
        memory.settled || memory.fruitless >= MAX_FRUITLESS -> PermissionState.BLOCKED
        else -> PermissionState.ASKABLE
    }

    /** Ghi nhận trạng thái máy báo; [answered] khi vừa đóng hộp thoại. */
    fun observe(
        granted: Boolean,
        rationale: Boolean,
        answered: Boolean,
        memory: Memory,
    ): Memory = when {
        granted -> Memory(settled = true)
        rationale -> Memory(settled = true)
        answered && !memory.settled -> memory.copy(fruitless = memory.fruitless + 1)
        else -> memory
    }
}
