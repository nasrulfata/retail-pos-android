package com.retailpos.retail_pos

import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class FileExportHandler(private val context: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "com.retailpos/file_export"
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "saveToDownloads" -> {
                val fileName = call.argument<String>("fileName") ?: ""
                val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                val bytes = call.argument<ByteArray>("bytes")
                if (fileName.isEmpty() || bytes == null || bytes.isEmpty()) {
                    result.error("INVALID_ARGS", "Nama file atau data kosong.", null)
                    return
                }
                saveToDownloads(fileName, mimeType, bytes, result)
            }
            else -> result.notImplemented()
        }
    }

    private fun saveToDownloads(
        fileName: String,
        mimeType: String,
        bytes: ByteArray,
        result: MethodChannel.Result
    ) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val resolver = context.contentResolver
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, fileName)
                    put(MediaStore.Downloads.MIME_TYPE, mimeType)
                    put(MediaStore.Downloads.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/RetailPOS")
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                    ?: throw IllegalStateException("MediaStore gagal membuat entry file.")

                resolver.openOutputStream(uri)?.use { stream ->
                    stream.write(bytes)
                    stream.flush()
                } ?: throw IllegalStateException("Gagal membuka output stream MediaStore.")

                values.clear()
                values.put(MediaStore.Downloads.IS_PENDING, 0)
                resolver.update(uri, values, null, null)

                result.success("Download/RetailPOS/$fileName")
            } else {
                @Suppress("DEPRECATION")
                val downloadsDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
                val targetDir = File(downloadsDir, "RetailPOS")
                if (!targetDir.exists()) {
                    targetDir.mkdirs()
                }
                val outFile = File(targetDir, fileName)
                FileOutputStream(outFile).use { stream ->
                    stream.write(bytes)
                    stream.flush()
                }
                result.success(outFile.absolutePath)
            }
        } catch (e: Exception) {
            result.error("SAVE_ERROR", e.message ?: "Gagal menyimpan file ke Download.", null)
        }
    }
}
