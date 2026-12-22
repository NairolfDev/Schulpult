package dev.nairolf.schulpult.nativepreview

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject

/** Ein Formularfeld, wie es `form.js` liest. */
internal data class QuizField(val name: String, val value: String) {
    companion object {
        fun json(fields: List<QuizField>) = JSONArray(fields.map { JSONObject().put("name", it.name).put("value", it.value) })
        fun parse(json: String?): List<QuizField>? = runCatching { JSONArray(json!!).objects().map { QuizField(it.getString("name"), it.getString("value")) } }.getOrNull()
        /** Form für `mod_quiz_save_attempt` und `mod_quiz_process_attempt`. */
        fun params(fields: List<QuizField>): Map<String, String> = fields.flatMapIndexed { i, f -> listOf("data[$i][name]" to f.name, "data[$i][value]" to f.value) }.toMap()
    }
}

/** Netz, Uhr und örtliche Entwürfe; im Test ersetzt. [write] wirft [EduWriteUncertain], wenn offen ist, ob der Aufruf ankam. */
internal interface QuizPort {
    suspend fun read(function: String, params: Map<String, String>): JSONObject
    suspend fun write(function: String, params: Map<String, String>): JSONObject
    fun now(): Long
    /** Gibt zurück, womit sich der Aufruf wieder abbestellen lässt. */
    fun later(ms: Long, run: () -> Unit): () -> Unit
    fun load(key: String): String?
    /** `null` löscht. */
    fun keep(key: String, value: String?)
}

internal data class QuizQuestion(val slot: Int, val number: String, val type: String, val html: String, val sequence: Long) {
    val native get() = type in EduCourse.nativeTypes
    companion object {
        fun of(data: JSONObject) = data.opt("questions").objects().map { QuizQuestion(it.num("slot").toInt(), it.str("questionnumber", "number"), it.str("type"), it.str("html"), it.num("sequencecheck")) }
    }
}
internal data class RunningAttempt(val id: Long, val state: String, val page: Int)
/** Alles, was der Startdialog wissen muss; Regeln und Gründe im Wortlaut von Moodle. */
internal data class QuizIntro(val gate: EduCourse.Gate, val rules: List<String>, val reasons: List<String>, val password: Boolean, val used: Int, val running: RunningAttempt?)
internal data class QuizRow(val slot: Int, val number: String, val page: Int, val status: String, val open: Boolean)
internal data class QuizReview(val grade: String, val info: List<Pair<String, String>>, val questions: List<QuizQuestion>)

/**
 * Ablauf eines Moodle-Tests ohne Oberfläche. Eine Warteschlange, also nie zwei Schreibaufrufe gleichzeitig; nach jedem Fehler
 * wird zuerst der Server gelesen. [scope] muss auf einem einzigen Thread laufen.
 */
internal class QuizRun(private val port: QuizPort, private val scope: CoroutineScope, val quizId: Long, val title: String, val sequential: Boolean, private val password: String) {
    enum class Phase { LOADING, PAGE, OVERVIEW, CLOSED }
    enum class Notice { NONE, OFFLINE, UNCERTAIN, NOT_SENT, CHANGED, OVERDUE, AUTH, REFUSED }

    var phase by mutableStateOf(Phase.LOADING); private set
    var notice by mutableStateOf(Notice.NONE); private set
    /** Hinweis von Moodle zu [Notice.REFUSED] oder zur gesperrten Durchsicht. */
    var detail by mutableStateOf(""); private set
    var busy by mutableStateOf(false); private set
    var attempt by mutableStateOf(0L); private set
    var page by mutableStateOf(0); private set
    var nextPage by mutableStateOf(-1); private set
    var questions by mutableStateOf(emptyList<QuizQuestion>()); private set
    /** Zählt mit jeder neu geladenen Seite; dann baut die Ansicht die Seite neu auf. */
    var version by mutableStateOf(0); private set
    /** Beim Aufbau einzusetzen: ungesendeter Entwurf dieser Seite. */
    var restore by mutableStateOf<List<QuizField>?>(null); private set
    /** Eigene Eingaben, die einem neueren Stand am Server weichen mussten. */
    var mine by mutableStateOf<List<QuizField>?>(null); private set
    /** Ungesendetes, das nach der Abgabe nicht mehr ankommen kann; der Entwurf bleibt am Gerät. */
    var lost by mutableStateOf(false); private set
    var expired by mutableStateOf(false); private set
    var summary by mutableStateOf(emptyList<QuizRow>()); private set
    var review by mutableStateOf<QuizReview?>(null); private set
    var savedAt by mutableStateOf(0L); private set
    var dirty by mutableStateOf(false); private set

