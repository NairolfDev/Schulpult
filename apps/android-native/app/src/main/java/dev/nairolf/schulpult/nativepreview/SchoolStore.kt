package dev.nairolf.schulpult.nativepreview

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import org.json.JSONObject
import java.io.File
import java.nio.file.Files
import java.nio.file.StandardCopyOption
import java.security.MessageDigest
import java.time.Duration
import java.time.Instant
import java.util.concurrent.ConcurrentHashMap

/** Fristen aus spec/fixtures/cache_policy.json: ab wann neu geladen und ab wann im Voraus geladen wird. */
internal enum class CachePolicy(val freshSeconds: Long, val prefetchSeconds: Long?) {
    TIMETABLE(5 * 60, 360 * 60),
    SCHOOL(5 * 60, 5 * 60),
    EDUVIDUAL(15 * 60, 360 * 60),
    MASTER(10080 * 60, 10080 * 60),
    FOREIGN(15 * 60, null);

    /** Ein Stand aus der Zukunft (verstellte Uhr) gilt nie als frisch. */
    fun fresh(at: Instant, now: Instant) = Duration.between(at, now).seconds in 0 until freshSeconds
    fun prefetchDue(at: Instant?, now: Instant): Boolean {
        val limit = prefetchSeconds ?: return false
        return at == null || Duration.between(at, now).seconds !in 0 until limit
    }
}

internal object CacheRules {
    const val MAX_PARALLEL = 4
    const val WEEKS_BEFORE = 1
    const val WEEKS_AFTER = 4
    const val KEEP_WEEKS = 12
}

internal enum class LoadFailure { NETWORK, FORBIDDEN }

/** Was eine Seite zeigt. „Keine …“ ist nur bei [CONTENT] und [CONTENT_STALE] erlaubt. */
internal enum class LoadState {
    FIRST_LOAD, FAILED, FORBIDDEN, CONTENT, CONTENT_STALE;

    val hasContent get() = this == CONTENT || this == CONTENT_STALE

    companion object {
        fun of(saved: Boolean, loading: Boolean, failure: LoadFailure?) = when {
            failure == LoadFailure.FORBIDDEN -> FORBIDDEN
            saved -> if (failure == null) CONTENT else CONTENT_STALE
            loading || failure == null -> FIRST_LOAD
            else -> FAILED
        }
    }
}

/** Eduvidual-Dateien im Voraus laden, pro Gerät. */
internal enum class FilePrefetch(val id: String) {
    WIFI("wifi"), ALWAYS("always"), OFF("off");

    fun allowed(metered: Boolean) = this == ALWAYS || this == WIFI && !metered

    companion object {
        val DEFAULT = WIFI
        const val DEFAULT_LIMIT_MB = 500
        fun of(id: String?) = entries.firstOrNull { it.id == id } ?: DEFAULT
    }
}

/** Die Schule erlaubt diesen Bereich nicht. Etwas anderes als ein Netzfehler oder eine leere Liste. */
internal open class SchoolForbidden : IllegalStateException("Forbidden")

internal fun sha256(value: String) = MessageDigest.getInstance("SHA-256").digest(value.toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it) }

/**
 * Anwendungsweiter Zwischenspeicher aller Schuldaten: zeigt sofort den letzten Stand, lädt je Datensatz höchstens einmal
 * gleichzeitig und lässt einen Fehler nie den gespeicherten Stand ersetzen. [refresh] nie innerhalb eines `fetch` aufrufen,
 * sonst warten alle Plätze aufeinander.
 */
internal class SchoolStore(private val storage: Storage, private val clock: () -> Instant, maxParallel: Int = CacheRules.MAX_PARALLEL) {
    data class Snapshot(val json: String, val at: Instant)
    data class Entry(val snapshot: Snapshot? = null, val loading: Boolean = false, val failure: LoadFailure? = null) {
        val state get() = LoadState.of(snapshot != null, loading, failure)
    }
    interface Storage {
        /** Null auch bei beschädigten Einträgen. */
        fun read(scope: String, key: String): Snapshot?
        fun write(scope: String, key: String, value: Snapshot)
        fun clear(scope: String)
        fun clearAll()
    }

