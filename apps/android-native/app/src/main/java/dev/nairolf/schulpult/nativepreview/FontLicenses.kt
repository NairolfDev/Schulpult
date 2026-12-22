package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp

/** Die mitgelieferten Schriften stehen unter der SIL Open Font License; ihr Text muss in der App lesbar sein. */
@Composable
internal fun FontLicenses(text: Copy) {
    var open by remember { mutableStateOf(false) }
    TextButton({ open = true }) { Text(text("Lizenzen der Schriften", "Font licences"), color = sp.accent) }
    if (!open) return
    val assets = LocalContext.current.assets
    // Absätze einzeln, damit die Liste erst zeichnet, was sichtbar ist.
    val paragraphs = remember { assets.list("licenses").orEmpty().sorted().flatMap { name -> assets.open("licenses/$name").bufferedReader().use { it.readText() }.replace("\r\n", "\n").split("\n\n") } }
    AlertDialog(
        onDismissRequest = { open = false }, containerColor = sp.surface, shape = sp.cardShape,
        title = { Text(text("Lizenzen der Schriften", "Font licences"), color = sp.text1) },
        text = { LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) { items(paragraphs) { Text(it, Modifier.fillMaxWidth(), style = MaterialTheme.typography.bodySmall, color = sp.text2) } } },
        confirmButton = { TextButton({ open = false }) { Text(text("Schließen", "Close"), color = sp.accent) } },
    )
}
