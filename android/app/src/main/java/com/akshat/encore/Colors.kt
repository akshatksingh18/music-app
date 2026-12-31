package com.akshat.encore

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import java.net.HttpURLConnection
import java.net.URL
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** The iPhone app's colours. */
object Look {
    val accent = Color(0xFF36D3B0)
    val page = Color(0xFF121212)
    val surface = Color(0xFF2A2A2A)
    val raised = Color(0xFF383838)
    val sheet = Color(0xFF1B1B1B)
    val chip = Color(0x1FFFFFFF)
    val dim = Color(0x99EBEBF5)
    val onTile = Color(0xD1FFFFFF)
    val warn = Color(0xFFFF6B6B)
}

/** Vivid colours taken from artwork, a port of `TileColor.swift`. */
object Hues {
    private val byName = doubleArrayOf(192.0, 8.0, 150.0, 345.0, 250.0, 28.0, 205.0, 335.0, 20.0, 300.0, 168.0, 214.0)

    fun band(name: String, palette: Int): Int = name.codePoints().toArray().fold(0) { sum, code -> (sum * 31 + code) and 0xFFFF } % palette
    fun named(name: String) = byName[band(name, byName.size)]

    /** The hue covering most of a picture; null for a grey one. */
    fun of(picture: Bitmap): Double? {
        val small = Bitmap.createScaledBitmap(picture, 24, 24, true)
        val pixels = IntArray(24 * 24)
        small.getPixels(pixels, 0, 24, 0, 0, 24, 24)
        return of(pixels)
    }

    fun of(pixels: IntArray): Double? {
        val bins = 24
        val weight = DoubleArray(bins); val across = DoubleArray(bins); val up = DoubleArray(bins)
        var total = 0.0
        for (pixel in pixels) {
            val red = (pixel shr 16 and 255) / 255.0; val green = (pixel shr 8 and 255) / 255.0; val blue = (pixel and 255) / 255.0
            val strongest = max(red, max(green, blue)); val spread = strongest - min(red, min(green, blue))
            if (spread < 0.08) continue
            val hue = wrapped(when (strongest) {
                red -> 60 * (green - blue) / spread
                green -> 60 * (blue - red) / spread + 120
                else -> 60 * (red - green) / spread + 240
            })
            val bin = min((hue / 360 * bins).toInt(), bins - 1)
            weight[bin] += spread; across[bin] += spread * cos(hue * PI / 180); up[bin] += spread * sin(hue * PI / 180); total += spread
        }
        if (total / max(pixels.size, 1) < 0.02) return null
        fun around(values: DoubleArray, bin: Int) = values[(bin + bins - 1) % bins] + values[bin] + values[(bin + 1) % bins]
        val best = (0 until bins).maxByOrNull { around(weight, it) } ?: 0
        return wrapped(atan2(around(up, best), around(across, best)) * 180 / PI)
    }

    /** The painted colour of a hue, dark enough for white text. */
    fun paint(hue: Double, darker: Double = 0.0): Color {
        var light = 0.36 - darker
        var color = rgb(wrapped(hue), light)
        while (1.05 / (luminance(color) + 0.05) < 4.5 && light > 0.05) { light -= 0.01; color = rgb(wrapped(hue), light) }
        return Color(color[0].toFloat(), color[1].toFloat(), color[2].toFloat())
    }

    fun tile(hue: Double) = Brush.linearGradient(listOf(paint(hue), paint(hue - 24, 0.07)), Offset.Zero, Offset.Infinite)

    /** A muted shade for the mini player and the player's page. */
    fun card(hue: Double): Color = Color(androidx.core.graphics.ColorUtils.HSLToColor(floatArrayOf(hue.toFloat(), 0.52f, 0.29f)))

    private fun wrapped(degrees: Double) = ((degrees % 360) + 360) % 360
    private fun rgb(hue: Double, light: Double) = doubleArrayOf(0.0, 8.0, 4.0).map { offset ->
        val place = (offset + hue / 30) % 12
        light - 0.76 * min(light, 1 - light) * max(-1.0, minOf(place - 3, 9 - place, 1.0))
    }.toDoubleArray()
    private fun luminance(color: DoubleArray): Double {
        fun linear(part: Double) = if (part <= 0.04045) part / 12.92 else ((part + 0.055) / 1.055).pow(2.4)
        return 0.2126 * linear(color[0]) + 0.7152 * linear(color[1]) + 0.0722 * linear(color[2])
    }
}

/** Covers, kept in memory and in the phone's cache. */
object Pictures {
    private val memory = object : LruCache<String, Bitmap>(48 * 1024 * 1024) {
        override fun sizeOf(key: String, value: Bitmap) = value.byteCount
    }
    private val hues = HashMap<String, Double?>()
    private val turn = kotlinx.coroutines.sync.Semaphore(8)

    fun ready(url: String?, size: Int): Bitmap? = url?.let { memory.get("$size|$it") }

    suspend fun load(url: String, size: Int): Bitmap? = ready(url, size) ?: withContext(Dispatchers.IO) {
        turn.acquire()
        try {
            val connection = URL(url).openConnection() as HttpURLConnection
            connection.connectTimeout = 10_000
            connection.readTimeout = 10_000
            val bytes = connection.inputStream.use { it.readBytes() }
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
            val options = BitmapFactory.Options()
            options.inSampleSize = max(1, Integer.highestOneBit(max(1, min(bounds.outWidth, bounds.outHeight) / max(size, 1))))
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)?.also { memory.put("$size|$url", it) }
        } catch (_: java.io.IOException) {
            null
        } finally {
            turn.release()
        }
    }

    fun knownHue(url: String?): Double? = hues[url]
    suspend fun hue(url: String): Double? {
        if (hues.containsKey(url)) return hues[url]
        val picture = load(url, 128) ?: return null
        return withContext(Dispatchers.Default) { Hues.of(picture) }.also { hues[url] = it }
    }
}

/** The hue of a cover, or the name's until it is known or when the cover is grey. */
@Composable
fun hueOf(url: String?, name: String): Double {
    var hue by remember(url) { mutableStateOf(Pictures.knownHue(url)) }
    LaunchedEffect(url) { if (url != null) hue = Pictures.hue(url) }
    return hue ?: Hues.named(name)
}
