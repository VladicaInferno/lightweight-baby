package com.lightweightbaby.lightweight_baby

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.media.AudioManager
import android.view.KeyEvent
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Controls the player that is active on the phone the way a headset button
 * does, which needs no permission. Track names would need a notification
 * listener service, and Play Protect refuses to install sideloaded apps that
 * declare one, so do not add it back.
 */
class MediaControl(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val audio = activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "playing" -> result.success(audio.isMusicActive)
            "play" -> key(KeyEvent.KEYCODE_MEDIA_PLAY, result)
            "pause" -> key(KeyEvent.KEYCODE_MEDIA_PAUSE, result)
            "next" -> key(KeyEvent.KEYCODE_MEDIA_NEXT, result)
            "previous" -> key(KeyEvent.KEYCODE_MEDIA_PREVIOUS, result)
            "openPlayer" -> result.success(openPlayer())
            else -> result.notImplemented()
        }
    }

    private fun key(code: Int, result: MethodChannel.Result) {
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, code))
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, code))
        result.success(null)
    }

    private fun openPlayer(): Boolean {
        for (p in PLAYERS) {
            val i = activity.packageManager.getLaunchIntentForPackage(p) ?: continue
            try {
                activity.startActivity(i)
                return true
            } catch (_: ActivityNotFoundException) {
                // try the next one
            }
        }
        return false
    }

    companion object {
        private val PLAYERS = listOf(
            "com.google.android.apps.youtube.music",
            "com.google.android.youtube",
            "com.spotify.music",
        )
    }
}
