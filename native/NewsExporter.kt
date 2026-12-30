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
import androidx.media3.common.util.Size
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
    private var lastClip: Uri? = null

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
        val presentation = Presentation.createForWidthAndHeight(w, h,
            if (a["fit"] == true) Presentation.LAYOUT_SCALE_TO_FIT
            else Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP)
        val graphics = OverlayEffect(ImmutableList.copyOf(listOfNotNull<TextureOverlay>(
            fixed,
            Ticker(w, a["ticker"] as String),
            if (style(a) == 0) null else Badge(badge(a["label"] as String, color))
        )))
        val clip = a["clip"] == true
        fun item(path: String, effects: List<androidx.media3.common.Effect>, mute: Boolean): EditedMediaItem {
            val media = MediaItem.Builder().setUri(Uri.fromFile(File(path)))
            if (clip) media.setClippingConfiguration(
                MediaItem.ClippingConfiguration.Builder().setEndPositionMs(5000).build()
            )
            return EditedMediaItem.Builder(media.build())
                .setRemoveAudio(mute)
                .setEffects(Effects(emptyList(), effects)).build()
        }
        val pip = a["pip"] as String?
        val single = item(a["video"] as String,
            if (pip == null) listOf(presentation, graphics) else listOf(presentation), false)
        val composition = if (pip == null) null else {
            val box = pipBox(w, h)
            val small = item(pip, listOf(Presentation.createForWidthAndHeight(
                box.width().toInt(), box.height().toInt(), Presentation.LAYOUT_SCALE_TO_FIT_WITH_CROP
            )), a["pipSound"] == false)
            // The first sequence is drawn on top. It loops until the main video ends.
            Composition.Builder(
                EditedMediaItemSequence(listOf(small), true),
                EditedMediaItemSequence(listOf(single), false)
            )
                .setVideoCompositorSettings(object : VideoCompositorSettings {
                    override fun getOutputSize(inputSizes: List<Size>) = Size(w, h)
                    override fun getOverlaySettings(inputId: Int, presentationTimeUs: Long): OverlaySettings {
                        val builder = OverlaySettings.Builder()
                        if (inputId == 0) builder
                            .setBackgroundFrameAnchor(2 * box.right / w - 1, 1 - 2 * box.bottom / h)
                            .setOverlayFrameAnchor(1f, -1f)
                        return builder.build()
                    }
                })
                .setEffects(Effects(emptyList(), listOf(graphics)))
                .build()
        }
        val file = File(context.cacheDir, "${if (clip) "preview" else "news"}_${System.currentTimeMillis()}.mp4")
        val t = Transformer.Builder(context)
            .setVideoMimeType(MimeTypes.VIDEO_H264)
            .setAudioMimeType(MimeTypes.AUDIO_AAC)
            .addListener(object : Transformer.Listener {
                override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                    try {
                        val saved = save(file)
                        if (clip) {
                            // Keep only the newest preview clip in the gallery
                            lastClip?.let { context.contentResolver.delete(it, null, null) }
                            lastClip = Uri.parse(saved)
                        }
                        finish(saved)
                    } catch (e: Exception) { fail(e.message) }
                }
                override fun onError(composition: Composition, exportResult: ExportResult, e: ExportException) =
                    fail(e.message)
            }).build()
        if (composition == null) t.start(single, file.absolutePath)
        else t.start(composition, file.absolutePath)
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
                val sx = w.toFloat() / source.width
                val sy = h.toFloat() / source.height
                val scale = if (a["fit"] == true) minOf(sx, sy) else maxOf(sx, sy)
                val dw = source.width * scale
                val dh = source.height * scale
                c.drawBitmap(source, null, RectF((w - dw) / 2, (h - dh) / 2, (w + dw) / 2, (h + dh) / 2), Paint(Paint.FILTER_BITMAP_FLAG))
                (a["pip"] as String?)?.let { path ->
                    val second = MediaMetadataRetriever()
                    try {
                        second.setDataSource(path)
                        second.getFrameAtTime(0)?.let {
                            val box = pipBox(w, h)
                            val ratio = box.width() / box.height()
                            val cw = minOf(it.width.toFloat(), it.height * ratio).toInt()
                            val ch = minOf(it.height.toFloat(), it.width / ratio).toInt()
                            val x = (it.width - cw) / 2
                            val y = (it.height - ch) / 2
                            c.drawBitmap(it, Rect(x, y, x + cw, y + ch), box, Paint(Paint.FILTER_BITMAP_FLAG))
                        }
                    } finally {
                        second.release()
                    }
                }
                c.drawBitmap(frameBitmap(w, h, (a["color"] as Number).toInt(), a), 0f, 0f, null)
                val strip = Paint().apply { color = Color.rgb(20, 20, 20) }
                c.drawRect(0f, h - 100f, w.toFloat(), h.toFloat(), strip)
                c.drawText(a["ticker"] as String, 30f, h - 32f, textPaint(52f))
                if (style(a) != 0) {
                    c.drawBitmap(badge(a["label"] as String, (a["color"] as Number).toInt()), w * 0.025f, h * 0.035f, null)
                }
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

    // Right side, above the lower graphics
    private fun pipBox(w: Int, h: Int): RectF {
        val bw = if (h > w) 420f else 520f
        val bh = if (h > w) 560f else 292f
        return RectF(w - 40f - bw, h - 460f - bh, w - 40f, h - 460f)
    }

    private fun style(a: Map<*, *>) = (a["style"] as Number?)?.toInt() ?: 0

    private fun badge(label: String, color: Int): Bitmap {
        val p = textPaint(46f)
        val bitmap = Bitmap.createBitmap(p.measureText(label).toInt() + 60, 80, Bitmap.Config.ARGB_8888)
        bitmap.eraseColor(color)
        Canvas(bitmap).drawText(label, 30f, 56f, p)
        return bitmap
    }

    // Label that pulses twice a second
    private class Badge(private val bitmap: Bitmap) : BitmapOverlay() {
        override fun getBitmap(presentationTimeUs: Long) = bitmap
        override fun getOverlaySettings(presentationTimeUs: Long): OverlaySettings =
            OverlaySettings.Builder()
                .setBackgroundFrameAnchor(-0.95f, 0.93f)
                .setOverlayFrameAnchor(-1f, 1f)
                .setAlphaScale(if ((presentationTimeUs / 500_000) % 2 == 0L) 1f else 0.55f)
                .build()
    }

    // Banner, headline, reporter line and logo: drawn once
    private fun frameBitmap(w: Int, h: Int, brand: Int, a: Map<*, *>): Bitmap {
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = Canvas(bitmap)
        val fill = Paint()
        val top = h - 420f
        fun band(y: Float, height: Float, color: Int) { fill.color = color; c.drawRect(0f, y, w.toFloat(), y + height, fill) }
        // Shrinks long text down to min before cutting it
        fun line(s: String, y: Float, size: Float, min: Float = size) {
            val p = textPaint(size)
            while (p.textSize > min && p.measureText(s) > w - 60f) p.textSize -= 2f
            val cut = TextUtils.ellipsize(s, p, w - 60f, TextUtils.TruncateAt.END).toString()
            c.drawText(cut, 30f, y, p)
        }
        val who = listOf(a["reporter"], a["location"]).filter { (it as String).isNotBlank() }.joinToString(" • ")
        when (style(a)) {
            1 -> { // Compact
                band(h - 250f, 150f, Color.argb(210, 15, 15, 20))
                fill.color = brand
                c.drawRect(0f, h - 250f, 14f, h - 100f, fill)
                line(a["headline"] as String, h - 180f, 54f, 36f)
                line("${a["channel"]}  $who", h - 122f, 34f, 24f)
            }
            2 -> { // Headline on top
                band(300f, 120f, brand)
                line(a["headline"] as String, 382f, 58f, 34f)
                band(h - 180f, 80f, Color.argb(215, 15, 15, 20))
                line("${a["channel"]}  $who", h - 128f, 36f, 24f)
            }
            else -> {
                band(top, 90f, brand)
                line("${a["label"]}  |  ${a["channel"]}", top + 62, 48f)
                band(top + 90, 140f, Color.argb(225, 15, 15, 20))
                val headline = a["headline"] as String
                if (textPaint(64f).measureText(headline) <= w - 60f) {
                    line(headline, top + 180, 64f)
                } else {
                    var n = textPaint(48f).breakText(headline, true, w - 60f, null)
                    val space = headline.lastIndexOf(' ', n)
                    if (n < headline.length && space > 0) n = space
                    line(headline.substring(0, n), top + 148, 48f)
                    line(headline.substring(n).trim(), top + 208, 48f)
                }
                band(top + 230, 70f, Color.argb(200, 40, 40, 50))
                line(listOf(a["reporter"], a["location"]).filter { (it as String).isNotBlank() }.joinToString(" • "), top + 278, 38f, 26f)
            }
        }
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
