package dev.nairolf.schulpult.nativepreview.wear

import android.app.PendingIntent
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.drawable.Icon
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationText
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.CountDownTimeReference
import androidx.wear.watchface.complications.data.LongTextComplicationData
import androidx.wear.watchface.complications.data.MonochromaticImage
import androidx.wear.watchface.complications.data.NoDataComplicationData
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.SmallImage
import androidx.wear.watchface.complications.data.SmallImageType
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.data.TimeDifferenceComplicationText
import androidx.wear.watchface.complications.data.TimeDifferenceStyle
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceService
import androidx.wear.watchface.complications.datasource.ComplicationDataTimeline
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.TimeInterval
import androidx.wear.watchface.complications.datasource.TimelineEntry
import java.time.Instant
import java.util.concurrent.TimeUnit

/**
 * Complication: during a lesson the time left (counting down by itself) and
 * the subject; in a break the next subject and its room. A timeline entry per
 * lesson boundary keeps it right without waking the app.
 */
class NextLessonComplicationService : ComplicationDataSourceService() {
    override fun onComplicationRequest(
        request: ComplicationRequest,
        listener: ComplicationRequestListener,
    ) {
        val type = request.complicationType
        val payload = WearPayload.load(this)
        val now = System.currentTimeMillis()
        if (payload == null) {
            listener.onComplicationData(build(type, null, null, now))
            return
        }
        val boundaries = payload.boundariesAfter(now, MAX_ENTRIES)
        val first = build(type, payload, payload.at(now), now)
        if (boundaries.isEmpty()) {
            listener.onComplicationData(first)
            return
        }
        val entries = mutableListOf<TimelineEntry>()
        var from = now
        for ((index, until) in boundaries.withIndex()) {
            val data = if (index == 0) first else build(type, payload, payload.at(from), from)
            entries += TimelineEntry(
                TimeInterval(Instant.ofEpochMilli(from), Instant.ofEpochMilli(until)),
                data,
            )
            from = until
        }
        // After the last boundary: whatever holds then (usually "done for today").
        val after = build(type, payload, payload.at(from), from)
        listener.onComplicationDataTimeline(ComplicationDataTimeline(after, entries))
    }

    override fun getPreviewData(type: ComplicationType): ComplicationData? {
        val texts = WearTexts("")
        return when (type) {
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(
                plain("AM"), plain("AM · R204"),
            ).setTitle(plain("R204")).setMonochromaticImage(icon()).setSmallImage(badge(Look.LINIE, null)).build()
            ComplicationType.LONG_TEXT -> LongTextComplicationData.Builder(
                plain("AM · R204"), plain("AM · R204"),
            ).setTitle(plain(texts.from("09:50"))).setMonochromaticImage(icon()).setSmallImage(badge(Look.LINIE, null)).build()
            else -> null
        }
    }

