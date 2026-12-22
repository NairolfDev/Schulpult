package dev.nairolf.schulpult.nativepreview.platform

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import dev.nairolf.schulpult.nativepreview.MainActivity
import dev.nairolf.schulpult.nativepreview.R

/** Zeilen der scrollbaren Widgets. Ein ScrollView ist in Widgets nicht erlaubt, eine Liste schon. */
class WidgetListService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = Rows(applicationContext, intent.data?.schemeSpecificPart.orEmpty())

    private class Rows(private val context: Context, private val kind: String) : RemoteViewsFactory {
        private var lines = emptyList<String>()
        override fun onCreate() = Unit
        override fun onDataSetChanged() {
            lines = when (kind) {
                AGENDA -> agendaLines(context)
                ABSENCE -> absenceLines(context)
                else -> WeeklyWidget.lines(context)
            }
        }
        override fun onDestroy() = Unit
        override fun getCount() = lines.size
        override fun getViewAt(position: Int): RemoteViews = RemoteViews(context.packageName, R.layout.widget_row).apply {
            // Zwischen Abfrage der Anzahl und der Zeile kann sich die Liste ändern.
            setTextViewText(R.id.widget_row, lines.getOrNull(position).orEmpty())
            WidgetLook(context).paintRow(this)
            setOnClickFillInIntent(R.id.widget_row, Intent())
        }
        override fun getLoadingView(): RemoteViews? = null
        override fun getViewTypeCount() = 1
        override fun getItemId(position: Int) = position.toLong()
        override fun hasStableIds() = false
    }

    companion object {
        const val AGENDA = "agenda"
        const val ABSENCE = "absence"
        const val WEEK = "week"

        /** Die Daten-URI unterscheidet die Listen; Extras zählen für Android beim Vergleich nicht. */
        fun attach(context: Context, view: RemoteViews, kind: String) {
            view.setRemoteAdapter(R.id.widget_list, Intent(context, WidgetListService::class.java).setData(Uri.fromParts("schulpult", kind, null)))
            val open = Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            // Zeilen ergänzen die Vorlage, darum muss sie veränderbar sein; das Ziel ist fest.
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
            view.setPendingIntentTemplate(R.id.widget_list, PendingIntent.getActivity(context, 2, open, flags))
        }
    }
}
