package com.akshat.encore

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Shows a message from any thread. */
fun kotlinx.coroutines.CoroutineScope.launchNotice(text: String) { launch { Notice.show(text) } }

/** The short message over the player, with an action such as Undo. */
object Notice {
    data class Message(val text: String, val action: String?, val run: () -> Unit)
    var shown by mutableStateOf<Message?>(null); private set
    private var job: Job? = null
    fun show(text: String, action: String? = null, run: () -> Unit = {}) {
        shown = Message(text, action, run)
        job?.cancel()
        job = Encore.scope.launch { delay(if (action == null) 2200 else 5000); shown = null }
    }
    fun hide() { shown = null }
}
