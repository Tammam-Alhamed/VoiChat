package com.voi.chat

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var chatVoiceCapture: ChatVoiceCapture? = null
    private var chatScreenCapture: ChatScreenCapture? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        chatVoiceCapture = ChatVoiceCapture(this, flutterEngine.dartExecutor.binaryMessenger)
        chatScreenCapture = ChatScreenCapture(this, flutterEngine.dartExecutor.binaryMessenger)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            flutterEngine.platformViewsController.registry.registerViewFactory(
                SecureChatThumbnailFactory.viewType, SecureChatThumbnailFactory(),
            )
            flutterEngine.platformViewsController.registry.registerViewFactory(
                SecureChatVideoFactory.viewType,
                SecureChatVideoFactory(flutterEngine.dartExecutor.binaryMessenger),
            )
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.voi.chat/settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openNotificationSettings" -> result.success(openNotificationSettings())
                    else -> result.notImplemented()
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        chatScreenCapture?.close()
        chatScreenCapture = null
        chatVoiceCapture?.close()
        chatVoiceCapture = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun openNotificationSettings(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val notificationSettings = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            if (launchSettings(notificationSettings)) return true
        }

        return launchSettings(
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", packageName, null)
            )
        )
    }

    private fun launchSettings(intent: Intent): Boolean = try {
        startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    } catch (_: SecurityException) {
        false
    }
}
