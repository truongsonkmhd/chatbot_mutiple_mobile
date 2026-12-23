package com.truongsonkmhd.chatbot_mutiple_mobile.push

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Nối Dart (lib/data/device_push.dart) với [PushHub]; mỗi màn hình một cầu. */
internal class PushBridge(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val hub = PushHub.of(activity)
    private val methods = MethodChannel(messenger, "chatbotmulti/push")
    private val tokens = EventStream(messenger, "chatbotmulti/push/tokens")
    private val opened = EventStream(messenger, "chatbotmulti/push/opened") { flushOpened() }

    /** Dart đã hỏi hội thoại mở app; từ đó lần chạm mới đi qua luồng sự kiện. */
    private var launchTaken = false
    private val permissionWaiters = mutableListOf<MethodChannel.Result>()

    init {
        hub.setVisibleSession(null)
        hub.onTokenChanged = tokens::send
        methods.setMethodCallHandler(this)
    }

    fun detach() {
        // Màn mới có thể đã nối cầu của nó trước khi màn cũ bị huỷ.
        if (current === this) {
            current = null
            hub.onTokenChanged = null
            hub.setVisibleSession(null)
        }
        methods.setMethodCallHandler(null)
        tokens.close()
        opened.close()
        replyPermission()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "permission" -> result.success(permission().wire)
            "requestPermission" -> requestPermission(result)
            "openSettings" -> {
                openSettings()
                result.success(null)
            }
            "register" -> hub.register(call.arguments as? String) {
                when (it) {
                    is PushResult.Token -> result.success(it.value)
                    is PushResult.Failed ->
                        result.error(if (it.canRetry) "unavailable" else "unsupported", null, null)
                }
            }
            "unregister" -> {
                hub.unregister()
                result.success(null)
            }
            "takeOpenedSession" -> {
                launchTaken = true
                result.success(hub.openedSession)
                hub.openedSession = null
            }
            "setVisibleSession" -> {
                hub.setVisibleSession(SessionId.parse(call.arguments as? String))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    fun onSessionOpened(sessionId: String) {
        hub.openedSession = if (opened.send(sessionId)) null else sessionId
    }

    private fun flushOpened() {
        if (launchTaken) hub.openedSession?.let(::onSessionOpened)
    }

    fun onPermissionResult(requestCode: Int, answered: Boolean) {
        if (requestCode != PERMISSION_REQUEST) return
        observePermission(answered)
        replyPermission()
    }

    private fun requestPermission(result: MethodChannel.Result) {
        if (permissionWaiters.isNotEmpty()) {
            permissionWaiters += result
            return
        }
        val state = permission()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            state != PermissionState.ASKABLE
        ) {
            result.success(state.wire)
            return
        }
        permissionWaiters += result
        activity.requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            PERMISSION_REQUEST,
        )
    }

    private fun replyPermission() {
        if (permissionWaiters.isEmpty()) return
        val waiters = permissionWaiters.toList()
        permissionWaiters.clear()
        val state = permission().wire
        waiters.forEach { it.success(state) }
    }

    private fun permission(): PermissionState {
        val memory = observePermission(answered = false)
        if (!postGranted()) {
            return PermissionRules.state(granted = false, rationale(), memory)
        }
        return if (hub.notifications.enabled) PermissionState.GRANTED else PermissionState.BLOCKED
    }

    private fun observePermission(answered: Boolean): PermissionRules.Memory {
        val before = hub.preferences.permission
        val after = PermissionRules.observe(postGranted(), rationale(), answered, before)
        if (after != before) hub.preferences.permission = after
        return after
    }

    private fun postGranted() = Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
        activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
        PackageManager.PERMISSION_GRANTED

    private fun rationale() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
        activity.shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)

    private fun openSettings() {
        val app = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, activity.packageName)
        } else {
            Intent("android.settings.APP_NOTIFICATION_SETTINGS")
                .putExtra("app_package", activity.packageName)
                .putExtra("app_uid", activity.applicationInfo.uid)
        }
        try {
            activity.startActivity(app)
        } catch (_: ActivityNotFoundException) {
            activity.startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", activity.packageName, null),
                ),
            )
        }
    }

    private class EventStream(
        messenger: BinaryMessenger,
        name: String,
        private val onReady: () -> Unit = {},
    ) : EventChannel.StreamHandler {
        private val channel = EventChannel(messenger, name)
        private var sink: EventChannel.EventSink? = null

        init {
            channel.setStreamHandler(this)
        }

        /** false khi Dart chưa nghe. */
        fun send(value: String): Boolean {
            val target = sink ?: return false
            target.success(value)
            return true
        }

        fun close() {
            channel.setStreamHandler(null)
            sink = null
        }

        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            sink = events
            onReady()
        }

        override fun onCancel(arguments: Any?) {
            sink = null
        }
    }

    companion object {
        private const val PERMISSION_REQUEST = 9009

        /** Cầu của màn hình đang sống gần nhất. */
        private var current: PushBridge? = null

        fun attach(activity: Activity, messenger: BinaryMessenger): PushBridge =
            PushBridge(activity, messenger).also { current = it }
    }
}
