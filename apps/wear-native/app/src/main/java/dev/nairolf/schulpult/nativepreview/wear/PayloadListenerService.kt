package dev.nairolf.schulpult.nativepreview.wear

import android.content.Context
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.WearableListenerService
import java.time.LocalDateTime

/** Receives the native phone's DataMap, even when the activity is closed. */
class PayloadListenerService : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        var updated = false
        for (event in events) {
            if (event.type != DataEvent.TYPE_CHANGED || event.dataItem.uri.path != PATH) continue
            val text = try { DataMapItem.fromDataItem(event.dataItem).dataMap.getString("payload") } catch (_: RuntimeException) { null } ?: continue
            if (store(this, text)) updated = true
        }
        if (updated) Surfaces.refresh(this)
    }
    companion object {
        const val PATH = "/schulpult-native/timetable"
        fun store(context: Context, text: String): Boolean {
            // Reject invalid, oversized and older data without erasing the offline copy.
            if (text.toByteArray(Charsets.UTF_8).size > 100_000) return false
            val incoming = WearPayload.parse(text) ?: return false
            val incomingAt = try { LocalDateTime.parse(incoming.generatedAt) } catch (_: Exception) { return false }
            val prefs = context.getSharedPreferences(WearPayload.PREFS, Context.MODE_PRIVATE)
            val current = WearPayload.parse(prefs.getString(WearPayload.KEY, null))
            val currentAt = try { current?.generatedAt?.let(LocalDateTime::parse) } catch (_: Exception) { null }
            if (currentAt != null && incomingAt.isBefore(currentAt)) return false
            return prefs.edit().putString(WearPayload.KEY, text).commit()
        }
    }
}
