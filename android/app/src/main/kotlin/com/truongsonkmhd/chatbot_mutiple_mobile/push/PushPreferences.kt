package com.truongsonkmhd.chatbot_mutiple_mobile.push

import android.content.Context

internal class PushPreferences(context: Context) : PushStore {
    private val prefs = context.getSharedPreferences("push_device", Context.MODE_PRIVATE)

    override val current: Registration?
        get() {
            val instance = prefs.getString(INSTANCE, null) ?: return null
            val key = prefs.getString(SERVER_KEY, null) ?: return null
            return Registration(instance, key, prefs.getBoolean(CONFIRMED, false))
        }

    /** Các đăng ký đã bỏ nhưng chưa huỷ xong với thư viện. */
    val abandoned: Set<String>
        get() = prefs.getStringSet(ABANDONED, null)?.toSet().orEmpty()

    var permission: PermissionRules.Memory
        get() = PermissionRules.Memory(
            settled = prefs.getBoolean(SETTLED, false),
            fruitless = prefs.getInt(FRUITLESS, 0),
        )
        set(value) {
            prefs.edit()
                .putBoolean(SETTLED, value.settled)
                .putInt(FRUITLESS, value.fruitless)
                .apply()
        }

    // commit: cờ tắt nhận phải còn nguyên kể cả khi tiến trình bị dừng ngay sau đó.
    @Synchronized
    override fun replace(next: Registration?) {
        val old = prefs.getString(INSTANCE, null)
        val editor = prefs.edit()
        if (old != null && old != next?.instance) {
            editor.putStringSet(ABANDONED, abandoned + old)
        }
        if (next == null) {
            editor.remove(INSTANCE).remove(SERVER_KEY).remove(CONFIRMED)
        } else {
            editor.putString(INSTANCE, next.instance)
                .putString(SERVER_KEY, next.serverKey)
                .putBoolean(CONFIRMED, next.confirmed)
        }
        editor.commit()
    }

    @Synchronized
    fun forget(instance: String) {
        prefs.edit().putStringSet(ABANDONED, abandoned - instance).commit()
    }

    private companion object {
        const val INSTANCE = "instance"
        const val SERVER_KEY = "server_key"
        const val CONFIRMED = "confirmed"
        const val ABANDONED = "abandoned"
        const val SETTLED = "permission_settled"
        const val FRUITLESS = "permission_fruitless"
    }
}
