package com.bumiti.bumiti_expenses

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.InputStream
import java.util.concurrent.Executors

/** Keep the document on Android. Only send the next chunk once Dart is ready. */
class AioMediaPicker(private val activity: Activity) {
    private val io = Executors.newSingleThreadExecutor()
    private var pending: MethodChannel.Result? = null
    // Only accessed on io. A late close must not close a newer selection.
    private var handle = 0
    private var input: InputStream? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "aio/media_picker").setMethodCallHandler { call, result ->
            when (call.method) {
                "pick" -> pick(result)
                "read", "close" -> io.execute {
                    if (call.arguments != handle) {
                        result.error("expired", "Hãy chọn lại tệp.", null)
                    } else if (call.method == "close") {
                        release()
                        result.success(null)
                    } else {
                        try {
                            val buffer = ByteArray(256 * 1024)
                            val count = checkNotNull(input).read(buffer)
                            result.success(when (count) {
                                -1 -> null
                                buffer.size -> buffer
                                else -> buffer.copyOf(count)
                            })
                        } catch (_: Exception) {
                            release()
                            result.error("read", "Đọc tệp bị gián đoạn. Hãy chọn lại tệp.", null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun pick(result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "Trình chọn tệp đang mở.", null)
            return
        }
        pending = result
        try {
            activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("audio/mpeg", "audio/mp3", "video/mp4"))
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }, PICK_MEDIA)
        } catch (_: Exception) {
            pending = null
            result.error("picker", "Không mở được trình chọn tệp.", null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != PICK_MEDIA) return false
        val result = pending ?: return true
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK) {
            result.success(null)
        } else if (uri == null || uri.scheme != "content") {
            result.error("uri", "Hãy chọn tệp MP3 hoặc MP4 trong ứng dụng Tệp.", null)
        } else {
            io.execute { open(uri, result) }
        }
        return true
    }

    private fun open(uri: Uri, result: MethodChannel.Result) {
        val resolver = activity.contentResolver
        release()
        try {
            // Some providers omit size and display name. Neither is needed to read.
            val name = runCatching {
                resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                    ?.use { if (it.moveToFirst()) it.getString(0) else null }
            }.getOrNull().orEmpty().trim()
            val video = name.endsWith(".mp4", true) ||
                (!name.endsWith(".mp3", true) && runCatching { resolver.getType(uri) }.getOrNull() == "video/mp4")
            input = checkNotNull(resolver.openInputStream(uri))
            handle++
            result.success(mapOf("handle" to handle, "name" to name, "video" to video))
        } catch (_: Exception) {
            release()
            result.error("open", "Không đọc được tệp. Hãy lưu tệp vào máy rồi chọn lại.", null)
        }
    }

    private fun release() {
        runCatching { input?.close() }
        input = null
    }

    fun close() {
        pending?.success(null)
        pending = null
        io.execute { release() }
        io.shutdown()
    }

    private companion object {
        const val PICK_MEDIA = 5105
    }
}
