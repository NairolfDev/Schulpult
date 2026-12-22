package dev.nairolf.schulpult.nativepreview.wear

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.concurrent.futures.CallbackToFutureAdapter
import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.DimensionBuilders.sp
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ModifiersBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.ListenableFuture

/**
 * Tile "Jetzt & Nächste": the running lesson with its end time and room, then
 * the next one. A timeline entry per lesson boundary lets the system switch the
 * content by itself, without waking the app.
 */
class NowNextTileService : TileService() {
    override fun onTileRequest(
        requestParams: RequestBuilders.TileRequest,
    ): ListenableFuture<TileBuilders.Tile> = done {
        val now = System.currentTimeMillis()
        val payload = WearPayload.load(this)
        TileBuilders.Tile.Builder()
            .setResourcesVersion(RESOURCES_VERSION)
            .setTileTimeline(timeline(payload, now))
            // Re-read once in a while in case the phone sent nothing new.
            .setFreshnessIntervalMillis(FRESHNESS)
            .build()
    }

    override fun onTileResourcesRequest(
        requestParams: RequestBuilders.ResourcesRequest,
    ): ListenableFuture<ResourceBuilders.Resources> = done {
        ResourceBuilders.Resources.Builder().setVersion(RESOURCES_VERSION).build()
    }

    private fun timeline(payload: WearPayload?, now: Long): TimelineBuilders.Timeline {
        val builder = TimelineBuilders.Timeline.Builder()
        if (payload == null) {
            builder.addTimelineEntry(entry(empty(Look.LINIE, WearTexts("").openPhone), null, null))
            return builder.build()
        }
        if (payload.transferOff) {
            builder.addTimelineEntry(entry(empty(payload.look, payload.texts.transferOff), null, null))
            return builder.build()
        }
        if (payload.isCleared) {
            builder.addTimelineEntry(entry(empty(payload.look, payload.texts.openPhone), null, null))
            return builder.build()
        }
        val boundaries = payload.boundariesAfter(now, MAX_ENTRIES)
        var from = now
        for (until in boundaries + listOf<Long?>(null)) {
            builder.addTimelineEntry(entry(layout(payload, from, now), from, until))
            if (until != null) from = until
        }
        return builder.build()
    }

    private fun entry(
        panel: Panel,
        from: Long?,
        until: Long?,
    ): TimelineBuilders.TimelineEntry {
        val entry = TimelineBuilders.TimelineEntry.Builder()
            .setLayout(LayoutElementBuilders.Layout.Builder().setRoot(clickable(panel)).build())
        if (from != null || until != null) {
            val interval = TimelineBuilders.TimeInterval.Builder()
            if (from != null) interval.setStartMillis(from)
            if (until != null) interval.setEndMillis(until)
            entry.setValidity(interval.build())
        }
        return entry.build()
    }

    /** What the tile shows from [time] on, on the look's now colour. */
    private fun layout(payload: WearPayload, time: Long, now: Long): Panel {
        val texts = payload.texts
        val state = payload.at(time)
        val lesson = state.current ?: state.next
        val allCancelled = payload.allCancelledToday(time)
        val c = watchColors(payload.look)
        val (fill, on) = nowPair(c, lesson)
        // Das Etikett im Schulheft steht auf Papier, alles andere direkt auf der Farbe.
        val lines = mutableListOf<LayoutElementBuilders.LayoutElement>()
        val below = mutableListOf<LayoutElementBuilders.LayoutElement>()
        val ink = if (c.look == Look.HEFT && lesson != null) c.text1 else on
        if (lesson != null) {
            val today = payload.day(time)
            val day = payload.day(lesson.start)
            val heading = if (state.current != null) texts.now else if (day == today) texts.next else texts.dayLabel(day, today)
            lines += label(heading, ink)
            lines += title(lesson.subject.ifEmpty { lesson.label }, ink)
            detail(listOf(lesson.room, lesson.teacher), ink)?.let(lines::add)
            detail(listOf(texts.state(lesson.state)), ink)?.let(lines::add)
            detail(listOf(if (state.current != null) texts.until(payload.time(lesson.end)) else texts.from(payload.time(lesson.start))), on)?.let(below::add)
            if (state.current != null) state.next?.let { next -> detail(listOf(texts.thenLine(payload.nextSummary(next, time))), on, maxLines = 2)?.let(below::add) }
            else if (allCancelled) detail(listOf("${texts.today}: ${texts.allCancelled}"), on)?.let(below::add)
        } else {
            lines += title(texts.free, on)
            detail(listOf(payload.emptyDayMessage(time)), on, maxLines = 3)?.let(lines::add)
        }
        texts.badge(payload.status(now, WearPayload.phoneConnected(this)))?.let { badge -> detail(listOf(badge), on)?.let(below::add) }
        val content = column(if (c.look == Look.HEFT && lesson != null) listOf(box(column(lines), c.surface, 5f, 6f, c.text1), gap(4f)) + below else lines + below)
        return Panel(content, fill, c.look)
    }