    private var fields = emptyList<QuizField>()
    /** Seit dem Laden der Seite selbst etwas eingegeben. Moodle übergeht ein Zwischenspeichern mit alter Zählung stillschweigend, darum zählt auch „Gespeichertes“ bei einem Konflikt noch als eigen. */
    private var touched = false
    /** Ein Aufruf ging schief: vor dem nächsten Schreiben zuerst den Server lesen. */
    private var stale = false
    private var leaving = false
    private var submitting = false
    private var wanted: Int? = null
    private var endsAt = 0L
    private var skew = 0L
    private var triedAt = 0L
    private var stopTimer: () -> Unit = {}
    private val queue = Mutex()

    /** Bricht einen Schreibaufruf ab, weil sich der Stand am Server geändert hat. */
    private class Stop : RuntimeException()

    /** Laufenden Versuch fortsetzen, sonst einen neuen beginnen. */
    fun start(running: RunningAttempt?): Job = run {
        val current = running ?: try {
            val a = port.write("mod_quiz_start_attempt", mapOf("quizid" to "$quizId", "forcenew" to "0") + preflight()).getJSONObject("attempt")
            // Gerade begonnen: `timestart` ist die Uhrzeit des Servers.
            val ahead = a.num("timestart") * 1000 - port.now()
            if (a.num("timestart") > 0 && kotlin.math.abs(ahead) > 2000) port.keep("${a.num("id")}:clock", "$ahead")
            RunningAttempt(a.num("id"), a.str("state"), a.num("currentpage").toInt())
        } catch (e: Exception) {
            if (e !is EduWriteUncertain && (e as? MoodleError)?.code != "attemptstillinprogress") throw e
            running(port, quizId) ?: throw e
        }
        check(current.id > 0)
        attempt = current.id
        skew = port.load("$attempt:clock")?.toLongOrNull() ?: 0
        wanted = current.page
        access()
        if (current.state == "overdue") showOverview(Notice.OVERDUE) else show(current.page)
    }

    /** Was beim Aufbau der Ansicht in die Felder gehört; nach dem Drehen auch das, was seit dem Laden der Seite getippt wurde. */
    fun shown(): List<QuizField>? = restore ?: fields.ifEmpty { null }

    /** Die Ansicht hat die Seite aufgebaut und den Entwurf eingesetzt. */
    fun ready(now: List<QuizField>) {
        if (phase != Phase.PAGE) return
        fields = now
        // Der Aufruf kam doch an und nur die Antwort ging verloren: Am Server steht schon genau das Eigene.
        if (mine != null && answers(mine!!) == answers(now)) settleMine()
        if (restore != null) { restore = null; dirty = true; touched = true; port.keep(key(), QuizField.json(now).toString()); schedule() }
    }
    private fun answers(fields: List<QuizField>) = fields.filterNot { ":sequencecheck" in it.name }.toSet()

    /** Jede Eingabe: sofort örtlich, drei Sekunden nach der letzten am Server. */
    fun input(now: List<QuizField>) {
        if (phase != Phase.PAGE || expired) return
        fields = now
        dirty = true
        touched = true
        port.keep(key(), QuizField.json(now).toString())
        schedule()
    }

    /** Seite wechseln: erst abgeben, was hier steht, dann die nächste frisch laden. */
    fun go(page: Int) = leave { show(page) }
    fun overview() = leave { showOverview(Notice.NONE) }
    /** Aus der Übersicht zurück; dort ist nichts mehr ungesendet. */
    fun back(page: Int) = run { show(page) }

