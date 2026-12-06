package app.beanslabs.shareit.ui

import android.Manifest
import android.app.DownloadManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.core.content.IntentCompat
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import app.beanslabs.shareit.data.Pairing
import app.beanslabs.shareit.sync.Files
import app.beanslabs.shareit.sync.LinkState
import app.beanslabs.shareit.sync.SyncEngine
import app.beanslabs.shareit.sync.SyncService
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning

class MainActivity : ComponentActivity() {

    /** Files shared into the app before it was paired; sent right after pairing. */
    private var pendingShares by mutableStateOf<List<Uri>>(emptyList())
    private var dialog by mutableStateOf<Dialog?>(null)
    private var batteryCheck by mutableIntStateOf(0)

    private enum class Dialog { EnterLink, Rename, Disconnect }

    private val pickFiles = registerForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) SyncService.upload(this, uris)
    }

    private val notificationPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) {}

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
        )
        super.onCreate(savedInstanceState)
        handleShare(intent)

        setContent {
            ShareItTheme {
                val link by SyncEngine.link.collectAsState()
                AnimatedContent(
                    targetState = link == LinkState.Unpaired,
                    transitionSpec = { fadeIn(tween(250)) togetherWith fadeOut(tween(200)) },
                    modifier = Modifier.fillMaxSize().background(C.Bg),
                    label = "screen",
                ) { unpaired ->
                    if (unpaired) {
                        PairScreen(pendingShares.size, onScan = ::scan, onEnterLink = { dialog = Dialog.EnterLink })
                    } else {
                        // Re-checked on every resume (the user may have just changed the battery setting).
                        val unrestricted = remember(batteryCheck) { isIgnoringBatteryOptimizations() }
                        HomeScreen(
                            HomeActions(
                                pickFiles = { pickFiles.launch(arrayOf("*/*")) },
                                scan = ::scan,
                                resume = ::resume,
                                openFile = ::openFile,
                                openDownloads = ::openDownloads,
                                rename = { dialog = Dialog.Rename },
                                batterySettings = if (unrestricted) null else ::requestBatteryExemption,
                                disconnect = { dialog = Dialog.Disconnect },
                            )
                        )
                    }
                }
                Dialogs()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleShare(intent)
    }

    override fun onResume() {
        super.onResume()
        batteryCheck++
        // Opening the app always (re)connects, even after the user tapped Stop.
        if (SyncEngine.isPaired && SyncEngine.link.value != LinkState.Expired) resume()
    }

    // ------------------------------------------------------------------ sharing into the app

    private fun handleShare(intent: Intent?) {
        intent ?: return
        val uris: List<Uri> = when (intent.action) {
            Intent.ACTION_SEND -> listOfNotNull(IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java))
            Intent.ACTION_SEND_MULTIPLE ->
                IntentCompat.getParcelableArrayListExtra(intent, Intent.EXTRA_STREAM, Uri::class.java).orEmpty()
            else -> return
        }
        if (uris.isEmpty()) {
            Toast.makeText(this, "Only files can be sent to the Mac", Toast.LENGTH_SHORT).show()
            return
        }
        if (SyncEngine.isPaired) {
            sendShared(uris)
        } else {
            pendingShares = uris
        }
        setIntent(Intent(this, MainActivity::class.java)) // don't resend on rotation
    }

    /**
     * Hands shared files to the service with their read grants. If a grant can't be passed on
     * (some apps share without a forwardable grant), copy the files into the app's cache while
     * this activity can still read them, and upload the copies.
     */
    private fun sendShared(uris: List<Uri>) {
        try {
            SyncService.upload(this, uris)
            Toast.makeText(this, if (uris.size == 1) "Sending to your Mac…" else "Sending ${uris.size} files to your Mac…", Toast.LENGTH_SHORT).show()
        } catch (_: SecurityException) {
            lifecycleScope.launch {
                val copies = withContext(Dispatchers.IO) { uris.mapNotNull { Files.copyToOutbox(this@MainActivity, it) } }
                if (copies.isEmpty()) {
                    Toast.makeText(this@MainActivity, "ShareIt wasn't allowed to read that file", Toast.LENGTH_LONG).show()
                } else {
                    SyncService.start(this@MainActivity)
                    SyncEngine.upload(copies)
                    Toast.makeText(this@MainActivity, "Sending to your Mac…", Toast.LENGTH_SHORT).show()
                }
            }
        }
    }

    // ------------------------------------------------------------------ pairing

    private fun scan() {
        val options = GmsBarcodeScannerOptions.Builder()
            .setBarcodeFormats(Barcode.FORMAT_QR_CODE)
            .enableAutoZoom()
            .build()
        GmsBarcodeScanning.getClient(this, options).startScan()
            .addOnSuccessListener { code -> code.rawValue?.let(::connect) }
            .addOnFailureListener {
                Toast.makeText(this, "Scanner unavailable — enter the link instead", Toast.LENGTH_LONG).show()
                dialog = Dialog.EnterLink
            }
    }

    private fun connect(text: String): Boolean {
        val pairing = Pairing.parse(text)
        if (pairing == null) {
            Toast.makeText(this, "That isn't a ShareIt code", Toast.LENGTH_SHORT).show()
            return false
        }
        SyncEngine.pair(pairing)
        askForNotifications()
        if (pendingShares.isNotEmpty()) {
            sendShared(pendingShares)
            pendingShares = emptyList()
        }
        return true
    }

    private fun resume() {
        SyncEngine.prefs.keepRunning = true
        SyncService.start(this)
    }

    private fun askForNotifications() {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    // ------------------------------------------------------------------ files

    private fun openFile(uri: Uri, name: String) {
        val view = Intent(Intent.ACTION_VIEW).setDataAndType(uri, Files.mimeType(name))
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        try { startActivity(view) } catch (_: ActivityNotFoundException) { openDownloads() }
    }

    private fun openDownloads() {
        try { startActivity(Intent(DownloadManager.ACTION_VIEW_DOWNLOADS)) }
        catch (_: ActivityNotFoundException) { Toast.makeText(this, "Files are in Downloads/${Files.FOLDER}", Toast.LENGTH_LONG).show() }
    }

    // ------------------------------------------------------------------ battery

    private fun isIgnoringBatteryOptimizations(): Boolean =
        getSystemService(PowerManager::class.java)?.isIgnoringBatteryOptimizations(packageName) == true

    @android.annotation.SuppressLint("BatteryLife") // sideloaded utility; user explicitly opts in from the menu
    private fun requestBatteryExemption() {
        val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName"))
        try { startActivity(intent) } catch (_: ActivityNotFoundException) {
            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        }
    }

    // ------------------------------------------------------------------ dialogs

    @Composable
    private fun Dialogs() {
        when (dialog) {
            Dialog.EnterLink -> TextDialog(
                title = "Enter link",
                message = "Copy the link from the ShareIt menu on your Mac (⋯ → Copy Link).",
                initial = "",
                placeholder = "http://192.168.1.4:8642/?k=…",
                confirm = "Connect",
                onConfirm = { if (connect(it)) dialog = null },
            )
            Dialog.Rename -> TextDialog(
                title = "Rename this phone",
                message = "This is the name your Mac shows.",
                initial = SyncEngine.deviceName.value,
                placeholder = "e.g. Pixel 8 Pro",
                confirm = "Save",
                onConfirm = { SyncEngine.setDeviceName(it); dialog = null },
            )
            Dialog.Disconnect -> AlertDialog(
                onDismissRequest = { dialog = null },
                containerColor = C.Surface2,
                shape = RoundedCornerShape(22.dp),
                title = { Text("Disconnect from ${SyncEngine.macName.value ?: "your Mac"}?", style = T.heading) },
                text = { Text("You'll need to scan the QR code again to reconnect. Files already saved stay in Downloads.", style = T.muted) },
                confirmButton = {
                    TextButton(onClick = { SyncEngine.unpair(); dialog = null }) { Text("Disconnect", style = T.button.copy(color = C.Danger)) }
                },
                dismissButton = {
                    TextButton(onClick = { dialog = null }) { Text("Cancel", style = T.button.copy(color = C.Muted)) }
                },
            )
            null -> Unit
        }
    }

    @Composable
    private fun TextDialog(
        title: String, message: String, initial: String, placeholder: String, confirm: String, onConfirm: (String) -> Unit,
    ) {
        var value by remember { mutableStateOf(initial) }
        AlertDialog(
            onDismissRequest = { dialog = null },
            containerColor = C.Surface2,
            shape = RoundedCornerShape(22.dp),
            title = { Text(title, style = T.heading) },
            text = {
                androidx.compose.foundation.layout.Column {
                    Text(message, style = T.muted)
                    OutlinedTextField(
                        value = value,
                        onValueChange = { value = it },
                        singleLine = true,
                        textStyle = T.body,
                        placeholder = { Text(placeholder, style = T.body.copy(color = C.Muted)) },
                        shape = RoundedCornerShape(12.dp),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedBorderColor = C.StrokeStrong, unfocusedBorderColor = C.Stroke,
                            focusedContainerColor = C.Bg, unfocusedContainerColor = C.Bg, cursorColor = C.Accent,
                        ),
                        modifier = Modifier.fillMaxWidth().padding(top = 14.dp),
                    )
                }
            },
            confirmButton = {
                TextButton(onClick = { onConfirm(value.trim()) }, enabled = value.isNotBlank()) {
                    Text(confirm, style = T.button.copy(color = if (value.isNotBlank()) C.Accent else C.Muted))
                }
            },
            dismissButton = {
                TextButton(onClick = { dialog = null }) { Text("Cancel", style = T.button.copy(color = C.Muted)) }
            },
        )
    }
}
