package com.voi.chat

import android.content.Context
import android.media.MediaRecorder
import android.os.Build
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

internal class ChatVoiceCapture(context: Context, messenger: BinaryMessenger) {
    private val appContext = context.applicationContext
    private val worker = Executors.newSingleThreadExecutor()
    private val channel = MethodChannel(messenger, "com.voi.chat/chat_voice")
    private val fileName = Regex("voice_[0-9]+\\.m4a")
    private var capture: Capture? = null

    private data class Capture(val file: File, val recorder: MediaRecorder)

    init {
        channel.setMethodCallHandler { call, result ->
            val method = call.method
            val name = call.argument<String>("name")
            if (name == null || !fileName.matches(name)) {
                result.error("invalid_capture", null, null)
            } else {
                worker.execute {
                    try {
                        when (method) {
                            "start" -> {
                                start(name)
                                result.success(null)
                            }
                            "amplitude" -> result.success(find(name)?.recorder?.maxAmplitude ?: 0)
                            "stop" -> result.success(finish(name, discard = false))
                            "discard" -> result.success(finish(name, discard = true))
                            else -> result.notImplemented()
                        }
                    } catch (_: Exception) {
                        result.error("voice_capture_failed", null, null)
                    }
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun start(name: String) {
        check(capture == null)
        val file = File(appContext.cacheDir, name)
        val recorder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            MediaRecorder(appContext)
        } else {
            MediaRecorder()
        }
        try {
            recorder.setAudioSource(MediaRecorder.AudioSource.MIC)
            recorder.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            recorder.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            recorder.setAudioChannels(1)
            recorder.setAudioSamplingRate(44100)
            recorder.setAudioEncodingBitRate(128000)
            recorder.setOutputFile(file.path)
            recorder.prepare()
            recorder.start()
            capture = Capture(file, recorder)
        } catch (error: Exception) {
            try {
                recorder.release()
            } finally {
                file.delete()
            }
            throw error
        }
    }

    private fun find(name: String): Capture? = capture?.takeIf { it.file.name == name }

    private fun finish(name: String, discard: Boolean): String? {
        val active = find(name) ?: return null
        capture = null
        var saved = false
        try {
            // Only a recording the user wants to keep needs a finalized file.
            if (!discard) {
                active.recorder.stop()
                saved = true
            }
        } finally {
            try {
                active.recorder.release()
            } finally {
                if (!saved) active.file.delete()
            }
        }
        return if (saved) active.file.path else null
    }

    fun close() {
        channel.setMethodCallHandler(null)
        worker.execute {
            capture?.let { runCatching { finish(it.file.name, discard = true) } }
        }
        worker.shutdown()
    }
}
