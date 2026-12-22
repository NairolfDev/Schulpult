package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.*
import androidx.compose.material.icons.outlined.*
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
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

/** Karte: Fläche und dünner Rand, in den Farbblöcken ohne Rand. Keine Schatten. */
@Composable
internal fun SpCard(modifier: Modifier = Modifier, onClick: (() -> Unit)? = null, color: Color = sp.surface, border: Color = if (sp.look == Look.BLOCK) Color.Transparent else sp.border, content: @Composable ColumnScope.() -> Unit) {
    val shape = sp.cardShape
    val m = modifier.clip(shape).background(color).border(1.dp, border, shape).let { if (onClick != null) it.clickable(onClick = onClick) else it }
    Column(m.padding(16.dp), content = content)
}

/** Grund des Screens; im Heft kariertes Papier mit rotem Rand. */
@Composable
internal fun Modifier.paper(margin: Boolean = true): Modifier {
    val c = sp
    return if (c.look != Look.HEFT) background(c.canvas) else background(c.canvas).drawBehind {
        val step = 20.dp.toPx(); val line = 1.dp.toPx()
        var x = 0f; while (x < size.width) { drawRect(c.gridLine, Offset(x, 0f), Size(line, size.height)); x += step }
        var y = 0f; while (y < size.height) { drawRect(c.gridLine, Offset(0f, y), Size(size.width, line)); y += step }
        if (margin) drawRect(c.margin, Offset(30.dp.toPx(), 0f), Size(2.dp.toPx(), size.height))
    }
}

/** Kopf des Screens samt Statusleiste. Das Heft hat keinen eigenen Streifen, dort läuft das Papier durch. */
@Composable
internal fun Modifier.headerArea(fill: Color = sp.header): Modifier =
    fillMaxWidth().then(if (sp.look == Look.HEFT) Modifier else Modifier.background(fill)).statusBarsPadding()

