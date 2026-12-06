package app.beanslabs.shareit.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import app.beanslabs.shareit.R

/** Same palette as the Mac app and the web page. */
object C {
    val Bg = Color(0xFF0E1015)
    val Surface = Color(0xFF161921)
    val Surface2 = Color(0xFF1C2029)
    val Stroke = Color(0x12FFFFFF)
    val StrokeStrong = Color(0x38FFFFFF)
    val Text = Color(0xFFECEEF3)
    val Muted = Color(0xFF8B91A1)
    val Accent = Color(0xFF4C8DFF)    // electric blue: primary
    val Ok = Color(0xFF3DDC97)        // green: live / done
    val Danger = Color(0xFFFF6B6B)
}

/** Rubik as static instances (variable-axis weights aren't applied reliably on every Android version). */
val Rubik = FontFamily(
    Font(R.font.rubik_regular, FontWeight.Normal),
    Font(R.font.rubik_medium, FontWeight.Medium),
    Font(R.font.rubik_semibold, FontWeight.SemiBold),
    Font(R.font.rubik_bold, FontWeight.Bold),
)

object T {
    val title = TextStyle(fontFamily = Rubik, fontWeight = FontWeight.SemiBold, fontSize = 19.sp, color = C.Text)
    val hero = TextStyle(fontFamily = Rubik, fontWeight = FontWeight.SemiBold, fontSize = 28.sp, color = C.Text)
    val heading = TextStyle(fontFamily = Rubik, fontWeight = FontWeight.SemiBold, fontSize = 17.sp, color = C.Text)
    val body = TextStyle(fontFamily = Rubik, fontWeight = FontWeight.Normal, fontSize = 15.sp, color = C.Text)
    val name = TextStyle(fontFamily = Rubik, fontWeight = FontWeight.Medium, fontSize = 14.5.sp, color = C.Text)
    val sub = TextStyle(fontFamily = Rubik, fontWeight = FontWeight.Normal, fontSize = 12.5.sp, color = C.Muted)
    val muted = TextStyle(fontFamily = Rubik, fontWeight = FontWeight.Normal, fontSize = 13.5.sp, color = C.Muted)
    val label = TextStyle(fontFamily = Rubik, fontWeight = FontWeight.Medium, fontSize = 12.sp, letterSpacing = 1.sp, color = C.Muted)
    val button = TextStyle(fontFamily = Rubik, fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
}

@Composable
fun ShareItTheme(content: @Composable () -> Unit) {
    val base = Typography()
    MaterialTheme(
        colorScheme = darkColorScheme(
            primary = C.Accent,
            onPrimary = Color.White,
            secondary = C.Accent,
            background = C.Bg,
            onBackground = C.Text,
            surface = C.Surface,
            onSurface = C.Text,
            surfaceContainer = C.Surface2,
            surfaceContainerHigh = C.Surface2,
            surfaceContainerHighest = C.Surface2,
            onSurfaceVariant = C.Muted,
            outline = C.Muted,
            error = C.Danger,
        ),
        typography = Typography(
            bodyLarge = base.bodyLarge.copy(fontFamily = Rubik),
            bodyMedium = base.bodyMedium.copy(fontFamily = Rubik),
            bodySmall = base.bodySmall.copy(fontFamily = Rubik),
            titleLarge = base.titleLarge.copy(fontFamily = Rubik),
            titleMedium = base.titleMedium.copy(fontFamily = Rubik),
            labelLarge = base.labelLarge.copy(fontFamily = Rubik),
            labelMedium = base.labelMedium.copy(fontFamily = Rubik),
            headlineSmall = base.headlineSmall.copy(fontFamily = Rubik),
        ),
        content = content,
    )
}
