package com.truongsonkmhd.chatbot_mutiple_mobile.push

import org.unifiedpush.android.connector.FailedReason
import org.unifiedpush.android.connector.PushService
import org.unifiedpush.android.connector.data.PushEndpoint
import org.unifiedpush.android.connector.data.PushMessage

/** Nhận sự kiện từ thư viện, kể cả khi app đã bị vuốt tắt. */
class ChatPushService : PushService() {
    private val hub by lazy { PushHub.of(this) }

    override fun onNewEndpoint(endpoint: PushEndpoint, instance: String) {
        val keys = endpoint.pubKeySet
        hub.registrar.onEndpoint(instance, endpoint.url, keys?.pubKey, keys?.auth)
    }

    override fun onMessage(message: PushMessage, instance: String) {
        if (message.decrypted) hub.onMessage(instance, message.content)
    }

    override fun onRegistrationFailed(reason: FailedReason, instance: String) {
        hub.registrar.onFailed(instance, canRetry = reason != FailedReason.ACTION_REQUIRED)
    }

    override fun onUnregistered(instance: String) = hub.registrar.onRemoved(instance)
}