    /** Endgültig abgeben, nur nach Bestätigung. */
    fun submit() {
        if (submitting || phase != Phase.OVERVIEW) return
        submitting = true
        run { finish(timeUp = false) }.invokeOnCompletion { submitting = false }
    }

    private fun settleMine() { mine = null; if (notice == Notice.CHANGED) notice = Notice.NONE; port.keep(key(), null) }
    fun dropMine() = settleMine()
    /** Die verdrängten Eingaben in die neue Seite einsetzen; die Zählung kommt dabei vom Server. */
    fun useMine() { val own = mine ?: return; mine = null; notice = Notice.NONE; restore = own; version++ }

    /** Wieder online, wieder im Vordergrund oder „Erneut versuchen“: erst der Server, dann das Ungesendete. */
    fun resume() {
        if (if (phase == Phase.CLOSED) notice == Notice.NONE else attempt == 0L) return
        run {
            if (phase == Phase.CLOSED) close()
            else { refresh(); if (dirty) save() }
        }
    }

    /** Verbleibende Zeit nach der Uhr des Servers, oder null ohne Zeitlimit. */
    fun left(): Long? = if (endsAt > 0) (endsAt - port.now() - skew).coerceAtLeast(0) else null

    /** Jede Sekunde: Ende der Zeit und erneute Versuche nach einem Ausfall. */
    fun tick() {
        if (queue.isLocked || phase == Phase.CLOSED || attempt == 0L) return
        val over = left() == 0L
        if (over && !expired) expired = true
        else if (!(over || stale || wanted != null) || port.now() - triedAt < RETRY_MS) return
        resume()
    }

    private fun key() = "$attempt:$page"
    private fun preflight() = if (password.isEmpty()) emptyMap() else mapOf("preflightdata[0][name]" to "quizpassword", "preflightdata[0][value]" to password)

    private fun schedule() {
        stopTimer()
        stopTimer = port.later(SAVE_AFTER_MS) { run(quiet = true) { save() } }
    }

