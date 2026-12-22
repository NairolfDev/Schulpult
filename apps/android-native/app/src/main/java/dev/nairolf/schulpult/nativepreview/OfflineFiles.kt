package dev.nairolf.schulpult.nativepreview

import android.content.Context
import java.io.File
import java.io.OutputStream

/**
 * Eduvidual-Dateien im privaten App-Speicher: `<Profil>/<Datei>/<Version>/<Name>`. Die Version hängt an Änderungszeit und
 * Größe, eine geänderte Datei der Lehrkraft gilt daher als noch nicht geladen; die alte Fassung wird beim Laden ersetzt.
 */
internal class OfflineFiles(private val root: File, profile: Credentials) {
    private val folder = File(root, profile.scopeId())
    private fun item(item: EduvidualItem) = File(folder, sha256("${item.id}|${EduvidualCodec.fileAddress(item.fileUrl)}"))
    private fun target(item: EduvidualItem) = File(File(item(item), sha256("${item.at}|${item.size}").take(16)), EduFiles.saveName(item.fileName.ifBlank { item.title }))

    fun find(item: EduvidualItem): File? = target(item).takeIf { it.isFile }?.also { it.setLastModified(System.currentTimeMillis()) }

    fun saved(item: EduvidualItem) = target(item).isFile

    /** Schreibt erst in eine Nebendatei; bei einem Abbruch bleibt keine halbe Datei als vollständig liegen. */
    suspend fun save(item: EduvidualItem, load: suspend (OutputStream) -> Unit): File {
        val target = target(item)
        val temp = File(folder, "${sha256(target.path)}.part")
        folder.mkdirs()
        try {
            temp.outputStream().use { load(it) }
            item(item).deleteRecursively()
            check(target.parentFile!!.mkdirs() && temp.renameTo(target)) { "Cannot store file" }
        } finally { temp.delete() }
        return target
    }

    fun clear() { folder.deleteRecursively() }

    private fun all() = root.walkTopDown().filter { it.isFile }.toList()
    fun bytes(): Long = all().sumOf { it.length() }

    /** Hält die Speichergrenze ein: Am längsten nicht geöffnete Dateien gehen zuerst, [keep] bleibt. */
    fun trim(limit: Long, keep: File? = null) {
        var used = bytes()
        for (file in all().sortedBy { it.lastModified() }) {
            if (used <= limit) break
            if (file == keep || file.parentFile?.parentFile == root) continue // auch keine Nebendatei eines laufenden Ladens
            used -= file.length()
            file.parentFile?.parentFile?.deleteRecursively()
        }
    }

    companion object {
        fun root(context: Context) = File(context.applicationContext.noBackupFilesDir, "edu_files")

        /** Welche Dateien im Voraus kommen: neueste zuerst, bis die Grenze erreicht ist. Gelöscht wird dafür nichts. */
        fun plan(items: List<EduvidualItem>, saved: (EduvidualItem) -> Boolean, used: Long, limit: Long): List<EduvidualItem> {
            var total = used
            return items.filter { it.size > 0 && EduFiles.canDownload(it.fileUrl, it.size) && !saved(it) }
                .sortedByDescending { it.at }.filter { item -> (total + item.size <= limit).also { if (it) total += item.size } }
        }
    }
}
