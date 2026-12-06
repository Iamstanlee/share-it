package app.beanslabs.shareit

import android.app.Application
import app.beanslabs.shareit.sync.Notifications
import app.beanslabs.shareit.sync.SyncEngine

class ShareItApp : Application() {
    override fun onCreate() {
        super.onCreate()
        Notifications.createChannels(this)
        SyncEngine.init(this)
    }
}
