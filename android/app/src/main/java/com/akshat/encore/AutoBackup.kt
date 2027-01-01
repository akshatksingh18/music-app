package com.akshat.encore

import android.net.Uri
import android.provider.DocumentsContract
import androidx.compose.runtime.*
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.temporal.ChronoUnit
import kotlinx.coroutines.*

/** A daily copy of the library in a folder picked once, made when the app goes to the background. */
object AutoBackup {
    var folder by mutableStateOf(Encore.prefs.getString("backupFolder", null)); private set
    var last by mutableStateOf(Encore.prefs.getString("backupDay", null)); private set
    fun choose() = Files.folder { uri ->
        runCatching { Encore.app.contentResolver.takePersistableUriPermission(uri, android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION or android.content.Intent.FLAG_GRANT_WRITE_URI_PERMISSION) }
        folder = uri.toString(); last = null
        Encore.prefs.edit().putString("backupFolder", folder).remove("backupDay").remove("backupFile").apply()
        run("A copy is in $folderName now, and a fresh one is saved there each day.")
    }
    /** The folder's own name. */
    val folderName: String get() = folder?.let { runCatching { DocumentsContract.getTreeDocumentId(Uri.parse(it)).substringAfterLast(':').substringAfterLast('/') }.getOrNull() }?.ifEmpty { null } ?: "the chosen folder"
    fun stop() { folder = null; Encore.prefs.edit().remove("backupFolder").remove("backupFile").apply() }
    /** [said] when it was asked for by hand. */
    fun run(said: String? = null) {
        val to = folder?.let(Uri::parse) ?: return
        val today = LocalDate.now().toString()
        if (last?.startsWith(today) == true && said == null) return
        Encore.scope.launch {
            val text = Store.backup()
            val kept = Encore.prefs.getString("backupFile", null)?.let(Uri::parse)
            var done = kept != null && Files.write(kept, text)
            if (!done) {
                val made = withContext(Dispatchers.IO) { runCatching { DocumentsContract.createDocument(Encore.app.contentResolver, DocumentsContract.buildDocumentUriUsingTree(to, DocumentsContract.getTreeDocumentId(to)), "application/json", "Encore library backup.json") }.getOrNull() }
                done = made != null && Files.write(made, text)
                if (done) Encore.prefs.edit().putString("backupFile", made.toString()).apply()
            }
            if (done) { last = LocalDateTime.now().truncatedTo(ChronoUnit.MINUTES).toString(); Encore.prefs.edit().putString("backupDay", last).apply(); if (said != null) Notice.show(said) } else Notice.show("The automatic backup was not saved. Pick its folder again in Settings.")
        }
    }
}
