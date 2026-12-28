package com.duas.fms.core.ui

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.ExperimentalTextApi
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import com.duas.fms.core.R

private val Primary = Color(0xFF3B44FF)

private val Light = lightColorScheme(
    primary = Primary,
    onPrimary = Color.White,
    secondary = Primary,
    background = Color.White,
    onBackground = Color.Black,
    surface = Color.White,
    onSurface = Color.Black,
    onSurfaceVariant = Color(0xFF444444),
    surfaceContainer = Color(0xFFF2F2F2),
    outline = Color(0xFF8A8A8A),
    outlineVariant = Color(0xFFE4E4E4),
)

private val Dark = darkColorScheme(
    primary = Primary,
    onPrimary = Color.White,
    secondary = Color(0xFF8EA0FF),
    background = Color(0xFF121212),
    onBackground = Color.White,
    surface = Color(0xFF121212),
    onSurface = Color.White,
    onSurfaceVariant = Color(0xFFC0C0C0),
    surfaceContainer = Color(0xFF252525),
    outline = Color(0xFF7A7A7A),
    outlineVariant = Color(0xFF393939),
)

@OptIn(ExperimentalTextApi::class)
private fun inter(weight: FontWeight) =
    Font(R.font.inter, weight, variationSettings = FontVariation.Settings(FontVariation.weight(weight.weight)))

private val Inter = FontFamily(inter(FontWeight.Normal), inter(FontWeight.SemiBold), inter(FontWeight.Bold))

private val Type = Typography(
    headlineMedium = style(FontWeight.Bold, 28.sp, 35.sp, (-0.02f * 28).sp),
    titleMedium = style(FontWeight.Bold, 16.sp, 24.sp),
    bodyLarge = style(FontWeight.Normal, 16.sp, 24.sp),
    labelLarge = style(FontWeight.SemiBold, 16.sp, 24.sp),
    labelSmall = style(FontWeight.SemiBold, 11.sp, 16.sp),
)

private fun style(
    weight: FontWeight,
    size: TextUnit,
    line: TextUnit,
    spacing: TextUnit = 0.sp,
) = TextStyle(fontFamily = Inter, fontWeight = weight, fontSize = size, lineHeight = line, letterSpacing = spacing)

@Composable
fun FmsTheme(dark: Boolean, content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = if (dark) Dark else Light, typography = Type, content = content)
}
