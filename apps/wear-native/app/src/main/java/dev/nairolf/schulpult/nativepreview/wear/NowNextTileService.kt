package dev.nairolf.schulpult.nativepreview.wear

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
 * Tile "Jetzt & Nächste": the running lesson with its end and room, then the
 * next one. A timeline entry per lesson boundary lets the system switch the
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
            builder.addTimelineEntry(entry(empty("Schulpult", WearTexts("").openPhone), null, null))
            return builder.build()
        }
        if (payload.transferOff) {
            builder.addTimelineEntry(entry(empty("Schulpult", payload.texts.transferOff), null, null))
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
        root: LayoutElementBuilders.LayoutElement,
        from: Long?,
        until: Long?,
    ): TimelineBuilders.TimelineEntry {
        val entry = TimelineBuilders.TimelineEntry.Builder()
            .setLayout(LayoutElementBuilders.Layout.Builder().setRoot(clickable(root)).build())
        if (from != null || until != null) {
            val interval = TimelineBuilders.TimeInterval.Builder()
            if (from != null) interval.setStartMillis(from)
            if (until != null) interval.setEndMillis(until)
            entry.setValidity(interval.build())
        }
        return entry.build()
    }

    /** What the tile shows from [time] on. */
    private fun layout(payload: WearPayload, time: Long, now: Long): LayoutElementBuilders.LayoutElement {
        val texts = payload.texts
        val state = payload.at(time)
        val current = state.current
        val next = state.next
        val column = LayoutElementBuilders.Column.Builder()
            .setWidth(expand())
            .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
        when {
            current != null -> {
                column.addContent(label(texts.now, ACCENT))
                column.addContent(title(current.label))
                column.addContent(detail(listOf(current.room, current.teacher)))
                column.addContent(detail(listOf(texts.minutesLeft(kotlin.math.ceil((current.end - time) / 60_000.0).toInt())), SECONDARY, 12f))
                if (next != null) {
                    column.addContent(gap(10f))
                    column.addContent(label(texts.then, SECONDARY))
                    column.addContent(detail(nextLine(payload, next, time), PRIMARY, 15f))
                }
            }
            next != null -> {
                val today = payload.day(time)
                val day = payload.day(next.start)
                val heading = if (day == today) texts.next else
                    texts.dayLabel(day, today).uppercase()
                column.addContent(label(heading, ACCENT))
                column.addContent(title(next.label))
                column.addContent(detail(listOf(next.room, texts.from(payload.time(next.start)))))
            }
            else -> return empty("Schulpult", if (payload.lessons.isEmpty() && !payload.isCleared) texts.noLessons else texts.openPhone)
        }
        // The same note the app shows: saved data is marked as saved.
        texts.badge(payload.status(now, WearPayload.phoneConnected(this)))?.let { badge ->
            column.addContent(gap(6f))
            column.addContent(detail(listOf(badge)))
        }
        return column.build()
    }

    private fun nextLine(payload: WearPayload, lesson: WearLesson, time: Long): List<String> {
        val parts = mutableListOf(lesson.subject.ifEmpty { lesson.label }, lesson.room)
        parts += if (payload.isToday(lesson.start, time)) payload.time(lesson.start)
        else payload.texts.dayLabel(payload.day(lesson.start), payload.day(time))
        return parts
    }

    private fun empty(heading: String, body: String) = LayoutElementBuilders.Column.Builder()
        .setWidth(expand())
        .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
        .addContent(label(heading.uppercase(), ACCENT))
        .addContent(gap(4f))
        .addContent(detail(listOf(body), SECONDARY, 14f, maxLines = 3))
        .build()

    private fun clickable(content: LayoutElementBuilders.LayoutElement) =
        LayoutElementBuilders.Box.Builder()
            .setWidth(expand())
            .setHeight(expand())
            .setVerticalAlignment(LayoutElementBuilders.VERTICAL_ALIGN_CENTER)
            .setModifiers(
                ModifiersBuilders.Modifiers.Builder()
                    .setPadding(
                        ModifiersBuilders.Padding.Builder()
                            .setStart(dp(22f)).setEnd(dp(22f)).build(),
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
            .addContent(card(content))
            .build()

    /** Dunkle, abgerundete Karte wie die JETZT-Karte der Uhr-App. */
    private fun card(content: LayoutElementBuilders.LayoutElement) =
        LayoutElementBuilders.Box.Builder()
            .setWidth(expand())
            .setModifiers(
                ModifiersBuilders.Modifiers.Builder()
                    .setBackground(
                        ModifiersBuilders.Background.Builder()
                            .setColor(argb(SURFACE))
                            .setCorner(ModifiersBuilders.Corner.Builder().setRadius(dp(22f)).build())
                            .build(),
                    )
                    .setBorder(ModifiersBuilders.Border.Builder().setWidth(dp(1f)).setColor(argb(BORDER)).build())
                    .setPadding(
                        ModifiersBuilders.Padding.Builder()
                            .setAll(dp(10f)).build(),
                    )
                    .build(),
            )
            .addContent(content)
            .build()

    private fun label(text: String, color: Int) = text(text, color, 12f, bold = true)

    private fun title(text: String) = text(text, PRIMARY, 22f, bold = true, maxLines = 2)

    private fun detail(
        parts: List<String>,
        color: Int = SECONDARY,
        size: Float = 14f,
        maxLines: Int = 1,
    ) = text(parts.filter { it.isNotEmpty() }.joinToString(" · "), color, size, maxLines = maxLines)

    private fun text(
        text: String,
        color: Int,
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
                .setColor(argb(color))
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
        private const val RESOURCES_VERSION = "1"
        private const val FRESHNESS = 2L * 60 * 60 * 1000
        private const val MAX_ENTRIES = 24

        // The watch app's colors (lib/src/theme.dart).
        private const val ACCENT = 0xFF93C5FD.toInt()
        private const val SURFACE = 0xFF161A26.toInt()
        private const val BORDER = 0x592563EB
        private const val PRIMARY = 0xFFF2F3F8.toInt()
        private const val SECONDARY = 0xFFA2A8BA.toInt()
    }
}
