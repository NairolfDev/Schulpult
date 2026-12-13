package dev.nairolf.schulpult.nativepreview.platform

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.widget.RemoteViews
import dev.nairolf.schulpult.nativepreview.MainActivity
import dev.nairolf.schulpult.nativepreview.ModuleSnapshots
import dev.nairolf.schulpult.nativepreview.R
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

private fun localized(context: Context): Context {
    val language = context.getSharedPreferences("native_settings", Context.MODE_PRIVATE).getString("language", "system")
    if (language != "de" && language != "en") return context
    return context.createConfigurationContext(Configuration(context.resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) })
}
private fun date(value: Int): LocalDate? = runCatching { LocalDate.parse(value.toString(), DateTimeFormatter.BASIC_ISO_DATE) }.getOrNull()
private fun subject(row: JSONObject): String {
    val raw = row.opt("subject")
    return if (raw is JSONObject) raw.optString("name").ifBlank { raw.optString("longName") } else if (raw is String) raw else ""
}
private fun shell(context: Context, title: String): RemoteViews = RemoteViews(context.packageName, R.layout.module_widget).apply {
    setTextViewText(R.id.module_title, title)
    val intent = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
    setOnClickPendingIntent(R.id.module_root, PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
}
private fun updated(snapshot: JSONObject?, strings: Context): String = snapshot?.optString("at")?.takeIf { it.isNotBlank() }
    ?.let { strings.getString(R.string.widget_updated, it.replace('T', ' ').take(16)) } ?: strings.getString(R.string.widget_no_data)

class AgendaWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val strings = localized(context)
        val exams = ModuleSnapshots.load(context, "exams")
        val homework = ModuleSnapshots.load(context, "homework")
        val locale = strings.resources.configuration.locales[0]
        val dateFormat = DateTimeFormatter.ofLocalizedDate(FormatStyle.SHORT).withLocale(locale)
        val today = LocalDate.now()
        fun lines(snapshot: JSONObject?, homeworkRows: Boolean): String {
            if (snapshot == null) return strings.getString(R.string.widget_module_unavailable)
            val rows = snapshot.optJSONArray("items") ?: return strings.getString(R.string.widget_module_unavailable)
            val entries = (0 until rows.length()).mapNotNull { rows.optJSONObject(it) }.mapNotNull { row ->
                if (homeworkRows && row.optBoolean("completed", false)) return@mapNotNull null
                val day = date(if (homeworkRows) row.optInt("dueDate", row.optInt("date")) else row.optInt("date", row.optInt("examDate"))) ?: return@mapNotNull null
                if (day.isBefore(today)) return@mapNotNull null
                val name = if (homeworkRows) subject(row).ifBlank { row.optString("text") } else row.optString("name").ifBlank { subject(row) }
                day to "${day.format(dateFormat)} · ${name.ifBlank { strings.getString(if (homeworkRows) R.string.widget_homework else R.string.widget_exams) }}"
            }.sortedBy { it.first }
            return entries.joinToString("\n") { it.second }.ifBlank { strings.getString(if (homeworkRows) R.string.widget_no_homework else R.string.widget_no_exams) }
        }
        val view = shell(context, strings.getString(R.string.widget_agenda_name))
        view.setTextViewText(R.id.module_first, strings.getString(R.string.widget_exams) + "\n" + lines(exams, false))
        view.setTextViewText(R.id.module_second, strings.getString(R.string.widget_homework) + "\n" + lines(homework, true))
        view.setTextViewText(R.id.module_updated, strings.getString(R.string.widget_module_sync, updated(exams, strings), updated(homework, strings)))
        ids.forEach { manager.updateAppWidget(it, view) }
    }
}

class AbsenceWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val strings = localized(context)
        val snapshot = ModuleSnapshots.load(context, "absences")
        val rows = snapshot?.optJSONArray("items")
        val locale = strings.resources.configuration.locales[0]
        val dateFormat = DateTimeFormatter.ofLocalizedDate(FormatStyle.SHORT).withLocale(locale)
        val entries = if (rows == null) emptyList() else (0 until rows.length()).mapNotNull { rows.optJSONObject(it) }.map { row ->
            val day = date(row.optInt("startDate"))?.format(dateFormat).orEmpty()
            val rawStatus = row.opt("excuseStatus")
            val status = (if (rawStatus is JSONObject) rawStatus.optString("name").ifBlank { rawStatus.optString("longname") } else if (rawStatus is String) rawStatus else "").ifBlank {
                val key = if (row.has("isExcused")) "isExcused" else if (row.has("excused")) "excused" else ""
                if (key.isEmpty()) "" else strings.getString(if (row.optBoolean(key)) R.string.widget_excused else R.string.widget_unexcused)
            }
            listOf(day, status, row.optString("reason").ifBlank { row.optString("reasonName") }).filter { it.isNotBlank() }.joinToString(" · ")
        }.filter { it.isNotBlank() }
        val view = shell(context, strings.getString(R.string.widget_absence_name))
        view.setTextViewText(R.id.module_first, if (rows == null) strings.getString(R.string.widget_module_unavailable) else strings.getString(R.string.widget_absence_count, rows.length()))
        view.setTextViewText(R.id.module_second, entries.joinToString("\n"))
        view.setTextViewText(R.id.module_updated, updated(snapshot, strings))
        ids.forEach { manager.updateAppWidget(it, view) }
    }
}
