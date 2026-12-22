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
import dev.nairolf.schulpult.nativepreview.PlatformHooks
import dev.nairolf.schulpult.nativepreview.R
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

internal fun localized(context: Context): Context {
    val language = context.getSharedPreferences("native_settings", Context.MODE_PRIVATE).getString("language", "system")
    if (language != "de" && language != "en") return context
    return context.createConfigurationContext(Configuration(context.resources.configuration).apply { setLocale(Locale.forLanguageTag(language)) })
}
private fun date(value: Int): LocalDate? = runCatching { LocalDate.parse(value.toString(), DateTimeFormatter.BASIC_ISO_DATE) }.getOrNull()
private fun subject(row: JSONObject): String {
    val raw = row.opt("subject")
    return if (raw is JSONObject) raw.optString("name").ifBlank { raw.optString("longName") } else if (raw is String) raw else ""
}
private fun shell(context: Context, title: String, kind: String): RemoteViews = RemoteViews(context.packageName, R.layout.module_widget).apply {
    setTextViewText(R.id.module_title, title)
    val colors = WidgetLook(context)
    colors.paintList(this, R.id.module_root, R.id.module_title, R.id.module_updated)
    colors.text(this, R.id.module_action) { it.accent }
    val intent = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
    setOnClickPendingIntent(R.id.module_root, PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
    WidgetListService.attach(context, this, kind)
}
/** „Aktualisiert …“ in Ortszeit und Sprache der App. */
internal fun updated(at: String?, strings: Context, missing: Int = R.string.widget_no_data): String = at?.let { PlatformHooks.widgetTime(it, strings.resources.configuration.locales[0]) }
    ?.let { strings.getString(R.string.widget_updated, it) } ?: strings.getString(missing)
private fun at(snapshot: JSONObject?) = snapshot?.optString("at")

internal fun agendaLines(context: Context): List<String> {
    val strings = localized(context)
    val dateFormat = DateTimeFormatter.ofLocalizedDate(FormatStyle.SHORT).withLocale(strings.resources.configuration.locales[0])
    val today = LocalDate.now()
    fun lines(snapshot: JSONObject?, homeworkRows: Boolean): List<String> {
        val rows = snapshot?.optJSONArray("items") ?: return listOf(strings.getString(R.string.widget_module_unavailable))
        val entries = (0 until rows.length()).mapNotNull { rows.optJSONObject(it) }.mapNotNull { row ->
            if (homeworkRows && row.optBoolean("completed", false)) return@mapNotNull null
            val day = date(if (homeworkRows) row.optInt("dueDate", row.optInt("date")) else row.optInt("date", row.optInt("examDate"))) ?: return@mapNotNull null
            if (day.isBefore(today)) return@mapNotNull null
            val name = if (homeworkRows) subject(row).ifBlank { row.optString("text") } else row.optString("name").ifBlank { subject(row) }
            day to "${day.format(dateFormat)} · ${name.ifBlank { strings.getString(if (homeworkRows) R.string.widget_homework else R.string.widget_exams) }}"
        }.sortedBy { it.first }
        return entries.map { it.second }.ifEmpty { listOf(strings.getString(if (homeworkRows) R.string.widget_no_homework else R.string.widget_no_exams)) }
    }
    return listOf(strings.getString(R.string.widget_exams)) + lines(ModuleSnapshots.load(context, "exams"), false) +
        strings.getString(R.string.widget_homework) + lines(ModuleSnapshots.load(context, "homework"), true)
}

class AgendaWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val strings = localized(context)
        val view = shell(context, strings.getString(R.string.widget_agenda_name), WidgetListService.AGENDA)
        view.setTextViewText(R.id.module_updated, strings.getString(R.string.widget_module_sync,
            updated(at(ModuleSnapshots.load(context, "exams")), strings, R.string.widget_module_unavailable), updated(at(ModuleSnapshots.load(context, "homework")), strings, R.string.widget_module_unavailable)))
        ids.forEach { manager.updateAppWidget(it, view) }
    }
}

private fun absenceSummary(context: Context): AbsenceWidgetModel.Summary? {
    val basis = ModuleSnapshots.load(context, "absence_calendar")?.optJSONArray("items")?.optJSONObject(0)
    val limit = ModuleSnapshots.activeProfile(context)
        ?.let { context.getSharedPreferences("native_settings", Context.MODE_PRIVATE).getInt("absenceThresholdHours:$it", 32) } ?: 32
    return AbsenceWidgetModel.summary(ModuleSnapshots.load(context, "absence_ledger")?.optJSONArray("items"), basis, limit, LocalDate.now())
}

internal fun absenceLines(context: Context): List<String> {
    val strings = localized(context)
    val dateFormat = DateTimeFormatter.ofLocalizedDate(FormatStyle.SHORT).withLocale(strings.resources.configuration.locales[0])
    val summary = absenceSummary(context) ?: return listOf(strings.getString(R.string.widget_module_unavailable))
    return listOfNotNull(
        strings.getString(R.string.widget_absence_unexcused, summary.open, summary.limit),
        strings.getString(R.string.widget_absence_excused_units, summary.excused),
        strings.getString(R.string.widget_absence_unknown_units, summary.unknown).takeIf { summary.unknown > 0 },
    ) + summary.openRows.map {
        val range = if (it.start == it.end) it.start.format(dateFormat) else "${it.start.format(dateFormat)} \u2013 ${it.end.format(dateFormat)}"
        strings.getString(R.string.widget_absence_row, range, it.units)
    }
}

class AbsenceWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val strings = localized(context)
        val view = shell(context, strings.getString(R.string.widget_absence_name), WidgetListService.ABSENCE)
        if (absenceSummary(context) != null) {
            // Print access: opens the absence screen with its export dialog (PDF / print) ready.
            view.setViewVisibility(R.id.module_action, android.view.View.VISIBLE)
            view.setTextViewText(R.id.module_action, strings.getString(R.string.widget_absence_print))
            val intent = Intent(context, MainActivity::class.java).setAction(PlannerReminderScheduler.OPEN_ABSENCES)
                .putExtra(PlannerReminderScheduler.EXTRA_EXPORT, true).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            view.setOnClickPendingIntent(R.id.module_action, PendingIntent.getActivity(context, 1, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        }
        view.setTextViewText(R.id.module_updated, updated(at(ModuleSnapshots.load(context, "absence_ledger")), strings, R.string.widget_module_unavailable))
        ids.forEach { manager.updateAppWidget(it, view) }
    }
}
