package app.beanslabs.shareit.sync

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Reconnects to the Mac after a reboot or app update, unless the user stopped ShareIt. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED && intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        if (SyncEngine.isPaired && SyncEngine.prefs.keepRunning) {
            runCatching { SyncService.start(context) }
        }
    }
}
