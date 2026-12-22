package dev.nairolf.schulpult.nativepreview.wear

import android.content.Context
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.Node
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService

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
    override fun onPeerConnected(peer: Node) = refreshLink(this)
    override fun onPeerDisconnected(peer: Node) = refreshLink(this)
    override fun onConnectedNodes(nodes: List<Node>) { setLink(this, nodes.isNotEmpty()) }

    companion object {
        /** Asks NodeClient whether a phone is connected and redraws the surfaces if that changed. */
        fun refreshLink(context: Context) {
            val app = context.applicationContext
            try {
                Wearable.getNodeClient(app).connectedNodes
                    .addOnSuccessListener { setLink(app, it.isNotEmpty()) }
                    .addOnFailureListener { /* Play services / Wearable API unavailable */ }
            } catch (_: Exception) {
                // Emulator or device without Wearable API.
            }
        }

        /** Bittet das Handy, neu zu laden; [result] sagt, ob die Bitte ein Handy erreicht hat. Die Daten kommen wie sonst über [PATH]. */
        fun requestRefresh(context: Context, result: (Boolean) -> Unit) {
            val app = context.applicationContext
            try {
                Wearable.getNodeClient(app).connectedNodes
                    .addOnSuccessListener { nodes ->
                        setLink(app, nodes.isNotEmpty())
                        val sent = nodes.map { Wearable.getMessageClient(app).sendMessage(it.id, REFRESH_PATH, null) }
                        if (sent.isEmpty()) result(false)
                        else Tasks.whenAllComplete(sent).addOnCompleteListener { result(sent.any { it.isSuccessful }) }
                    }
                    .addOnFailureListener { result(false) }
            } catch (_: Exception) {
                result(false)
            }
        }

        const val REFRESH_PATH = "/schulpult-native/refresh"

        fun setLink(context: Context, connected: Boolean) {
            val prefs = context.getSharedPreferences(WearPayload.PREFS, Context.MODE_PRIVATE)
            if (prefs.contains(WearPayload.LINK) && prefs.getBoolean(WearPayload.LINK, false) == connected) return
            prefs.edit().putBoolean(WearPayload.LINK, connected).apply()
            Surfaces.refresh(context)
        }

        const val PATH = "/schulpult-native/timetable"
        fun store(context: Context, text: String): Boolean {
            // Reject invalid, oversized and older data without erasing the offline copy.
            if (text.toByteArray(Charsets.UTF_8).size > 100_000) return false
            val incoming = WearPayload.parse(text) ?: return false
            val prefs = context.getSharedPreferences(WearPayload.PREFS, Context.MODE_PRIVATE)
            val current = WearPayload.parse(prefs.getString(WearPayload.KEY, null))
            if (!WearPayload.accepts(current, incoming)) return false
            return prefs.edit().putString(WearPayload.KEY, text).commit()
        }
    }
}