/** Kopfzeile; Symbole in [actions] zeichnen mit sp.onHeader. */
@Composable
internal fun ScreenHeader(title: String, subtitle: String? = null, modifier: Modifier = Modifier, actions: @Composable RowScope.() -> Unit = {}) {
    Row(modifier.headerArea().padding(start = if (sp.look == Look.HEFT) 42.dp else 20.dp, end = 12.dp, top = 12.dp, bottom = 12.dp).heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            // Neben vielen Knöpfen verkleinert sich der Titel, statt abgeschnitten zu werden.
            val style = MaterialTheme.typography.headlineMedium
            Text(title, style = style, autoSize = TextAutoSize.StepBased(minFontSize = with(LocalDensity.current) { 16.dp.toSp() }, maxFontSize = style.fontSize), color = sp.onHeader, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (subtitle != null) Text(subtitle, style = MaterialTheme.typography.bodyMedium, fontWeight = if (sp.look == Look.LINIE) FontWeight.SemiBold else null, color = if (sp.look == Look.LINIE) sp.onHeader else sp.text2, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
        actions()
    }
}

@Composable
internal fun SectionLabel(text: String, modifier: Modifier = Modifier) =
    Text(text, modifier.padding(start = 4.dp, top = 8.dp, bottom = 2.dp), style = MaterialTheme.typography.titleSmall, color = sp.text1)

/** Auswahl in der Form des Looks; ausgewählt = Akzentfläche. */
@Composable
internal fun Pill(label: String, selected: Boolean, onClick: () -> Unit, modifier: Modifier = Modifier, sub: String? = null) {
    val bg = if (selected) sp.accent else sp.nested
    val fg = if (selected) sp.onAccent else sp.text1
    Column(modifier.heightIn(min = 48.dp).clip(sp.controlShape).background(bg).selectable(selected, role = Role.Tab, onClick = onClick).padding(horizontal = 14.dp, vertical = 6.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
        Text(label, color = fg, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        if (sub != null) Text(sub, color = fg, fontSize = 13.sp, maxLines = 2, textAlign = TextAlign.Center)
    }
}

/** Segmentierte Auswahlpille wie in der Flutter-App (Offen | Alle, Offen | Entschuldigt | Alle). */
@Composable
internal fun SegmentedPill(
    options: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    expand: Boolean = false,
) {
    Row(
        modifier
            .clip(sp.controlShape)
            .background(sp.surface)
            .border(1.dp, sp.border, sp.controlShape),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        options.forEachIndexed { i, label ->
            if (i > 0) Box(Modifier.width(1.dp).height(26.dp).background(sp.border))
            val selected = i == selectedIndex
            Box(
                Modifier
                    .then(if (expand) Modifier.weight(1f) else Modifier)
                    .heightIn(min = 48.dp)
                    .background(if (selected) sp.accent else Color.Transparent)
                    .selectable(selected, role = Role.Tab) { onSelect(i) }
                    .padding(horizontal = if (expand) 8.dp else 16.dp, vertical = 10.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    color = if (selected) sp.onAccent else sp.text1,
                    fontWeight = if (selected) FontWeight.Bold else FontWeight.SemiBold,
                    autoSize = TextAutoSize.StepBased(with(LocalDensity.current) { 13.dp.toSp() }, 15.sp, 0.5.sp),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

/** Flache Tab-Leiste mit Unterstreichung wie in Planer und Noten der Flutter-App. */
@Composable
internal fun UnderlineTabs(
    tabs: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    scrollable: Boolean = true,
) {
    Column(modifier.fillMaxWidth()) {
        val rowMod = if (scrollable) {
            Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(start = sp.sideStart - 12.dp, end = 12.dp)
        } else {
            Modifier.fillMaxWidth().padding(start = sp.sideStart - 12.dp, end = 12.dp)
        }
        Row(rowMod, horizontalArrangement = Arrangement.spacedBy(if (scrollable) 6.dp else 0.dp)) {
            tabs.forEachIndexed { i, label ->
                val selected = i == selectedIndex
                Column(
                    Modifier
                        .then(if (!scrollable) Modifier.weight(1f) else Modifier)
                        .selectable(selected, role = Role.Tab) { onSelect(i) }
                        .padding(horizontal = 12.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Text(
                        label,
                        modifier = Modifier.padding(top = 12.dp, bottom = 12.dp),
                        color = if (selected) sp.accent else sp.text2,
                        fontWeight = if (selected) FontWeight.Bold else FontWeight.SemiBold,
                        fontSize = 15.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Box(
                        Modifier
                            .then(if (scrollable) Modifier.widthIn(min = 48.dp) else Modifier.fillMaxWidth())
                            .height(if (sp.look == Look.HEFT) 3.dp else 4.dp)
                            .background(if (selected) sp.accent else Color.Transparent),
                    )
                }
            }
        }
        HorizontalDivider(color = sp.border, thickness = 1.dp)
    }
}

/** Runder Abhak-Kreis wie bei Hausübungen in der Flutter-App (48 dp Tippfläche). */
@Composable
internal fun CheckRing(
    checked: Boolean,
    onToggle: () -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    ringColor: Color = sp.homework,
    checkedColor: Color = sp.success,
    size: Dp = 24.dp,
) {
    Box(
        modifier
            .size(48.dp)
            .clip(CircleShape)
            .toggleable(checked, enabled = enabled, role = Role.Checkbox) { onToggle() },
        contentAlignment = Alignment.Center,
    ) {
        val alpha = if (enabled) 1f else 0.45f
        Box(
            Modifier
                .size(size)
                .clip(CircleShape)
                .background(if (checked) checkedColor.copy(alpha = alpha) else Color.Transparent)
                .border(2.dp, (if (checked) checkedColor else ringColor).copy(alpha = alpha), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            if (checked) Icon(Ico.check, null, Modifier.size(size * 0.66f), tint = readableOn(checkedColor))
        }
    }
}

@Composable
internal fun Avatar(initials: String, size: Dp = 40.dp, modifier: Modifier = Modifier, fill: Color = sp.accent, on: Color = sp.onAccent) {
    Box(modifier.size(size).clip(CircleShape).background(fill), contentAlignment = Alignment.Center) {
        // Feste Größe: Die Kürzel sollen auch bei großer Systemschrift in den Kreis passen.
        Text(initials, color = on, fontWeight = FontWeight.Bold, fontSize = with(LocalDensity.current) { (size * 0.38f).toSp() }, maxLines = 1, softWrap = false)
    }
}

/** Logo: Quadrat mit Punktraster in der Akzentfarbe. */
@Composable
internal fun SchulpultLogo(size: Dp = 56.dp, modifier: Modifier = Modifier) {
    val fill = sp.accent; val dots = sp.onAccent
    Canvas(modifier.size(size)) {
        drawRoundRect(fill, size = this.size, cornerRadius = CornerRadius(this.size.width * 0.26f))
        val pad = this.size.width * 0.24f
        val step = (this.size.width - 2 * pad) / 4f
        for (x in 0..4) for (y in 0..4) drawCircle(dots.copy(alpha = if ((x + y) % 2 == 0) 1f else 0.7f), step * 0.2f, Offset(pad + x * step, pad + y * step))
    }
}

@Composable
internal fun spFieldColors() = OutlinedTextFieldDefaults.colors(
    focusedContainerColor = sp.surface,
    unfocusedContainerColor = sp.surface,
    focusedBorderColor = sp.accent,
    unfocusedBorderColor = sp.border,
    focusedLabelColor = sp.accent,
    unfocusedLabelColor = sp.text2,
    cursorColor = sp.accent,
    focusedTextColor = sp.text1,
    unfocusedTextColor = sp.text1,
)

@Composable
internal fun SpField(value: String, change: (String) -> Unit, label: String, secret: Boolean = false, enabled: Boolean = true, keyboardType: KeyboardType = if (secret) KeyboardType.Password else KeyboardType.Text, modifier: Modifier = Modifier.fillMaxWidth()) {
    OutlinedTextField(
        value, change, modifier = modifier, label = { Text(label) }, singleLine = true, enabled = enabled, shape = sp.controlShape,
        visualTransformation = if (secret) PasswordVisualTransformation() else VisualTransformation.None,
        keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
        colors = spFieldColors(),
    )
}

@Composable
internal fun PrimaryButton(label: String, onClick: () -> Unit, modifier: Modifier = Modifier.fillMaxWidth(), enabled: Boolean = true, icon: ImageVector? = null) =
    Button(
        onClick,
        modifier.heightIn(min = 52.dp),
        enabled = enabled,
        shape = sp.controlShape,
        colors = ButtonDefaults.buttonColors(
            containerColor = sp.accent,
            contentColor = sp.onAccent,
            disabledContainerColor = sp.nested,
            disabledContentColor = sp.text2,
        ),
        elevation = ButtonDefaults.buttonElevation(0.dp, 0.dp, 0.dp, 0.dp, 0.dp),
    ) {
        if (icon != null) {
            Icon(icon, null, Modifier.size(18.dp))
            Spacer(Modifier.width(8.dp))
        }
        Text(label, fontWeight = FontWeight.SemiBold, fontSize = 16.sp, maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
    }

@Composable
internal fun SoftButton(label: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, icon: ImageVector? = null, contentColor: Color = sp.text1) =
    FilledTonalButton(
        onClick,
        modifier.heightIn(min = 48.dp),
        enabled = enabled,
        shape = sp.controlShape,
        colors = ButtonDefaults.filledTonalButtonColors(
            containerColor = sp.nested,
            contentColor = contentColor,
            disabledContainerColor = sp.nested.copy(alpha = 0.55f),
            disabledContentColor = sp.text2,
        ),
    ) {
        if (icon != null) {
            Icon(icon, null, Modifier.size(17.dp))
            Spacer(Modifier.width(6.dp))
        }
        Text(label, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }

@Composable
internal fun Banner(text: String, error: Boolean = false, modifier: Modifier = Modifier, action: (@Composable () -> Unit)? = null) {
    val tint = if (error) sp.cancelled else sp.accent
    Row(modifier.fillMaxWidth().clip(sp.controlShape).background(sp.surface).background(tint.copy(alpha = 0.12f)).border(BorderStroke(1.dp, tint), sp.controlShape).padding(horizontal = 14.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(text, Modifier.weight(1f), color = sp.text1, style = MaterialTheme.typography.bodyMedium)
        action?.invoke()
    }
}

@Composable
internal fun SettingsGroup(title: String, modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Column(modifier.fillMaxWidth()) {
        SectionLabel(title)
        SpCard(Modifier.fillMaxWidth()) { Column(verticalArrangement = Arrangement.spacedBy(8.dp), content = content) }
    }
}

@Composable
internal fun spSwitchColors() = SwitchDefaults.colors(
    checkedThumbColor = sp.onAccent,
    checkedTrackColor = sp.accent,
    checkedBorderColor = sp.accent,
    uncheckedThumbColor = if (sp.dark) sp.text2 else sp.text2,
    uncheckedTrackColor = sp.nested,
    uncheckedBorderColor = sp.border,
)

@Composable
internal fun SwitchRow(title: String, detail: String? = null, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f)) {
            Text(title, color = sp.text1, style = MaterialTheme.typography.bodyLarge)
            if (detail != null) Text(detail, style = MaterialTheme.typography.bodySmall, color = sp.text2)
        }
        Switch(checked, onChange, colors = spSwitchColors())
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
    val tasks = Icons.AutoMirrored.Outlined.Assignment
    val grades = Icons.Outlined.School
    val more = Icons.Outlined.Menu
    val absences = Icons.Outlined.EventBusy
    val messages = Icons.Outlined.Mail
    val search = Icons.Outlined.Search
    val rooms = Icons.Outlined.TravelExplore
    val settings = Icons.Outlined.Settings
    val edu = Icons.AutoMirrored.Outlined.MenuBook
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
    val exam = Icons.AutoMirrored.Outlined.FactCheck
    val homework = Icons.Outlined.EditNote
    val changes = Icons.Outlined.PublishedWithChanges
    val person = Icons.Outlined.Person
    val logout = Icons.AutoMirrored.Outlined.Logout
    val palette = Icons.Outlined.Palette
    val more3 = Icons.Outlined.MoreVert
    val expand = Icons.Outlined.ExpandLess
    val add = Icons.Outlined.Add
    val delete = Icons.Outlined.Delete
    val edit = Icons.Outlined.Edit
    val check = Icons.Outlined.Check
    val checkCircle = Icons.Outlined.CheckCircle
    val print = Icons.Outlined.Print
    val download = Icons.Outlined.Download
    val share = Icons.Outlined.Share
    val forum = Icons.Outlined.Forum
    val room = Icons.Outlined.MeetingRoom
    val group = Icons.Outlined.Groups
    val file = Icons.Outlined.Description
    val undo = Icons.AutoMirrored.Outlined.Undo
    val upload = Icons.Outlined.UploadFile
    val notifications = Icons.Outlined.Notifications
    val openInNew = Icons.AutoMirrored.Outlined.OpenInNew
    val schedule = Icons.Outlined.Schedule
    val trending = Icons.AutoMirrored.Outlined.TrendingUp
    val close = Icons.Outlined.Close
    val info = Icons.Outlined.Info
    val bolt = Icons.Outlined.Bolt
    val classbook = Icons.AutoMirrored.Outlined.MenuBook
    val send = Icons.AutoMirrored.Outlined.Send
    val chevronDown = Icons.Outlined.ExpandMore
    val arrowBack = Icons.AutoMirrored.Outlined.ArrowBack
}

/** Notenfarbe von 1 (gut) bis 5 (rot) aus den Statusrollen. */
internal fun gradeColor(grade: Double, c: SpColors): Color = when {
    grade < 1.5 -> c.success
    grade < 2.5 -> c.homework
    grade < 3.5 -> c.roomChange
    grade < 4.5 -> c.substitution
    else -> c.cancelled
}

/** Statuswort mit Rand in Statusfarbe; ohne Tönung, damit der Text überall lesbar bleibt. */
@Composable
internal fun StatusPill(label: String, color: Color, modifier: Modifier = Modifier) {
    Text(
        label,
        modifier.border(1.5.dp, color, sp.controlShape).padding(horizontal = 8.dp, vertical = 3.dp),
        color = color,
        fontSize = 13.sp,
        fontWeight = FontWeight.SemiBold,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
    )
}

@Composable
internal fun IconBadge(icon: ImageVector, color: Color, size: Dp = 40.dp, modifier: Modifier = Modifier) {
    Box(modifier.size(size).clip(sp.controlShape).background(color.copy(alpha = 0.12f)), contentAlignment = Alignment.Center) {
        Icon(icon, null, Modifier.size(size * 0.55f), tint = color)
    }
}

@Composable
internal fun EmptyStateCard(icon: ImageVector, title: String, message: String? = null, modifier: Modifier = Modifier, action: (@Composable () -> Unit)? = null) {
    SpCard(modifier.fillMaxWidth()) {
        Column(Modifier.fillMaxWidth().padding(vertical = 18.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            IconBadge(icon, sp.accent, 52.dp)
            Text(title, style = MaterialTheme.typography.titleMedium, color = sp.text1, fontWeight = FontWeight.SemiBold)
            if (!message.isNullOrBlank()) Text(message, style = MaterialTheme.typography.bodySmall, color = sp.text2, textAlign = TextAlign.Center)
            if (action != null) { Spacer(Modifier.height(4.dp)); action() }
        }
    }
}

@Composable
internal fun SpDialog(
    onDismissRequest: () -> Unit,
    title: @Composable () -> Unit,
    text: @Composable () -> Unit,
    confirmButton: @Composable () -> Unit,
    dismissButton: (@Composable () -> Unit)? = null,
) = AlertDialog(
    onDismissRequest = onDismissRequest,
    containerColor = sp.surface,
    titleContentColor = sp.text1,
    textContentColor = sp.text1,
    shape = sp.cardShape,
    title = title,
    text = text,
    confirmButton = confirmButton,
    dismissButton = dismissButton,
)

/** Rückfrage vor etwas, das auf diesem Gerät Daten löscht. */
@Composable
internal fun ConfirmDialog(text: Copy, title: String, body: String, action: String, onDismiss: () -> Unit, onConfirm: () -> Unit) = SpDialog(
    onDismissRequest = onDismiss,
    title = { Text(title) },
    text = { Text(body) },
    confirmButton = { TextButton(onClick = onConfirm) { Text(action, color = sp.cancelled, fontWeight = FontWeight.SemiBold) } },
    dismissButton = { TextButton(onClick = onDismiss) { Text(text("Abbrechen", "Cancel"), color = sp.text2) } },
)
