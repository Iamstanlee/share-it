package app.beanslabs.shareit.ui

import androidx.annotation.DrawableRes
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** Rounded surface with a hairline border, scales down slightly when pressed. */
@Composable
fun Panel(
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(18.dp),
    color: Color = C.Surface,
    border: Color = C.Stroke,
    onClick: (() -> Unit)? = null,
    content: @Composable () -> Unit,
) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed && onClick != null) 0.985f else 1f, label = "press")
    Box(
        modifier
            .scale(scale)
            .clip(shape)
            .background(color)
            .border(BorderStroke(1.dp, border), shape)
            .then(if (onClick != null) Modifier.clickable(interaction, indication = null, onClick = onClick) else Modifier)
    ) { content() }
}

private fun badgeColor(ext: String): Color = when {
    ext.matches(Regex("jpe?g|png|gif|heic|heif|webp|bmp|svg|tiff?")) -> Color(0xFF3DDC97)
    ext.matches(Regex("mp4|mov|mkv|avi|webm|m4v|3gp")) -> Color(0xFF38BDF8)
    ext.matches(Regex("mp3|m4a|wav|flac|aac|ogg|opus")) -> Color(0xFFC084FC)
    ext.matches(Regex("zip|rar|7z|tar|gz|apk|dmg")) -> Color(0xFFFBBF24)
    ext.matches(Regex("pdf|docx?|xlsx?|pptx?|txt|md|csv|pages|key|numbers")) -> Color(0xFFFF8A65)
    else -> Color(0xFF9AA3B5)
}

@Composable
fun FileBadge(name: String) {
    val ext = name.substringAfterLast('.', "").lowercase().takeIf { it.length in 1..5 } ?: ""
    Box(
        Modifier.size(42.dp).clip(RoundedCornerShape(12.dp)).background(badgeColor(ext)),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            (ext.take(4).ifEmpty { "file" }).uppercase(),
            style = T.sub.copy(color = C.Bg, fontWeight = FontWeight.SemiBold, fontSize = 10.5.sp, letterSpacing = 0.4.sp),
        )
    }
}

/** 38dp square action on the right side of a row. */
@Composable
fun RowAction(
    @DrawableRes icon: Int?,
    tint: Color = C.Text,
    background: Color = C.Surface2,
    border: Color = C.Stroke,
    progress: Float? = null,
    busy: Boolean = false,
    onClick: (() -> Unit)? = null,
) {
    Box(
        Modifier
            .size(38.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(background)
            .border(1.dp, border, RoundedCornerShape(12.dp))
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier),
        contentAlignment = Alignment.Center,
    ) {
        when {
            busy && progress != null && progress > 0f -> CircularProgressIndicator(
                progress = { progress }, modifier = Modifier.size(18.dp), color = C.Accent,
                trackColor = Color(0x26FFFFFF), strokeWidth = 2.dp,
            )
            busy -> CircularProgressIndicator(Modifier.size(18.dp), color = C.Accent, trackColor = Color(0x26FFFFFF), strokeWidth = 2.dp)
            icon != null -> Icon(painterResource(icon), null, tint = tint, modifier = Modifier.size(18.dp))
        }
    }
}

@Composable
fun FileRow(
    name: String,
    leading: (@Composable () -> Unit)? = null,
    dimmed: Boolean = false,
    onClick: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
    subtitle: @Composable () -> Unit,
    progress: Float? = null,
    trailing: @Composable () -> Unit = {},
) {
    Panel(modifier.fillMaxWidth(), shape = RoundedCornerShape(16.dp), onClick = onClick) {
        Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            if (leading != null) leading() else FileBadge(name)
            androidx.compose.foundation.layout.Column(
                Modifier.weight(1f).padding(horizontal = 12.dp)
            ) {
                Text(name, style = T.name.copy(color = if (dimmed) C.Muted else C.Text), maxLines = 1,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                Box(Modifier.padding(top = 2.dp)) { subtitle() }
                if (progress != null) {
                    ProgressBar(progress, Modifier.padding(top = 8.dp))
                }
            }
            trailing()
        }
    }
}

@Composable
fun ProgressBar(value: Float, modifier: Modifier = Modifier) {
    val animated by animateFloatAsState(value, animationSpec = tween(150, easing = LinearEasing), label = "bar")
    Box(
        modifier
            .fillMaxWidth()
            .height(4.dp)
            .clip(RoundedCornerShape(4.dp))
            .background(Color(0x12FFFFFF))
            .drawBehind {
                drawRoundRect(C.Accent, size = size.copy(width = size.width * animated.coerceIn(0f, 1f)),
                    cornerRadius = androidx.compose.ui.geometry.CornerRadius(size.height / 2))
            }
    )
}

