package com.duoconnect.app.duo_connect

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat

class CallForegroundService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val manager = getSystemService(NotificationManager::class.java)
        val channel = "duo_ongoing_call"
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(NotificationChannel(channel, "Ongoing calls", NotificationManager.IMPORTANCE_LOW))
        }
        val pending = PendingIntent.getActivity(this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val notification = NotificationCompat.Builder(this, channel)
            .setSmallIcon(R.mipmap.ic_launcher).setContentTitle("DuoConnect call")
            .setContentText("Tap to return to your call").setContentIntent(pending)
            .setOngoing(true).setCategory(NotificationCompat.CATEGORY_CALL).build()
        if (Build.VERSION.SDK_INT >= 30) {
            val type = ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE or
                (if (intent?.getBooleanExtra("video", false) == true) ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA else 0)
            startForeground(7319, notification, type)
        } else {startForeground(7319, notification)}
        return START_NOT_STICKY
    }
    override fun onTaskRemoved(rootIntent: Intent?) {stopSelf(); super.onTaskRemoved(rootIntent)}
}
