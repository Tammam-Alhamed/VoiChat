package com.voi.chat

import android.app.Activity
import android.os.Build
import android.view.WindowManager.LayoutParams.FLAG_SECURE
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

internal class ChatScreenCapture(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    private val channel = MethodChannel(messenger, "com.voi.chat/chat_capture")
    private var viewerProtected = false
    private var ownsSecureFlag = false

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "supportsSecureThumbnails", "supportsSecureInlineVideo" -> result.success(
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.P,
                )
                "protectViewer" -> {
                    setViewerProtected(call.arguments == true)
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun close() {
        setViewerProtected(false)
        channel.setMethodCallHandler(null)
    }

    private fun setViewerProtected(value: Boolean) {
        if (viewerProtected == value) return
        viewerProtected = value
        val window = activity.window
        if (value) {
            ownsSecureFlag = (window.attributes.flags and FLAG_SECURE) == 0
            if (ownsSecureFlag) window.addFlags(FLAG_SECURE)
        } else if (ownsSecureFlag) {
            window.clearFlags(FLAG_SECURE)
            ownsSecureFlag = false
        }
    }
}
