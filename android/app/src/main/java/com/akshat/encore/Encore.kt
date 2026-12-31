package com.akshat.encore

import android.app.Application
import android.net.http.HttpResponseCache
import java.io.File
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob

/** The app: one library, one page and one player for as long as it runs. */
class Encore : Application() {
    override fun onCreate() {
        super.onCreate()
        app = this
        runCatching { HttpResponseCache.install(File(cacheDir, "pictures"), 150L * 1024 * 1024) }
        Store.load(filesDir)
        Downloads.load()
        PhoneControls.start()
    }

    companion object {
        lateinit var app: Encore
            private set
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
        val prefs get() = app.getSharedPreferences("settings", MODE_PRIVATE)
    }
}