    private data class Id(val scope: String, val key: String)
    private val flows = ConcurrentHashMap<Id, MutableStateFlow<Entry>>()
    private val flights = HashMap<Id, Deferred<Entry>>()
    private val epochs = ConcurrentHashMap<String, Int>()
    private val disk = Any()
    private val slots = Semaphore(maxParallel)
    // Eigener Bereich: Wer die Seite verlässt, bricht die gemeinsame Anfrage der anderen nicht ab.
    private val work = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private val changes = MutableStateFlow(0)
    /** Zählt jede Änderung an Daten oder Zustand; für Seiten, die viele Teile zusammen zeigen. */
    val revision: StateFlow<Int> = changes.asStateFlow()

    private fun flow(id: Id) = flows.getOrPut(id) { MutableStateFlow(Entry(if (id.scope.startsWith(VOLATILE)) null else storage.read(id.scope, id.key))) }

    fun peek(scope: String, key: String): Snapshot? = flow(Id(scope, key)).value.snapshot
    fun state(scope: String, key: String): StateFlow<Entry> = flow(Id(scope, key)).asStateFlow()
    fun fresh(scope: String, key: String, policy: CachePolicy) = peek(scope, key)?.let { policy.fresh(it.at, clock()) } == true
    fun prefetchDue(scope: String, key: String, policy: CachePolicy) = policy.prefetchDue(peek(scope, key)?.at, clock())

    suspend fun refresh(scope: String, key: String, policy: CachePolicy, force: Boolean = false, fetch: suspend () -> String): Entry {
        val id = Id(scope, key)
        val flow = flow(id)
        val flight = synchronized(flights) {
            flights[id] ?: run {
                if (!force && fresh(scope, key, policy)) return flow.value
                val epoch = epochs[scope]
                flow.value = flow.value.copy(loading = true)
                work.async { load(id, flow, epoch, fetch) }.also { flights[id] = it }
            }
        }
        return flight.await()
    }

    /** Nach dem Senden: Eine schon laufende Abfrage kennt die Änderung vielleicht nicht, also danach frisch laden. */
    suspend fun refreshAfterWrite(scope: String, key: String, policy: CachePolicy, fetch: suspend () -> String): Entry {
        synchronized(flights) { flights[Id(scope, key)] }?.await()
        return refresh(scope, key, policy, force = true, fetch)
    }

    private suspend fun load(id: Id, flow: MutableStateFlow<Entry>, epoch: Int?, fetch: suspend () -> String): Entry {
        var result = flow.value.copy(loading = false)
        try {
            val json = slots.withPermit { fetch() }
            result = Entry(Snapshot(json, clock()))
        } catch (_: SchoolForbidden) {
            result = result.copy(failure = LoadFailure.FORBIDDEN)
        } catch (_: Exception) {
            kotlin.coroutines.coroutineContext.ensureActive()
            result = result.copy(failure = LoadFailure.NETWORK)
        } finally {
            synchronized(disk) {
                // Inzwischen abgemeldet oder geleert: Ergebnis verwerfen.
                if (epochs[id.scope] != epoch) result = Entry()
                else if (result.failure == null) result.snapshot?.let { save(id, it) }
                synchronized(flights) { flights.remove(id); flow.value = result }
                changes.update { it + 1 }
            }
        }
        return result
    }

    private fun save(id: Id, value: Snapshot) {
        // Voller Speicher darf geladene Daten nicht verstecken; sie bleiben dann nur bis zum Beenden.
        if (!id.scope.startsWith(VOLATILE)) runCatching { storage.write(id.scope, id.key, value) }
    }

    /** Übernimmt einen Stand aus einer älteren App-Version mit seiner Zeit; Vorhandenes bleibt. */
    fun adopt(scope: String, key: String, json: String, at: Instant) = synchronized(disk) {
        val id = Id(scope, key)
        val flow = flow(id)
        if (flow.value.snapshot == null) {
            val value = Snapshot(json, at)
            save(id, value)
            flow.value = flow.value.copy(snapshot = value)
        }
    }

