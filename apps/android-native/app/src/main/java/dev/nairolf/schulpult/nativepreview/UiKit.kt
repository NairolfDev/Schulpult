package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.util.Locale

/** Zweisprachiger Text: text("Deutsch", "English"). */
internal data class Copy(val english: Boolean) {
    operator fun invoke(german: String, english: String): String = if (this.english) english else german
    val locale: Locale get() = if (english) Locale.UK else Locale.GERMANY
}

/** Breites Layout ab 840 dp (Tablet, Chromebook, Desktop-Modus). */
internal const val WIDE_DP = 840

/** Karte wie in der Flutter-App: Fläche, dünner Rand, Radius 20, keine Schatten. */
@Composable
internal fun SpCard(modifier: Modifier = Modifier, onClick: (() -> Unit)? = null, color: Color = sp.surface, border: Color = sp.border, content: @Composable ColumnScope.() -> Unit) {
    val shape = RoundedCornerShape(20.dp)
    val m = modifier.clip(shape).background(color).border(1.dp, border, shape).let { if (onClick != null) it.clickable(onClick = onClick) else it }
    Column(m.padding(16.dp), content = content)
}

@Composable
internal fun ScreenHeader(title: String, subtitle: String? = null, modifier: Modifier = Modifier, actions: @Composable RowScope.() -> Unit = {}) {
    Row(modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.headlineMedium, color = sp.text1, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (subtitle != null) Text(subtitle, style = MaterialTheme.typography.bodyMedium, color = sp.text2, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        actions()
    }
}

@Composable
internal fun SectionLabel(text: String, modifier: Modifier = Modifier) =
    Text(text, modifier.padding(start = 4.dp, top = 8.dp, bottom = 2.dp), style = MaterialTheme.typography.labelLarge, color = sp.text2, fontWeight = FontWeight.SemiBold)

/** Voll gerundete Pille; ausgewählt = Akzentfläche. */
@Composable
internal fun Pill(label: String, selected: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier, sub: String? = null) {
    val bg = if (selected) sp.accent else sp.nested
    val fg = if (selected) sp.onAccent else sp.text1
    Column(modifier.clip(CircleShape).background(bg).clickable(onClick = onClick).padding(horizontal = 14.dp, vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Text(label, color = fg, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
        if (sub != null) Text(sub, color = fg.copy(alpha = 0.85f), fontSize = 12.sp)
    }
}

@Composable
internal fun Avatar(initials: String, size: Dp = 40.dp, modifier: Modifier = Modifier) {
    Box(modifier.size(size).clip(CircleShape).background(Brand.gradient), contentAlignment = Alignment.Center) {
        Text(initials, color = Color.White, fontWeight = FontWeight.Bold, fontSize = (size.value * 0.38f).sp)
    }
}

/** Logo: Verlaufsquadrat mit Punktraster (Blau nach Teal). */
@Composable
internal fun SchulpultLogo(size: Dp = 56.dp, modifier: Modifier = Modifier) {
    Canvas(modifier.size(size)) {
        drawRoundRect(Brand.gradient, size = this.size, cornerRadius = CornerRadius(this.size.width * 0.26f))
        val pad = this.size.width * 0.24f
        val step = (this.size.width - 2 * pad) / 4f
        for (x in 0..4) for (y in 0..4) drawCircle(Color.White.copy(alpha = if ((x + y) % 2 == 0) 1f else 0.7f), step * 0.2f, Offset(pad + x * step, pad + y * step))
    }
}

@Composable
internal fun SpField(value: String, change: (String) -> Unit, label: String, secret: Boolean = false, enabled: Boolean = true, keyboardType: KeyboardType = if (secret) KeyboardType.Password else KeyboardType.Text, modifier: Modifier = Modifier.fillMaxWidth()) {
    OutlinedTextField(
        value, change, modifier = modifier, label = { Text(label) }, singleLine = true, enabled = enabled, shape = RoundedCornerShape(14.dp),
        visualTransformation = if (secret) PasswordVisualTransformation() else VisualTransformation.None,
        keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
        colors = OutlinedTextFieldDefaults.colors(focusedContainerColor = sp.surface, unfocusedContainerColor = sp.surface, unfocusedBorderColor = sp.border),
    )
}

@Composable
internal fun PrimaryButton(label: String, onClick: () -> Unit, modifier: Modifier = Modifier.fillMaxWidth(), enabled: Boolean = true) =
    Button(onClick, modifier.heightIn(min = 52.dp), enabled = enabled, shape = RoundedCornerShape(16.dp)) { Text(label, fontWeight = FontWeight.SemiBold, fontSize = 16.sp) }

@Composable
internal fun SoftButton(label: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) =
    FilledTonalButton(onClick, modifier, enabled = enabled, shape = RoundedCornerShape(14.dp), colors = ButtonDefaults.filledTonalButtonColors(containerColor = sp.nested, contentColor = sp.text1)) { Text(label) }

@Composable
internal fun Banner(text: String, error: Boolean = false, modifier: Modifier = Modifier, action: (@Composable () -> Unit)? = null) {
    val tint = if (error) sp.cancelled else sp.accent
    Row(modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(tint.copy(alpha = 0.12f)).border(BorderStroke(1.dp, tint.copy(alpha = 0.4f)), RoundedCornerShape(16.dp)).padding(horizontal = 14.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(text, Modifier.weight(1f), color = sp.text1, style = MaterialTheme.typography.bodyMedium)
        action?.invoke()
    }
}

@Composable
internal fun SettingsGroup(title: String, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Column(modifier.fillMaxWidth()) {
        SectionLabel(title)
        SpCard(Modifier.fillMaxWidth()) { Column(verticalArrangement = Arrangement.spacedBy(6.dp), content = content) }
    }
}

@Composable
internal fun SwitchRow(title: String, detail: String? = null, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, color = sp.text1)
            if (detail != null) Text(detail, style = MaterialTheme.typography.bodySmall, color = sp.text2)
        }
        Switch(checked, onChange)
    }
}

internal fun initialsOf(username: String): String {
    val parts = username.split('.', ' ', '_', '-', '@').filter { it.isNotBlank() }
    return when {
        parts.size >= 2 -> "${parts[0].first()}${parts[1].first()}"
        parts.size == 1 -> parts[0].take(2)
        else -> "?"
    }.uppercase()
}

internal fun firstNameOf(username: String): String {
    val first = username.substringBefore('@').split('.', ' ', '_', '-').firstOrNull { it.isNotBlank() }.orEmpty()
    return first.replaceFirstChar { it.uppercase() }
}

internal object Ico {
    val home = Icons.Outlined.Dashboard
    val plan = Icons.Outlined.ViewWeek
    val tasks = Icons.Outlined.Assignment
    val grades = Icons.Outlined.School
    val more = Icons.Outlined.Menu
    val absences = Icons.Outlined.EventBusy
    val messages = Icons.Outlined.Mail
    val search = Icons.Outlined.Search
    val rooms = Icons.Outlined.TravelExplore
    val settings = Icons.Outlined.Settings
    val edu = Icons.Outlined.MenuBook
    val refresh = Icons.Outlined.Refresh
    val back = Icons.Outlined.ChevronLeft
    val next = Icons.Outlined.ChevronRight
    val calendar = Icons.Outlined.CalendarToday
    val cancelled: ImageVector = Icons.Outlined.Block
    val swap = Icons.Outlined.SwapHoriz
    val star = Icons.Outlined.Star
    val note = Icons.Outlined.EditNote
    val dayList = Icons.Outlined.ViewAgenda
    val tune = Icons.Outlined.Tune
    val quiz = Icons.Outlined.Quiz
    val news = Icons.Outlined.Newspaper
    val holiday = Icons.Outlined.BeachAccess
    val exam = Icons.Outlined.FactCheck
    val homework = Icons.Outlined.EditNote
    val changes = Icons.Outlined.PublishedWithChanges
    val person = Icons.Outlined.Person
    val logout = Icons.Outlined.Logout
    val palette = Icons.Outlined.Palette
    val more3 = Icons.Outlined.MoreVert
    val expand = Icons.Outlined.ExpandLess
}
