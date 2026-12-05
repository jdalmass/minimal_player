package com.jdalmas.minimal_player

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import androidx.core.content.FileProvider
import androidx.core.app.ActivityCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : AudioServiceActivity() {
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        ).setMethodCallHandler { call, result -> handle(call, result) }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "ensurePermission" -> ensurePermission(result)
            "queryAudio" -> {
                if (!hasAudioPermission()) {
                    result.error("NO_PERMISSION", "Permiso de audio no concedido", null)
                } else {
                    result.success(queryAudio())
                }
            }
            "readUri" -> {
                val uriString = call.argument<String>("uri")
                if (uriString.isNullOrEmpty()) {
                    result.success(null)
                    return
                }
                try {
                    val stream = contentResolver.openInputStream(Uri.parse(uriString))
                    result.success(stream?.use { it.readBytes() })
                } catch (e: Exception) {
                    result.success(null)
                }
            }
            "readText" -> {
                val path = call.argument<String>("path")
                if (path.isNullOrEmpty()) {
                    result.success(null)
                    return
                }
                try {
                    val text = if (path.startsWith("content://")) {
                        contentResolver.openInputStream(Uri.parse(path))?.use {
                            String(it.readBytes(), Charsets.UTF_8)
                        }
                    } else {
                        File(path).readText(Charsets.UTF_8)
                    }
                    result.success(text)
                } catch (e: Exception) {
                    result.success(null)
                }
            }
            "scanFolder" -> {
                val path = call.argument<String>("path")
                if (path.isNullOrEmpty()) {
                    result.success(0)
                    return
                }
                try {
                    val extensions = setOf(
                        "mp3", "m4a", "aac", "ogg", "oga", "flac",
                        "wav", "opus", "wma", "aiff", "ape"
                    )
                    val files = File(path)
                        .walkTopDown()
                        .filter { it.isFile && it.extension.lowercase() in extensions }
                        .map { it.absolutePath }
                        .toList()
                    if (files.isNotEmpty()) {
                        MediaScannerConnection.scanFile(
                            this,
                            files.toTypedArray(),
                            Array(files.size) { "audio/*" },
                            null,
                        )
                    }
                    result.success(files.size)
                } catch (e: Exception) {
                    result.success(0)
                }
            }
            "scanFile" -> {
                val path = call.argument<String>("path")
                if (path.isNullOrEmpty()) {
                    result.success(false)
                    return
                }
                MediaScannerConnection.scanFile(
                    this,
                    arrayOf(path),
                    arrayOf("audio/*"),
                    null,
                )
                result.success(true)
            }
            "installApk" -> {
                val path = call.argument<String>("path")
                if (path.isNullOrEmpty()) {
                    result.error("NO_PATH", "Falta la ruta del APK", null)
                    return
                }
                try {
                    val file = File(path)
                    val uri: Uri = FileProvider.getUriForFile(
                        this,
                        "$packageName.fileprovider",
                        file
                    )
                    val intent = Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(uri, "application/vnd.android.package-archive")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(intent)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("INSTALL_ERROR", e.message, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun audioPermission(): String =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }

    private fun hasAudioPermission(): Boolean =
        ActivityCompat.checkSelfPermission(this, audioPermission()) ==
            PackageManager.PERMISSION_GRANTED

    private fun ensurePermission(result: MethodChannel.Result) {
        if (hasAudioPermission()) {
            result.success(true)
            return
        }
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(audioPermission()),
            PERMISSION_REQUEST_CODE
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PERMISSION_REQUEST_CODE) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingPermissionResult?.success(granted)
        pendingPermissionResult = null
    }

    private fun queryAudio(): List<Map<String, Any?>> {
        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.DATA,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.RELATIVE_PATH,
        )
        val selection = "${MediaStore.Audio.Media.IS_MUSIC} != 0"
        val sortOrder = "${MediaStore.Audio.Media.DATE_ADDED} DESC"
        val songs = mutableListOf<Map<String, Any?>>()

        val cursor = contentResolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            projection,
            selection,
            null,
            sortOrder,
        ) ?: return songs

        cursor.use { c ->
            val idCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val dataCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DATA)
            val titleCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val artistCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val albumCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val albumIdCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM_ID)
            val durationCol = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val relativeCol = c.getColumnIndex(MediaStore.Audio.Media.RELATIVE_PATH)

            while (c.moveToNext()) {
                val id = c.getLong(idCol)
                val uri = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                    .buildUpon()
                    .appendPath(id.toString())
                    .build()
                    .toString()
                val relative =
                    if (relativeCol >= 0) (c.getString(relativeCol) ?: "") else ""
                songs.add(
                    mapOf<String, Any?>(
                        "uri" to uri,
                        "path" to (c.getString(dataCol) ?: ""),
                        "title" to (c.getString(titleCol) ?: ""),
                        "artist" to (c.getString(artistCol) ?: ""),
                        "album" to (c.getString(albumCol) ?: ""),
                        "albumId" to c.getLong(albumIdCol),
                        "duration" to c.getLong(durationCol),
                        "relativePath" to relative,
                    )
                )
            }
        }
        return songs
    }

    companion object {
        private const val CHANNEL = "minimal_player/media"
        private const val PERMISSION_REQUEST_CODE = 4321
    }
}
