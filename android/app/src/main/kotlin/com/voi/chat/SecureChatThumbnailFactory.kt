package com.voi.chat

import android.annotation.TargetApi
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.ImageDecoder
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.PorterDuff
import android.graphics.RectF
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors
import java.util.concurrent.Future
import kotlin.math.max
import kotlin.math.roundToInt

@TargetApi(Build.VERSION_CODES.P)
internal class SecureChatThumbnailFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    companion object {
        const val viewType = "com.voi.chat/secure_thumbnail"
        private val decodeExecutor = Executors.newFixedThreadPool(2)
    }

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = args as Map<*, *>
        val file = File(params["path"] as String)
        val radius = (params["radius"] as Number).toFloat()
        return Thumbnail(
            context,
            file,
            radius * context.resources.displayMetrics.density,
            aboveVideo = params["aboveVideo"] == true,
        )
    }

    private class Thumbnail(
        context: Context,
        private val file: File,
        private val radius: Float,
        aboveVideo: Boolean,
    ) : PlatformView, SurfaceHolder.Callback {
        private val main = Handler(Looper.getMainLooper())
        private val surface = SurfaceView(context).apply {
            setSecure(true)
            if (aboveVideo) setZOrderMediaOverlay(true)
            holder.setFormat(PixelFormat.TRANSLUCENT)
            holder.addCallback(this@Thumbnail)
        }
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        private var decode: Future<*>? = null
        private var bitmap: Bitmap? = null
        private var disposed = false

        override fun getView(): View = surface

        override fun surfaceCreated(holder: SurfaceHolder) = Unit

        override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {
            if (width <= 0 || height <= 0) return
            if (decode == null && bitmap == null) {
                val maxSide = max(width, height) * 2
                decode = decodeExecutor.submit {
                    val image = decodeThumbnail(maxSide)
                    main.post {
                        if (disposed) {
                            image?.recycle()
                        } else {
                            bitmap = image
                            drawThumbnail()
                        }
                    }
                }
            }
            drawThumbnail()
        }

        override fun surfaceDestroyed(holder: SurfaceHolder) = Unit

        private fun decodeThumbnail(maxSide: Int): Bitmap? = try {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(file)) { decoder, info, _ ->
                val size = info.size
                val scale = maxSide.toFloat() / max(size.width, size.height)
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                if (scale < 1) {
                    decoder.setTargetSize(
                        (size.width * scale).roundToInt().coerceAtLeast(1),
                        (size.height * scale).roundToInt().coerceAtLeast(1),
                    )
                }
            }
        } catch (_: IOException) {
            null
        }

        private fun drawThumbnail() {
            val image = bitmap ?: return
            val holder = surface.holder
            if (!holder.surface.isValid) return
            val canvas = holder.lockCanvas() ?: return
            try {
                val width = canvas.width.toFloat()
                val height = canvas.height.toFloat()
                val scale = max(width / image.width, height / image.height)
                val left = (width - image.width * scale) / 2
                val top = (height - image.height * scale) / 2
                val crop = RectF(left, top, width - left, height - top)
                val clip = Path().apply {
                    addRoundRect(0f, 0f, width, height, radius, radius, Path.Direction.CW)
                }
                canvas.drawColor(Color.TRANSPARENT, PorterDuff.Mode.CLEAR)
                canvas.clipPath(clip)
                canvas.drawBitmap(image, null, crop, paint)
            } finally {
                holder.unlockCanvasAndPost(canvas)
            }
        }

        override fun dispose() {
            disposed = true
            surface.holder.removeCallback(this)
            decode?.cancel(true)
            bitmap?.recycle()
            bitmap = null
        }
    }
}
