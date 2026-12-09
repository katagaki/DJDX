package com.tsubuzaki.djdxgo

import android.net.Uri
import android.os.Build
import androidx.core.net.toUri

object SupportLink {
    val uri: Uri
        get() = "https://support.ktgk.app/".toUri().buildUpon()
            .appendQueryParameter("app", "djdx")
            .appendQueryParameter("platform", "android")
            .appendQueryParameter("version", BuildConfig.VERSION_NAME)
            .appendQueryParameter("os", "Android ${Build.VERSION.RELEASE}")
            .appendQueryParameter("device", "${Build.MANUFACTURER} ${Build.MODEL}")
            .build()
}
