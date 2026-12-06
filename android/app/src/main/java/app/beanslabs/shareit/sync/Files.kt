package app.beanslabs.shareit.sync

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Environment
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import java.io.File
import java.io.IOException
import java.io.OutputStream

object Files {
    const val FOLDER = "ShareIt"

    fun mimeType(name: String): String =
        MimeTypeMap.getSingleton().getMimeTypeFromExtension(name.substringAfterLast('.', "").lowercase())
            ?: "application/octet-stream"

    /** Copies a shared file into the app's cache so it can be uploaded without the sender's grant. */
    fun copyToOutbox(context: Context, uri: Uri): Uri? = runCatching {
        val (name, _) = describe(context, uri)
        val dir = File(context.cacheDir, "outbox").apply { mkdirs() }
        val dest = File(dir, "${System.nanoTime()}-${name.replace('/', '_')}")
        context.contentResolver.openInputStream(uri)!!.use { input -> dest.outputStream().use { input.copyTo(it) } }
        Uri.fromFile(dest)
    }.getOrNull()

    fun isOutbox(context: Context, uri: Uri) =
        uri.scheme == "file" && uri.path?.startsWith(File(context.cacheDir, "outbox").path) == true

    /** Display name and size (-1 if unknown) of a content:// or own-cache file:// URI. */
    fun describe(context: Context, uri: Uri): Pair<String, Long> {
        if (uri.scheme == "file") {
            val f = File(uri.path ?: "")
            return f.name.substringAfter('-') to (if (f.exists()) f.length() else -1L)
        }
        var name: String? = null
        var size = -1L
        runCatching {
            context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)
                ?.use { c ->
                    if (c.moveToFirst()) {
                        val n = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        val s = c.getColumnIndex(OpenableColumns.SIZE)
                        if (n >= 0 && !c.isNull(n)) name = c.getString(n)
                        if (s >= 0 && !c.isNull(s)) size = c.getLong(s)
                    }
                }
        }
        return (name ?: uri.lastPathSegment ?: "file") to size
    }

    /**
     * Streams a file into Downloads/ShareIt through MediaStore (no storage permission needed).
     * The entry stays hidden (IS_PENDING) until it is complete and is removed if anything fails.
     */
    suspend fun saveToDownloads(context: Context, name: String, write: suspend (OutputStream) -> Unit): Uri {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeType(name))
            put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/$FOLDER")
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("Could not create $name in Downloads")
        try {
            val out = resolver.openOutputStream(uri) ?: throw IOException("Could not open $name")
            out.use { write(it) }
            resolver.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
            return uri
        } catch (t: Throwable) {
            runCatching { resolver.delete(uri, null, null) }
            throw t
        }
    }
}
