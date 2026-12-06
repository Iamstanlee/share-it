package app.beanslabs.shareit.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.ThumbnailUtils
import android.net.Uri
import android.util.LruCache
import android.util.Size
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import app.beanslabs.shareit.net.ShareItClient
import app.beanslabs.shareit.sync.Files
import app.beanslabs.shareit.sync.SyncEngine
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.util.concurrent.ConcurrentHashMap

/** Small in-memory cache so thumbnails don't reload as rows scroll in and out. */
private object ThumbCache {
    private val images = LruCache<String, ImageBitmap>(80)
    private val misses = ConcurrentHashMap.newKeySet<String>()
    fun get(key: String): ImageBitmap? = images.get(key)
    fun missed(key: String) = key in misses
    fun put(key: String, value: ImageBitmap?) { if (value != null) images.put(key, value) else misses.add(key) }
}

private const val PX = 192

/** Quick Look thumbnail from the Mac (`/api/thumb/<id>`), or null if the file has none. */
private fun remoteThumb(id: String): ImageBitmap? {
    val p = SyncEngine.prefs.pairing ?: return null
    val bytes = ShareItClient.thumbnail(p, id) ?: return null
    return BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.asImageBitmap()
}

/** Thumbnail of a file on this phone: MediaStore/document provider, or a file in the app's cache. */
private fun localThumb(context: Context, uri: Uri, name: String): ImageBitmap? {
    val size = Size(PX, PX)
    val bitmap: Bitmap? = if (uri.scheme == "file") {
        val file = File(uri.path ?: return null)
        val mime = Files.mimeType(name)
        when {
            mime.startsWith("image/") -> ThumbnailUtils.createImageThumbnail(file, size, null)
            mime.startsWith("video/") -> ThumbnailUtils.createVideoThumbnail(file, size, null)
            else -> null
        }
    } else {
        context.contentResolver.loadThumbnail(uri, size, null)
    }
    return bitmap?.asImageBitmap()
}

/** Type badge with the real thumbnail fading in on top when one exists. */
@Composable
private fun Thumb(name: String, key: String, load: () -> ImageBitmap?) {
    val image by produceState(ThumbCache.get(key), key) {
        if (value == null && !ThumbCache.missed(key)) {
            value = withContext(Dispatchers.IO) { runCatching { load() }.getOrNull() }.also { ThumbCache.put(key, it) }
        }
    }
    val alpha by animateFloatAsState(if (image != null) 1f else 0f, tween(250), label = "thumb")
    Box(Modifier.size(42.dp)) {
        FileBadge(name)
        image?.let {
            Image(
                it, null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.size(42.dp).clip(RoundedCornerShape(12.dp)).alpha(alpha),
            )
        }
    }
}

@Composable
fun RemoteThumb(id: String, name: String) = Thumb(name, "r:$id") { remoteThumb(id) }

@Composable
fun LocalThumb(context: Context, uri: Uri, name: String) = Thumb(name, "l:$uri") { localThumb(context, uri, name) }
