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
import dev.nairolf.schulpult.nativepreview.PlannerReminderScheduler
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
        val locale = strings.resources.configuration.locales[0]
        val dateFormat = DateTimeFormatter.ofLocalizedDate(FormatStyle.SHORT).withLocale(locale)
        val ledger = ModuleSnapshots.load(context, "absence_ledger")
        val basis = ModuleSnapshots.load(context, "absence_calendar")?.optJSONArray("items")?.optJSONObject(0)
        val limit = ModuleSnapshots.activeProfile(context)
            ?.let { context.getSharedPreferences("native_settings", Context.MODE_PRIVATE).getInt("absenceThresholdHours:$it", 32) } ?: 32
        val summary = AbsenceWidgetModel.summary(ledger?.optJSONArray("items"), basis, limit, LocalDate.now())
        val view = shell(context, strings.getString(R.string.widget_absence_name))
        if (summary == null) {
            view.setTextViewText(R.id.module_first, strings.getString(R.string.widget_module_unavailable))
            view.setTextViewText(R.id.module_second, "")
        } else {
            view.setTextViewText(R.id.module_first, listOfNotNull(
                strings.getString(R.string.widget_absence_unexcused, summary.open, summary.limit),
                strings.getString(R.string.widget_absence_excused_units, summary.excused),
                strings.getString(R.string.widget_absence_unknown_units, summary.unknown).takeIf { summary.unknown > 0 },
            ).joinToString("\n"))
            view.setTextViewText(R.id.module_second, summary.openRows.take(5).joinToString("\n") {
                val range = if (it.start == it.end) it.start.format(dateFormat) else "${it.start.format(dateFormat)} \u2013 ${it.end.format(dateFormat)}"
                strings.getString(R.string.widget_absence_row, range, it.units)
            })
            // Print access: opens the absence screen with its export dialog (PDF / print) ready.
            view.setViewVisibility(R.id.module_action, android.view.View.VISIBLE)
            view.setTextViewText(R.id.module_action, strings.getString(R.string.widget_absence_print))
            val intent = Intent(context, MainActivity::class.java).setAction(PlannerReminderScheduler.OPEN_ABSENCES)
                .putExtra(PlannerReminderScheduler.EXTRA_EXPORT, true).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            view.setOnClickPendingIntent(R.id.module_action, PendingIntent.getActivity(context, 1, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        }
        view.setTextViewText(R.id.module_updated, updated(ledger, strings))
        ids.forEach { manager.updateAppWidget(it, view) }
    }
}
