package dev.nairolf.schulpult.nativepreview

import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.key
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/**
 * Gespeicherter Stand eines Datensatzes. [key] bindet ihn an Profil und Datensatz: Beim Wechsel von Woche, Profil oder
 * Nachricht gibt es kein Bild, in dem noch die Daten des vorigen Ziels stehen.
 */
@Composable
internal fun rememberEntry(store: SchoolStore, scope: String, key: String): SchoolStore.Entry =
    key(scope, key) { store.state(scope, key).collectAsState().value }

/** „Stand …“ ist immer die Speicherzeit der gezeigten Daten; heute reicht die Uhrzeit. */
internal fun standText(at: Instant?, text: Copy, now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): String? = at?.atZone(zone)?.let { saved ->
    val format = if (saved.toLocalDate() == now.atZone(zone).toLocalDate()) DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT) else DateTimeFormatter.ofLocalizedDateTime(FormatStyle.SHORT)
    text("Stand ", "As of ") + format.withLocale(text.locale).format(saved)
}

/** Text, solange es keine Daten gibt; null, sobald Inhalt da ist und „Keine …“ erlaubt ist. */
internal fun loadHint(state: LoadState, text: Copy): String? = when (state) {
    LoadState.FIRST_LOAD -> text("Wird geladen …", "Loading …")
    LoadState.FAILED -> text("Konnte nicht geladen werden. Zieh nach unten, um es noch einmal zu versuchen.", "Could not be loaded. Pull down to try again.")
    LoadState.FORBIDDEN -> text("Von deiner Schule nicht freigegeben.", "Not enabled by your school.")
    LoadState.CONTENT, LoadState.CONTENT_STALE -> null
}

/** Ein Datensatz mit seinem gelesenen Inhalt; ein Stand, den die App nicht lesen kann, gilt als nicht geladen. */
internal class Loaded<T>(val entry: SchoolStore.Entry, val value: T?) {
    val forbidden get() = entry.failure == LoadFailure.FORBIDDEN
    val at get() = entry.snapshot?.at
    fun hint(text: Copy): String? = when {
        forbidden -> loadHint(LoadState.FORBIDDEN, text)
        value != null -> null
        else -> loadHint(if (entry.snapshot != null && !entry.loading) LoadState.FAILED else if (entry.loading) LoadState.FIRST_LOAD else entry.state, text)
    }
}

@Composable
internal fun <T> rememberLoaded(store: SchoolStore, scope: String, key: String, read: (String) -> T): Loaded<T> {
    val entry = rememberEntry(store, scope, key)
    val value = androidx.compose.runtime.remember(scope, key, entry.snapshot) { entry.snapshot?.let { runCatching { read(it.json) }.getOrNull() } }
    return Loaded(entry, value)
}
