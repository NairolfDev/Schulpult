package dev.nairolf.schulpult.nativepreview

import androidx.compose.material3.lightColorScheme
import androidx.compose.ui.graphics.Color

private val blue = Color(0xFF2563EB)
private val deepBlue = Color(0xFF1D4ED8)
private val teal = Color(0xFF0D9488)
private val blueContainer = Color(0xFFE2ECFF)
private val tealContainer = Color(0xFFCBF4EF)
private val ink = Color(0xFF142238)
private val slate = Color(0xFF44556B)
private val border = Color(0xFF77889D)
private val softBorder = Color(0xFFD4DFEC)
private val background = Color(0xFFF6F8FC)
private val white = Color.White

internal val schulpultLightColors = lightColorScheme(
    primary = blue,
    onPrimary = white,
    primaryContainer = blueContainer,
    onPrimaryContainer = ink,
    inversePrimary = Color(0xFFB5CEFF),
    primaryFixed = blueContainer,
    primaryFixedDim = Color(0xFFB5CEFF),
    onPrimaryFixed = ink,
    onPrimaryFixedVariant = deepBlue,
    secondary = teal,
    onSecondary = ink,
    secondaryContainer = tealContainer,
    onSecondaryContainer = ink,
    secondaryFixed = tealContainer,
    secondaryFixedDim = Color(0xFF99E4DA),
    onSecondaryFixed = ink,
    onSecondaryFixedVariant = ink,
    tertiary = deepBlue,
    onTertiary = white,
    tertiaryContainer = blueContainer,
    onTertiaryContainer = ink,
    tertiaryFixed = blueContainer,
    tertiaryFixedDim = Color(0xFFB5CEFF),
    onTertiaryFixed = ink,
    onTertiaryFixedVariant = deepBlue,
    background = background,
    onBackground = ink,
    surface = background,
    onSurface = ink,
    surfaceVariant = blueContainer,
    onSurfaceVariant = slate,
    surfaceTint = blue,
    inverseSurface = ink,
    inverseOnSurface = white,
    surfaceBright = white,
    surfaceDim = Color(0xFFDFE8F4),
    surfaceContainerLowest = white,
    surfaceContainerLow = Color(0xFFF0F5FB),
    surfaceContainer = Color(0xFFEBF1F8),
    surfaceContainerHigh = Color(0xFFE6EEF8),
    surfaceContainerHighest = Color(0xFFDFE8F4),
    outline = border,
    outlineVariant = softBorder,
)
