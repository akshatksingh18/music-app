package com.akshat.encore

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Shows a message from any thread. */
fun kotlinx.coroutines.CoroutineScope.launchNotice(text: String) { launch { Notice.show(text) } }

/** The short message over the player, with an action such as Undo, and after a quick save Edit too. */
object Notice {
    class Message(val text: String, val action: String?, val edit: (() -> Unit)?, val run: () -> Unit)
    var shown by mutableStateOf<Message?>(null); private set
    private var job: Job? = null
    fun show(text: String, action: String? = null, edit: (() -> Unit)? = null, run: () -> Unit = {}) {
        shown = Message(text, action, edit, run)
        job?.cancel()
        job = Encore.scope.launch { delay(6000); shown = null }
    }
    fun hide() { shown = null }
}
