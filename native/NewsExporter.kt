package com.mohitkanjolia.reporterstudio

import android.content.ContentValues
import android.content.Context
import android.graphics.*
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.Environment
import android.provider.MediaStore
import android.text.TextPaint
import android.text.TextUtils
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.effect.*
import androidx.media3.transformer.*
import com.google.common.collect.ImmutableList
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File

class NewsExporter(private val context: Context) {
    private var transformer: Transformer? = null
    private var pending: MethodChannel.Result? = null
    private var output: File? = null

    fun start(a: Map<*, *>, result: MethodChannel.Result) {
        if (pending != null) return result.error("busy", "An export is already running", null)
        val portrait = a["portrait"] as Boolean
        val w = if (portrait) 1080 else 1920
        val h = if (portrait) 1920 else 1080
        val color = (a["color"] as Number).toInt()

        val frame = frameBitmap(w, h, color, a)
        val fixed = object : BitmapOverlay() {
            override fun getBitmap(presentationTimeUs: Long) = frame
        }
        val effects = Effects(
            emptyList(),
            listOf(
                Presentation.createForWidthAndHeight(w, h, Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP),
                OverlayEffect(ImmutableList.of<TextureOverlay>(fixed, Ticker(w, a["ticker"] as String)))
            )
        )
        val item = EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(File(a["video"] as String))))
            .setEffects(effects).build()
        val file = File(context.cacheDir, "news_${System.currentTimeMillis()}.mp4")
        val t = Transformer.Builder(context)
            .setVideoMimeType(MimeTypes.VIDEO_H264)
            .setAudioMimeType(MimeTypes.AUDIO_AAC)
            .addListener(object : Transformer.Listener {
                override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                    try { finish(save(file)) } catch (e: Exception) { fail(e.message) }
                }
                override fun onError(composition: Composition, exportResult: ExportResult, e: ExportException) =
                    fail(e.message)
            }).build()
        t.start(item, file.absolutePath)
        transformer = t; output = file; pending = result
    }

    // Still preview: first video frame plus the same graphics used for export
    fun preview(a: Map<*, *>, result: MethodChannel.Result) {
        val main = Handler(Looper.getMainLooper())
        Thread {
            try {
                val portrait = a["portrait"] as Boolean
                val w = if (portrait) 1080 else 1920
                val h = if (portrait) 1920 else 1080
                val retriever = MediaMetadataRetriever()
                val source = try {
                    retriever.setDataSource(a["video"] as String)
                    retriever.getFrameAtTime(0) ?: error("Cannot read video frame")
                } finally {
                    retriever.release()
                }
                val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
                val c = Canvas(out)
                val scale = maxOf(w.toFloat() / source.width, h.toFloat() / source.height)
                val dw = source.width * scale
                val dh = source.height * scale
                c.drawBitmap(source, null, RectF((w - dw) / 2, (h - dh) / 2, (w + dw) / 2, (h + dh) / 2), Paint(Paint.FILTER_BITMAP_FLAG))
                c.drawBitmap(frameBitmap(w, h, (a["color"] as Number).toInt(), a), 0f, 0f, null)
                val strip = Paint().apply { color = Color.rgb(20, 20, 20) }
                c.drawRect(0f, h - 100f, w.toFloat(), h.toFloat(), strip)
                c.drawText(a["ticker"] as String, 30f, h - 32f, textPaint(52f))
                val bytes = ByteArrayOutputStream()
                out.compress(Bitmap.CompressFormat.JPEG, 85, bytes)
                main.post { result.success(bytes.toByteArray()) }
            } catch (e: Exception) {
                main.post { result.error("preview", e.message, null) }
            }
        }.start()
    }

    fun progress(): Int {
        val holder = ProgressHolder()
        val state = transformer?.getProgress(holder)
        return if (state == Transformer.PROGRESS_STATE_AVAILABLE) holder.progress else 0
    }

    fun cancel() {
        if (pending == null) return
        transformer?.cancel()
        fail("Export cancelled")
    }

    private fun finish(uri: String) { pending?.success(uri); clear() }
    private fun fail(message: String?) { pending?.error("export", message, null); clear() }
    private fun clear() { output?.delete(); pending = null; transformer = null }

    private fun save(file: File): String {
        val values = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, file.name)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            put(MediaStore.Video.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MOVIES}/ReporterStudio")
            put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val resolver = context.contentResolver
        val uri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, values)
            ?: error("Could not create gallery entry")
        try {
            resolver.openOutputStream(uri)!!.use { out -> file.inputStream().use { it.copyTo(out) } }
        } catch (e: Exception) {
            resolver.delete(uri, null, null); throw e
        }
        resolver.update(uri, ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }, null, null)
        return uri.toString()
    }

    private fun textPaint(size: Float) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        textSize = size; color = Color.WHITE; typeface = Typeface.DEFAULT_BOLD
    }

    // Banner, headline, reporter line and logo: drawn once
    private fun frameBitmap(w: Int, h: Int, brand: Int, a: Map<*, *>): Bitmap {
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(bitmap)
        val fill = Paint()
        val top = h - 420f
        fun band(y: Float, height: Float, color: Int) { fill.color = color; c.drawRect(0f, y, w.toFloat(), y + height, fill) }
        fun line(s: String, y: Float, size: Float) {
            val p = textPaint(size)
            val cut = TextUtils.ellipsize(s, p, w - 60f, TextUtils.TruncateAt.END).toString()
            c.drawText(cut, 30f, y, p)
        }
        band(top, 90f, brand)
        line("${a["label"]}  |  ${a["channel"]}", top + 62, 48f)
        band(top + 90, 140f, Color.argb(225, 15, 15, 20))
        line(a["headline"] as String, top + 180, 64f)
        band(top + 230, 70f, Color.argb(200, 40, 40, 50))
        line(listOf(a["reporter"], a["location"]).filter { (it as String).isNotBlank() }.joinToString(" • "), top + 278, 38f)
        (a["logo"] as String?)?.let { path ->
            BitmapFactory.decodeFile(path)?.let {
                val scale = 220f / maxOf(it.width, it.height)
                val lw = it.width * scale
                c.drawBitmap(it, null, RectF(w - 40 - lw, 60f, w - 40f, 60 + it.height * scale), Paint(Paint.FILTER_BITMAP_FLAG))
            }
        }
        return bitmap
    }

    private inner class Ticker(private val w: Int, private val text: String) : BitmapOverlay() {
        private val paint = textPaint(52f)
        private val textWidth = paint.measureText(text)
        // Two buffers, so each frame hands Media3 a different bitmap to upload
        private val buffers = Array(2) { Bitmap.createBitmap(w, 100, Bitmap.Config.ARGB_8888) }
        private var index = 0
        private val settings = OverlaySettings.Builder()
            .setBackgroundFrameAnchor(0f, -1f).setOverlayFrameAnchor(0f, -1f).build()

        override fun getBitmap(presentationTimeUs: Long): Bitmap {
            index = 1 - index
            val c = Canvas(buffers[index])
            c.drawColor(Color.rgb(20, 20, 20))
            val x = w - (presentationTimeUs / 1_000_000f * 220f) % (w + textWidth)
            c.drawText(text, x, 68f, paint)
            return buffers[index]
        }

        override fun getOverlaySettings(presentationTimeUs: Long) = settings
    }
}
