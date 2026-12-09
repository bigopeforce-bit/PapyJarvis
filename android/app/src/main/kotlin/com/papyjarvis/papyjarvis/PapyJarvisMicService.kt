package com.papyjarvis.papyjarvis

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

/**
 * Microphone foreground service for hands-free wake-word listening.
 *
 * Android only allows continuous microphone capture in the background
 * while a microphone-type foreground service is running (this is how
 * Google Assistant/Gemini stay listenable with the screen off or while
 * another app is in front). This service does no recognition itself — it
 * keeps the process and mic permission legitimately alive while the
 * always-on recognizer in [MainActivity] listens. Started from Dart via
 * the `startMicService` channel method when always-on is armed, stopped
 * when it is turned off. The notification tap opens PapyJarvis; its
 * action stops listening entirely.
 */
class PapyJarvisMicService : Service() {

    companion object {
        const val ACTION_STOP_LISTENING = "com.papyjarvis.action.STOP_LISTENING"
        private const val CHANNEL_ID = "papyjarvis_listening"
        private const val NOTIFICATION_ID = 9101
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP_LISTENING) {
            stopSelf()
            return START_NOT_STICKY
        }
        try {
            startInForeground()
        } catch (e: SecurityException) {
            android.util.Log.e("PapyJarvisMicService", "Mic FGS not allowed: ${e.message}")
            stopSelf()
            return START_NOT_STICKY
        } catch (e: Exception) {
            android.util.Log.e("PapyJarvisMicService", "Mic FGS failed: ${e.message}")
            stopSelf()
            return START_NOT_STICKY
        }
        return START_STICKY
    }

    private fun startInForeground() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "PapyJarvis listening",
                NotificationManager.IMPORTANCE_LOW,
            ).apply {
                description = "Shown while PapyJarvis waits for \"Hey PapyJarvis\""
                setShowBadge(false)
            }
            manager.createNotificationChannel(channel)
        }

        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        val contentIntent = launchIntent?.let {
            PendingIntent.getActivity(
                this,
                0,
                it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        val stopIntent = PendingIntent.getService(
            this,
            1,
            Intent(this, PapyJarvisMicService::class.java).setAction(ACTION_STOP_LISTENING),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentTitle("PapyJarvis is listening")
            .setContentText("Say \"Hey PapyJarvis\" — hands-free is on")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
        if (contentIntent != null) builder.setContentIntent(contentIntent)
        builder.addAction(
            Notification.Action.Builder(null, "Stop listening", stopIntent).build()
        )
        val notification = builder.build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
            )
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }
}
