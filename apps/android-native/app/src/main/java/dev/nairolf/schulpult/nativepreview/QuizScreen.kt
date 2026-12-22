package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay

/** Ohne eine dieser Funktionen geht ein Test nur im Browser. */
private val quizFunctions = listOf("get_quiz_access_information", "get_quiz_required_qtypes", "get_user_attempts", "get_attempt_access_information", "start_attempt", "get_attempt_data", "save_attempt", "process_attempt", "get_attempt_summary").map { "mod_quiz_$it" }

/** Startseite eines Tests; der laufende Versuch hängt an [SchoolHub] und übersteht Drehen und Seitenwechsel. */
@Composable
internal fun QuizScreen(hub: SchoolHub, session: SchoolSession, edu: EduvidualCache.Scope, view: EduView.Quiz, title: String, text: Copy, onAttempts: () -> Unit, onBack: () -> Unit) {
    val run = hub.quiz
    if (run != null && run.quizId == view.id && !(run.attempt == 0L && run.notice != QuizRun.Notice.NONE)) {
        QuizRunScreen(hub, session, run, text, onBack)
        return
    }
    var refresh by remember { mutableIntStateOf(0) }
    val saved = rememberEdu(session, edu, EduResource.quizzes(view.course), refresh) { json -> EduCourse.quizzes(json).firstOrNull { it.id == view.id } ?: throw EduvidualUnavailable() }
    val quiz = saved.value ?: EduCourse.Quiz(view.id, view.module, title, "", 0, 0, false)
    val link = EduvidualActivities.quizUrl(view.module).orEmpty()
    val context = LocalContext.current
    val inApp = remember(edu, saved.entry) { quizFunctions.all { session.eduAllows(edu, it) } }
    var intro by remember { mutableStateOf<QuizIntro?>(null) }
    var problem by remember { mutableStateOf("") }
    var asking by remember { mutableStateOf(false) }
    // Nach einem gescheiterten Start ist offen, ob ein Versuch läuft: Regeln und Versuche neu lesen.
    val failed = run?.takeIf { it.quizId == view.id }?.notice
    LaunchedEffect(refresh, inApp, failed) {
        if (!inApp) return@LaunchedEffect
        intro = null; problem = ""
        try { intro = session.store.request { QuizRun.intro(hub.quizPort(session, edu), view.id) } }
        catch (cancelled: CancellationException) { throw cancelled }
        catch (_: SchoolForbidden) { problem = text("Dieser Test ist in der App nicht freigegeben. Im Browser kannst du ihn öffnen.", "This quiz is not enabled in the app. You can open it in the browser.") }
        catch (_: Exception) { problem = text("Für den Start braucht es eine Verbindung zu Eduvidual.", "Starting requires a connection to Eduvidual.") }
    }
    EduFrame(quiz.title, standText(saved.at, text), text, link, onBack, { refresh++ }) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = sp.page(top = 12.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item { HtmlText(quiz.intro) }
            if (failed != null && failed != QuizRun.Notice.NONE) item { Banner(run.detail.ifEmpty { noticeText(failed, text) }, error = true) }
            val now = intro
            item {
                SpCard(Modifier.fillMaxWidth()) {
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        quizFacts(quiz, now, text).forEach { Text(it, color = sp.text1) }
                        now?.rules?.forEach { Text(it, style = MaterialTheme.typography.bodySmall, color = sp.text2) }
                        now?.reasons?.forEach { Text(it, color = sp.cancelled) }
                    }
                }
            }
            if (problem.isNotEmpty()) item { Banner(problem) }
            item {
                when {
                    !inApp || now?.gate == EduCourse.Gate.BROWSER -> Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Banner(text("Dieser Test enthält Fragen oder Regeln, die nur im Browser gehen.", "This quiz has questions or rules that only work in the browser."))
                        PrimaryButton(text("Test im Browser öffnen", "Open quiz in browser"), { openWeb(context, link) }, icon = Ico.openInNew)
                    }
                    now?.gate == EduCourse.Gate.BLOCKED -> Text(text("Der Test kann gerade nicht begonnen werden.", "The quiz cannot be started right now."), color = sp.text2)
                    else -> PrimaryButton(if (now?.running != null) text("Versuch fortsetzen", "Continue attempt") else text("Test starten", "Start quiz"), { asking = true }, enabled = now != null)
                }
            }
            item { SoftButton(text("Frühere Versuche", "Previous attempts"), onAttempts) }
        }
    }
    val ready = intro
    if (asking && ready != null) StartDialog(quiz, ready, text, { asking = false }) { password -> asking = false; hub.startQuiz(session, edu, quiz, ready, password) }
}

