package app.beanslabs.shareit.data

import android.content.Context
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.edit

/** Where the Mac is and the access key from its QR code. */
data class Pairing(val baseUrl: String, val token: String) {
    companion object {
        /** Parses the QR link the Mac shows, e.g. `http://192.168.1.4:8642/?k=abcd2345`. */
        fun parse(text: String): Pairing? {
            val raw = text.trim().let { if (it.startsWith("http://") || it.startsWith("https://")) it else "http://$it" }
            val uri = runCatching { Uri.parse(raw) }.getOrNull() ?: return null
            val host = uri.host?.takeIf { it.isNotBlank() } ?: return null
            val token = uri.getQueryParameter("k")?.takeIf { it.isNotBlank() } ?: return null
            val port = if (uri.port > 0) uri.port else 80
            return Pairing("http://$host:$port", token)
        }
    }
}

class Prefs(private val context: Context) {
    private val sp = context.getSharedPreferences("shareit", Context.MODE_PRIVATE)

    var pairing: Pairing?
        get() {
            val base = sp.getString("baseUrl", null) ?: return null
            val token = sp.getString("token", null) ?: return null
            return Pairing(base, token)
        }
        set(value) = sp.edit {
            if (value == null) { remove("baseUrl"); remove("token") }
            else { putString("baseUrl", value.baseUrl); putString("token", value.token) }
        }

    var macName: String?
        get() = sp.getString("macName", null)
        set(value) = sp.edit { putString("macName", value) }

    /** False after the user taps Stop; the service then stays off until the app is opened again. */
    var keepRunning: Boolean
        get() = sp.getBoolean("keepRunning", true)
        set(value) = sp.edit { putBoolean("keepRunning", value) }

    var deviceName: String
        get() = sp.getString("deviceName", null)?.takeIf { it.isNotBlank() } ?: systemDeviceName()
        set(value) = sp.edit { putString("deviceName", value.trim().take(40)) }

    var downloadedIds: Set<String>
        get() = sp.getStringSet("downloaded", emptySet())!!.toSet()
        set(value) = sp.edit { putStringSet("downloaded", value.toList().takeLast(500).toSet()) }

    private fun systemDeviceName(): String {
        Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME)
            ?.takeIf { it.isNotBlank() }?.let { return it }
        val model = Build.MODEL ?: "Android phone"
        val maker = Build.MANUFACTURER?.replaceFirstChar { it.uppercase() } ?: ""
        return if (model.startsWith(maker, ignoreCase = true)) model else "$maker $model".trim()
    }
}
