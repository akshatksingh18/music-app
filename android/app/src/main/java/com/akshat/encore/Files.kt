package com.akshat.encore

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.Base64
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContract
import androidx.activity.result.contract.ActivityResultContracts
import java.io.ByteArrayOutputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** The phone's own file pickers, for whichever screen needs one. */
object Files {
    var host: ComponentActivity? = null
    private var turn = 0

    private fun <I, O> ask(contract: ActivityResultContract<I, O>, input: I, done: (O) -> Unit) {
        val from = host ?: return
        var launcher: androidx.activity.result.ActivityResultLauncher<I>? = null
        launcher = from.activityResultRegistry.register("encore${turn++}", contract) { answer -> launcher?.unregister(); done(answer) }
        runCatching { launcher.launch(input) }.onFailure { launcher.unregister(); Notice.show("This phone has no app for that") }
    }

    fun open(types: Array<String>, done: (Uri) -> Unit) = ask(ActivityResultContracts.OpenDocument(), types) { uri: Uri? -> if (uri != null) done(uri) }
    fun openMany(types: Array<String>, done: (List<Uri>) -> Unit) = ask(ActivityResultContracts.OpenMultipleDocuments(), types) { uris -> if (uris.isNotEmpty()) done(uris) }
    fun folder(done: (Uri) -> Unit) = ask(ActivityResultContracts.OpenDocumentTree(), null) { uri: Uri? -> if (uri != null) done(uri) }
    fun allow(permission: String, done: (Boolean) -> Unit) = ask(ActivityResultContracts.RequestPermission(), permission, done)

    fun save(name: String, type: String, saved: String, done: () -> Unit = {}, text: () -> String) = ask(ActivityResultContracts.CreateDocument(type), name) { uri: Uri? ->
        if (uri != null) Encore.scope.launch { if (write(uri, text())) { done(); Notice.show(saved) } else Notice.show("The file was not saved") }
    }

    suspend fun write(to: Uri, text: String) = withContext(Dispatchers.IO) { runCatching { Encore.app.contentResolver.openOutputStream(to, "wt")!!.use { it.write(text.toByteArray()) } }.isSuccess }
    suspend fun read(from: Uri): String? = withContext(Dispatchers.IO) { runCatching { Encore.app.contentResolver.openInputStream(from)!!.use { it.readBytes().decodeToString() } }.getOrNull() }

    /** A photo as a playlist's cover: a square of 600, small enough for the library file. */
    fun cover(from: Uri): String? = runCatching {
        val bytes = Encore.app.contentResolver.openInputStream(from)!!.use { it.readBytes() }
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        val whole = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = (minOf(bounds.outWidth, bounds.outHeight) / 600).coerceAtLeast(1) })!!
        val side = minOf(whole.width, whole.height)
        val square = Bitmap.createScaledBitmap(Bitmap.createBitmap(whole, (whole.width - side) / 2, (whole.height - side) / 2, side, side), 600, 600, true)
        Base64.encodeToString(ByteArrayOutputStream().also { square.compress(Bitmap.CompressFormat.JPEG, 80, it) }.toByteArray(), Base64.NO_WRAP)
    }.getOrNull()
}
