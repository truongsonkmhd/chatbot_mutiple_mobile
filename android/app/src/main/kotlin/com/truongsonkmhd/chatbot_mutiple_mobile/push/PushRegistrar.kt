package com.truongsonkmhd.chatbot_mutiple_mobile.push

/**
 * Lần đăng ký hiện hành. Mỗi lần bật hoặc đổi khoá server dùng một [instance]
 * mới, nên tin và mã của lần trước đến muộn thì nhận ra được để bỏ.
 */
internal data class Registration(
    val instance: String,
    val serverKey: String,
    /** Đã từng có mã đăng ký, tức server có thể đang gửi tới. */
    val confirmed: Boolean,
)

internal interface PushStore {
    /** null là đang tắt nhận. */
    val current: Registration?

    /** Ghi bền ngay; bản ghi cũ khác instance được đưa vào danh sách chờ huỷ. */
    fun replace(next: Registration?)
}

internal interface PushGateway {
    /** Huỷ các đăng ký cũ rồi đăng ký [next] nếu có; chạy nền, không ném lỗi. */
    fun sync(next: Registration?)
}

internal fun interface PushTimer {
    /** Trả hàm huỷ hẹn giờ. */
    fun after(delayMs: Long, action: () -> Unit): () -> Unit
}

internal sealed interface PushResult {
    data class Token(val value: String) : PushResult

    data class Failed(val canRetry: Boolean) : PushResult
}

/** Thư viện báo kết quả ở luồng bất kỳ nên mọi hàm đều khoá trên đối tượng này. */
internal class PushRegistrar(
    private val store: PushStore,
    private val gateway: PushGateway,
    private val timer: PushTimer,
    private val newInstance: () -> String,
    private val onTokenChanged: (String) -> Unit,
) {
    private class Pending(val registration: Registration) {
        val waiters = mutableListOf<(PushResult) -> Unit>()
        var cancelTimer: () -> Unit = {}
    }

    private var pending: Pending? = null
    private var lastToken: String? = null

    @Synchronized
    fun register(serverKey: String, done: (PushResult) -> Unit) {
        pending?.let {
            if (it.registration.serverKey == serverKey) {
                it.waiters += done
                return
            }
        }
        val saved = store.current
        val next = saved?.takeIf { it.serverKey == serverKey }
            ?: Registration(newInstance(), serverKey, confirmed = false)
        if (next != saved) {
            lastToken = null
            store.replace(next)
        }
        finish(PushResult.Failed(canRetry = true))
        val started = Pending(next)
        started.waiters += done
        pending = started
        started.cancelTimer = timer.after(TIMEOUT_MS) { onTimeout(started) }
        gateway.sync(next)
    }

    /** Tắt nhận. [clear] chạy sau khi đã xoá cờ, trước mọi tin đến sau. */
    @Synchronized
    fun unregister(clear: () -> Unit) {
        store.replace(null)
        lastToken = null
        clear()
        finish(PushResult.Failed(canRetry = true))
        gateway.sync(null)
    }

    @Synchronized
    fun onEndpoint(instance: String, endpoint: String, p256dh: String?, auth: String?) {
        val saved = store.current?.takeIf { it.instance == instance } ?: return
        val token = PushToken.build(endpoint, p256dh, auth)
        if (token == null) {
            onFailed(instance, canRetry = true)
            return
        }
        if (!saved.confirmed) store.replace(saved.copy(confirmed = true))
        val changed = token != lastToken
        lastToken = token
        if (pending != null) {
            finish(PushResult.Token(token))
        } else if (changed) {
            onTokenChanged(token)
        }
    }

    @Synchronized
    fun onFailed(instance: String, canRetry: Boolean) {
        if (pending?.registration?.instance == instance) fail(canRetry)
    }

    /** Dịch vụ đẩy tự huỷ đăng ký; lần mở app sau sẽ đăng ký lại. */
    @Synchronized
    fun onRemoved(instance: String) {
        if (store.current?.instance != instance) return
        store.replace(null)
        lastToken = null
        finish(PushResult.Failed(canRetry = true))
    }

    /** Chạy [action] nếu [instance] còn được nhận tin; không xen kẽ với [unregister]. */
    @Synchronized
    fun ifReceiving(instance: String, action: () -> Unit) {
        if (store.current?.instance == instance) action()
    }

    @Synchronized
    private fun onTimeout(expired: Pending) {
        if (pending === expired) fail(canRetry = true)
    }

    private fun fail(canRetry: Boolean) {
        // Chưa có mã nào tới server thì coi như chưa bật.
        if (store.current?.confirmed == false) {
            store.replace(null)
            gateway.sync(null)
        }
        finish(PushResult.Failed(canRetry))
    }

    private fun finish(result: PushResult) {
        val done = pending ?: return
        pending = null
        done.cancelTimer()
        done.waiters.forEach { it(result) }
    }

    companion object {
        const val TIMEOUT_MS = 30_000L
    }
}
