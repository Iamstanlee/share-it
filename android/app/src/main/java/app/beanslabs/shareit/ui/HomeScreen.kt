package app.beanslabs.shareit.ui

import android.net.Uri
import android.text.format.Formatter
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.beanslabs.shareit.R
import app.beanslabs.shareit.net.RemoteFile
import app.beanslabs.shareit.sync.LinkState
import app.beanslabs.shareit.sync.SyncEngine
import app.beanslabs.shareit.sync.UploadItem
import app.beanslabs.shareit.sync.UploadStatus

class HomeActions(
    val pickFiles: () -> Unit,
    val scan: () -> Unit,
    val resume: () -> Unit,
    val openFile: (Uri, String) -> Unit,
    val openDownloads: () -> Unit,
    val rename: () -> Unit,
    val batterySettings: (() -> Unit)?,
    val disconnect: () -> Unit,
)

private sealed interface DlState {
    data object Idle : DlState
    data class Busy(val progress: Float?) : DlState
    data object Done : DlState
}

@Composable
fun HomeScreen(actions: HomeActions) {
    val link by SyncEngine.link.collectAsState()
    val mac by SyncEngine.macName.collectAsState()
    val files by SyncEngine.files.collectAsState()
    val downloads by SyncEngine.downloads.collectAsState()
    val done by SyncEngine.done.collectAsState()
    val saved by SyncEngine.saved.collectAsState()
    val uploads by SyncEngine.uploads.collectAsState()
    val device by SyncEngine.deviceName.collectAsState()

    fun stateOf(f: RemoteFile): DlState {
        val p = downloads[f.id]
        return when {
            p != null -> DlState.Busy(p)
            f.downloaded || f.id in done -> DlState.Done
            f.downloading -> DlState.Busy(null)
            else -> DlState.Idle
        }
    }

    val insets = WindowInsets.safeDrawing.asPaddingValues()
    LazyColumn(
        Modifier.fillMaxSize().background(C.Bg),
        contentPadding = PaddingValues(
            start = 18.dp, end = 18.dp,
            top = insets.calculateTopPadding() + 14.dp,
            bottom = insets.calculateBottomPadding() + 28.dp,
        ),
    ) {
        item(key = "header") { Header(link, mac, device, actions) }

        item(key = "banner") {
            AnimatedVisibility(link == LinkState.Expired || link == LinkState.Stopped || link == LinkState.Offline) {
                Banner(link, mac, actions)
            }
        }

        item(key = "send") { SendCard(actions.pickFiles) }

        if (uploads.isNotEmpty()) {
            item(key = "uploads-head") {
                val pending = uploads.count { it.status == UploadStatus.Waiting || it.status == UploadStatus.Sending }
                SectionHeader("Sending") {
                    if (pending > 0) Text("$pending left", style = T.sub)
                    else Chip("Clear", onClick = { SyncEngine.clearFinishedUploads() })
                }
            }
            items(uploads, key = { "u${it.key}" }) { u ->
                UploadRow(u, Modifier.animateItem().padding(bottom = 8.dp))
            }
        }

        item(key = "files-head") {
            SectionHeader("From your Mac") {
                if (files.isNotEmpty()) {
                    val states = files.map(::stateOf)
                    val idle = states.count { it == DlState.Idle }
                    val allDone = states.all { it == DlState.Done }
                    when {
                        idle > 0 -> Chip(
                            if (idle == files.size) "Download all" else "Download $idle more",
                            icon = R.drawable.ic_arrow_down,
                            onClick = { SyncEngine.downloadAll() },
                        )
                        allDone -> Chip("All downloaded", icon = R.drawable.ic_check, color = C.Ok, onClick = null)
                        else -> Chip("Downloading…", color = C.Muted, busy = true, onClick = null)
                    }
                }
            }
        }

        if (files.isEmpty()) {
            item(key = "empty") {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(16.dp))
                        .border(1.dp, C.Stroke, RoundedCornerShape(16.dp))
                        .padding(horizontal = 16.dp, vertical = 26.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        if (link == LinkState.Connected) "Files you drop into ShareIt on your Mac will appear here."
                        else "Waiting for your Mac…",
                        style = T.muted, textAlign = TextAlign.Center,
                    )
                }
            }
        } else {
            items(files, key = { "f${it.id}" }) { f ->
                val st = stateOf(f)
                RemoteRow(
                    f, st,
                    onClick = {
                        when (st) {
                            DlState.Idle -> SyncEngine.download(f)
                            DlState.Done -> saved[f.id]?.let { actions.openFile(it, f.name) } ?: actions.openDownloads()
                            is DlState.Busy -> Unit
                        }
                    },
                    modifier = Modifier.animateItem().padding(bottom = 8.dp),
                )
            }
        }

        item(key = "footer") {
            Text(
                "Transfers stay on your local network.",
                style = T.sub.copy(fontSize = 12.sp, color = C.Muted.copy(alpha = 0.7f)),
                textAlign = TextAlign.Center,
                modifier = Modifier.fillMaxWidth().padding(top = 26.dp),
            )
        }
    }
}

