package com.lightweightbaby.lightweight_baby

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Bundle

/**
 * Opened by Health Connect when the user taps "privacy policy" for this app
 * (ACTION_SHOW_PERMISSIONS_RATIONALE on Android 13 and lower,
 * VIEW_PERMISSION_USAGE on Android 14+). Google Play requires that this
 * shows the privacy policy, so it opens it in the browser and closes itself.
 */
class PrivacyPolicyActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        try {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(PRIVACY_URL)))
        } catch (_: ActivityNotFoundException) {
        }
        finish()
    }

    companion object {
        const val PRIVACY_URL = "https://vladicainferno.github.io/lightweight-baby/privacy.html"
    }
}
