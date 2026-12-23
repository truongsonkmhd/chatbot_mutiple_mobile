package com.truongsonkmhd.chatbot_mutiple_mobile.push

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import com.truongsonkmhd.chatbot_mutiple_mobile.MainActivity
import com.truongsonkmhd.chatbot_mutiple_mobile.R

internal class PushNotifications(private val context: Context) {
    private val manager = context.getSystemService(NotificationManager::class.java)

    /** false khi người dùng tắt thông báo của app hoặc của riêng kênh. */
    val enabled: Boolean
        get() = manager.areNotificationsEnabled() && !channelBlocked

    val channelBlocked: Boolean
        get() {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
            createChannel()
            return manager.getNotificationChannel(CHANNEL)?.importance ==
                NotificationManager.IMPORTANCE_NONE
        }

    fun show(note: PushNote) {
        createChannel()
        val notification = builder()
            .setContentTitle(note.title)
            .setContentText(note.body)
            .setStyle(Notification.BigTextStyle().bigText(note.body))
            .setCategory(Notification.CATEGORY_MESSAGE)
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setPublicVersion(builder().setContentTitle(PushText.PUBLIC_TITLE).build())
            .setContentIntent(open(note.sessionId))
            .setAutoCancel(true)
            .build()
        manager.notify(tag(note.sessionId), NOTIFICATION_ID, notification)
    }

    fun cancel(sessionId: String) = manager.cancel(tag(sessionId), NOTIFICATION_ID)

    fun cancelAll() = manager.cancelAll()

    private fun builder(): Notification.Builder {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
                .setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL)
        }
        return builder.setSmallIcon(R.drawable.ic_notification).setShowWhen(true)
    }

    private fun open(sessionId: String?): PendingIntent {
        // Giống hệt intent của biểu tượng app: nếu khác, bấm biểu tượng khi task được
        // mở từ thông báo có thể tạo thêm một màn thứ hai.
        val intent = Intent(context, MainActivity::class.java)
            .setAction(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .putExtra(EXTRA_SESSION, sessionId)
            // CLEAR_TOP: đang mở trình chọn ảnh thì về lại màn cũ, không tạo màn thứ hai.
            .addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP,
            )
        return PendingIntent.getActivity(
            context,
            // Extra không phân biệt được PendingIntent nên mỗi hội thoại một mã riêng.
            sessionId.hashCode(),
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel(
            CHANNEL,
            "Tin nhắn khách",
            NotificationManager.IMPORTANCE_HIGH,
        )
        channel.lockscreenVisibility = Notification.VISIBILITY_PRIVATE
        manager.createNotificationChannel(channel)
    }

    private fun tag(sessionId: String?) = sessionId ?: "chung"

    companion object {
        const val CHANNEL = "customer_messages"
        private const val NOTIFICATION_ID = 1
        private const val EXTRA_SESSION = "push_session"

        /** Intent có thể do app khác gửi nên chỉ nhận UUID; gói dữ liệu hỏng thì bỏ. */
        fun sessionOf(intent: Intent): String? = try {
            SessionId.parse(intent.getStringExtra(EXTRA_SESSION))
        } catch (_: RuntimeException) {
            null
        }
    }
}
