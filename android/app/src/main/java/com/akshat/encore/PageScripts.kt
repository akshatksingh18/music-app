package com.akshat.encore

import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * Newer tested page scripts from this repository's `web-scripts` branch, as in the iPhone app: looked for
 * at most every six hours, kept only when every file matches its SHA-256, used from the next launch.
 */
object PageScripts {
    private const val SOURCE = "https://raw.githubusercontent.com/akshatksingh18/music-app/web-scripts/"
    private const val MOST = 500_000
    private val folder get() = File(Encore.app.filesDir, "scripts")
    private val build get() = Encore.app.resources.getInteger(R.integer.scripts_build)
    private val api by lazy { own("scripts-api.txt").decodeToString().trim().toIntOrNull() ?: 0 }
    private fun own(name: String) = Encore.app.assets.open(name).use { it.readBytes() }
    private val bundled by lazy { Encore.app.assets.list("")!!.filter { it != "android.js" && it.endsWith(".js") || it == "blocklist.json" }.associateWith { hash(own(it)) } }
    private fun hash(bytes: ByteArray) = MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }
    private val on get() = Encore.prefs.getBoolean("updatePageScripts", true)

    /** The update in use since launch: its build, and the files it changes. */
    private val kept: Pair<Int, Map<String, String>>? by lazy {
        if (!on) return@lazy null
        val manifest = runCatching { JSONObject(File(folder, "manifest.json").readText()) }.getOrNull() ?: return@lazy null
        if (manifest.optInt("build") <= build) { folder.deleteRecursively(); return@lazy null }
        val files = files(manifest) ?: return@lazy null
        val texts = files.filter { bundled[it.key] != it.value }.mapValues { (name, wanted) -> runCatching { File(folder, name).readBytes() }.getOrNull()?.takeIf { hash(it) == wanted }?.decodeToString() ?: return@lazy null }
        manifest.optInt("build") to texts
    }

    /** The manifest's files when it fits this app: its script format and exactly its files. */
    private fun files(manifest: JSONObject): Map<String, String>? {
        val files = manifest.obj("files") ?: return null
        val all = files.keys().asSequence().associateWith { files.optString(it) }
        return all.takeIf { manifest.optInt("api", -1) == api && it.keys == bundled.keys && it.values.all { one -> Regex("[0-9a-f]{64}").matches(one) } }
    }

    fun text(name: String): String? = kept?.second?.get(name)
    val summary: String get() = kept?.let { "Updated to build ${it.first}" } ?: "The app's own (build $build)"
    fun forget() { folder.deleteRecursively(); Encore.prefs.edit().remove("scriptsChecked").apply() }

    suspend fun look() {
        val now = System.currentTimeMillis()
        if (!on || now - Encore.prefs.getLong("scriptsChecked", 0) < 6 * 3600_000L) return
        withContext(Dispatchers.IO) {
            runCatching {
                val list = fetch("manifest.json"); val manifest = JSONObject(list.decodeToString())
                Encore.prefs.edit().putLong("scriptsChecked", now).apply()
                val have = runCatching { JSONObject(File(folder, "manifest.json").readText()).optInt("build") }.getOrDefault(0)
                if (manifest.optInt("build") <= maxOf(build, have)) return@runCatching
                val files = files(manifest) ?: return@runCatching
                val next = File(Encore.app.filesDir, "scripts.next").apply { deleteRecursively(); mkdirs() }
                for ((name, wanted) in files) if (bundled[name] != wanted) { val bytes = fetch(name); check(hash(bytes) == wanted) { "$name did not match" }; File(next, name).writeBytes(bytes) }
                File(next, "manifest.json").writeBytes(list)
                folder.deleteRecursively(); next.renameTo(folder)
            }
        }
    }

    private fun fetch(name: String): ByteArray {
        val connection = URL(SOURCE + name).openConnection() as HttpURLConnection
        connection.connectTimeout = 20_000; connection.readTimeout = 20_000; connection.useCaches = false
        check(connection.responseCode == 200)
        return connection.inputStream.use { it.readNBytes2(MOST + 1) }.also { check(it.size <= MOST) }
    }

    private fun java.io.InputStream.readNBytes2(most: Int): ByteArray {
        val out = java.io.ByteArrayOutputStream(); val part = ByteArray(16_384)
        while (out.size() < most) { val count = read(part); if (count < 0) break; out.write(part, 0, count) }
        return out.toByteArray()
    }
}
