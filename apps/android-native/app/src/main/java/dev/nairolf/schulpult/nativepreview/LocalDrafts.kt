package dev.nairolf.schulpult.nativepreview

import java.time.Instant
import java.util.concurrent.ConcurrentHashMap

/**
 * Nicht gesendete Texte (Nachricht, Testantworten) eines Kontos, verschlüsselt und getrennt vom Zwischenspeicher: Sie
 * überstehen „Zwischenspeicher leeren“ und einen Neustart. Ohne „Anmeldung merken“ nur bis zum Beenden der App.
 */
internal class LocalDrafts(private val storage: FileStorage, private val scope: String, private val persistent: Boolean) {
    private val memory = ConcurrentHashMap<String, String>()
    fun load(key: String): String? = memory[key] ?: if (persistent) storage.read(scope, key)?.json else null
    /** Leer oder null löscht. */
    fun keep(key: String, value: String?) {
        if (value.isNullOrEmpty()) { memory.remove(key); if (persistent) storage.delete(scope, key) }
        else {
            memory[key] = value
            if (persistent) runCatching { storage.write(scope, key, SchoolStore.Snapshot(value, Instant.now())) }
        }
    }
}
