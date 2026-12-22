package dev.nairolf.schulpult.nativepreview

import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.webkit.MimeTypeMap
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/** Welche Dateien die App selbst zeigt; alles andere öffnet eine andere App. */
internal enum class FileKind {
    PDF, IMAGE, TEXT, OTHER;

    companion object {
        fun of(name: String) = when (name.substringAfterLast('.', "").lowercase()) {
            "pdf" -> PDF
            "png", "jpg", "jpeg", "webp", "gif", "bmp" -> IMAGE
            "txt", "md", "csv", "json", "xml", "java", "kt", "py", "c", "cpp", "h", "cs", "js", "ts", "css", "sql", "log", "ini", "yml", "yaml" -> TEXT
            else -> OTHER
        }
    }
}

/** Gibt genau diese Datei nur zum Lesen weiter. False, wenn keine App sie öffnen kann. */
internal fun openWithOtherApp(context: Context, file: File): Boolean = runCatching {
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
    val type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(file.extension.lowercase()) ?: "*/*"
    context.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri, type).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
}.isSuccess

private const val TEXT_LIMIT = 512 * 1024

@Composable
internal fun FileViewer(file: File, text: Copy, onClose: () -> Unit) {
    val context = LocalContext.current
    var noApp by remember { mutableStateOf(false) }
    BackHandler(onBack = onClose)
    Column(Modifier.fillMaxSize()) {
        ScreenHeader(file.name) {
            IconButton(onClose) { Icon(Ico.back, text("Zurück", "Back"), tint = sp.onHeader) }
            IconButton({ noApp = !openWithOtherApp(context, file) }) { Icon(Ico.openInNew, text("Mit anderer App öffnen", "Open in another app"), tint = sp.onHeader) }
        }
        if (noApp) Banner(text("Keine passende App gefunden.", "No matching app found."), error = true, modifier = Modifier.padding(sp.page(top = 8.dp, bottom = 4.dp)))
        when (FileKind.of(file.name)) {
            FileKind.PDF -> PdfPages(file, text)
            FileKind.IMAGE -> {
                val image by produceState<Result<Bitmap>?>(null, file) { value = withContext(Dispatchers.IO) { runCatching { decodeImage(file) } } }
                Shown(image, text) { Image(it.asImageBitmap(), file.name, Modifier.fillMaxSize().padding(16.dp), contentScale = ContentScale.Fit) }
            }
            else -> {
                val content by produceState<Result<String>?>(null, file) {
                    value = withContext(Dispatchers.IO) { runCatching { file.inputStream().use { String(it.readNBytesCompat(TEXT_LIMIT), Charsets.UTF_8) } } }
                }
                Shown(content, text) { SelectionContainer(Modifier.verticalScroll(rememberScrollState()).padding(16.dp)) { Text(it, color = sp.text1) } }
            }
        }
    }
}

@Composable
private fun <T> Shown(result: Result<T>?, text: Copy, content: @Composable (T) -> Unit) {
    result?.fold({ content(it) }, { Banner(text("Die Datei kann hier nicht angezeigt werden.", "This file cannot be shown here."), error = true, modifier = Modifier.padding(16.dp)) })
}

private fun java.io.InputStream.readNBytesCompat(limit: Int): ByteArray {
    val out = java.io.ByteArrayOutputStream()
    val buffer = ByteArray(16 * 1024)
    while (out.size() < limit) { val n = read(buffer, 0, minOf(buffer.size, limit - out.size())); if (n < 0) break; out.write(buffer, 0, n) }
    return out.toByteArray()
}

/** Große Fotos verkleinert laden, damit der Speicher reicht. */
private fun decodeImage(file: File): Bitmap {
    val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }.also { BitmapFactory.decodeFile(file.path, it) }
    var sample = 1
    while (maxOf(size.outWidth, size.outHeight) / sample > 3000) sample *= 2
    return BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample }) ?: error("Not an image")
}

/** PdfRenderer erlaubt nur eine offene Seite, daher die Sperre um [page] und [close]. */
private class Pdf(file: File) {
    private val descriptor = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
    private val renderer = try { PdfRenderer(descriptor) } catch (e: Exception) { descriptor.close(); throw e }
    private var closed = false
    val count = renderer.pageCount

    @Synchronized fun page(index: Int, width: Int): Bitmap? = if (closed) null else renderer.openPage(index).use { page ->
        Bitmap.createBitmap(width, (width.toLong() * page.height / page.width).toInt().coerceIn(1, width * 4), Bitmap.Config.ARGB_8888).also {
            it.eraseColor(android.graphics.Color.WHITE)
            page.render(it, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
        }
    }
    @Synchronized fun close() { if (!closed) { closed = true; renderer.close(); descriptor.close() } }
}

@Composable
private fun PdfPages(file: File, text: Copy) {
    val pdf = remember(file) { runCatching { Pdf(file) } }
    DisposableEffect(pdf) { onDispose { pdf.getOrNull()?.close() } }
    Shown(pdf, text) { open ->
        BoxWithConstraints(Modifier.fillMaxSize()) {
            val width = constraints.maxWidth.coerceIn(1, 2400)
            LazyColumn(contentPadding = PaddingValues(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                items(open.count) { index ->
                    val page by produceState<Bitmap?>(null, open, index, width) { value = withContext(Dispatchers.IO) { runCatching { open.page(index, width) }.getOrNull() } }
                    val image = page
                    if (image == null) Spacer(Modifier.fillMaxWidth().aspectRatio(0.707f))
                    else Image(image.asImageBitmap(), text("Seite ${index + 1}", "Page ${index + 1}"), Modifier.fillMaxWidth(), contentScale = ContentScale.FillWidth)
                }
            }
        }
    }
}
