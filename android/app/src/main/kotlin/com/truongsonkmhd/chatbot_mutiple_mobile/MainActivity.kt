package com.truongsonkmhd.chatbot_mutiple_mobile

import android.content.Intent
import android.os.Bundle
import com.truongsonkmhd.chatbot_mutiple_mobile.files.DocumentPicker
import com.truongsonkmhd.chatbot_mutiple_mobile.push.PushBridge
import com.truongsonkmhd.chatbot_mutiple_mobile.push.PushHub
import com.truongsonkmhd.chatbot_mutiple_mobile.push.PushNotifications
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var push: PushBridge? = null
    private var documents: DocumentPicker? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Màn được dựng lại vẫn giữ intent cũ: chỉ lần mở mới mới tính là chạm.
        if (savedInstanceState == null) {
            PushHub.of(this).openedSession = openedSession(intent)
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        push = PushBridge.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        documents = DocumentPicker(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        push?.detach()
        push = null
        documents?.detach()
        documents = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onStart() {
        super.onStart()
        PushHub.of(this).onActivityStarted()
    }

    override fun onStop() {
        PushHub.of(this).onActivityStopped()
        super.onStop()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openedSession(intent)?.let { push?.onSessionOpened(it) }
    }

    @Deprecated("FlutterActivity chưa hỗ trợ cách mới")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (documents?.onActivityResult(requestCode, resultCode, data) == true) return
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        // Mảng rỗng: hộp thoại bị ngắt giữa chừng, người dùng chưa trả lời.
        push?.onPermissionResult(requestCode, answered = grantResults.isNotEmpty())
    }

    /** Mở lại từ danh sách gần đây thì hệ thống gửi lại đúng intent cũ. */
    private fun openedSession(intent: Intent?): String? {
        if (intent == null) return null
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        return PushNotifications.sessionOf(intent)
    }
}
