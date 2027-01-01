package com.akshat.encore

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.graphics.*
import android.net.Uri
import android.os.ParcelFileDescriptor
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import java.io.File
import kotlinx.coroutines.*

/** Sharing pictures, text and files from the app. */
object Share {
    private val folder get() = File(Encore.app.cacheDir, "shared").apply { mkdirs() }

    fun text(context: Context, text: String) = context.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text), null))

    fun file(context: Context, name: String, type: String, text: String) { File(folder, name).writeText(text); send(context, name, type) }

    fun picture(context: Context, name: String, make: suspend () -> Bitmap) {
        Encore.scope.launch {
            val picture = make()
            val file = name.replace(Regex("[^\\p{L}\\p{N} ]"), "").trim().take(40).ifEmpty { "Encore" } + ".png"
            withContext(Dispatchers.IO) { File(folder, file).outputStream().use { picture.compress(Bitmap.CompressFormat.PNG, 100, it) } }
            send(context, file, "image/png")
        }
    }

    private fun send(context: Context, name: String, type: String) {
        val uri = Uri.Builder().scheme("content").authority("com.akshat.encore.shared").appendPath(name).build()
        val intent = Intent(Intent.ACTION_SEND).setType(type).putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        intent.clipData = android.content.ClipData.newRawUri(null, uri)
        context.startActivity(Intent.createChooser(intent, null).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
    }

    fun open(name: String): ParcelFileDescriptor = ParcelFileDescriptor.open(File(folder, File(name).name), ParcelFileDescriptor.MODE_READ_ONLY)

    /** A card with a cover, a title and lines (lyrics or numbers) in the cover's colour. */
    suspend fun card(item: Item?, lines: List<String>, title: String, detail: String, hue: Double): Bitmap {
        val cover = item?.artwork(600)?.let { Pictures.load(it, 600) }
        return withContext(Dispatchers.Default) {
            val pad = 80; val wide = 1080 - pad * 2
            fun words(text: String, size: Float, bold: Boolean, alpha: Int = 255, width: Int = wide) = StaticLayout.Builder.obtain(text, 0, text.length, TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb(alpha, 255, 255, 255); textSize = size; typeface = Typeface.create(Typeface.DEFAULT, if (bold) Typeface.BOLD else Typeface.NORMAL)
            }, width).setAlignment(Layout.Alignment.ALIGN_NORMAL).setLineSpacing(8f, 1f).build()
            val big = lines.isEmpty()
            val body = lines.map { words(it, 58f, true) }
            val side = if (big) wide else 150
            val name = words(title, if (big) 62f else 40f, true, width = if (big) wide else wide - side - 36); val under = words(detail, if (big) 42f else 34f, false, 200, if (big) wide else wide - side - 36)
            val height = pad + side + (if (big) 50 + name.height + 14 + under.height else 60 + body.sumOf { it.height + 26 }) + 40 + 50 + pad
            val picture = Bitmap.createBitmap(1080, height, Bitmap.Config.ARGB_8888); val canvas = Canvas(picture)
            val color = Hues.card(hue); val tone = Color.rgb((color.red * 255).toInt(), (color.green * 255).toInt(), (color.blue * 255).toInt())
            canvas.drawPaint(Paint().apply { shader = LinearGradient(0f, 0f, 0f, height.toFloat(), tone, androidx.core.graphics.ColorUtils.blendARGB(tone, Color.BLACK, 0.55f), Shader.TileMode.CLAMP) })
            val frame = RectF(pad.toFloat(), pad.toFloat(), (pad + side).toFloat(), (pad + side).toFloat())
            if (cover != null) {
                canvas.save(); canvas.clipPath(Path().apply { addRoundRect(frame, 16f, 16f, Path.Direction.CW) }); canvas.drawBitmap(cover, null, frame, Paint(Paint.FILTER_BITMAP_FLAG)); canvas.restore()
            }
            fun put(text: StaticLayout, x: Int, y: Int) { canvas.save(); canvas.translate(x.toFloat(), y.toFloat()); text.draw(canvas); canvas.restore() }
            if (big) { put(name, pad, pad + side + 50); put(under, pad, pad + side + 64 + name.height) }
            else { put(name, pad + side + 36, pad + 20); put(under, pad + side + 36, pad + 30 + name.height); var y = pad + side + 60; for (line in body) { put(line, pad, y); y += line.height + 26 } }
            put(words("Encore", 32f, true, 170), pad, height - pad - 40)
            picture
        }
    }

    class Line(val text: String, val size: Float, val above: Int = 9, val bold: Boolean = true, val accent: Boolean = false, val alpha: Int = 255, val lines: Int = 1)

    /** A black card with a teal edge and lines of text: a year, or an artist's. */
    fun poster(lines: List<Line>): Bitmap {
        val picture = Bitmap.createBitmap(1080, 1590, Bitmap.Config.ARGB_8888); val canvas = Canvas(picture); val pad = 72f
        val frame = RectF(3f, 3f, 1077f, 1587f); val teal = Color.rgb(54, 211, 176)
        canvas.drawRoundRect(frame, 60f, 60f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.BLACK })
        canvas.drawRoundRect(frame, 60f, 60f, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = teal; alpha = 153; style = Paint.Style.STROKE; strokeWidth = 6f })
        var y = pad
        for (line in lines) {
            val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { color = if (line.accent) teal else Color.WHITE; alpha = line.alpha; textSize = line.size; typeface = Typeface.create(Typeface.DEFAULT, if (line.bold) Typeface.BOLD else Typeface.NORMAL) }
            val text = StaticLayout.Builder.obtain(line.text, 0, line.text.length, paint, (1080 - pad * 2).toInt()).setMaxLines(line.lines).setEllipsize(android.text.TextUtils.TruncateAt.END).build()
            y += line.above; canvas.save(); canvas.translate(pad, y); text.draw(canvas); canvas.restore(); y += text.height
        }
        return picture
    }

    fun code(code: Array<BooleanArray>): Bitmap = Bitmap.createBitmap((code.size + 8) * 20, (code.size + 8) * 20, Bitmap.Config.ARGB_8888).also { picture ->
        val canvas = Canvas(picture); canvas.drawColor(Color.WHITE)
        for (y in code.indices) for (x in code.indices) if (code[y][x]) canvas.drawRect((x + 4) * 20f, (y + 4) * 20f, (x + 5) * 20f, (y + 5) * 20f, Paint())
    }

    /** The song's link as a code to scan. */
    fun link(item: Item): String = "https://music.youtube.com/" + when {
        item.videoId != null && item.isTrack -> "watch?v=${item.videoId}"
        item.kind == Kind.artist -> "channel/${item.browseId}"
        item.playlistId != null -> "playlist?list=${item.playlistId}"
        else -> "browse/${item.browseId}"
    }
}

/** Hands the app's shared pictures and files, and nothing else, to the app picked in the share sheet. */
class SharedFiles : ContentProvider() {
    override fun onCreate() = true
    override fun getType(uri: Uri) = when (uri.lastPathSegment?.substringAfterLast('.')) { "png" -> "image/png"; "json" -> "application/json"; else -> "text/plain" }
    override fun openFile(uri: Uri, mode: String): ParcelFileDescriptor = Share.open(uri.lastPathSegment ?: "")
    override fun query(uri: Uri, projection: Array<String>?, selection: String?, args: Array<String>?, order: String?) = android.database.MatrixCursor(arrayOf(android.provider.OpenableColumns.DISPLAY_NAME)).apply { addRow(arrayOf(uri.lastPathSegment)) }
    override fun insert(uri: Uri, values: ContentValues?): Uri? = null
    override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<String>?) = 0
    override fun delete(uri: Uri, selection: String?, args: Array<String>?) = 0
}
