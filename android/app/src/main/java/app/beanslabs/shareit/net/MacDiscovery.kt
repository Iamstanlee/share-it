package app.beanslabs.shareit.net

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import java.io.ByteArrayOutputStream
import java.net.Inet4Address
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.coroutines.resume

/**
 * Finds the ShareIt Mac via Bonjour (`_shareit._tcp`) so the phone can follow it
 * when its IP address or port changes. The access key still comes from the QR code.
 */
object MacDiscovery {
    private const val TYPE = "_shareit._tcp"

    data class Endpoint(val host: String, val port: Int)

    @Suppress("DEPRECATION") // resolveService is deprecated on API 34 but is the only API down to 29
    suspend fun find(context: Context, macName: String?, timeoutMs: Long = 6_000): Endpoint? {
        val nsd = context.getSystemService(NsdManager::class.java) ?: return null
        var listener: NsdManager.DiscoveryListener? = null
        try {
            return withTimeoutOrNull(timeoutMs) {
                suspendCancellableCoroutine { cont ->
                    val done = AtomicBoolean(false)
                    fun finish(value: Endpoint?) {
                        if (done.compareAndSet(false, true)) cont.resume(value)
                    }
                    val l = object : NsdManager.DiscoveryListener {
                        override fun onServiceFound(info: NsdServiceInfo) {
                            if (macName != null && unescape(info.serviceName) != macName) return
                            nsd.resolveService(info, object : NsdManager.ResolveListener {
                                override fun onServiceResolved(r: NsdServiceInfo) {
                                    val host = r.host
                                    if (host is Inet4Address) finish(Endpoint(host.hostAddress!!, r.port))
                                }
                                override fun onResolveFailed(info: NsdServiceInfo, errorCode: Int) {}
                            })
                        }
                        override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) = finish(null)
                        override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) {}
                        override fun onDiscoveryStarted(serviceType: String) {}
                        override fun onDiscoveryStopped(serviceType: String) {}
                        override fun onServiceLost(info: NsdServiceInfo) {}
                    }
                    listener = l
                    nsd.discoverServices(TYPE, NsdManager.PROTOCOL_DNS_SD, l)
                }
            }
        } finally {
            listener?.let { runCatching { nsd.stopServiceDiscovery(it) } }
        }
    }

    /** DNS-SD names arrive with `\DDD` byte escapes on some Android versions (e.g. "Stanley\226\128\153s"). */
    private fun unescape(name: String): String {
        if (!name.contains('\\')) return name
        val out = ByteArrayOutputStream()
        var i = 0
        while (i < name.length) {
            val c = name[i]
            if (c == '\\' && i + 3 < name.length && name.substring(i + 1, i + 4).all { it.isDigit() }) {
                out.write(name.substring(i + 1, i + 4).toInt())
                i += 4
            } else if (c == '\\' && i + 1 < name.length) {
                out.write(name[i + 1].toString().toByteArray())
                i += 2
            } else {
                out.write(c.toString().toByteArray())
                i += 1
            }
        }
        return out.toString(Charsets.UTF_8.name())
    }
}
