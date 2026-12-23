package org.snonux.audio_capture

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.annotation.RequiresApi

/**
 * Holds the media projection that playback capture needs. Android only hands one
 * out to a running foreground service of this type, hence the service; it does
 * no work itself.
 */
@RequiresApi(Build.VERSION_CODES.Q)
class CaptureService : Service() {
    private var projection: MediaProjection? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForeground(NOTIFICATION, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        val consent = intent?.let(::consentOf)
        val obtained =
            consent?.let {
                val manager = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
                runCatching { manager.getMediaProjection(android.app.Activity.RESULT_OK, it) }.getOrNull()
            }
        projection = obtained
        // The user can end it from the status bar at any time.
        obtained?.registerCallback(
            object : MediaProjection.Callback() {
                override fun onStop() {
                    onEnded?.invoke()
                    stopSelf()
                }
            },
            Handler(Looper.getMainLooper()),
        )
        onReady?.invoke(obtained)
        onReady = null
        if (obtained == null) stopSelf()
        // The consent dies with the process, so a restart would have nothing to do.
        return START_NOT_STICKY
    }

    /** The app was swiped away: nothing shows the picture any more. */
    override fun onTaskRemoved(rootIntent: Intent?) = stopSelf()

    override fun onDestroy() {
        projection?.stop()
        projection = null
        super.onDestroy()
    }

    private fun consentOf(intent: Intent): Intent? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(CONSENT, Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(CONSENT)
        }

    private fun notification(): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL, "Sound capture", NotificationManager.IMPORTANCE_LOW),
        )
        val open =
            packageManager.getLaunchIntentForPackage(packageName)?.let {
                PendingIntent.getActivity(this, 0, it, PendingIntent.FLAG_IMMUTABLE)
            }
        return Notification.Builder(this, CHANNEL)
            .setContentTitle(applicationInfo.loadLabel(packageManager))
            .setContentText("Listening to the music this device plays")
            .setSmallIcon(android.R.drawable.ic_lock_silent_mode_off)
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }

    companion object {
        private const val CHANNEL = "capture"
        private const val NOTIFICATION = 1
        private const val CONSENT = "consent"

        /** Called once with the projection, or null if Android refused it. */
        private var onReady: ((MediaProjection?) -> Unit)? = null
        private var onEnded: (() -> Unit)? = null

        fun start(context: Context, consent: Intent, ready: (MediaProjection?) -> Unit, ended: () -> Unit) {
            onReady = ready
            onEnded = ended
            context.startForegroundService(Intent(context, CaptureService::class.java).putExtra(CONSENT, consent))
        }

        fun stop(context: Context) {
            onReady = null
            onEnded = null
            context.stopService(Intent(context, CaptureService::class.java))
        }
    }
}