    private fun build(type: ComplicationType, payload: WearPayload?, state: WearNow?, time: Long): ComplicationData {
        val texts = payload?.texts ?: WearTexts("")
        val current = state?.current
        val next = state?.next
        val tap = tapIntent()
        val description: String
        val shortText: ComplicationText
        val shortTitle: String
        val longText: String
        val longTitle: String
        when {
            current != null -> {
                val end = payload!!.time(current.end)
                shortText = TimeDifferenceComplicationText.Builder(
                    TimeDifferenceStyle.SHORT_SINGLE_UNIT,
                    CountDownTimeReference(Instant.ofEpochMilli(current.end)),
                ).setMinimumTimeUnit(TimeUnit.MINUTES).build()
                shortTitle = current.subject.ifEmpty { current.label }
                longText = listOf(current.subject.ifEmpty { current.label }, current.room)
                    .filter { it.isNotEmpty() }.joinToString(" · ")
                longTitle = texts.until(end)
                description = "${texts.now}: $longText, ${texts.until(end)}"
            }
            next != null -> {
                val start = payload!!.time(next.start)
                val today = payload.isToday(next.start, time)
                shortText = plain(next.subject.ifEmpty { next.label })
                shortTitle = next.room.ifEmpty {
                    if (today) start else payload.texts.dayLabel(payload.day(next.start), payload.day(time))
                }
                longText = listOf(next.subject.ifEmpty { next.label }, next.room)
                    .filter { it.isNotEmpty() }.joinToString(" · ")
                longTitle = if (today) texts.from(start)
                else "${texts.dayLabel(payload.day(next.start), payload.day(time))} · $start"
                description = "${texts.next}: $longText, $longTitle"
            }
            else -> {
                if (type != ComplicationType.SHORT_TEXT && type != ComplicationType.LONG_TEXT) {
                    return NoDataComplicationData()
                }
                val unavailable = payload == null || payload.transferOff || payload.isCleared
                shortText = plain(
                    when {
                        unavailable -> "—"
                        payload.allCancelledToday(time) -> texts.cancelled
                        else -> texts.free
                    },
                )
                shortTitle = "Schulpult"
                longText = when {
                    payload == null -> texts.openPhone
                    else -> payload.emptyDayMessage(time)
                }
                longTitle = "Schulpult"
                description = longText
            }
        }
        val status = payload?.status(time, WearPayload.phoneConnected(this))
        // Transfer off and cleared are already the main text; only saved/offline data gets a badge.
        val badge = status?.takeIf { it == WearStatus.STALE || it == WearStatus.PHONE_OFFLINE }?.let(texts::badge)
        val combinedLongTitle = when {
            badge == null -> longTitle
            current != null || next != null -> "$longTitle · $badge"
            else -> badge
        }
        return when (type) {
            ComplicationType.LONG_TEXT -> LongTextComplicationData.Builder(plain(longText), plain(if (badge != null) "$description, $badge" else description))
                .setTitle(plain(combinedLongTitle))
                .setMonochromaticImage(icon())
                .setSmallImage(badge(payload?.look ?: Look.LINIE, current ?: next))
                .setTapAction(tap)
                .build()
            ComplicationType.SHORT_TEXT -> ShortTextComplicationData.Builder(shortText, plain(if (badge != null) "$description, $badge" else description))
                .apply { if (shortTitle.isNotEmpty()) setTitle(plain(shortTitle)) }
                .setMonochromaticImage(icon())
                .setSmallImage(badge(payload?.look ?: Look.LINIE, current ?: next))
                .setTapAction(tap)
                .build()
            else -> NoDataComplicationData()
        }
    }

    private fun plain(text: String) = PlainComplicationText.Builder(text).build()

    private fun icon() = MonochromaticImage.Builder(
        Icon.createWithResource(this, R.drawable.ic_complication_units),
    ).build()

    /** Zeichen in den Farben des Looks. Text und einfarbiges Zeichen färbt immer das Zifferblatt, dieses Bild nicht. */
    private fun badge(look: Look, lesson: WearLesson?): SmallImage {
        val pair = nowPair(watchColors(look), lesson)
        return badges.getOrPut(look to pair) { drawBadge(look, pair) }
    }

    /** Je Farbe nur ein Bild, auch wenn die Zeitleiste viele Einträge hat. */
    private val badges = mutableMapOf<Any, SmallImage>()

    private fun drawBadge(look: Look, pair: Pair<Color, Color>): SmallImage {
        val (fill, on) = pair
        val size = 48
        val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val radius = look.card.toFloat()
        canvas.drawRoundRect(0f, 0f, size.toFloat(), size.toFloat(), radius, radius, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = fill.toArgb() })
        getDrawable(R.drawable.ic_complication_units)?.mutate()?.apply {
            setTint(on.toArgb())
            setBounds(size / 6, size / 6, size * 5 / 6, size * 5 / 6)
            draw(canvas)
        }
        return SmallImage.Builder(Icon.createWithBitmap(bitmap), SmallImageType.PHOTO).setAmbientImage(Icon.createWithResource(this, R.drawable.ic_complication_units)).build()
    }

    private fun tapIntent(): PendingIntent = PendingIntent.getActivity(
        this,
        0,
        Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    companion object {
        private const val MAX_ENTRIES = 24
    }
}
