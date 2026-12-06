package app.beanslabs.shareit.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import app.beanslabs.shareit.R

@Composable
fun PairScreen(pendingShares: Int, onScan: () -> Unit, onEnterLink: () -> Unit) {
    Box(
        Modifier.fillMaxSize().background(C.Bg).windowInsetsPadding(WindowInsets.safeDrawing),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier
                .widthIn(max = 520.dp)
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 22.dp, vertical = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Image(painterResource(R.drawable.ic_app_logo), null, Modifier.size(92.dp))
            Spacer(Modifier.height(22.dp))
            Text("ShareIt", style = T.hero)
            Spacer(Modifier.height(6.dp))
            Text(
                "Send files between this phone and your Mac over Wi‑Fi.",
                style = T.muted.copy(fontSize = androidx.compose.ui.unit.TextUnit(15f, androidx.compose.ui.unit.TextUnitType.Sp)),
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(30.dp))

            Panel(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    Step(1, "Click ShareIt in your Mac's menu bar", "The QR code is at the top of the menu.")
                    Step(2, "Scan it with this phone", "Both devices need to be on the same Wi‑Fi.")
                    Step(3, "That's it", "Files from your Mac save to Downloads automatically, even with the screen off.")
                }
            }

            if (pendingShares > 0) {
                Spacer(Modifier.height(14.dp))
                Text(
                    "Connect first — then ${if (pendingShares == 1) "your file" else "your $pendingShares files"} will be sent.",
                    style = T.sub.copy(color = C.Accent),
                    textAlign = TextAlign.Center,
                )
            }

            Spacer(Modifier.height(26.dp))
            PrimaryButton("Scan QR code", icon = R.drawable.ic_qr, modifier = Modifier.fillMaxWidth(), onClick = onScan)
            Spacer(Modifier.height(6.dp))
            Text(
                "Enter link instead",
                style = T.muted.copy(fontWeight = FontWeight.Medium),
                modifier = Modifier
                    .clip(RoundedCornerShape(10.dp))
                    .clickable(onClick = onEnterLink)
                    .padding(horizontal = 14.dp, vertical = 12.dp),
            )
        }
    }
}

@Composable
private fun Step(n: Int, title: String, detail: String) {
    Row(verticalAlignment = Alignment.Top) {
        Box(
            Modifier.size(26.dp).clip(CircleShape).background(C.Surface2),
            contentAlignment = Alignment.Center,
        ) { Text("$n", style = T.sub.copy(color = C.Accent, fontWeight = FontWeight.SemiBold)) }
        Column(Modifier.padding(start = 12.dp)) {
            Text(title, style = T.name)
            Text(detail, style = T.sub, modifier = Modifier.padding(top = 2.dp))
        }
    }
}
