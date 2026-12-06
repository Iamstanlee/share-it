package app.beanslabs.shareit.net

import app.beanslabs.shareit.data.Pairing
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import org.json.JSONObject
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

data class RemoteFile(
    val id: String,
    val name: String,
    val size: Long,
    val downloaded: Boolean,
    val downloading: Boolean,
)

data class RemoteState(val macName: String, val files: List<RemoteFile>, val you: String?)

class UnauthorizedException : IOException("The Mac reset its link")

/** Talks to the HTTP server inside the ShareIt Mac app. Blocking I/O: call from Dispatchers.IO. */
object ShareItClient {
    private const val USER_AGENT = "ShareIt-Android/1.0"

    private fun enc(s: String) = URLEncoder.encode(s, "UTF-8").replace("+", "%20")

    private fun url(p: Pairing, path: String, params: Map<String, String> = emptyMap()): URL {
        val query = (params + ("k" to p.token)).entries.joinToString("&") { "${enc(it.key)}=${enc(it.value)}" }
        return URL("${p.baseUrl}$path?$query")
    }

    private fun open(url: URL, readTimeout: Int): HttpURLConnection =
        (url.openConnection() as HttpURLConnection).apply {
            connectTimeout = 4_000
            this.readTimeout = readTimeout
            useCaches = false
            setRequestProperty("User-Agent", USER_AGENT)
        }

    private fun check(c: HttpURLConnection) {
        val code = c.responseCode
        if (code == 401) throw UnauthorizedException()
        if (code !in 200..299) throw IOException("HTTP $code")
    }

    fun state(p: Pairing, deviceId: String): RemoteState {
        val c = open(url(p, "/api/state", mapOf("d" to deviceId)), readTimeout = 5_000)
        try {
            check(c)
            val json = JSONObject(c.inputStream.bufferedReader().use { it.readText() })
            val arr = json.optJSONArray("files")
            val files = (0 until (arr?.length() ?: 0)).map { i ->
                val f = arr!!.getJSONObject(i)
                RemoteFile(
                    id = f.getString("id"),
                    name = f.getString("name"),
                    size = f.optLong("size"),
                    downloaded = f.optBoolean("downloaded"),
                    downloading = f.optBoolean("downloading"),
                )
            }
            return RemoteState(json.optString("host", "Mac"), files, json.optString("you").takeIf { it.isNotBlank() })
        } finally {
            c.disconnect()
        }
    }

    /** JPEG thumbnail from the Mac's Quick Look, or null when the file has no preview. */
    fun thumbnail(p: Pairing, id: String): ByteArray? {
        val c = open(url(p, "/api/thumb/$id"), readTimeout = 8_000)
        try {
            if (c.responseCode == 404) return null
            check(c)
            return c.inputStream.use { it.readBytes() }
        } finally {
            c.disconnect()
        }
    }

    suspend fun upload(p: Pairing, name: String, size: Long, input: InputStream, onProgress: (Long) -> Unit) {
        val c = open(url(p, "/api/upload", mapOf("name" to name)), readTimeout = 60_000)
        try {
            c.requestMethod = "POST"
            c.doOutput = true
            c.setFixedLengthStreamingMode(size)
            c.setRequestProperty("Content-Type", "application/octet-stream")
            c.outputStream.use { out -> copy(input, out, onProgress) }
            check(c)
            c.inputStream.use { it.readBytes() }
        } finally {
            c.disconnect()
        }
    }

    suspend fun download(p: Pairing, id: String, out: OutputStream, onProgress: (Long) -> Unit) {
        val c = open(url(p, "/api/file/$id"), readTimeout = 30_000)
        try {
            check(c)
            c.inputStream.use { copy(it, out, onProgress) }
        } finally {
            c.disconnect()
        }
    }

    private suspend fun copy(input: InputStream, out: OutputStream, onProgress: (Long) -> Unit) {
        val buffer = ByteArray(256 * 1024)
        var total = 0L
        val context = currentCoroutineContext()
        while (true) {
            context.ensureActive()
            val n = input.read(buffer)
            if (n < 0) break
            out.write(buffer, 0, n)
            total += n
            onProgress(total)
        }
        out.flush()
    }
}