    /** Lokale Änderung am gespeicherten Stand (z. B. „gelesen“); die Zeit des Standes bleibt. */
    fun edit(scope: String, key: String, change: (String) -> String) = synchronized(disk) {
        val id = Id(scope, key)
        val flow = flow(id)
        val old = flow.value.snapshot ?: return@synchronized
        val value = old.copy(json = change(old.json))
        save(id, value)
        flow.value = flow.value.copy(snapshot = value)
        changes.update { it + 1 }
    }

    /** Lädt etwas, das nicht in den Zwischenspeicher gehört (Dateien), auf einem der gemeinsamen Plätze. */
    suspend fun <T> request(block: suspend () -> T): T = slots.withPermit { block() }

    fun clear(scope: String) = synchronized(disk) {
        epochs.merge(scope, 1, Int::plus)
        storage.clear(scope)
        flows.filterKeys { it.scope == scope }.forEach { (_, flow) -> flow.value = Entry(loading = flow.value.loading) }
        changes.update { it + 1 }
    }

    fun clearAll() = synchronized(disk) {
        flows.keys.map { it.scope }.distinct().forEach { clear(it) }
        storage.clearAll()
    }

    companion object {
        /** Bereiche ohne „Anmeldung merken“ bleiben nur im Arbeitsspeicher. */
        const val VOLATILE = "volatile:"
    }
}

/**
 * Eine Datei je Datensatz im privaten Speicher. Ordner- und Dateinamen sind Hashwerte; Bereiche mit [SEALED] am Anfang sind
 * verschlüsselt. Geschrieben wird in eine Nebendatei und dann umbenannt, damit ein Abbruch nie halbe Daten hinterlässt.
 */
internal class FileStorage(private val root: File, private val sealer: DraftSealer? = null) : SchoolStore.Storage {
    private fun dir(scope: String) = File(root, sha256(scope))
    private fun file(scope: String, key: String) = File(dir(scope), sha256(key))
    private fun sealer(scope: String) = if (scope.startsWith(SEALED)) requireNotNull(sealer) else null
    private fun aad(scope: String, key: String) = "$scope|$key".toByteArray(Charsets.UTF_8)

    override fun read(scope: String, key: String): SchoolStore.Snapshot? = try {
        val bytes = file(scope, key).takeIf { it.isFile }?.readBytes()
        bytes?.let {
            val row = JSONObject(String(sealer(scope)?.open(it, aad(scope, key)) ?: it, Charsets.UTF_8))
            require(row.getInt("v") == 1)
            SchoolStore.Snapshot(row.getString("data"), Instant.parse(row.getString("at")))
        }
    } catch (_: Exception) { null }

    override fun write(scope: String, key: String, value: SchoolStore.Snapshot) {
        val target = file(scope, key)
        target.parentFile?.mkdirs()
        val bytes = JSONObject().put("v", 1).put("at", value.at.toString()).put("data", value.json).toString().toByteArray(Charsets.UTF_8)
        val temp = File(target.path + ".tmp")
        temp.writeBytes(sealer(scope)?.seal(bytes, aad(scope, key)) ?: bytes)
        temp.setLastModified(value.at.toEpochMilli())
        Files.move(temp.toPath(), target.toPath(), StandardCopyOption.REPLACE_EXISTING)
    }

    fun delete(scope: String, key: String) { file(scope, key).delete() }
    override fun clear(scope: String) { dir(scope).deleteRecursively() }
    override fun clearAll() { root.listFiles().orEmpty().forEach { it.deleteRecursively() } }

    /** Entfernt, was seit [before] nicht mehr erneuert wurde (alte Wochen, Pläne anderer). */
    fun prune(before: Instant) {
        root.walkTopDown().filter { it.isFile && it.lastModified() < before.toEpochMilli() }.toList().forEach { it.delete() }
    }

    companion object { const val SEALED = "edu:" }
}
