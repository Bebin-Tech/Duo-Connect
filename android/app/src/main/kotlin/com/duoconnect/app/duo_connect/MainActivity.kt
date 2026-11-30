package com.duoconnect.app.duo_connect

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.content.Intent
import androidx.core.content.ContextCompat

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "duoconnect/call_lifecycle")
            .setMethodCallHandler { call, result ->
                try {
                    when(call.method) {
                        "start" -> {
                            ContextCompat.startForegroundService(this, Intent(this, CallForegroundService::class.java)
                                .putExtra("video", call.argument<Boolean>("video") ?: false))
                            result.success(null)
                        }
                        "stop" -> {stopService(Intent(this, CallForegroundService::class.java)); result.success(null)}
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {result.error("CALL_SERVICE", "Could not start the ongoing call service", null)}
            }
    }
}
