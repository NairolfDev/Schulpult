package dev.nairolf.schulpult.nativepreview

import android.content.Context
import java.io.File
import java.util.Locale

/** Size and clearing of re-loadable data (timetables, Eduvidual cache, temp files). Grades, planner and sign-ins stay. */
internal object StorageUsage {
    fun format(bytes: Long, locale: Locale = Locale.ROOT): String = when {
        bytes < 1024 -> "$bytes B"
        bytes < 1024 * 1024 -> String.format(locale, "%.1f KB", bytes / 1024.0)
        else -> String.format(locale, "%.1f MB", bytes / 1048576.0)
    }

    private fun size(file: File): Long = if (file.isDirectory) file.listFiles().orEmpty().sumOf(::size) else file.length()

    fun bytes(context: Context): Long = size(SchoolHub.storeDir(context)) + size(OfflineFiles.root(context)) + size(context.cacheDir)

    /** Also removes the downloaded files. Sign-ins, grades, planner, notes and unsent drafts are not touched. */
    fun clear(context: Context) {
        val hub = SchoolHub.get(context)
        hub.store.clearAll()
        hub.edu.clearLoaded()
        OfflineFiles.root(context).deleteRecursively()
        context.cacheDir.listFiles().orEmpty().forEach { it.deleteRecursively() }
    }
}
