package dev.nairolf.schulpult.nativepreview

import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.yield
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

/** Kleiner Moodle-Nachbau: zwei Seiten mit je einer Frage, Zählung wie `sequencecheck`. */
private class FakeQuiz : QuizPort {
    var time = 1_000_000L
    var ahead = 0L
    var offline = false
    /** Der nächste Schreibaufruf kommt an, aber die Antwort geht verloren. */
    var loseAnswer = false
    var state = ""
    var endtime = 0L
    val answers = arrayOf("", "")
    val sequence = longArrayOf(1, 1)
    var review = true
    val calls = mutableListOf<Pair<String, Map<String, String>>>()
    val store = HashMap<String, String>()
    private val timers = mutableListOf<Pair<Long, () -> Unit>>()
    private var writing = 0
    var mostWrites = 0

    fun writes() = calls.map { it.first.removePrefix("mod_quiz_") }.filter { Regex("start|save|process").containsMatchIn(it) }
    fun finishes() = calls.map { it.second }.filter { it["finishattempt"] == "1" }
    override fun now() = time + ahead
    override fun load(key: String) = store[key]
    override fun keep(key: String, value: String?) { if (value == null) store.remove(key) else store[key] = value }
    override fun later(ms: Long, run: () -> Unit): () -> Unit { val timer = time + ms to run; timers += timer; return { timers -= timer } }
    fun pass(ms: Long) { time += ms; val due = timers.filter { it.first <= time }; timers -= due.toSet(); due.forEach { it.second() } }

    private fun question(page: Int) = JSONObject().put("slot", page + 1).put("type", "essay").put("page", page).put("html", "<div>${answers[page]}</div>").put("sequencecheck", sequence[page])
        .put("number", "${page + 1}").put("state", if (answers[page].isEmpty()) "todo" else "complete").put("status", if (answers[page].isEmpty()) "Offen" else "Gespeichert")
    override suspend fun read(function: String, params: Map<String, String>): JSONObject {
        yield()
        if (offline) throw java.io.IOException()
        calls += function to params
        return handle(function, params)
    }
    override suspend fun write(function: String, params: Map<String, String>): JSONObject {
        mostWrites = maxOf(mostWrites, ++writing)
        try {
            yield()
            if (offline) throw EduWriteUncertain()
            calls += function to params
            return handle(function, params).also { if (loseAnswer) { loseAnswer = false; throw EduWriteUncertain() } }
        } finally { writing-- }
    }
    private fun take(params: Map<String, String>, count: Boolean) {
        val fields = (0 until 20).mapNotNull { i -> params["data[$i][name]"]?.let { it to params.getValue("data[$i][value]") } }
        // Wie Moodle: Ein Zwischenspeichern mit alter Zählung wird ohne Fehler übergangen.
        if (!count && fields.any { (name, value) -> (0..1).any { name == "q9:${it + 1}_:sequencecheck" && value.toLong() != sequence[it] } }) return
        for (page in 0..1) for ((name, value) in fields) {
            if (name == "q9:${page + 1}_:sequencecheck" && count && value.toLong() != sequence[page]) throw MoodleError("submissionoutofsequencefriendlymessage", "")
            if (name == "q9:${page + 1}_answer" && value != answers[page]) { answers[page] = value; if (count) sequence[page]++ }
        }
    }
    private fun handle(function: String, p: Map<String, String>): JSONObject {
        fun open() { if (state != "inprogress") throw MoodleError("attemptalreadyclosed", "Bereits abgegeben") }
        fun attempt() = JSONObject().put("id", 77).put("state", state).put("currentpage", 0).put("timestart", time / 1000)
        return when (function) {
            "mod_quiz_get_quiz_access_information" -> JSONObject("""{"canattempt":true,"accessrules":["Zeit: 10 min"],"activerulenames":["quizaccess_password"],"preventaccessreasons":[]}""")
            "mod_quiz_get_quiz_required_qtypes" -> JSONObject("""{"questiontypes":["essay"]}""")
            "mod_quiz_get_user_attempts" -> JSONObject().put("attempts", if (p["status"] == "unfinished" && state in listOf("inprogress", "overdue")) JSONArray().put(attempt()) else JSONArray())
            "mod_quiz_get_attempt_access_information" -> JSONObject().put("isfinished", state == "finished").put("endtime", endtime).put("preventnewattemptreasons", JSONArray(if (p["attemptid"] == "0" && state == "finished") listOf("Keine Versuche") else emptyList<String>()))
            "mod_quiz_start_attempt" -> { state = "inprogress"; JSONObject().put("attempt", attempt()) }
            "mod_quiz_get_attempt_data" -> { open(); val page = p.getValue("page").toInt(); JSONObject().put("nextpage", if (page == 0) 1 else -1).put("questions", JSONArray().put(question(page))) }
            "mod_quiz_save_attempt" -> { open(); take(p, false); JSONObject("""{"status":true}""") }
            "mod_quiz_process_attempt" -> { open(); take(p, true); if (p["finishattempt"] == "1") state = "finished"; JSONObject().put("state", state) }
            "mod_quiz_get_attempt_summary" -> JSONObject().put("questions", JSONArray().put(question(0)).put(question(1)))
            "mod_quiz_get_attempt_review" -> { if (!review) throw MoodleError("noreview", "Erst nach Schluss sichtbar"); JSONObject().put("grade", "8").put("questions", JSONArray().put(question(0))) }
            else -> throw EduvidualUnavailable()
        }
    }
}

