package com.tsubuzaki.djdxgo

import android.app.Application
import com.google.mlkit.common.MlKit
import com.tsubuzaki.djdxgo.data.sessions.OfflineMlKitContext

class DJDXApplication : Application() {
    lateinit var container: AppContainer
        private set

    override fun onCreate() {
        super.onCreate()
        MlKit.initialize(OfflineMlKitContext(this))
        container = AppContainer(this)
    }
}