private fun quizFacts(quiz: EduCourse.Quiz, intro: QuizIntro?, text: Copy): List<String> = listOfNotNull(
    if (quiz.minutes > 0) text("Zeitlimit: ${quiz.minutes} Minuten", "Time limit: ${quiz.minutes} minutes") else text("Kein Zeitlimit", "No time limit"),
    (if (quiz.attempts > 0) "${quiz.attempts}" else text("unbegrenzt", "unlimited")).let { allowed -> if (intro != null) text("Versuche: ${intro.used} verbraucht, $allowed erlaubt", "Attempts: ${intro.used} used, $allowed allowed") else text("Erlaubte Versuche: $allowed", "Allowed attempts: $allowed") },
    if (quiz.sequential) text("Die Fragen kommen der Reihe nach, zurück geht es nicht.", "Questions come in order; you cannot go back.") else null,
)

@Composable
private fun StartDialog(quiz: EduCourse.Quiz, intro: QuizIntro, text: Copy, onDismiss: () -> Unit, onStart: (String) -> Unit) {
    // Nur im Speicher: Das Passwort wird nie abgelegt, auch nicht beim Drehen.
    var password by remember { mutableStateOf("") }
    val resume = intro.running != null
    SpDialog(onDismiss, { Text(if (resume) text("„${quiz.title}“ fortsetzen?", "Continue “${quiz.title}”?") else text("„${quiz.title}“ starten?", "Start “${quiz.title}”?")) }, {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            quizFacts(quiz, intro, text).forEach { Text(it) }
            if (!resume) Text(text("Ein begonnener Versuch zählt.", "A started attempt counts."))
            if (quiz.minutes > 0) Text(text("Nach Ablauf der Zeit wird automatisch abgegeben.", "When time runs out, the quiz is handed in automatically."), fontWeight = FontWeight.SemiBold)
            if (intro.password) SpField(password, { password = it }, text("Passwort des Tests", "Quiz password"), secret = true)
        }
    }, { TextButton({ onStart(password) }, enabled = !intro.password || password.isNotEmpty()) { Text(if (resume) text("Fortsetzen", "Continue") else text("Starten", "Start"), color = if (!intro.password || password.isNotEmpty()) sp.accent else sp.text2, fontWeight = FontWeight.SemiBold) } },
        { TextButton(onDismiss) { Text(text("Abbrechen", "Cancel"), color = sp.text2) } })
}

private fun noticeText(notice: QuizRun.Notice, text: Copy) = when (notice) {
    QuizRun.Notice.NONE -> ""
    QuizRun.Notice.OFFLINE -> text("Keine Verbindung. Deine Antworten sind am Gerät gespeichert und werden gesendet, sobald Eduvidual wieder erreichbar ist.", "No connection. Your answers are saved on this device and will be sent once Eduvidual is reachable again.")
    QuizRun.Notice.UNCERTAIN -> text("Unklar, ob es angekommen ist. Der Stand am Server wird geprüft, gesendet wird nichts doppelt.", "Unclear whether it arrived. The server is being checked; nothing is sent twice.")
    QuizRun.Notice.NOT_SENT -> text("Die Abgabe ist nicht angekommen. Du kannst jetzt noch einmal abgeben.", "The hand-in did not arrive. You can hand in again now.")
    QuizRun.Notice.CHANGED -> text("Der Test wurde inzwischen an anderer Stelle bearbeitet. Du siehst den Stand vom Server.", "The quiz was edited elsewhere in the meantime. You are seeing the state on the server.")
    QuizRun.Notice.OVERDUE -> text("Die Zeit ist abgelaufen. Gib den Test jetzt ab, ändern lässt sich nichts mehr.", "Time is up. Hand in the quiz now; nothing can be changed any more.")
    QuizRun.Notice.AUTH -> text("Eduvidual hat die Anmeldung abgelehnt. Deine Antworten sind am Gerät gespeichert. Melde dich neu an.", "Eduvidual rejected the sign-in. Your answers are saved on this device. Sign in again.")
    QuizRun.Notice.REFUSED -> text("Eduvidual hat das nicht angenommen.", "Eduvidual did not accept this.")
}

