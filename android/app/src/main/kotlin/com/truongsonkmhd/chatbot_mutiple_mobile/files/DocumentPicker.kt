package com.truongsonkmhd.chatbot_mutiple_mobile.files

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Trình chọn tệp cho lib/data/android_documents.dart. Chỉ báo tên và cỡ; Dart
 * hỏi đọc từng tệp, nên tệp quá lớn không vào bộ nhớ và một tệp hỏng không làm
 * mất cả lượt. Không chép tệp ra đĩa.
 */
internal class DocumentPicker(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "chatbotmulti/documents")
    private val main = Handler(Looper.getMainLooper())

    // Nhiều luồng: một nguồn trên mạng bị treo không chặn lượt chọn sau.
    private val worker = Executors.newCachedThreadPool()
    private var waiting: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun detach() {
        channel.setMethodCallHandler(null)
        finish(emptyList())
        worker.shutdownNow()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "open" -> open(call.arguments<List<String>>().orEmpty(), result)
            "read" -> read(
                Uri.parse(call.argument<String>("uri").orEmpty()),
                call.argument<Int>("limit") ?: 0,
                result,
            )
            else -> result.notImplemented()
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST) return false
        val chosen = if (resultCode == Activity.RESULT_OK) urisOf(data) else emptyList()
        worker.execute {
            val files = chosen.map(::describe)
            main.post { finish(files) }
        }
        return true
    }

    private fun open(types: List<String>, result: MethodChannel.Result) {
        if (waiting != null) {
            result.error("already_active", null, null)
            return
        }
        waiting = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*")
            .putExtra(Intent.EXTRA_MIME_TYPES, types.toTypedArray())
            .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST)
        } catch (_: ActivityNotFoundException) {
            waiting = null
            result.error("unavailable", null, null)
        }
    }

    private fun finish(files: List<Map<String, Any?>>) {
        waiting?.success(files)
        waiting = null
    }

    private fun urisOf(data: Intent?): List<Uri> {
        val clip = data?.clipData ?: return listOfNotNull(data?.data)
        return List(clip.itemCount) { clip.getItemAt(it).uri }.filterNotNull()
    }

    private fun describe(uri: Uri): Map<String, Any?> {
        var name: String? = null
        var size: Long? = null
        try {
            val columns = arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
            activity.contentResolver.query(uri, columns, null, null, null)?.use {
                if (it.moveToFirst()) {
                    val nameAt = it.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    val sizeAt = it.getColumnIndex(OpenableColumns.SIZE)
                    if (nameAt >= 0) name = it.getString(nameAt)
                    if (sizeAt >= 0 && !it.isNull(sizeAt)) size = it.getLong(sizeAt)
                }
            }
        } catch (_: Exception) {
            // Vẫn trả tệp để Dart nêu là không dùng được.
        }
        return mapOf(
            "uri" to uri.toString(),
            "name" to (name ?: uri.lastPathSegment.orEmpty()),
            "size" to size,
        )
    }

    private fun read(uri: Uri, limit: Int, result: MethodChannel.Result) {
        worker.execute {
            val bytes = try {
                // Chỉ đọc tệp của app khác, không để ai trỏ ngược vào app này.
                val foreign = uri.scheme == ContentResolver.SCHEME_CONTENT &&
                    uri.authority?.startsWith(activity.packageName) == false
                if (foreign) {
                    activity.contentResolver.openInputStream(uri)?.use { readUpTo(it, limit) }
                } else {
                    null
                }
            } catch (_: Exception) {
                null
            }
            main.post {
                if (bytes == null) result.error("unreadable", null, null) else result.success(bytes)
            }
        }
    }

    private companion object {
        const val REQUEST = 9010
    }
}