    private class Panel(val content: LayoutElementBuilders.LayoutElement, val fill: Color, val look: Look)

    private fun column(items: List<LayoutElementBuilders.LayoutElement>) = LayoutElementBuilders.Column.Builder()
        .setWidth(expand())
        .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
        .apply { items.forEach { addContent(it) } }
        .build()

    private fun empty(look: Look, body: String): Panel {
        val c = watchColors(look)
        return Panel(column(listOfNotNull(label("Schulpult", c.onNow), gap(4f), detail(listOf(body), c.onNow, maxLines = 3))), c.now, look)
    }

    private fun clickable(panel: Panel) =
        LayoutElementBuilders.Box.Builder()
            .setWidth(expand())
            .setHeight(expand())
            .setVerticalAlignment(LayoutElementBuilders.VERTICAL_ALIGN_CENTER)
            .setModifiers(
                ModifiersBuilders.Modifiers.Builder()
                    .setPadding(
                        ModifiersBuilders.Padding.Builder()
                            .setStart(dp(20f))
                            .setEnd(dp(20f))
                            .setTop(dp(16f))
                            .setBottom(dp(16f))
                            .build(),
                    )
                    .setClickable(
                        ModifiersBuilders.Clickable.Builder()
                            .setId("open")
                            .setOnClick(
                                ActionBuilders.LaunchAction.Builder()
                                    .setAndroidActivity(
                                        ActionBuilders.AndroidActivity.Builder()
                                            .setPackageName(packageName)
                                            .setClassName(MainActivity::class.java.name)
                                            .build(),
                                    )
                                    .build(),
                            )
                            .build(),
                    )
                    .build(),
            )
            .addContent(box(panel.content, panel.fill, panel.look.card.toFloat(), 12f))
            .build()

    private fun box(content: LayoutElementBuilders.LayoutElement, fill: Color, radius: Float, padding: Float, border: Color? = null) =
        LayoutElementBuilders.Box.Builder()
            .setWidth(expand())
            .setModifiers(
                ModifiersBuilders.Modifiers.Builder()
                    .setBackground(
                        ModifiersBuilders.Background.Builder()
                            .setColor(argb(fill.toArgb()))
                            .setCorner(ModifiersBuilders.Corner.Builder().setRadius(dp(radius)).build())
                            .build(),
                    )
                    .apply { if (border != null) setBorder(ModifiersBuilders.Border.Builder().setWidth(dp(1.5f)).setColor(argb(border.toArgb())).build()) }
                    .setPadding(ModifiersBuilders.Padding.Builder().setAll(dp(padding)).build())
                    .build(),
            )
            .addContent(content)
            .build()

    private fun label(text: String, color: Color) = text(text, color, 13f, bold = true)

    private fun title(text: String, color: Color) = text(text, color, 26f, bold = true)

    /** Null, wenn nichts dasteht: Eine leere Zeile nähme nur Platz weg. */
    private fun detail(parts: List<String>, color: Color, maxLines: Int = 1) =
        parts.filter { it.isNotEmpty() }.joinToString(" · ").takeIf { it.isNotEmpty() }?.let { text(it, color, 13f, maxLines = maxLines) }

    private fun text(
        text: String,
        color: Color,
        size: Float,
        bold: Boolean = false,
        maxLines: Int = 1,
    ) = LayoutElementBuilders.Text.Builder()
        .setText(text)
        .setMaxLines(maxLines)
        .setMultilineAlignment(LayoutElementBuilders.TEXT_ALIGN_CENTER)
        .setOverflow(LayoutElementBuilders.TEXT_OVERFLOW_ELLIPSIZE)
        .setFontStyle(
            LayoutElementBuilders.FontStyle.Builder()
                .setSize(sp(size))
                .setColor(argb(color.toArgb()))
                .setWeight(
                    if (bold) LayoutElementBuilders.FONT_WEIGHT_BOLD
                    else LayoutElementBuilders.FONT_WEIGHT_NORMAL,
                )
                .build(),
        )
        .build()

    private fun gap(height: Float) = LayoutElementBuilders.Spacer.Builder().setHeight(dp(height)).build()

    private fun <T> done(block: () -> T): ListenableFuture<T> =
        CallbackToFutureAdapter.getFuture { completer ->
            try {
                completer.set(block())
            } catch (e: Exception) {
                completer.setException(e)
            }
            "units-tile"
        }

    companion object {
        private const val RESOURCES_VERSION = "2"
        private const val FRESHNESS = 2L * 60 * 60 * 1000
        private const val MAX_ENTRIES = 24
    }
}