class QuizRunTest {
    private val fake = FakeQuiz()
    private fun typed(run: QuizRun, page: Int, value: String) = listOf(QuizField("q9:${page + 1}_:sequencecheck", "${run.questions[0].sequence}"), QuizField("q9:${page + 1}_answer", value))
    private fun QuizField.isAnswer() = name.endsWith("_answer")

    private fun quiz(test: suspend (CoroutineScope) -> Unit) = runBlocking {
        val scope = CoroutineScope(coroutineContext + SupervisorJob(coroutineContext[Job]))
        try { test(scope) } finally { scope.cancel() }
    }
    private suspend fun settle() = repeat(80) { yield() }
    private suspend fun begin(scope: CoroutineScope, password: String = ""): QuizRun {
        val run = QuizRun(fake, scope, 30, "Test", false, password)
        run.start(QuizRun.intro(fake, 30).running); settle()
        run.ready(typed(run, 0, fake.answers[0]))
        return run
    }

    @Test fun introKnowsGatePasswordAndRunningAttempt() = quiz {
        val intro = QuizRun.intro(fake, 30)
        assertEquals(EduCourse.Gate.APP, intro.gate); assertTrue(intro.password); assertNull(intro.running)
        fake.state = "inprogress"; assertEquals(77L, QuizRun.intro(fake, 30).running?.id)
        fake.state = "finished"; assertEquals(EduCourse.Gate.BLOCKED to listOf("Keine Versuche"), QuizRun.intro(fake, 30).let { it.gate to it.reasons })
    }

    @Test fun savedOnceThreeSecondsAfterTheLastInputAndTheDraftIsKeptUntilThen() = quiz { scope ->
        val run = begin(scope, "geheim")
        run.input(typed(run, 0, "A")); run.input(typed(run, 0, "Ab"))
        assertTrue(fake.store.toString().contains("Ab"))
        fake.pass(2900); settle(); assertEquals(listOf("start_attempt"), fake.writes())
        fake.pass(200); settle(); assertEquals(listOf("start_attempt", "save_attempt"), fake.writes())
        assertEquals("Ab", fake.answers[0]); assertFalse(fake.store.toString().contains("Ab") || fake.store.toString().contains("geheim"))
        assertEquals("geheim", fake.calls.last().second["preflightdata[0][value]"])
    }

    // ---- Review Focus 1: Netzverlust
    @Test fun offlineKeepsAnswersSaysSoAndSavesOnceAfterAskingTheServer() = quiz { scope ->
        val run = begin(scope)
        fake.offline = true
        run.input(typed(run, 0, "Mein Text")); fake.pass(3000); settle()
        assertEquals(QuizRun.Notice.OFFLINE to QuizRun.Phase.PAGE, run.notice to run.phase)
        assertTrue(fake.store.toString().contains("Mein Text"))
        val seen = fake.calls.size
        run.go(1); settle(); assertEquals(0, run.page)
        fake.offline = false
        run.resume(); settle()
        assertEquals(QuizRun.Notice.NONE, run.notice); assertEquals("Mein Text", fake.answers[0])
        val after = fake.calls.drop(seen).map { it.first }
        assertTrue(after.indexOf("mod_quiz_get_attempt_data") < after.indexOf("mod_quiz_save_attempt")); assertEquals(1, after.count { it == "mod_quiz_save_attempt" })
    }