@Composable
private fun Header(link: LinkState, mac: String?, device: String, actions: HomeActions) {
    var menu by remember { mutableStateOf(false) }
    Row(Modifier.fillMaxWidth().padding(bottom = 20.dp), verticalAlignment = Alignment.CenterVertically) {
        Image(painterResource(R.drawable.ic_app_logo), null, Modifier.size(42.dp))
        Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
            Text("ShareIt", style = T.title)
            Text(
                "${mac ?: "Your Mac"} · as $device",
                style = T.sub.copy(fontSize = 13.sp), maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
        }
        StatusPill(link)
        Box {
            Box(
                Modifier.padding(start = 6.dp).size(36.dp).clip(CircleShape).clickable { menu = true },
                contentAlignment = Alignment.Center,
            ) { Icon(painterResource(R.drawable.ic_more), "More", tint = C.Muted, modifier = Modifier.size(20.dp)) }
            DropdownMenu(
                expanded = menu, onDismissRequest = { menu = false },
                containerColor = C.Surface2, shape = RoundedCornerShape(14.dp),
            ) {
                MenuItem("Rename this phone") { menu = false; actions.rename() }
                MenuItem("Open Downloads") { menu = false; actions.openDownloads() }
                actions.batterySettings?.let { MenuItem("Allow background activity") { menu = false; it() } }
                MenuItem("Scan a new code") { menu = false; actions.scan() }
                MenuItem("Disconnect", color = C.Danger) { menu = false; actions.disconnect() }
            }
        }
    }
}

@Composable
private fun MenuItem(text: String, color: Color = C.Text, onClick: () -> Unit) {
    DropdownMenuItem(text = { Text(text, style = T.body.copy(color = color)) }, onClick = onClick)
}

@Composable
private fun StatusPill(link: LinkState) {
    val (label, color, pulsing) = when (link) {
        LinkState.Connected -> Triple("Live", C.Ok, true)
        LinkState.Connecting -> Triple("Connecting", C.Muted, false)
        LinkState.Offline -> Triple("Offline", C.Danger, false)
        LinkState.Stopped -> Triple("Paused", C.Muted, false)
        LinkState.Expired -> Triple("Expired", C.Danger, false)
        LinkState.Unpaired -> Triple("", C.Muted, false)
    }
    Row(
        Modifier.clip(CircleShape).background(C.Surface).border(1.dp, C.Stroke, CircleShape)
            .padding(horizontal = 10.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        PulseDot(color, pulsing)
        Spacer(Modifier.width(7.dp))
        Text(label, style = T.sub.copy(fontSize = 12.sp))
    }
}

@Composable
private fun Banner(link: LinkState, mac: String?, actions: HomeActions) {
    val (title, detail, button, action) = when (link) {
        LinkState.Expired -> Quad("Link expired", "${mac ?: "Your Mac"} reset its link. Scan the new code to reconnect.", "Scan", actions.scan)
        LinkState.Stopped -> Quad("ShareIt is paused", "Files from your Mac won't download until you resume.", "Resume", actions.resume)
        else -> Quad("Can't reach ${mac ?: "your Mac"}", "Make sure ShareIt is running on the Mac and you're on the same Wi‑Fi.", null, null)
    }
    Panel(Modifier.fillMaxWidth().padding(bottom = 14.dp)) {
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(title, style = T.name.copy(fontWeight = FontWeight.SemiBold))
                Text(detail, style = T.sub, modifier = Modifier.padding(top = 3.dp))
            }
            if (button != null && action != null) {
                Spacer(Modifier.width(12.dp))
                Text(
                    button,
                    style = T.sub.copy(color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 13.5.sp),
                    modifier = Modifier.clip(CircleShape).background(C.Accent).clickable(onClick = action)
                        .padding(horizontal = 16.dp, vertical = 9.dp),
                )
            }
        }
    }
}