@Composable
private fun QuizRunScreen(hub: SchoolHub, session: SchoolSession, run: QuizRun, text: Copy, onBack: () -> Unit) {
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(run, lifecycle) {
        var first = true
        val observer = LifecycleEventObserver { _, event ->
            // Zurück aus dem Hintergrund oder aus dem Browser: zuerst der Server. Beim Öffnen der Seite ist er gerade erst gelesen.
            if (event == Lifecycle.Event.ON_PAUSE) first = false
            if (event == Lifecycle.Event.ON_RESUME && !first) run.resume()
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    val left by produceState(run.left(), run, run.phase) { while (true) { value = run.left(); delay(500) } }
    var confirm by remember { mutableStateOf(false) }
    val link = if (run.attempt > 0) "${EduFiles.HOST}/mod/quiz/attempt.php?attempt=${run.attempt}" else ""
    val status = when {
        run.phase == QuizRun.Phase.CLOSED -> text("Abgegeben", "Handed in")
        else -> listOfNotNull(left?.let { ms -> text("Noch ", "Time left ") + (ms / 1000).let { "%d:%02d".format(it / 60, it % 60) } },
            if (run.dirty) text("noch nicht gesendet", "not sent yet") else if (run.savedAt > 0) text("gespeichert", "saved") else null).joinToString(" · ").ifEmpty { null }
    }
    EduFrame(run.title, status, text, link, onBack, null) {
        val pad = Modifier.padding(sp.page(top = 8.dp, bottom = 0.dp))
        if (run.notice != QuizRun.Notice.NONE) Banner(listOf(noticeText(run.notice, text), run.detail.takeIf { it != "-" }.orEmpty()).filter(String::isNotEmpty).joinToString(" "), error = run.notice != QuizRun.Notice.CHANGED, modifier = pad) {
            if (run.notice != QuizRun.Notice.CHANGED) TextButton({ run.resume() }, enabled = !run.busy) { Text(text("Prüfen", "Check"), color = sp.accent) }
        }
        if (run.mine != null) FlowRow(pad, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            SoftButton(text("Meine Eingaben einsetzen", "Use my answers"), run::useMine)
            SoftButton(text("Stand vom Server behalten", "Keep server state"), run::dropMine)
        }
        when (run.phase) {
            QuizRun.Phase.LOADING -> Text(if (run.notice == QuizRun.Notice.NONE) text("Frage wird geladen …", "Loading question …") else "", Modifier.padding(sp.page(top = 16.dp)), color = sp.text2)
            QuizRun.Phase.PAGE -> {
                QuizPage(hub, session, run, text, Modifier.weight(1f).fillMaxWidth())
                Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (!run.sequential) SoftButton(text("Zurück", "Back"), { run.go(run.page - 1) }, enabled = run.page > 0 && !run.busy)
                    if (run.nextPage >= 0) PrimaryButton(text("Weiter", "Next"), { run.go(run.nextPage) }, Modifier.weight(1f), enabled = !run.busy && !run.expired)
                    if (run.nextPage < 0) PrimaryButton(text("Zur Übersicht", "To overview"), { run.overview() }, Modifier.weight(1f), enabled = !run.busy && !run.expired)
                    else if (!run.sequential) SoftButton(text("Übersicht", "Overview"), { run.overview() }, enabled = !run.busy && !run.expired)
                }
            }
            QuizRun.Phase.OVERVIEW -> LazyColumn(Modifier.fillMaxSize(), contentPadding = sp.page(top = 12.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                val open = run.summary.filter { it.open }
                item { Text(if (open.isEmpty()) text("Alle Fragen sind beantwortet.", "All questions are answered.") else text("Noch offen: ", "Still open: ") + open.joinToString(", ") { it.number }, fontWeight = FontWeight.SemiBold, color = if (open.isEmpty()) sp.text1 else sp.cancelled) }
                items(run.summary, key = { it.slot }) { row ->
                    SpCard(Modifier.fillMaxWidth(), onClick = if (run.sequential || run.notice == QuizRun.Notice.OVERDUE || run.busy) null else ({ run.back(row.page) })) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(text("Frage ", "Question ") + row.number, Modifier.weight(1f), color = sp.text1)
                            StatusPill(row.status.ifEmpty { if (row.open) text("Offen", "Open") else text("Gespeichert", "Saved") }, if (row.open) sp.cancelled else sp.success)
                        }
                    }
                }
                item { PrimaryButton(if (run.busy) text("Bitte warten …", "Please wait …") else text("Test abgeben", "Hand in quiz"), { confirm = true }, enabled = !run.busy && run.notice != QuizRun.Notice.UNCERTAIN) }
            }
            QuizRun.Phase.CLOSED -> QuizReviewView(hub, session, run, text, Modifier.weight(1f)) { hub.leaveQuiz(); onBack() }
        }
    }
    if (confirm) run.summary.count { it.open }.let { open ->
        SendDialog(text, text("„${run.title}“ abgeben?", "Hand in “${run.title}”?"),
            (if (open > 0) text("$open Fragen sind noch offen. ", "$open questions are still open. ") else "") + text("Danach lässt sich nichts mehr ändern.", "Nothing can be changed afterwards."),
            text("Abgeben", "Hand in"), { confirm = false }) { confirm = false; run.submit() }
    }
}