    @Test fun retriesByItselfEveryFifteenSeconds() = quiz { scope ->
        val run = begin(scope)
        fake.offline = true
        run.input(typed(run, 0, "x")); fake.pass(3000); settle()
        fake.offline = false
        fake.time += 5000; run.tick(); settle(); assertEquals("", fake.answers[0])
        fake.time += 11_000; run.tick(); settle(); assertEquals("x", fake.answers[0])
    }

    @Test fun restartContinuesTheAttemptWithTheUnsentText() = quiz { scope ->
        val run = begin(scope)
        fake.offline = true
        run.input(typed(run, 0, "Unterwegs")); fake.pass(3000); settle()
        fake.offline = false
        val again = QuizRun(fake, scope, 30, "Test", false, "")
        again.start(QuizRun.intro(fake, 30).running); settle()
        assertEquals("Unterwegs", again.restore?.first { it.isAnswer() }?.value)
        again.ready(typed(again, 0, "Unterwegs")); fake.pass(3000); settle()
        assertEquals("Unterwegs", fake.answers[0]); assertEquals(1, fake.writes().count { it == "start_attempt" })
    }

    @Test fun lostStartAnswerNeverStartsTwice() = quiz { scope ->
        fake.loseAnswer = true
        assertEquals(77L, begin(scope).attempt); assertEquals(listOf("start_attempt"), fake.writes())
    }

    @Test fun lostPageAnswerIsNoConflictWithOneself() = quiz { scope ->
        val run = begin(scope)
        run.input(typed(run, 0, "eins")); fake.loseAnswer = true
        run.go(1); settle(); assertEquals(QuizRun.Notice.OFFLINE, run.notice)
        run.resume(); settle(); assertEquals(QuizRun.Notice.CHANGED, run.notice)
        run.ready(typed(run, 0, "eins"))
        assertEquals(QuizRun.Notice.NONE, run.notice); assertNull(run.mine)
        run.go(1); settle(); assertEquals(1, run.page)
    }

    @Test fun oneConfirmedSubmitAndNeverTwoWritesAtOnce() = quiz { scope ->
        val run = begin(scope)
        run.input(typed(run, 0, "eins")); fake.pass(3000); run.go(1); run.go(1); settle()
        assertEquals(1, run.page); assertEquals(1, fake.writes().count { it == "process_attempt" })
        run.ready(typed(run, 1, "")); run.overview(); settle()
        assertEquals(listOf(false, true), run.summary.map { it.open })
        run.submit(); run.submit(); settle()
        assertEquals(QuizRun.Phase.CLOSED, run.phase); assertEquals("8", run.review?.grade)
        assertEquals(1, fake.finishes().size); assertEquals(1, fake.mostWrites)
    }

    @Test fun lostSubmitAnswerIsNeverSentAgain() = quiz { scope ->
        val run = begin(scope)
        run.overview(); settle(); fake.loseAnswer = true
        run.submit(); settle(); assertEquals(QuizRun.Notice.UNCERTAIN, run.notice)
        run.resume(); settle(); assertEquals(QuizRun.Phase.CLOSED, run.phase); assertEquals(1, fake.finishes().size)
    }

    @Test fun submitThatNeverArrivedWaitsForTheNextTap() = quiz { scope ->
        val run = begin(scope)
        run.overview(); settle(); fake.offline = true; run.submit(); settle()
        fake.offline = false; run.resume(); settle()
        assertEquals(QuizRun.Phase.OVERVIEW to QuizRun.Notice.NOT_SENT, run.phase to run.notice); assertEquals("inprogress", fake.state)
    }

    // ---- Review Focus 2: Zeitlimit
    @Test fun timeEndsInTheForeground() = quiz { scope ->
        fake.endtime = fake.time / 1000 + 60
        val run = begin(scope); assertEquals(60_000L, run.left())
        run.input(typed(run, 0, "fast fertig")); fake.time += 60_000; run.tick(); run.tick(); settle()
        assertEquals(listOf("1"), fake.finishes().map { it["timeup"] }); assertEquals("fast fertig", fake.answers[0]); assertEquals(QuizRun.Phase.CLOSED, run.phase)
    }

    @Test fun afterSleepTheServerDecides() = quiz { scope ->
        fake.endtime = fake.time / 1000 + 60
        val run = begin(scope)
        fake.endtime += 600; fake.time += 120_000; run.resume(); settle()
        assertEquals(QuizRun.Phase.PAGE to 540_000L, run.phase to run.left())
        fake.state = "finished"; fake.time += 600_000; run.resume(); settle()
        assertEquals(QuizRun.Phase.CLOSED, run.phase); assertTrue(fake.finishes().isEmpty())
    }

