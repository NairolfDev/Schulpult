package dev.nairolf.schulpult.nativepreview.platform

import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.WearableListenerService
import dev.nairolf.schulpult.nativepreview.PlatformHooks
import dev.nairolf.schulpult.nativepreview.SchoolHub
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeoutOrNull

/** „Aktualisieren“ auf der Uhr: Das Handy lädt neu und schickt den Stand wie sonst auch. Ohne Anmeldung passiert nichts. */
class WearRefreshService : WearableListenerService() {
    override fun onMessageReceived(event: MessageEvent) {
        if (event.path != PATH || !PlatformHooks.wearTransferEnabled(this)) return
        val hub = SchoolHub.get(this)
        val session = hub.session ?: return
        // Läuft auf einem eigenen Thread des Dienstes; solange er arbeitet, bleibt der Dienst am Leben.
        runBlocking { withTimeoutOrNull(25_000) { hub.refresh(session, force = true) } ?: hub.publish(session) }
    }
    companion object { const val PATH = "/schulpult-native/refresh" }
}
