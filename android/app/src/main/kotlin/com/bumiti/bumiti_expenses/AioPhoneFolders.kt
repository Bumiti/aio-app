package com.bumiti.bumiti_expenses

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class AioPhoneFolders(private val activity: Activity) {
    private val io = Executors.newSingleThreadExecutor()
    private val resolver get() = activity.contentResolver
    private var pendingPicker: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "aio/phone_folders").setMethodCallHandler { call, result ->
            when (call.method) {
                "pick" -> pick(result)
                "open" -> {
                    try {
                        activity.startActivity(Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(document(tree(call), required(call, "id")), required(call, "mime"))
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        })
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("open", "Không mở được tệp.", null)
                    }
                }
                "list", "create", "rename", "delete", "export" -> io.execute {
                    try {
                        result.success(handle(call))
                    } catch (_: SecurityException) {
                        result.error("permission", "Hãy chọn lại thư mục để cấp quyền.", null)
                    } catch (_: Exception) {
                        result.error("folder", "Chưa xử lý được mục này trong thư mục.", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun close() {
        pendingPicker?.success(null)
        pendingPicker = null
        io.shutdown()
    }

    private fun pick(result: MethodChannel.Result) {
        if (pendingPicker != null) {
            result.error("busy", "Trình chọn thư mục đang mở.", null)
            return
        }
        pendingPicker = result
        try {
            activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or Intent.FLAG_GRANT_PREFIX_URI_PERMISSION)
            }, PICK_FOLDER)
        } catch (_: Exception) {
            pendingPicker = null
            result.error("picker", "Không mở được trình chọn thư mục.", null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != PICK_FOLDER) return false
        val result = pendingPicker ?: return true
        pendingPicker = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return true
        }
        try {
            val grants = data.flags and
                (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            resolver.takePersistableUriPermission(uri, grants)
            result.success(uri.toString())
        } catch (_: SecurityException) {
            result.error("permission", "Android chưa cấp quyền cho thư mục.", null)
        }
        return true
    }

    private fun required(call: MethodCall, key: String): String =
        requireNotNull(call.argument<String>(key)).also { require(it.isNotBlank()) }

    private fun tree(call: MethodCall): Uri = Uri.parse(required(call, "tree")).also { uri ->
        require(uri.scheme == "content" && DocumentsContract.isTreeUri(uri))
        if (resolver.persistedUriPermissions.none { it.uri == uri && it.isReadPermission })
            throw SecurityException()
    }

    private fun document(tree: Uri, id: String?): Uri =
        DocumentsContract.buildDocumentUriUsingTree(tree, id ?: DocumentsContract.getTreeDocumentId(tree))

    private fun handle(call: MethodCall): Any? {
        val tree = tree(call)
        val id = call.argument<String>("id")
        val target = document(tree, id)
        return when (call.method) {
            "list" -> entries(tree, id)
            "create" -> DocumentsContract.getDocumentId(requireNotNull(
                DocumentsContract.createDocument(resolver, target, Document.MIME_TYPE_DIR, required(call, "name"))
            ))
            "rename" -> {
                require(id != null)
                requireNotNull(DocumentsContract.renameDocument(resolver, target, required(call, "name"))).toString()
            }
            "delete" -> {
                require(id != null && DocumentsContract.deleteDocument(resolver, target))
                null
            }
            "export" -> exportMp3(call, target)
            else -> error("Unsupported folder operation")
        }
    }

    private fun entries(tree: Uri, id: String?): List<Map<String, Any>> {
        val contents = DocumentsContract.buildChildDocumentsUriUsingTree(
            tree, id ?: DocumentsContract.getTreeDocumentId(tree)
        )
        val projection = arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_MIME_TYPE)
        return resolver.query(contents, projection, null, null, null)?.use { cursor ->
            buildList {
                while (cursor.moveToNext()) {
                    val mime = cursor.getString(2) ?: "application/octet-stream"
                    add(mapOf(
                        "id" to cursor.getString(0),
                        "name" to (cursor.getString(1) ?: "Tệp"),
                        "mime" to mime,
                        "directory" to (mime == Document.MIME_TYPE_DIR)
                    ))
                }
            }
        } ?: error("Folder cannot be listed")
    }

    private fun exportMp3(call: MethodCall, target: Uri): String {
        val source = File(required(call, "source")).canonicalFile
        val appMusic = File(activity.applicationInfo.dataDir, "app_flutter/tily-music").canonicalFile
        require(source.path.startsWith(appMusic.path + File.separator) && source.extension in setOf("mp3","mp4") && source.isFile)
        val output = requireNotNull(
            DocumentsContract.createDocument(resolver, target, if (source.extension == "mp4") "video/mp4" else "audio/mpeg", required(call, "name"))
        )
        try {
            source.inputStream().use { input ->
                requireNotNull(resolver.openOutputStream(output, "w")).use { input.copyTo(it) }
            }
        } catch (error: Exception) {
            runCatching { DocumentsContract.deleteDocument(resolver, output) }
            throw error
        }
        return output.toString()
    }

    private companion object {
        const val PICK_FOLDER = 5104
    }
}