@Composable
fun SectionHeader(title: String, trailing: @Composable RowScope.() -> Unit = {}) {
    Row(
        Modifier.fillMaxWidth().padding(start = 4.dp, end = 0.dp, top = 22.dp, bottom = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Text(title.uppercase(), style = T.label)
        Row(verticalAlignment = Alignment.CenterVertically, content = trailing)
    }
}

/** Small pill button used for "Download all" / "Clear". */
@Composable
fun Chip(
    text: String,
    @DrawableRes icon: Int? = null,
    color: Color = C.Text,
    background: Color = C.Surface,
    border: Color = C.Stroke,
    busy: Boolean = false,
    onClick: (() -> Unit)?,
) {
    Row(
        Modifier
            .clip(CircleShape)
            .background(background)
            .border(1.dp, border, CircleShape)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .padding(horizontal = 12.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        if (busy) CircularProgressIndicator(Modifier.size(12.dp), color = C.Accent, trackColor = Color(0x26FFFFFF), strokeWidth = 1.5.dp)
        else if (icon != null) Icon(painterResource(icon), null, tint = color, modifier = Modifier.size(14.dp))
        Text(text, style = T.sub.copy(color = color, fontWeight = FontWeight.Medium))
    }
}

@Composable
fun PulseDot(color: Color, pulsing: Boolean, size: Dp = 7.dp) {
    val transition = rememberInfiniteTransition(label = "pulse")
    val t by transition.animateFloat(
        0f, 1f, infiniteRepeatable(tween(1800, easing = LinearEasing), RepeatMode.Restart), label = "t",
    )
    Box(Modifier.size(size).drawBehind {
        if (pulsing) {
            val eased = 1f - (1f - t) * (1f - t)
            drawCircle(color.copy(alpha = 0.45f * (1f - eased)), radius = this.size.minDimension / 2 * (1f + 1.4f * eased))
        }
        drawCircle(color)
    })
}

@Composable
fun PrimaryButton(text: String, @DrawableRes icon: Int? = null, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) 0.97f else 1f, label = "press")
    Row(
        modifier
            .scale(scale)
            .height(54.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(C.Accent)
            .clickable(interaction, indication = null, onClick = onClick),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center,
    ) {
        if (icon != null) {
            Icon(painterResource(icon), null, tint = Color.White, modifier = Modifier.size(20.dp))
            Box(Modifier.size(10.dp))
        }
        Text(text, style = T.button.copy(color = Color.White), textAlign = TextAlign.Center)
    }
}

/** The app logo with its waves rippling outward from the document (same geometry as AppIcon.swift). */
@Composable
fun WavingLogo(size: Dp) {
    val transition = rememberInfiniteTransition(label = "waves")
    val t by transition.animateFloat(
        0f, 1f, infiniteRepeatable(tween(1800, easing = LinearEasing), RepeatMode.Restart), label = "t",
    )
    Box(Modifier.size(size)) {
        androidx.compose.foundation.Image(painterResource(app.beanslabs.shareit.R.drawable.ic_app_logo_base), null, Modifier.size(size))
        androidx.compose.foundation.Canvas(Modifier.size(size)) {
            val w = this.size.width
            val span = 0.6f * 180f / Math.PI.toFloat()           // ±0.6 rad, in degrees
            listOf(0.24f to 0.85f, 0.34f to 0.5f).forEachIndexed { i, (radius, rest) ->
                var phase = (t - i * 0.22f) % 1f
                if (phase < 0) phase += 1f
                val s = kotlin.math.sin(Math.PI * phase).toFloat()
                val alpha = rest * (0.25f + 0.75f * s * s)
                val r = radius * w
                val topLeft = androidx.compose.ui.geometry.Offset(w / 2 - r, w / 2 - r)
                val arcSize = androidx.compose.ui.geometry.Size(2 * r, 2 * r)
                val stroke = androidx.compose.ui.graphics.drawscope.Stroke(width = 0.05f * w, cap = androidx.compose.ui.graphics.StrokeCap.Round)
                for (start in listOf(-span, 180f - span)) {
                    drawArc(Color.White.copy(alpha = alpha), start, 2 * span, useCenter = false, topLeft = topLeft, size = arcSize, style = stroke)
                }
            }
        }
    }
}
