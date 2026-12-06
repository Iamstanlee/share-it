package app.beanslabs.shareit.sync

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import app.beanslabs.shareit.R
import app.beanslabs.shareit.ui.MainActivity

object Notifications {
    const val SERVICE_ID = 1
    private const val EXPIRED_ID = 2
    private const val CH_CONNECTION = "connection"
    private const val CH_FILES = "files"
    private const val ACCENT = 0xFF4C8DFF.toInt()

    fun createChannels(context: Context) {
        val nm = context.getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(
            NotificationChannel(CH_CONNECTION, "Connection", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Shows while ShareIt stays connected to your Mac"
                setShowBadge(false)
            }
        )
        nm.createNotificationChannel(
            NotificationChannel(CH_FILES, "Received files", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Files saved from your Mac"
            }
        )
    }

    private fun openApp(context: Context): PendingIntent =
        PendingIntent.getActivity(
            context, 0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

    fun service(context: Context, link: LinkState, mac: String?, activity: Activity?): Notification {
        val macName = mac ?: "your Mac"
        val title = when (link) {
            LinkState.Connected -> "Connected to $macName"
            LinkState.Offline -> "Looking for $macName…"
            else -> "Connecting to $macName…"
        }
        val stop = PendingIntent.getService(
            context, 1,
            Intent(context, SyncService::class.java).setAction(SyncService.ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(context, CH_CONNECTION)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(ACCENT)
            .setContentTitle(activity?.text ?: title)
            .setContentText(if (activity != null) title else "Files from your Mac save to Downloads/${Files.FOLDER}")
            .setContentIntent(openApp(context))
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .apply {
                if (activity != null) {
                    val p = activity.progress
                    if (p != null) setProgress(100, (p * 100).toInt(), false) else setProgress(0, 0, true)
                }
            }
            .addAction(0, "Stop", stop)
            .build()
    }

    fun updateService(context: Context, link: LinkState, mac: String?, activity: Activity?) {
        if (!canNotify(context)) return
        NotificationManagerCompat.from(context).notify(SERVICE_ID, service(context, link, mac, activity))
    }

    fun received(context: Context, name: String, uri: Uri) {
        if (!canNotify(context)) return
        val view = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, Files.mimeType(name))
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        val pi = PendingIntent.getActivity(context, uri.hashCode(), view, PendingIntent.FLAG_IMMUTABLE)
        val n = NotificationCompat.Builder(context, CH_FILES)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(ACCENT)
            .setContentTitle(name)
            .setContentText("Saved to Downloads/${Files.FOLDER}")
            .setContentIntent(pi)
            .setAutoCancel(true)
            .setGroup("received")
            .build()
        NotificationManagerCompat.from(context).notify(name.hashCode(), n)
    }

    fun linkExpired(context: Context) {
        if (!canNotify(context)) return
        val n = NotificationCompat.Builder(context, CH_FILES)
            .setSmallIcon(R.drawable.ic_notification)
            .setColor(ACCENT)
            .setContentTitle("Disconnected from your Mac")
            .setContentText("The Mac reset its link. Open ShareIt and scan the new code.")
            .setContentIntent(openApp(context))
            .setAutoCancel(true)
            .build()
        NotificationManagerCompat.from(context).notify(EXPIRED_ID, n)
    }

    private fun canNotify(context: Context): Boolean =
        Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
}
