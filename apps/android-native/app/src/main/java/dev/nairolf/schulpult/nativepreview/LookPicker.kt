package dev.nairolf.schulpult.nativepreview

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import java.time.LocalDateTime

/** Wann die Auswahl erscheint: beim ersten Start ohne Schließen, einmal nach dem Update und aus den Einstellungen mit Schließen. */
internal enum class PickerMode { NONE, FIRST_START, CLOSABLE }
internal fun pickerMode(lookChosen: Boolean, hasSession: Boolean, opened: Boolean): PickerMode = when {
    opened -> PickerMode.CLOSABLE
    lookChosen -> PickerMode.NONE
    hasSession -> PickerMode.CLOSABLE
    else -> PickerMode.FIRST_START
}

/** Erfundener Vormittag für die Vorschau, unabhängig von echten Daten und Uhrzeit. */
private val sampleNow = LocalDateTime.of(2026, 12, 15, 10, 20)
private fun sample(text: Copy) = listOf(
    Lesson(1, 20261215, 955, 1045, "GGP", "112", "BAU", text("Geografie", "Geography"), "normal"),
    Lesson(2, 20261215, 1045, 1135, "AM", "112", "MAY", text("Mathematik", "Mathematics"), "normal"),
)

/**
 * Look wählen: beim ersten Start, einmal nach dem Update und aus den Einstellungen.
 * [onClose] null = erster Start, dort gibt es nur „Diesen nehmen“; der Linienplan ist schon ausgewählt.
 */
@Composable
internal fun LookPicker(text: Copy, current: Look, onLanguage: (() -> Unit)?, onClose: (() -> Unit)?, onTake: (Look) -> Unit) {
    var picked by rememberSaveable { mutableStateOf(current) }
    if (onClose != null) BackHandler(onBack = onClose)
    BoxWithConstraints(Modifier.fillMaxSize().background(sp.canvas).statusBarsPadding().navigationBarsPadding()) {
        val wide = maxWidth >= WIDE_DP.dp
        SystemBars(sp.canvas, sp.canvas)
        Column(Modifier.fillMaxSize()) {
            Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
                Row(verticalAlignment = Alignment.Top) {
                    Column(Modifier.weight(1f)) {
                        Text(text("Wie soll Schulpult aussehen?", "How should Schulpult look?"), style = MaterialTheme.typography.headlineSmall, color = sp.text1)
                        Text(text("Du kannst das jederzeit in den Einstellungen ändern.", "You can change this in the settings at any time."), Modifier.padding(top = 4.dp), style = MaterialTheme.typography.bodyLarge, color = sp.text2)
                    }
                    if (onLanguage != null) SoftButton(if (text.english) "DE" else "EN", onLanguage)
                    if (onClose != null) IconButton(onClose) { Icon(Ico.close, text("Schließen", "Close"), tint = sp.text1) }
                }
                val option: @Composable (Look, Modifier) -> Unit = { look, m -> LookOption(look, text, look == picked, m) { picked = look } }
                if (wide) Row(Modifier.selectableGroup(), horizontalArrangement = Arrangement.spacedBy(16.dp)) { Look.entries.forEach { option(it, Modifier.weight(1f)) } }
                else Column(Modifier.selectableGroup(), verticalArrangement = Arrangement.spacedBy(20.dp)) { Look.entries.forEach { option(it, Modifier.fillMaxWidth()) } }
            }
            Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp), contentAlignment = Alignment.Center) {
                PrimaryButton(text("Diesen nehmen", "Use this one"), { onTake(picked) }, Modifier.widthIn(max = 460.dp).fillMaxWidth())
            }
        }
    }
}

/** Vorschau aus den echten Bausteinen, darunter Name und ein Satz. */
@Composable
private fun LookOption(look: Look, text: Copy, selected: Boolean, modifier: Modifier, onSelect: () -> Unit) {
    val outer = sp
    Column(
        modifier.clip(outer.controlShape).border(if (selected) 3.dp else 1.dp, if (selected) outer.accent else outer.border, outer.controlShape)
            .selectable(selected, role = Role.RadioButton, onClick = onSelect).padding(3.dp),
    ) {
        Row(Modifier.fillMaxWidth().padding(start = 4.dp, end = 12.dp, top = 8.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            RadioButton(selected, onClick = null, Modifier.padding(12.dp), colors = RadioButtonDefaults.colors(selectedColor = outer.accent, unselectedColor = outer.text2))
            Column(Modifier.weight(1f)) {
                Text(text(look.de, look.en), style = MaterialTheme.typography.titleMedium, color = outer.text1)
                Text(text(look.claimDe, look.claimEn), style = MaterialTheme.typography.bodyMedium, color = outer.text2)
            }
        }
        // Die Vorschau ist ein Bild aus Bausteinen: feste Schriftgröße, für Vorlesehilfen stumm.
        val density = LocalDensity.current
        CompositionLocalProvider(LocalDensity provides Density(density.density, 1f)) {
            LookTheme(look, outer.dark, UiPrefs.mode == ThemeMode.AMOLED) { LookPreview(text) }
        }
    }
}

@Composable
private fun LookPreview(text: Copy) {
    val lessons = remember(text) { sample(text) }
    val state = remember(lessons) { nowState(lessons, sampleNow) }
    Column(Modifier.fillMaxWidth().paper().clearAndSetSemantics {}) {
        NowBlock(state, text, null, if (sp.look == Look.HEFT) Modifier.padding(start = 16.dp, end = 12.dp, top = 16.dp) else Modifier)
        Box(Modifier.padding(start = if (sp.look == Look.HEFT) 42.dp else if (sp.look == Look.BLOCK) 0.dp else 16.dp, end = if (sp.look == Look.BLOCK) 0.dp else 16.dp, top = if (sp.look == Look.BLOCK) 0.dp else 14.dp, bottom = if (sp.look == Look.BLOCK) 0.dp else 10.dp)) {
            // Ohne eigene Klicks: Die ganze Karte ist die Auswahl.
            DayList(text, if (sp.look == Look.LINIE) lessons else lessons.drop(1), sampleNow, { false }, null)
        }
    }
}

/** Zeile „Aussehen“ in den Einstellungen. */
@Composable
internal fun LookSetting(text: Copy, onChange: () -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f)) {
            Text(text(UiPrefs.look.de, UiPrefs.look.en), style = MaterialTheme.typography.titleSmall, color = sp.text1)
            Text(text(UiPrefs.look.claimDe, UiPrefs.look.claimEn), style = MaterialTheme.typography.bodySmall, color = sp.text2)
        }
        SoftButton(text("Ändern", "Change"), onChange, icon = Ico.palette)
    }
}
