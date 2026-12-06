package app.beanslabs.shareit.sync

import android.annotation.SuppressLint
import android.content.Context
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.PowerManager
import android.util.Log
import app.beanslabs.shareit.data.Pairing
import app.beanslabs.shareit.data.Prefs
import app.beanslabs.shareit.net.MacDiscovery
import app.beanslabs.shareit.net.RemoteFile
import app.beanslabs.shareit.net.ShareItClient
import app.beanslabs.shareit.net.UnauthorizedException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.io.File
import java.io.FileInputStream
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicLong

enum class LinkState { Unpaired, Stopped, Connecting, Connected, Offline, Expired }

enum class UploadStatus { Waiting, Sending, Sent, Failed }

data class UploadItem(
    val key: Long,
    val uri: Uri,
    val name: String,
    val size: Long,
    val sent: Long = 0,
    val status: UploadStatus = UploadStatus.Waiting,
) {
    val progress: Float get() = if (size > 0) (sent.toFloat() / size).coerceIn(0f, 1f) else 0f
}

/** What the foreground notification should say right now. */
data class Activity(val text: String, val progress: Float?)

/**
 * App-wide sync state and logic. Lives for the whole process; [SyncService] keeps the
 * process alive (foreground) and switches polling on/off. The UI only observes flows.
 */
@SuppressLint("StaticFieldLeak") // holds the application context only
object SyncEngine {
    private const val TAG = "ShareIt"

    private lateinit var app: Context
    lateinit var prefs: Prefs
        private set

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private val _link = MutableStateFlow(LinkState.Unpaired)
    val link: StateFlow<LinkState> = _link.asStateFlow()

    private val _macName = MutableStateFlow<String?>(null)
    val macName: StateFlow<String?> = _macName.asStateFlow()

    private val _files = MutableStateFlow<List<RemoteFile>>(emptyList())
    val files: StateFlow<List<RemoteFile>> = _files.asStateFlow()

    /** file id -> progress (0..1) for queued/active downloads. */
    private val _downloads = MutableStateFlow<Map<String, Float>>(emptyMap())
    val downloads: StateFlow<Map<String, Float>> = _downloads.asStateFlow()

    private val _done = MutableStateFlow<Set<String>>(emptySet())
    val done: StateFlow<Set<String>> = _done.asStateFlow()

    private val _saved = MutableStateFlow<Map<String, Uri>>(emptyMap())
    val saved: StateFlow<Map<String, Uri>> = _saved.asStateFlow()

    private val _uploads = MutableStateFlow<List<UploadItem>>(emptyList())
    val uploads: StateFlow<List<UploadItem>> = _uploads.asStateFlow()

    private val _deviceName = MutableStateFlow("")
    val deviceName: StateFlow<String> = _deviceName.asStateFlow()

    private val _activity = MutableStateFlow<Activity?>(null)
    val activity: StateFlow<Activity?> = _activity.asStateFlow()

    private var pollJob: Job? = null
    private val downloadQueue = Channel<RemoteFile>(Channel.UNLIMITED)
    private val uploadQueue = Channel<UploadItem>(Channel.UNLIMITED)
    private val queued = ConcurrentHashMap.newKeySet<String>()
    private val autoTried = ConcurrentHashMap.newKeySet<String>()
    private val uploadKeys = AtomicLong(0)

    fun init(context: Context) {
        app = context.applicationContext
        prefs = Prefs(app)
        _deviceName.value = prefs.pseudonym ?: ""
        _macName.value = prefs.macName
        _done.value = prefs.downloadedIds
        _link.value = if (prefs.pairing == null) LinkState.Unpaired else LinkState.Stopped
        scope.launch { for (f in downloadQueue) runDownload(f) }
        scope.launch { for (u in uploadQueue) runUpload(u) }
    }

    val isPaired: Boolean get() = prefs.pairing != null

    // ---------------------------------------------------------------- pairing

    fun pair(p: Pairing) {
        prefs.pairing = p
        prefs.keepRunning = true
        autoTried.clear()
        _files.value = emptyList()
        _link.value = LinkState.Connecting
        SyncService.start(app)
    }