    @Test fun offlineAtTheEndAsksTheServerFirst() = quiz { scope ->
        fake.endtime = fake.time / 1000 + 60
        val run = begin(scope); run.input(typed(run, 0, "bleibt"))
        fake.time += 61_000; fake.offline = true; run.tick(); settle()
        assertTrue(run.expired); assertEquals(QuizRun.Notice.OFFLINE, run.notice); assertTrue(fake.store.toString().contains("bleibt"))
        fake.offline = false; val seen = fake.calls.size; run.resume(); settle()
        assertEquals("mod_quiz_get_attempt_access_information", fake.calls[seen].first); assertEquals(QuizRun.Phase.CLOSED, run.phase)
    }

    /** Anderswo beantwortet und dann lief die Zeit ab: Moodle lehnt die alte Zählung ab, abgegeben wird trotzdem. */
    @Test fun timeEndsAfterTheBrowserAnswered() = quiz { scope ->
        fake.endtime = fake.time / 1000 + 60
        val run = begin(scope); run.input(typed(run, 0, "hier getippt"))
        fake.answers[0] = "aus dem Browser"; fake.sequence[0]++
        fake.time += 60_000; run.tick(); settle()
        assertEquals(QuizRun.Phase.CLOSED to "finished", run.phase to fake.state); assertEquals("aus dem Browser", fake.answers[0])
        assertTrue(run.lost); assertTrue(fake.store.toString().contains("hier getippt"))
    }

    @Test fun theClockOfTheServerCounts() = quiz { scope ->
        fake.ahead = 300_000; fake.endtime = fake.time / 1000 + 60
        assertEquals(60_000L, begin(scope).left())
    }

    // ---- Review Focus 3: gleichzeitig im Browser
    @Test fun continuedInTheBrowserNothingIsOverwritten() = quiz { scope ->
        val run = begin(scope)
        fake.answers[0] = "aus dem Browser"; fake.sequence[0]++
        run.input(typed(run, 0, "hier getippt")); run.go(1); settle()
        assertEquals(0 to QuizRun.Notice.CHANGED, run.page to run.notice); assertEquals("aus dem Browser", fake.answers[0])
        assertTrue(run.questions[0].html.contains("aus dem Browser"))
        run.ready(typed(run, 0, "aus dem Browser"))
        run.useMine(); assertEquals("hier getippt", run.restore?.first { it.isAnswer() }?.value)
        run.ready(typed(run, 0, "hier getippt")); run.go(1); settle()
        assertEquals(1, run.page); assertEquals("hier getippt", fake.answers[0])
    }

    @Test fun answersThatOnlySeemedSavedAreStillOffered() = quiz { scope ->
        val run = begin(scope)
        fake.answers[0] = "aus dem Browser"; fake.sequence[0]++
        run.input(typed(run, 0, "hier getippt")); fake.pass(3000); settle()
        assertEquals("aus dem Browser", fake.answers[0]); assertFalse(run.dirty)
        run.go(1); settle()
        assertEquals(0 to QuizRun.Notice.CHANGED, run.page to run.notice)
        assertEquals("hier getippt", run.mine?.first { it.isAnswer() }?.value)
        assertTrue(fake.store.values.any { "hier getippt" in it })
        run.dropMine(); assertFalse(fake.store.values.any { "hier getippt" in it })
    }

    @Test fun reloadedPageWithoutOwnAnswersStillSaysWhy() = quiz { scope ->
        val run = begin(scope)
        run.ready(typed(run, 0, "")); fake.answers[0] = "aus dem Browser"; fake.sequence[0]++
        run.go(1); settle()
        assertEquals(0 to QuizRun.Notice.CHANGED, run.page to run.notice); assertNull(run.mine)
        run.ready(typed(run, 0, "aus dem Browser")); run.go(1); settle(); assertEquals(1, run.page)
    }

    @Test fun alreadySubmittedElsewhere() = quiz { scope ->
        val run = begin(scope)
        fake.state = "finished"; fake.review = false
        run.input(typed(run, 0, "zu spät")); fake.pass(3000); settle()
        assertEquals(QuizRun.Phase.CLOSED, run.phase); assertNull(run.review); assertEquals("Erst nach Schluss sichtbar", run.detail)
        assertTrue(run.lost); assertTrue(fake.store.toString().contains("zu spät"))
    }
}