/** Die Seite wird erst mit ihren Bildern aufgebaut: Ein späterer Neuaufbau nähme dem Eingabefeld den Fokus. */
@Composable
private fun QuizPage(hub: SchoolHub, session: SchoolSession, run: QuizRun, text: Copy, modifier: Modifier) {
    val context = LocalContext.current
    val css = pageCss()
    val html by produceState<String?>(null, run, run.version, css, text) {
        value = null
        val questions = run.questions
        val images = if (questions.any { "<img" in it.html }) hub.images(session, questions.joinToString("") { it.html }) else emptyMap()
        val script = context.assets.open("form.js").use { it.readBytes().toString(Charsets.UTF_8) }
        value = SafePage.quiz(questions, images, script, EduvidualSso.passport(), css, if (text.english) "en" else "de", run.shown())
    }
    val page = html
    if (page == null) Text(text("Frage wird geladen …", "Loading question …"), modifier.padding(sp.page(top = 16.dp)), color = sp.text2)
    else key(page) {
        SafeWebView(page, modifier) { kind, json -> QuizField.parse(json)?.let { if (kind == "ready") run.ready(it) else run.input(it) } }
    }
}

@Composable
private fun QuizReviewView(hub: SchoolHub, session: SchoolSession, run: QuizRun, text: Copy, modifier: Modifier, onDone: () -> Unit) {
    val review = run.review
    Column(modifier.fillMaxWidth()) {
        Column(Modifier.padding(sp.page(top = 12.dp, bottom = 8.dp)), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(text("Der Test ist abgegeben.", "The quiz is handed in."), style = MaterialTheme.typography.titleMedium, color = sp.text1)
            if (run.lost) Banner(text("Der Test war schon zu, bevor deine letzten Eingaben ankamen. Sie liegen noch am Gerät, zählen aber nicht.", "The quiz was closed before your last answers arrived. They are still on this device but do not count."), error = true)
            if (review?.grade?.isNotEmpty() == true) Text(text("Bewertung: ", "Grade: ") + review.grade, fontWeight = FontWeight.SemiBold, color = sp.accent)
            review?.info?.forEach { (name, value) -> Text("$name: $value", style = MaterialTheme.typography.bodySmall, color = sp.text2) }
            if (review == null && run.detail.isNotEmpty()) Text(run.detail.takeIf { it != "-" } ?: text("Die Schule zeigt hier keine Durchsicht.", "The school does not show a review here."), color = sp.text2)
            SoftButton(text("Fertig", "Done"), onDone)
        }
        if (review != null) HtmlPage(hub, session, remember(review) { review.questions.joinToString("<hr>") { it.html } }, text, Modifier.weight(1f).fillMaxWidth())
    }
}
