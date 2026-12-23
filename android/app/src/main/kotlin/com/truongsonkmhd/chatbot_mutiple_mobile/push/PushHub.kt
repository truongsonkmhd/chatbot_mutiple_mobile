package com.truongsonkmhd.chatbot_mutiple_mobile.push

import android.content.Context
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import java.util.UUID
import java.util.concurrent.Executors
import org.unifiedpush.android.connector.UnifiedPush

/**
 * Trạng thái thông báo của cả tiến trình, dùng chung cho dịch vụ nhận tin (chạy
 * cả khi không có Flutter) và màn hình.
 */
internal class PushHub private constructor(private val context: Context) {
    val preferences = PushPreferences(context)
    val notifications = PushNotifications(context)

    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()

    /** Chỉ dùng trên luồng chính. */
    var onTokenChanged: ((String) -> Unit)? = null

    val registrar: PushRegistrar = PushRegistrar(
        store = preferences,
        gateway = Gateway(),
        timer = PushTimer { delay, action ->
            val task = Runnable(action)
            main.postDelayed(task, delay)
            val cancel = { main.removeCallbacks(task) }
            cancel
        },
        newInstance = { UUID.randomUUID().toString() },
        onTokenChanged = { token -> main.post { onTokenChanged?.invoke(token) } },
    )

    // Hai biến dưới được khoá bằng registrar, cùng khoá với lúc hiện thông báo.
    private var visibleSession: String? = null
    private var startedActivities = 0

    /** Chạm thông báo nhưng Flutter chưa lấy; chỉ dùng trên luồng chính. */
    var openedSession: String? = null

    fun register(rawKey: String?, done: (PushResult) -> Unit) {
        val reply = { result: PushResult ->
            main.post { done(result) }
            Unit
        }
        val key = PushToken.serverKey(rawKey)
        when {
            key == null -> reply(PushResult.Failed(canRetry = true))
            !hasGoogleServices() -> reply(PushResult.Failed(canRetry = false))
            else -> registrar.register(key, reply)
        }
    }

    fun unregister() {
        openedSession = null
        registrar.unregister(clear = notifications::cancelAll)
    }

    fun onMessage(instance: String, content: ByteArray) {
        val note = PushText.read(content) ?: return
        registrar.ifReceiving(instance) {
            val watching = startedActivities > 0 &&
                note.sessionId != null &&
                note.sessionId == visibleSession
            if (!watching) notifications.show(note)
        }
    }

    fun setVisibleSession(sessionId: String?) = synchronized(registrar) {
        visibleSession = sessionId
        if (sessionId != null) notifications.cancel(sessionId)
    }

    fun onActivityStarted() = synchronized(registrar) {
        startedActivities++
        // Tin của hội thoại đang mở có thể đã hiện lúc app ở nền.
        visibleSession?.let(notifications::cancel)
        Unit
    }

    fun onActivityStopped() = synchronized(registrar) {
        startedActivities--
        Unit
    }

    private fun hasGoogleServices(): Boolean = try {
        context.packageManager.getApplicationInfo("com.google.android.gms", 0).enabled
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    /** Một luồng duy nhất nên đăng ký và huỷ không bao giờ chen nhau. */
    private inner class Gateway : PushGateway {
        override fun sync(next: Registration?) {
            worker.execute {
                for (old in preferences.abandoned) {
                    try {
                        UnifiedPush.unregister(context, old)
                        preferences.forget(old)
                    } catch (_: Exception) {
                        // Còn trong danh sách nên lần sau huỷ lại; tin của nó đã bị bỏ.
                    }
                }
                if (next == null || preferences.current?.instance != next.instance) return@execute
                try {
                    // Luôn là dịch vụ nhúng trong app: server chỉ gửi được qua Google.
                    UnifiedPush.saveDistributor(context, context.packageName)
                    UnifiedPush.register(context, next.instance, vapid = next.serverKey)
                } catch (_: Exception) {
                    registrar.onFailed(next.instance, canRetry = true)
                }
            }
        }
    }

    companion object {
        @Volatile
        private var hub: PushHub? = null

        fun of(context: Context): PushHub = hub ?: synchronized(this) {
            hub ?: PushHub(context.applicationContext).also { hub = it }
        }
    }
}
