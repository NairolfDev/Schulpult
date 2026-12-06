package dev.nairolf.units.wear

import android.content.Context
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.WearableListenerService
import java.io.ByteArrayInputStream
import java.io.InputStream
import java.io.InvalidClassException
import java.io.ObjectInputStream
import java.io.ObjectStreamClass

/**
 * Receives the timetable from the phone while the watch app is closed, so
 * the tile and the complication stay current without opening the app.
 *
 * The watch_connectivity plugin stores the application context as a Java
 * serialized map in the data item `/watch_connectivity`.
 */
class PayloadListenerService : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        var changed = false
        for (event in events) {
            if (event.type != DataEvent.TYPE_CHANGED) continue
            val item = event.dataItem
            if (item.uri.path != PATH) continue
            val text = decode(item.data ?: continue) ?: continue
            if (store(this, text)) changed = true
        }
        if (changed) Surfaces.refresh(this)
    }

    companion object {
        const val PATH = "/watch_connectivity"

        /** Reads the `units` string out of the serialized context map. */
        fun decode(bytes: ByteArray): String? = try {
            SafeObjectInputStream(ByteArrayInputStream(bytes)).use { input ->
                (input.readObject() as? Map<*, *>)?.get("units") as? String
            }
        } catch (e: Exception) {
            null
        }

        /** Keeps [text] if it parses and is newer than the stored payload. */
        fun store(context: Context, text: String): Boolean {
            val incoming = WearPayload.parse(text) ?: return false
            val prefs = context.getSharedPreferences(WearPayload.PREFS, Context.MODE_PRIVATE)
            val current = WearPayload.parse(prefs.getString(WearPayload.KEY, null))
            // "yyyy-MM-ddTHH:mm" sorts like the time it names.
            if (current != null && incoming.generatedAt <= current.generatedAt) return false
            prefs.edit().putString(WearPayload.KEY, text).apply()
            return true
        }
    }
}

/** Deserializes only the plain types a Flutter map can contain. */
private class SafeObjectInputStream(input: InputStream) : ObjectInputStream(input) {
    override fun resolveClass(desc: ObjectStreamClass): Class<*> {
        if (desc.name !in ALLOWED) throw InvalidClassException("Not allowed", desc.name)
        return super.resolveClass(desc)
    }

    companion object {
        val ALLOWED = setOf(
            "java.util.HashMap",
            "java.util.LinkedHashMap",
            "java.util.ArrayList",
            "java.lang.String",
            "java.lang.Number",
            "java.lang.Integer",
            "java.lang.Long",
            "java.lang.Double",
            "java.lang.Boolean",
        )
    }
}