    fun unpair() {
        SyncService.stop(app)
        stopPolling()
        prefs.pairing = null
        prefs.macName = null
        _macName.value = null
        _files.value = emptyList()
        _link.value = LinkState.Unpaired
    }

    // ---------------------------------------------------------------- polling (driven by SyncService)

    fun startPolling() {
        if (pollJob?.isActive == true) return
        pollJob = scope.launch { pollLoop() }
    }

    fun stopPolling() {
        pollJob?.cancel()
        pollJob = null
        if (_link.value != LinkState.Unpaired && _link.value != LinkState.Expired) _link.value = LinkState.Stopped
    }

    private suspend fun pollLoop() {
        var failures = 0
        if (_link.value != LinkState.Connected) _link.value = LinkState.Connecting
        while (currentCoroutineContext().isActive) {
            val p = prefs.pairing ?: run { _link.value = LinkState.Unpaired; return }
            try {
                val state = ShareItClient.state(p, prefs.deviceId)
                failures = 0
                _link.value = LinkState.Connected
                if (_macName.value != state.macName) {
                    _macName.value = state.macName
                    prefs.macName = state.macName
                }
                if (state.you != null && state.you != _deviceName.value) {
                    _deviceName.value = state.you
                    prefs.pseudonym = state.you
                }
                _files.value = state.files
                // Auto-download is always on: each new file is fetched once by itself.
                state.files.filter(::shouldAuto).forEach { autoTried += it.id; enqueue(it) }
            } catch (e: CancellationException) {
                throw e
            } catch (e: UnauthorizedException) {
                _link.value = LinkState.Expired
                _files.value = emptyList()
                Notifications.linkExpired(app)
                SyncService.stop(app)
                return
            } catch (e: Exception) {
                failures++
                if (failures >= 2) _link.value = LinkState.Offline
                if (failures == 3 || failures % 12 == 0) rediscover(p)
            }
            delay(
                when {
                    _link.value == LinkState.Connected -> 2_000L
                    failures < 10 -> 3_000L
                    else -> 10_000L
                }
            )
        }
    }

    /** The Mac moved (new IP or port): find it again over Bonjour and keep the same key. */
    private suspend fun rediscover(p: Pairing) {
        val ep = runCatching { MacDiscovery.find(app, prefs.macName) }.getOrNull() ?: return
        val base = "http://${ep.host}:${ep.port}"
        if (base != p.baseUrl) {
            Log.i(TAG, "Mac moved to $base")
            prefs.pairing = p.copy(baseUrl = base)
        }
    }

    // ---------------------------------------------------------------- downloads (Mac -> phone)

    fun isDone(f: RemoteFile) = f.downloaded || f.id in _done.value

    private fun shouldAuto(f: RemoteFile) =
        !isDone(f) && !f.downloading && f.id !in autoTried && f.id !in queued

    fun download(f: RemoteFile) = enqueue(f)

    fun downloadAll() = _files.value.filter { !isDone(it) && it.id !in queued }.forEach(::enqueue)

    private fun enqueue(f: RemoteFile) {
        if (!queued.add(f.id)) return
        _downloads.update { it + (f.id to 0f) }
        downloadQueue.trySend(f)
    }

    private suspend fun runDownload(f: RemoteFile) {
        val p = prefs.pairing
        try {
            if (p == null) return
            val uri = withTransferLocks {
                var last = 0L
                Files.saveToDownloads(app, f.name) { out ->
                    ShareItClient.download(p, f.id, out) { bytes ->
                        val now = System.currentTimeMillis()
                        if (now - last > 150) {
                            last = now
                            val progress = if (f.size > 0) (bytes.toFloat() / f.size).coerceIn(0f, 1f) else 0f
                            _downloads.update { it + (f.id to progress) }
                            _activity.value = Activity("Receiving ${f.name}", progress)
                        }
                    }
                }
            }
            _done.update { it + f.id }
            prefs.downloadedIds = _done.value
            _saved.update { it + (f.id to uri) }
            Notifications.received(app, f.name, uri)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.w(TAG, "Download of ${f.name} failed", e)
        } finally {
            queued.remove(f.id)
            _downloads.update { it - f.id }
            _activity.value = null
        }
    }

