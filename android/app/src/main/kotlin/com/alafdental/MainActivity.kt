package com.alafdental

import android.content.ContentValues
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val backupChannel = "com.alafdental/backup"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, backupChannel)
            .setMethodCallHandler { call, result ->
                if (call.method != "saveBackup") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                val fileName = call.argument<String>("fileName")
                val content = call.argument<String>("content")

                if (fileName.isNullOrBlank() || content == null) {
                    result.error(
                        "INVALID_BACKUP",
                        "Backup file name or content was missing.",
                        null,
                    )
                    return@setMethodCallHandler
                }

                try {
                    result.success(saveBackupToDownloads(fileName, content))
                } catch (error: Exception) {
                    result.error(
                        "BACKUP_FAILED",
                        error.localizedMessage ?: "Could not save backup.",
                        null,
                    )
                }
            }
    }

    private fun saveBackupToDownloads(fileName: String, content: String): String {
        val folderName = "Alaf Dental Care"

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            throw IllegalStateException("Local backup requires Android 10 or newer.")
        }

        val resolver = applicationContext.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, fileName)
            put(MediaStore.Downloads.MIME_TYPE, "application/json")
            put(
                MediaStore.Downloads.RELATIVE_PATH,
                "${Environment.DIRECTORY_DOWNLOADS}/$folderName",
            )
            put(MediaStore.Downloads.IS_PENDING, 1)
        }

        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("Could not create backup file.")

        resolver.openOutputStream(uri)?.use { output ->
            output.write(content.toByteArray(Charsets.UTF_8))
        } ?: throw IllegalStateException("Could not open backup file.")

        values.clear()
        values.put(MediaStore.Downloads.IS_PENDING, 0)
        resolver.update(uri, values, null, null)

        return "Downloads/$folderName/$fileName"
    }
}
