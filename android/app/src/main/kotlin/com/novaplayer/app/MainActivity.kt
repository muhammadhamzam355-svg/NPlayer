package com.novaplayer.app

import android.content.Context
import android.Manifest
import android.app.PictureInPictureParams
import android.content.ContentUris
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.util.Rational
import android.webkit.MimeTypeMap
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : AudioServiceActivity() {
    private val pipChannel = "com.novaplayer.app/pip"
    private val mediaChannel = "com.novaplayer.app/media"
    private val mediaPermissionRequest = 4812
    private var pendingMediaScanResult: MethodChannel.Result? = null
    private val mediaScanExecutor = Executors.newSingleThreadExecutor()

    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        val engine = super.provideFlutterEngine(context)
        if (engine != null) registerChannels(engine)
        return engine
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        registerChannels(flutterEngine)
    }

    private fun registerChannels(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, pipChannel)
            .setMethodCallHandler { call, result ->
                if (call.method != "enterPictureInPicture") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                    result.success(false)
                    return@setMethodCallHandler
                }

                val width = (call.argument<Int>("width") ?: 16).coerceIn(1, 100)
                val height = (call.argument<Int>("height") ?: 9).coerceIn(1, 100)
                try {
                    val params = PictureInPictureParams.Builder()
                        .setAspectRatio(Rational(width, height))
                        .build()
                    result.success(enterPictureInPictureMode(params))
                } catch (_: IllegalArgumentException) {
                    result.success(false)
                } catch (error: Exception) {
                    result.error("PIP_FAILED", error.message, null)
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, mediaChannel)
            .setMethodCallHandler { call, result ->
                if (call.method != "scanMedia") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                if (pendingMediaScanResult != null) {
                    result.error("SCAN_BUSY", "A media permission request is already pending.", null)
                    return@setMethodCallHandler
                }
                requestMediaPermissionsOrScan(result)
            }
    }

    private fun requestMediaPermissionsOrScan(result: MethodChannel.Result) {
        val requested = if (Build.VERSION.SDK_INT >= 33) {
            buildList {
                add(Manifest.permission.READ_MEDIA_AUDIO)
                add(Manifest.permission.READ_MEDIA_VIDEO)
                add(Manifest.permission.READ_MEDIA_IMAGES)
                if (Build.VERSION.SDK_INT >= 34) {
                    add(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
                }
            }
        } else {
            listOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }

        val missing = requested.filterNot(::hasPermission)
        if (missing.isEmpty()) {
            executeMediaScan(result)
            return
        }

        pendingMediaScanResult = result
        ActivityCompat.requestPermissions(
            this,
            missing.toTypedArray(),
            mediaPermissionRequest,
        )
    }

    private fun hasPermission(permission: String): Boolean =
        ContextCompat.checkSelfPermission(this, permission) ==
            PackageManager.PERMISSION_GRANTED

    private fun hasAnyMediaPermission(): Boolean {
        if (Build.VERSION.SDK_INT >= 33) {
            return hasPermission(Manifest.permission.READ_MEDIA_AUDIO) ||
                hasPermission(Manifest.permission.READ_MEDIA_VIDEO) ||
                hasPermission(Manifest.permission.READ_MEDIA_IMAGES) ||
                (Build.VERSION.SDK_INT >= 34 &&
                    hasPermission(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED))
        }
        return hasPermission(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != mediaPermissionRequest) return
        val result = pendingMediaScanResult ?: return
        pendingMediaScanResult = null
        if (!hasAnyMediaPermission()) {
            result.error("MEDIA_PERMISSION_DENIED", "Media access was not granted.", null)
            return
        }
        executeMediaScan(result)
    }

    private fun executeMediaScan(result: MethodChannel.Result) {
        mediaScanExecutor.execute {
            try {
                val items = scanMedia()
                runOnUiThread { result.success(items) }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("MEDIA_SCAN_FAILED", error.message, null)
                }
            }
        }
    }

    private fun scanMedia(): List<Map<String, Any>> {
        val items = mutableListOf<Map<String, Any>>()
        if (Build.VERSION.SDK_INT >= 33) {
            if (hasPermission(Manifest.permission.READ_MEDIA_VIDEO) ||
                (Build.VERSION.SDK_INT >= 34 &&
                    hasPermission(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED))) {
                items += queryMedia(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, "Videos")
            }
            if (hasPermission(Manifest.permission.READ_MEDIA_AUDIO)) {
                items += queryMedia(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, "Music")
            }
            if (hasPermission(Manifest.permission.READ_MEDIA_IMAGES) ||
                (Build.VERSION.SDK_INT >= 34 &&
                    hasPermission(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED))) {
                items += queryMedia(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, "Images")
            }
        } else if (hasPermission(Manifest.permission.READ_EXTERNAL_STORAGE)) {
            items += queryMedia(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, "Videos")
            items += queryMedia(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, "Music")
            items += queryMedia(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, "Images")
        }
        return items
    }

    private fun queryMedia(collection: Uri, kind: String): List<Map<String, Any>> {
        val projection = arrayOf(
            MediaStore.MediaColumns._ID,
            MediaStore.MediaColumns.DISPLAY_NAME,
            MediaStore.MediaColumns.SIZE,
            MediaStore.MediaColumns.DATE_ADDED,
            MediaStore.MediaColumns.MIME_TYPE,
        )
        val rows = mutableListOf<Map<String, Any>>()
        contentResolver.query(
            collection,
            projection,
            null,
            null,
            "${MediaStore.MediaColumns.DATE_ADDED} DESC",
        )?.use { cursor ->
            val idColumn = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns._ID)
            val nameColumn = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns.DISPLAY_NAME)
            val sizeColumn = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns.SIZE)
            val dateColumn = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns.DATE_ADDED)
            val mimeColumn = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns.MIME_TYPE)
            while (cursor.moveToNext() && rows.size < 5000) {
                val id = cursor.getLong(idColumn)
                val name = if (cursor.isNull(nameColumn)) "media_$id" else cursor.getString(nameColumn)
                val mime = if (cursor.isNull(mimeColumn)) "" else cursor.getString(mimeColumn)
                val extension = name.substringAfterLast('.', "").lowercase()
                    .ifEmpty { MimeTypeMap.getSingleton().getExtensionFromMimeType(mime)?.lowercase() ?: "" }
                rows.add(
                    mapOf(
                        "path" to ContentUris.withAppendedId(collection, id).toString(),
                        "name" to name,
                        "size" to if (cursor.isNull(sizeColumn)) 0L else cursor.getLong(sizeColumn),
                        "extension" to extension,
                        "addedAt" to cursor.getLong(dateColumn) * 1000L,
                        "kind" to kind,
                    ),
                )
            }
        }
        return rows
    }
}
