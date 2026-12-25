package com.tsubuzaki.djdxgo.data.sessions

import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.ServiceConnection
import java.util.concurrent.Executor

// ML Kit only binds services to report usage to Google Play services.
internal class OfflineMlKitContext(base: Context) : ContextWrapper(base) {
    override fun getApplicationContext(): Context = this

    override fun bindService(service: Intent, conn: ServiceConnection, flags: Int): Boolean = false

    override fun bindService(service: Intent, flags: Int, executor: Executor, conn: ServiceConnection): Boolean = false
}
