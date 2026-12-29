package com.lightweightbaby.lightweight_baby

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.media.AudioManager
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.view.KeyEvent
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/**
 * Exists only because Android shows other apps' media sessions to enabled
 * notification listeners and to nobody else. It handles no notifications (the
 * manifest also filters them all out).
 */
class NowPlayingListener : NotificationListenerService()

/** Reads and controls the player that is active on the phone. */
class MediaControl(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val audio = activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val sessions =
        activity.getSystemService(Context.MEDIA_SESSION_SERVICE) as MediaSessionManager
    private val listener = ComponentName(activity, NowPlayingListener::class.java)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "state" -> result.success(state(call.arguments as? String ?: ""))
            "play" -> {
                controller()?.transportControls?.play() ?: key(KeyEvent.KEYCODE_MEDIA_PLAY)
                result.success(null)
            }
            "pause" -> {
                controller()?.transportControls?.pause() ?: key(KeyEvent.KEYCODE_MEDIA_PAUSE)
                result.success(null)
            }
            "next" -> {
                controller()?.transportControls?.skipToNext() ?: key(KeyEvent.KEYCODE_MEDIA_NEXT)
                result.success(null)
            }
            "previous" -> {
                controller()?.transportControls?.skipToPrevious()
                    ?: key(KeyEvent.KEYCODE_MEDIA_PREVIOUS)
                result.success(null)
            }
            "openPlayer" -> result.success(openPlayer())
            "openAccess" -> {
                openAccess()
                result.success(null)
            }
            "openAppInfo" -> {
                open(
                    Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", activity.packageName, null),
                    ),
                )
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun hasAccess(): Boolean {
        val on = Settings.Secure.getString(
            activity.contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        return on.split(':').any { ComponentName.unflattenFromString(it) == listener }
    }

    /** The session that plays now, else the most recent one that has a track. */
    private fun controller(): MediaController? {
        if (!hasAccess()) return null
        val all = try {
            sessions.getActiveSessions(listener)
        } catch (_: SecurityException) {
            return null // access was just taken away
        }
        return all.firstOrNull { isPlaying(it) }
            ?: all.firstOrNull { it.metadata != null }
            ?: all.firstOrNull()
    }

    private fun isPlaying(c: MediaController): Boolean = when (c.playbackState?.state) {
        PlaybackState.STATE_PLAYING, PlaybackState.STATE_BUFFERING -> true
        else -> false
    }

    private fun state(knownArt: String): Map<String, Any?> {
        val access = hasAccess()
        val c = if (access) controller() else null
        if (c == null) return mapOf("access" to access, "playing" to audio.isMusicActive)
        val m = c.metadata
        val title = m?.getString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE)
            ?: m?.getString(MediaMetadata.METADATA_KEY_TITLE)
            ?: ""
        val artist = m?.getString(MediaMetadata.METADATA_KEY_ARTIST)
            ?: m?.getString(MediaMetadata.METADATA_KEY_DISPLAY_SUBTITLE)
            ?: ""
        val art = m?.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART)
            ?: m?.getBitmap(MediaMetadata.METADATA_KEY_ART)
            ?: m?.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON)
        // the cover often arrives a moment after the title
        val artKey = "${c.packageName}|$title|$artist|${art != null}"
        return mapOf(
            "access" to true,
            "title" to title,
            "artist" to artist,
            "playing" to isPlaying(c),
            "app" to c.packageName,
            "artKey" to artKey,
            "art" to if (artKey == knownArt) null else art?.let(::jpeg),
        )
    }

    private fun jpeg(b: Bitmap): ByteArray? = try {
        val side = 144
        val scale = side.toFloat() / maxOf(b.width, b.height, 1)
        val small = if (scale >= 1f) b else Bitmap.createScaledBitmap(
            b,
            maxOf(1, (b.width * scale).toInt()),
            maxOf(1, (b.height * scale).toInt()),
            true,
        )
        ByteArrayOutputStream().use {
            small.compress(Bitmap.CompressFormat.JPEG, 85, it)
            it.toByteArray()
        }
    } catch (_: RuntimeException) {
        null // recycled by the player in the meantime
    }

    /** Like a headset button: works without any access. */
    private fun key(code: Int) {
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_DOWN, code))
        audio.dispatchMediaKeyEvent(KeyEvent(KeyEvent.ACTION_UP, code))
    }

    private fun openPlayer(): Boolean {
        val pm = activity.packageManager
        val apps = listOfNotNull(controller()?.packageName) + PLAYERS
        for (p in apps) {
            val i = pm.getLaunchIntentForPackage(p) ?: continue
            if (open(i)) return true
        }
        return false
    }

    private fun openAccess() {
        if (Build.VERSION.SDK_INT >= 30) {
            val i = Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS).putExtra(
                Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                listener.flattenToString(),
            )
            if (open(i)) return
        }
        open(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
    }

    private fun open(i: Intent): Boolean = try {
        activity.startActivity(i)
        true
    } catch (_: ActivityNotFoundException) {
        false
    }

    companion object {
        private val PLAYERS = listOf(
            "com.google.android.apps.youtube.music",
            "com.google.android.youtube",
            "com.spotify.music",
        )
    }
}
