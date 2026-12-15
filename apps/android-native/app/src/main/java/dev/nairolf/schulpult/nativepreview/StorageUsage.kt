package dev.nairolf.schulpult.nativepreview

import android.content.Context
import java.io.File
import java.util.Locale

/** Size and clearing of re-loadable data (timetables, Eduvidual cache, temp files). Grades, planner and sign-ins stay. */
internal object StorageUsage {
    private val cachePrefs = listOf("weekly_timetable", "eduvidual_cache_v1")

    fun format(bytes: Long, locale: Locale = Locale.ROOT): String = when {
        bytes < 1024 -> "$bytes B"
        bytes < 1024 * 1024 -> String.format(locale, "%.1f KB", bytes / 1024.0)
        else -> String.format(locale, "%.1f MB", bytes / 1048576.0)
    }

    private fun size(file: File): Long = if (file.isDirectory) file.listFiles().orEmpty().sumOf(::size) else file.length()

    private fun prefsFile(context: Context, name: String) = File(context.applicationContext.dataDir, "shared_prefs/$name.xml")

    fun bytes(context: Context): Long =
        cachePrefs.sumOf { prefsFile(context, it).takeIf(File::exists)?.length() ?: 0L } + size(context.cacheDir)

    /** Also removes the downloaded-files cache. Sign-ins, grades and planner are not touched. */
    fun clear(context: Context) {
        cachePrefs.forEach { context.applicationContext.getSharedPreferences(it, Context.MODE_PRIVATE).edit().clear().commit() }
        context.cacheDir.listFiles().orEmpty().forEach { it.deleteRecursively() }
    }
}
