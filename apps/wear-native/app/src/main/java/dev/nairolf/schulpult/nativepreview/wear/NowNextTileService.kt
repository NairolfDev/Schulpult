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
            builder.addTimelineEntry(entry(empty("Schulpult", WearTexts("").openPhone), BORDER_DEFAULT, null, null))
            return builder.build()
        }
        if (payload.transferOff) {
            builder.addTimelineEntry(entry(empty("Schulpult", payload.texts.transferOff), BORDER_DEFAULT, null, null))
            return builder.build()
        }
        if (payload.isCleared) {
            builder.addTimelineEntry(entry(empty("Schulpult", payload.texts.openPhone), BORDER_DEFAULT, null, null))
            return builder.build()
        }
        val boundaries = payload.boundariesAfter(now, MAX_ENTRIES)
        var from = now
        for (until in boundaries + listOf<Long?>(null)) {
            val (root, border) = layout(payload, from, now)
            builder.addTimelineEntry(entry(root, border, from, until))
            if (until != null) from = until
        }
        return builder.build()
    }

    private fun entry(
        root: LayoutElementBuilders.LayoutElement,
        borderColor: Int,
        from: Long?,
        until: Long?,
    ): TimelineBuilders.TimelineEntry {
        val entry = TimelineBuilders.TimelineEntry.Builder()
            .setLayout(LayoutElementBuilders.Layout.Builder().setRoot(clickable(root, borderColor)).build())
        if (from != null || until != null) {
            val interval = TimelineBuilders.TimeInterval.Builder()
            if (from != null) interval.setStartMillis(from)
            if (until != null) interval.setEndMillis(until)
            entry.setValidity(interval.build())
        }
        return entry.build()
    }

    /** What the tile shows from [time] on, paired with the card border color. */
    private fun layout(
        payload: WearPayload,
        time: Long,
        now: Long,
    ): Pair<LayoutElementBuilders.LayoutElement, Int> {
        val texts = payload.texts
        val state = payload.at(time)
        val current = state.current
        val next = state.next
        val featured = current ?: next
        val allCancelled = payload.allCancelledToday(time)
        val accent = if (current == null && allCancelled) CANCELLED else accentColor(featured)
        val border = if (current == null && allCancelled) BORDER_CANCELLED else borderFor(featured)
        val column = LayoutElementBuilders.Column.Builder()
            .setWidth(expand())
            .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
        when {
            current != null -> {
                column.addContent(label(texts.now, accent))
                column.addContent(title(current.subject.ifEmpty { current.label }))
                column.addContent(detail(listOf(current.room, current.teacher)))
                column.addContent(detail(listOf(texts.until(payload.time(current.end))), SECONDARY, 12f))
                if (next != null) {
                    column.addContent(gap(8f))
                    column.addContent(label(texts.then, SECONDARY))
                    column.addContent(detail(listOf(payload.nextSummary(next, time)), PRIMARY, 14f))
                }
            }
            next != null -> {
                val today = payload.day(time)
                val day = payload.day(next.start)
                val heading = if (day == today) texts.next else texts.dayLabel(day, today).uppercase()
                column.addContent(label(heading, accent))
                column.addContent(title(next.subject.ifEmpty { next.label }))
                val place = listOf(next.room, next.teacher).filter(String::isNotEmpty)
                if (place.isNotEmpty()) column.addContent(detail(place))
                column.addContent(detail(listOf(texts.from(payload.time(next.start))), SECONDARY, 12f))
                if (allCancelled) {
                    column.addContent(gap(4f))
                    column.addContent(detail(listOf("${texts.today}: ${texts.allCancelled}"), CANCELLED, 11f))
                }
            }
            else -> {
                val heading = if (allCancelled) texts.today else "Schulpult"
                val color = if (allCancelled) CANCELLED else ACCENT
                val cardBorder = if (allCancelled) BORDER_CANCELLED else BORDER_DEFAULT
                return empty(heading, payload.emptyDayMessage(time), color) to cardBorder
            }
        }
        // Highlight saved/offline snapshot in amber so it matches the watch app footer.
        texts.badge(payload.status(now, WearPayload.phoneConnected(this)))?.let { badge ->
            column.addContent(gap(6f))
            column.addContent(detail(listOf(badge), CHANGED, 11f))
        }
        return column.build() to border
    }

    private fun empty(heading: String, body: String, headingColor: Int = ACCENT) = LayoutElementBuilders.Column.Builder()
        .setWidth(expand())
        .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
        .addContent(label(heading.uppercase(), headingColor))
        .addContent(gap(4f))
        .addContent(detail(listOf(body), SECONDARY, 14f, maxLines = 3))
        .build()

    private fun clickable(content: LayoutElementBuilders.LayoutElement, borderColor: Int) =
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
            .addContent(card(content, borderColor))
            .build()

    /** Dark rounded card matching the watch app's JETZT card on pure black AMOLED. */
    private fun card(content: LayoutElementBuilders.LayoutElement, borderColor: Int) =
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
                    .setBorder(
                        ModifiersBuilders.Border.Builder()
                            .setWidth(dp(1f))
                            .setColor(argb(borderColor))
                            .build(),
                    )
                    .setPadding(ModifiersBuilders.Padding.Builder().setAll(dp(10f)).build())
                    .build(),
            )
            .addContent(content)
            .build()

    private fun accentColor(lesson: WearLesson?): Int = when (lesson?.state) {
        "cancelled" -> CANCELLED
        "exam" -> EXAM
        "changed" -> CHANGED
        "extra" -> EXTRA
        else -> ACCENT
    }

    private fun borderFor(lesson: WearLesson?): Int = when (lesson?.state) {
        "cancelled" -> BORDER_CANCELLED
        "exam" -> 0x59F472B6
        "changed" -> 0x59FBBF24
        "extra" -> 0x59FACC15
        else -> BORDER_DEFAULT
    }

    private fun label(text: String, color: Int) = text(text, color, 11f, bold = true)

    private fun title(text: String) = text(text, PRIMARY, 25f, bold = true, maxLines = 1)

    private fun detail(
        parts: List<String>,
        color: Int = SECONDARY,
        size: Float = 13f,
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
        private const val RESOURCES_VERSION = "2"
        private const val FRESHNESS = 2L * 60 * 60 * 1000
        private const val MAX_ENTRIES = 24

        // The watch app's colors (apps/wear/lib/src/theme.dart — zero purple/violet).
        private const val ACCENT = 0xFF93C5FD.toInt()
        private const val SURFACE = 0xFF161A26.toInt()
        private const val BORDER_DEFAULT = 0x592563EB
        private const val BORDER_CANCELLED = 0x59F87171
        private const val PRIMARY = 0xFFF2F3F8.toInt()
        private const val SECONDARY = 0xFFA2A8BA.toInt()
        private const val CANCELLED = 0xFFF87171.toInt()
        private const val CHANGED = 0xFFFBBF24.toInt()
        private const val EXAM = 0xFFF472B6.toInt()
        private const val EXTRA = 0xFFFACC15.toInt()
    }
}
