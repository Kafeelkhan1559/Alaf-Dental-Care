package com.alafdental

import android.content.ContentUris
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
                try {
                    when (call.method) {
                        "saveBackup" -> {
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

                            result.success(saveBackupToDownloads(fileName, content))
                        }
                        "listBackups" -> {
                            result.success(listBackupsInDownloads())
                        }
                        "loadBackup" -> {
                            val fileName = call.argument<String>("fileName")
                            if (fileName.isNullOrBlank()) {
                                result.error(
                                    "INVALID_BACKUP",
                                    "Backup file name was missing.",
                                    null,
                                )
                                return@setMethodCallHandler
                            }

                            result.success(loadBackupFromDownloads(fileName))
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error(
                        "BACKUP_ERROR",
                        error.localizedMessage ?: "An error occurred.",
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

    private fun listBackupsInDownloads(): List<String> {
        val folderName = "Alaf Dental Care"

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return emptyList()
        }

        val resolver = applicationContext.contentResolver
        val projection = arrayOf(MediaStore.Downloads.DISPLAY_NAME)
        val selection = "${MediaStore.Downloads.RELATIVE_PATH} = ? OR ${MediaStore.Downloads.RELATIVE_PATH} = ?"
        val selectionArgs = arrayOf(
            "${Environment.DIRECTORY_DOWNLOADS}/$folderName",
            "${Environment.DIRECTORY_DOWNLOADS}/$folderName/",
        )
        val sortOrder = "${MediaStore.Downloads.DATE_MODIFIED} DESC"

        val backups = mutableListOf<String>()
        resolver.query(
            MediaStore.Downloads.EXTERNAL_CONTENT_URI,
            projection,
            selection,
            selectionArgs,
            sortOrder,
        )?.use { cursor ->
            val displayNameColumn =
                cursor.getColumnIndexOrThrow(MediaStore.Downloads.DISPLAY_NAME)
            while (cursor.moveToNext()) {
                val displayName = cursor.getString(displayNameColumn)
                if (displayName.endsWith(".json")) {
                    backups.add(displayName)
                }
            }
        }

        return backups
    }

    private fun loadBackupFromDownloads(fileName: String): String {
        val folderName = "Alaf Dental Care"

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            throw IllegalStateException("Backup loading requires Android 10 or newer.")
        }

        val resolver = applicationContext.contentResolver
        val projection = arrayOf(MediaStore.Downloads._ID)
        val selection = "${MediaStore.Downloads.DISPLAY_NAME} = ? AND (${MediaStore.Downloads.RELATIVE_PATH} = ? OR ${MediaStore.Downloads.RELATIVE_PATH} = ?)"
        val selectionArgs = arrayOf(
            fileName,
            "${Environment.DIRECTORY_DOWNLOADS}/$folderName",
            "${Environment.DIRECTORY_DOWNLOADS}/$folderName/",
        )

        val uri = resolver.query(
            MediaStore.Downloads.EXTERNAL_CONTENT_URI,
            projection,
            selection,
            selectionArgs,
            null,
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                val id = cursor.getLong(cursor.getColumnIndexOrThrow(MediaStore.Downloads._ID))
                ContentUris.withAppendedId(
                    MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                    id,
                )
            } else {
                null
            }
        } ?: throw IllegalStateException("Backup file '$fileName' was not found.")

        return resolver.openInputStream(uri)?.use { input ->
            input.bufferedReader().readText()
        } ?: throw IllegalStateException("Could not read backup file.")
    }
}
