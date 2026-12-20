package com.novaplayer.app

import android.app.PictureInPictureParams
import android.os.Build
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private val pipChannel = "com.novaplayer.app/pip"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
    }
}