    // ---------------------------------------------------------------- uploads (phone -> Mac)

    /** Call from SyncService, which holds the URI read grants. */
    fun upload(uris: List<Uri>) {
        for (uri in uris) {
            val (name, size) = Files.describe(app, uri)
            val item = UploadItem(uploadKeys.incrementAndGet(), uri, name, size)
            _uploads.update { listOf(item) + it }
            uploadQueue.trySend(item)
        }
    }

    fun retry(item: UploadItem) {
        val fresh = item.copy(sent = 0, status = UploadStatus.Waiting)
        _uploads.update { list -> list.map { if (it.key == item.key) fresh else it } }
        uploadQueue.trySend(fresh)
    }

    fun clearFinishedUploads() =
        _uploads.update { list -> list.filter { it.status == UploadStatus.Waiting || it.status == UploadStatus.Sending } }

    private fun updateUpload(key: Long, change: (UploadItem) -> UploadItem) =
        _uploads.update { list -> list.map { if (it.key == key) change(it) else it } }

    private suspend fun runUpload(item: UploadItem) {
        val p = prefs.pairing ?: run { updateUpload(item.key) { it.copy(status = UploadStatus.Failed) }; return }
        updateUpload(item.key) { it.copy(status = UploadStatus.Sending, sent = 0) }
        var temp: File? = null
        try {
            withTransferLocks {
                var size = item.size
                val input = if (size >= 0) {
                    app.contentResolver.openInputStream(item.uri) ?: error("Cannot read ${item.name}")
                } else {
                    // Unknown length: buffer to cache first, the Mac needs Content-Length.
                    val t = File.createTempFile("upload", null, app.cacheDir).also { temp = it }
                    app.contentResolver.openInputStream(item.uri)!!.use { src -> t.outputStream().use { src.copyTo(it) } }
                    size = t.length()
                    updateUpload(item.key) { it.copy(size = t.length()) }
                    FileInputStream(t)
                }
                var last = 0L
                input.use {
                    ShareItClient.upload(p, item.name, size, it) { sent ->
                        val now = System.currentTimeMillis()
                        if (now - last > 120) {
                            last = now
                            updateUpload(item.key) { u -> u.copy(sent = sent) }
                            _activity.value = Activity("Sending ${item.name}", if (size > 0) sent.toFloat() / size else null)
                        }
                    }
                }
                updateUpload(item.key) { it.copy(sent = size, size = size, status = UploadStatus.Sent) }
            }
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            Log.w(TAG, "Upload of ${item.name} failed", e)
            updateUpload(item.key) { it.copy(status = UploadStatus.Failed) }
        } finally {
            temp?.delete()
            if (Files.isOutbox(app, item.uri) && _uploads.value.any { it.key == item.key && it.status == UploadStatus.Sent }) {
                runCatching { File(item.uri.path!!).delete() }
            }
            _activity.value = null
        }
    }

    // ---------------------------------------------------------------- locks

    private val activeTransfers = AtomicInteger(0)
    private var wifiLock: WifiManager.WifiLock? = null
    private var wakeLock: PowerManager.WakeLock? = null

    /** Keeps Wi‑Fi and CPU awake while bytes are moving, so transfers survive the screen turning off. */
    private suspend fun <T> withTransferLocks(block: suspend () -> T): T {
        acquireLocks()
        try {
            return block()
        } finally {
            releaseLocks()
        }
    }

    @Synchronized
    @Suppress("DEPRECATION")
    private fun acquireLocks() {
        if (activeTransfers.getAndIncrement() > 0) return
        val wifi = app.getSystemService(WifiManager::class.java)
        wifiLock = wifi?.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "ShareIt:transfer")?.apply {
            setReferenceCounted(false); acquire()
        }
        val power = app.getSystemService(PowerManager::class.java)
        wakeLock = power?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ShareIt:transfer")?.apply {
            setReferenceCounted(false); acquire(60 * 60 * 1000L)
        }
    }

    @Synchronized
    private fun releaseLocks() {
        if (activeTransfers.decrementAndGet() > 0) return
        runCatching { wifiLock?.release() }
        runCatching { wakeLock?.release() }
        wifiLock = null
        wakeLock = null
    }
}