    /** [quiet]: Das Speichern nebenbei sperrt keine Tasten; ein Tippen auf „Weiter“ reiht sich dahinter ein. */
    private fun run(quiet: Boolean = false, work: suspend () -> Unit): Job = scope.launch {
        queue.withLock {
            busy = !quiet
            triedAt = port.now()
            try { work() }
            catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Stop) {}
            catch (e: Exception) { failed(e) }
            finally { busy = false }
        }
    }

    private suspend fun failed(error: Exception) {
        detail = ""
        val code = (error as? MoodleError)?.code
        if (code == "attemptalreadyclosed") return quietly { close() }
        stale = true
        when {
            code == "submissionoutofsequencefriendlymessage" -> quietly { refresh() }
            // Der Zugang ist abgelaufen, gesendet wurde nichts: Beim nächsten Lesen kommt ein neuer.
            code == "invalidtoken" -> { notice = Notice.OFFLINE; triedAt = 0 }
            error is MoodleError -> { notice = Notice.REFUSED; detail = EduCourse.plain(error.detail) }
            error is SchoolForbidden -> notice = Notice.REFUSED
            error is LoginRejected -> notice = Notice.AUTH
            else -> notice = if (error is EduWriteUncertain && phase == Phase.OVERVIEW) Notice.UNCERTAIN else Notice.OFFLINE
        }
    }
    private suspend fun quietly(work: suspend () -> Unit) {
        try { work() }
        catch (cancelled: CancellationException) { throw cancelled }
        catch (_: Stop) {}
        catch (_: Exception) { notice = Notice.OFFLINE }
    }

    private suspend fun write(function: String, params: Map<String, String>): JSONObject {
        if (stale) refresh()
        stopTimer()
        return port.write(function, mapOf("attemptid" to "$attempt") + params + preflight())
    }

    private suspend fun access() {
        val info = port.read("mod_quiz_get_attempt_access_information", mapOf("quizid" to "$quizId", "attemptid" to "$attempt"))
        endsAt = info.num("endtime") * 1000
        if (info.optBoolean("isfinished")) { close(); throw Stop() }
        expired = left() == 0L
    }

    /** Stand am Server lesen; bricht ab, wenn der Versuch zu Ende ist oder anderswo weiterging. */
    private suspend fun refresh() {
        access()
        if (expired) { stale = false; finish(timeUp = true); throw Stop() }
        if (phase == Phase.OVERVIEW) {
            val uncertain = notice == Notice.UNCERTAIN
            showOverview(if (uncertain) Notice.NOT_SENT else if (notice == Notice.OVERDUE) notice else Notice.NONE)
            if (uncertain) throw Stop()
            return
        }
        wanted?.let { show(it); throw Stop() }
        val data = load(page)
        val conflict = moved(fields, QuizQuestion.of(data))
        stale = false
        if (notice != Notice.CHANGED) notice = Notice.NONE
        if (conflict) { adopt(data, fields.takeIf { touched } ?: mine, conflict = true); throw Stop() }
    }

    /** `sequencecheck` am Server weiter als hier: Jemand hat inzwischen geantwortet. */
    private fun moved(fields: List<QuizField>, questions: List<QuizQuestion>) = fields.any { f ->
        val slot = Regex(":(\\d+)_:sequencecheck$").find(f.name)?.groupValues?.get(1)?.toIntOrNull()
        val now = questions.firstOrNull { it.slot == slot }?.sequence ?: 0
        now > 0 && now != f.value.toLongOrNull()
    }

    private suspend fun load(page: Int) = port.read("mod_quiz_get_attempt_data", mapOf("attemptid" to "$attempt", "page" to "$page") + preflight())

    /** Neuer Stand vom Server; [own] sind verdrängte eigene Eingaben. */
    private fun adopt(data: JSONObject, own: List<QuizField>?, conflict: Boolean = false) {
        questions = QuizQuestion.of(data)
        nextPage = if (data.isNull("nextpage")) -1 else data.num("nextpage").toInt()
        fields = emptyList()
        dirty = false
        touched = false
        restore = null
        mine = own
        if (own != null) port.keep(key(), QuizField.json(own).toString())
        notice = if (own != null || conflict) Notice.CHANGED else Notice.NONE
        phase = Phase.PAGE
        version++
    }

    private suspend fun show(target: Int) {
        wanted = target
        phase = Phase.LOADING
        val data = load(target)
        wanted = null
        stale = false
        page = target
        val saved = QuizField.parse(port.load(key()))
        val old = saved != null && moved(saved, QuizQuestion.of(data))
        adopt(data, saved.takeIf { old })
        if (saved != null && !old) { restore = saved; fields = saved; dirty = true }
    }

    private suspend fun showOverview(next: Notice) {
        val data = port.read("mod_quiz_get_attempt_summary", mapOf("attemptid" to "$attempt") + preflight())
        summary = data.opt("questions").objects().map {
            QuizRow(it.num("slot").toInt(), it.str("questionnumber", "number"), it.num("page").toInt(), EduCourse.plain(it.str("status")),
                it.str("stateclass") in setOf("notyetanswered", "invalidanswer") || it.str("state") in setOf("todo", "invalid"))
        }
        wanted = null
        stale = false
        notice = next
        phase = Phase.OVERVIEW
    }

    private suspend fun save() {
        if (!dirty || phase != Phase.PAGE) return
        if (stale) refresh()
        val sent = fields
        write("mod_quiz_save_attempt", QuizField.params(sent))
        savedAt = port.now()
        notice = Notice.NONE
        if (fields === sent) settled() else schedule()
    }

    /** Bestätigt am Server: Der Entwurf wird nicht mehr gebraucht. */
    private fun settled() { dirty = false; port.keep(key(), null) }

    private fun leave(then: suspend () -> Unit) {
        if (leaving || phase != Phase.PAGE) return
        leaving = true
        run {
            if (phase == Phase.PAGE) {
                if (stale) refresh()
                val result = write("mod_quiz_process_attempt", QuizField.params(fields) + mapOf("finishattempt" to "0", "timeup" to "0"))
                settled()
                val state = result.str("state")
                if (state == "overdue") showOverview(Notice.OVERDUE)
                else if (state.isNotEmpty() && state != "inprogress") close()
                else then()
            }
        }.invokeOnCompletion { leaving = false }
    }

    private suspend fun finish(timeUp: Boolean) {
        val onPage = phase == Phase.PAGE
        if (stale) refresh()
        val end = mapOf("finishattempt" to "1", "timeup" to if (timeUp) "1" else "0")
        val result = try {
            write("mod_quiz_process_attempt", (if (onPage) QuizField.params(fields) else emptyMap()) + end).also { if (onPage) settled() }
        } catch (e: MoodleError) {
            // Anderswo beantwortet und die Zeit ist um: ohne die eigenen Eingaben abgeben, der Stand am Server zählt.
            if (!onPage || e.code != "submissionoutofsequencefriendlymessage") throw e
            dirty = touched
            if (touched) port.keep(key(), QuizField.json(fields).toString())
            write("mod_quiz_process_attempt", end)
        }
        if (result.str("state") == "overdue") showOverview(Notice.OVERDUE) else close()
    }

    /** Abgegeben, egal von wo: Durchsicht zeigen, wenn die Schule sie erlaubt. */
    private suspend fun close() {
        stopTimer()
        lost = lost || dirty
        phase = Phase.CLOSED
        endsAt = 0
        notice = Notice.NONE
        detail = ""
        port.keep("$attempt:clock", null)
        try {
            val data = port.read("mod_quiz_get_attempt_review", mapOf("attemptid" to "$attempt", "page" to "-1"))
            review = QuizReview(EduCourse.plain(data.str("grade")),
                data.opt("additionaldata").objects().map { EduCourse.plain(it.str("title")) to EduCourse.plain(it.str("content")) }.filter { it.second.isNotEmpty() }, QuizQuestion.of(data))
        } catch (cancelled: CancellationException) { throw cancelled }
        catch (e: MoodleError) { detail = EduCourse.plain(e.detail).ifEmpty { "-" } }
        catch (_: SchoolForbidden) { detail = "-" }
        catch (_: Exception) { notice = Notice.OFFLINE }
    }

    companion object {
        const val SAVE_AFTER_MS = 3000L
        const val RETRY_MS = 15_000L

        private suspend fun running(port: QuizPort, quizId: Long): RunningAttempt? =
            port.read("mod_quiz_get_user_attempts", mapOf("quizid" to "$quizId", "status" to "unfinished")).needed("attempts").lastOrNull()
                ?.takeIf { it.num("id") > 0 }?.let { RunningAttempt(it.num("id"), it.str("state"), it.num("currentpage").toInt().coerceAtLeast(0)) }

        suspend fun intro(port: QuizPort, quizId: Long): QuizIntro {
            val id = mapOf("quizid" to "$quizId")
            val access = port.read("mod_quiz_get_quiz_access_information", id)
            val types = port.read("mod_quiz_get_quiz_required_qtypes", id).strings("questiontypes")
            val running = running(port, quizId)
            val finished = port.read("mod_quiz_get_user_attempts", id + ("status" to "finished")).needed("attempts").size
            val rules = access.strings("activerulenames")
            // „Keine weiteren Versuche“ gilt nicht für einen Versuch, der schon läuft.
            val reasons = access.strings("preventaccessreasons") +
                if (running != null) emptyList() else port.read("mod_quiz_get_attempt_access_information", id + ("attemptid" to "0")).strings("preventnewattemptreasons")
            return QuizIntro(EduCourse.quizGate(types, rules, access.optBoolean("canattempt"), reasons), access.strings("accessrules").map(EduCourse::plain),
                reasons.map(EduCourse::plain), "quizaccess_password" in rules, finished + if (running != null) 1 else 0, running)
        }
    }
}
