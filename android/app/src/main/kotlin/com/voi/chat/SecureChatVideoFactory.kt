package com.voi.chat

import android.annotation.TargetApi
import android.content.Context
import android.graphics.PixelFormat
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.IOException

@TargetApi(Build.VERSION_CODES.P)
internal class SecureChatVideoFactory(private val messenger: BinaryMessenger) :
    PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    companion object {
        const val viewType = "com.voi.chat/secure_video"
        private const val startupProgressMs = 150
        private const val startupCheckIntervalMs = 150L
    }

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val parameters = args as Map<*, *>
        return SecureVideo(
            context,
            parameters["url"] as String,
            parameters["visible"] == true,
            MethodChannel(messenger, "$viewType/$viewId"),
        )
    }

    private class SecureVideo(
        context: Context,
        url: String,
        private var visible: Boolean,
        private val channel: MethodChannel,
    ) : PlatformView, SurfaceHolder.Callback {
        private val surface = SurfaceView(context).apply {
            setSecure(true)
            holder.setFormat(PixelFormat.TRANSLUCENT)
            holder.addCallback(this@SecureVideo)
        }
        private val player = MediaPlayer()
        private val mainHandler = Handler(Looper.getMainLooper())
        private val startupCheck = Runnable(::checkStartupProgress)
        private var surfaceReady = false
        private var prepared = false
        private var playRequested = true
        private var seeking = false
        private var released = false
        private var readyForDisplay = false
        private var startupPosition: Int? = null

        init {
            channel.setMethodCallHandler { call, result ->
                try {
                    if (released) {
                        result.success(null)
                    } else {
                        when (call.method) {
                            "setVisible" -> {
                                visible = call.arguments == true
                                syncPlayback()
                                result.success(null)
                            }
                            "play", "pause" -> {
                                playRequested = call.method == "play"
                                syncPlayback()
                                result.success(null)
                            }
                            "pauseForViewer" -> {
                                playRequested = false
                                syncPlayback()
                                result.success(if (prepared) player.currentPosition else 0)
                            }
                            "restore" -> {
                                val arguments = call.arguments as Map<*, *>
                                playRequested = arguments["playing"] == true
                                val position = (arguments["position"] as Number).toLong()
                                if (prepared && position != player.currentPosition.toLong()) {
                                    seeking = true
                                    syncPlayback()
                                    player.seekTo(position, MediaPlayer.SEEK_CLOSEST)
                                } else {
                                    syncPlayback()
                                }
                                result.success(null)
                            }
                            else -> result.notImplemented()
                        }
                    }
                } catch (_: IllegalStateException) {
                    fail()
                    result.success(null)
                }
            }
            try {
                player.setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MOVIE)
                        .build(),
                )
                player.setOnPreparedListener {
                    if (released) return@setOnPreparedListener
                    prepared = true
                    player.setVideoScalingMode(MediaPlayer.VIDEO_SCALING_MODE_SCALE_TO_FIT_WITH_CROPPING)
                    syncPlayback()
                }
                player.setOnCompletionListener {
                    markReadyForDisplay()
                    playRequested = false
                    publishPlayback(false)
                }
                player.setOnSeekCompleteListener {
                    seeking = false
                    syncPlayback()
                }
                player.setOnInfoListener { _, event, _ ->
                    val firstFrame = event == MediaPlayer.MEDIA_INFO_VIDEO_RENDERING_START
                    if (firstFrame) markReadyForDisplay()
                    firstFrame
                }
                player.setOnErrorListener { _, _, _ ->
                    fail()
                    true
                }
                player.setDataSource(url)
                player.prepareAsync()
            } catch (_: IOException) {
                fail()
            } catch (_: IllegalArgumentException) {
                fail()
            } catch (_: SecurityException) {
                fail()
            } catch (_: IllegalStateException) {
                fail()
            }
        }

        override fun getView(): View = surface

        override fun surfaceCreated(holder: SurfaceHolder) {
            if (released) return
            try {
                player.setDisplay(holder)
                surfaceReady = true
                syncPlayback()
            } catch (_: IllegalStateException) {
                fail()
            }
        }

        override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) = Unit

        override fun surfaceDestroyed(holder: SurfaceHolder) {
            if (released) return
            surfaceReady = false
            syncPlayback()
            if (!released) player.setDisplay(null)
        }

        private fun syncPlayback() {
            if (released || !prepared) return
            val shouldPlay = surfaceReady && visible && playRequested && !seeking
            try {
                if (shouldPlay && !player.isPlaying) player.start()
                if (!shouldPlay && player.isPlaying) player.pause()
                if (shouldPlay) {
                    if (!readyForDisplay && startupPosition == null) {
                        startupPosition = player.currentPosition
                        mainHandler.postDelayed(startupCheck, startupCheckIntervalMs)
                    }
                } else {
                    stopStartupCheck()
                }
                publishPlayback(shouldPlay)
            } catch (_: IllegalStateException) {
                fail()
            }
        }

        private fun checkStartupProgress() {
            val start = startupPosition ?: return
            try {
                // Some players advance without delivering the first-frame callback.
                if (player.currentPosition - start >= startupProgressMs) {
                    markReadyForDisplay()
                } else {
                    mainHandler.postDelayed(startupCheck, startupCheckIntervalMs)
                }
            } catch (_: IllegalStateException) {
                fail()
            }
        }

        private fun stopStartupCheck() {
            startupPosition = null
            mainHandler.removeCallbacks(startupCheck)
        }

        private fun markReadyForDisplay() {
            if (released || readyForDisplay) return
            readyForDisplay = true
            stopStartupCheck()
            channel.invokeMethod("readyForDisplay", null)
        }

        private fun publishPlayback(playing: Boolean) {
            channel.invokeMethod("playback", playing)
        }

        private fun fail() {
            if (released) return
            dispose()
            channel.invokeMethod("playbackError", null)
        }

        override fun dispose() {
            if (released) return
            released = true
            stopStartupCheck()
            surface.holder.removeCallback(this)
            channel.setMethodCallHandler(null)
            player.release()
        }
    }
}