private data class Quad(val a: String, val b: String, val c: String?, val d: (() -> Unit)?)

@Composable
private fun SendCard(onPick: () -> Unit) {
    Panel(Modifier.fillMaxWidth(), shape = RoundedCornerShape(22.dp), onClick = onPick) {
        Column(
            Modifier.fillMaxWidth().padding(vertical = 30.dp, horizontal = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Box(
                Modifier.size(58.dp).clip(RoundedCornerShape(18.dp)).background(C.Accent),
                contentAlignment = Alignment.Center,
            ) { Icon(painterResource(R.drawable.ic_arrow_up), null, tint = Color.White, modifier = Modifier.size(26.dp)) }
            Spacer(Modifier.height(14.dp))
            Text("Send to Mac", style = T.heading)
            Spacer(Modifier.height(6.dp))
            Text("Tap to choose photos, videos or any files", style = T.muted, textAlign = TextAlign.Center)
        }
    }
}

@Composable
private fun RemoteRow(f: RemoteFile, st: DlState, onClick: () -> Unit, modifier: Modifier) {
    val context = LocalContext.current
    val size = Formatter.formatShortFileSize(context, f.size)
    FileRow(
        name = f.name,
        leading = { RemoteThumb(f.id, f.name) },
        dimmed = st == DlState.Done,
        onClick = onClick,
        modifier = modifier,
        subtitle = {
            when (st) {
                DlState.Done -> Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("$size · ", style = T.sub)
                    Icon(painterResource(R.drawable.ic_check), null, tint = C.Ok, modifier = Modifier.size(13.dp))
                    Text(" Downloaded", style = T.sub.copy(color = C.Ok, fontWeight = FontWeight.Medium))
                }
                is DlState.Busy -> Text(
                    if (st.progress != null && st.progress > 0f) "$size · ${(st.progress * 100).toInt()}%" else "$size · Downloading…",
                    style = T.sub,
                )
                DlState.Idle -> Text(size, style = T.sub)
            }
        },
        trailing = {
            when (st) {
                DlState.Done -> RowAction(R.drawable.ic_check, tint = C.Ok)
                is DlState.Busy -> RowAction(null, busy = true, progress = st.progress)
                DlState.Idle -> RowAction(R.drawable.ic_arrow_down)
            }
        },
    )
}

@Composable
private fun UploadRow(u: UploadItem, modifier: Modifier) {
    val context = LocalContext.current
    val size = if (u.size >= 0) Formatter.formatShortFileSize(context, u.size) else "—"
    FileRow(
        name = u.name,
        leading = { LocalThumb(context, u.uri, u.name) },
        modifier = modifier,
        onClick = if (u.status == UploadStatus.Failed) ({ SyncEngine.retry(u) }) else null,
        progress = if (u.status == UploadStatus.Sending) u.progress else null,
        subtitle = {
            when (u.status) {
                UploadStatus.Waiting -> Text("Waiting…", style = T.sub)
                UploadStatus.Sending -> Text(
                    "${Formatter.formatShortFileSize(context, u.sent)} of $size", style = T.sub,
                )
                UploadStatus.Sent -> Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(painterResource(R.drawable.ic_check), null, tint = C.Ok, modifier = Modifier.size(13.dp))
                    Text(" Sent", style = T.sub.copy(color = C.Ok, fontWeight = FontWeight.Medium))
                    Text(" · $size", style = T.sub)
                }
                UploadStatus.Failed -> Text("Failed — tap to retry", style = T.sub.copy(color = C.Danger))
            }
        },
        trailing = {
            if (u.status == UploadStatus.Failed) RowAction(R.drawable.ic_retry, tint = C.Danger)
        },
    )
}
