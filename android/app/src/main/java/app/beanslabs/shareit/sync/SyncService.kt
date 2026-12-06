package app.beanslabs.shareit.sync

import android.app.Service
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.IBinder
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch

/**
 * Foreground service that keeps the phone connected to the Mac while the app is closed or the
 * screen is off. Type "connectedDevice": an ongoing link to another device over the network.
 */
class SyncService : Service() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        goForeground()
        scope.launch {
            combine(SyncEngine.link, SyncEngine.macName, SyncEngine.activity) { link, mac, act -> Triple(link, mac, act) }
                .distinctUntilChanged()
                .collect { (link, mac, act) ->
                    Notifications.updateService(this@SyncService, link, mac, act)
                }
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        goForeground()
        when (intent?.action) {
            ACTION_STOP -> {
                SyncEngine.prefs.keepRunning = false
                SyncEngine.stopPolling()
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_UPLOAD -> {
                val clip = intent.clipData
                val uris = if (clip != null) (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).uri } else emptyList()
                if (uris.isNotEmpty()) SyncEngine.upload(uris)
            }
        }
        if (!SyncEngine.isPaired) {
            stopSelf()
            return START_NOT_STICKY
        }
        SyncEngine.startPolling()
        return START_STICKY
    }

    override fun onDestroy() {
        SyncEngine.stopPolling()
        scope.cancel()
        super.onDestroy()
    }

    private fun goForeground() {
        ServiceCompat.startForeground(
            this,
            Notifications.SERVICE_ID,
            Notifications.service(this, SyncEngine.link.value, SyncEngine.macName.value, SyncEngine.activity.value),
            ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE,
        )
    }

    companion object {
        const val ACTION_STOP = "app.beanslabs.shareit.STOP"
        const val ACTION_UPLOAD = "app.beanslabs.shareit.UPLOAD"

        fun start(context: Context) {
            ContextCompat.startForegroundService(context, Intent(context, SyncService::class.java))
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, SyncService::class.java))
        }

        /** Hands URIs to the service with read grants so uploads keep going after the app closes. */
        fun upload(context: Context, uris: List<Uri>) {
            if (uris.isEmpty()) return
            val clip = ClipData.newRawUri("files", uris.first()).apply { uris.drop(1).forEach { addItem(ClipData.Item(it)) } }
            val intent = Intent(context, SyncService::class.java)
                .setAction(ACTION_UPLOAD)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            intent.clipData = clip
            ContextCompat.startForegroundService(context, intent)
        }
    }
}
