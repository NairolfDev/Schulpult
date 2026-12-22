package dev.nairolf.schulpult.nativepreview

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import org.json.JSONArray
import org.json.JSONObject

/** Seiten von Eduvidual mit eigener Ansicht. */
internal sealed interface EduView {
    data class Activity(val item: CourseItem, val course: Long) : EduView
    /** [module] ist die Nummer im Kurs, [id] die des Tests. */
    data class Quiz(val id: Long, val module: Long, val course: Long) : EduView
    data class Web(val url: String) : EduView
    data class Courses(val classification: String) : EduView
    data object Upcoming : EduView
    data object Grades : EduView
}

internal fun EduvidualList.label(text: Copy) = when (this) {
    EduvidualList.ASSIGNMENTS -> text("Aufgaben", "Assignments")
    EduvidualList.FORUMS -> text("Foren", "Forums")
    EduvidualList.QUIZZES -> "Tests".let { text(it, "Quizzes") }
    EduvidualList.GRADES -> text("Noten", "Grades")
    EduvidualList.MATERIALS -> text("Unterlagen", "Materials")
    else -> error("Not a course category")
}

private val CourseItem.icon get() = when (opens) {
    Opens.ASSIGN -> Ico.homework
    Opens.FORUM -> Ico.forum
    Opens.QUIZ -> Ico.quiz
    Opens.PAGE, Opens.WIKI, Opens.GLOSSARY, Opens.BOOK -> Ico.edu
    Opens.CHOICE, Opens.FEEDBACK -> Ico.exam
    Opens.FILES -> Ico.file
    Opens.LINK, Opens.WEB -> Ico.openInNew
    Opens.TEXT -> Ico.info
    Opens.LOCKED -> Ico.cancelled
}

/** Ein Kurs: alle Abschnitte mit allen Aktivitäten, darüber die gewohnten Listen. */
@Composable
internal fun CourseScreen(hub: SchoolHub, session: SchoolSession, edu: EduvidualCache.Scope, page: EduvidualPage, text: Copy, refreshKey: Int, onOpen: (EduvidualPage) -> Unit, onBack: () -> Unit) {
    val context = LocalContext.current
    val what = remember(page.id) { EduResource.contents(page.id) }
    val key = edu.key(what.key)
    val contents = rememberLoaded(session.store, edu.scope, key) { EduCourse.sections(JSONArray(it)) }
    var refresh by remember { mutableIntStateOf(0) }
    var message by remember { mutableStateOf("") }
    val firstRefresh = remember { refreshKey }
    BackHandler(onBack = onBack)
    LaunchedEffect(refresh, refreshKey) { session.eduResource(edu, what, force = refresh > 0 || refreshKey != firstRefresh) }

    fun open(item: CourseItem) {
        message = ""
        when (item.opens) {
            Opens.LOCKED, Opens.TEXT -> Unit
            Opens.ASSIGN -> {
                val row = edu.activities(EduvidualList.ASSIGNMENTS, page.id)?.value?.firstOrNull { it.id == item.instance } ?: EduvidualItem(item.instance, item.title, item.html)
                onOpen(EduvidualPage(item.title, item.instance, assignment = row, courseId = page.id))
            }
            Opens.FORUM -> onOpen(EduvidualPage(item.title, item.instance, EduvidualList.DISCUSSIONS, courseId = page.id))
            Opens.QUIZ -> onOpen(EduvidualPage(item.title, item.id, view = EduView.Quiz(item.instance, item.id, page.id)))
            Opens.LINK -> if (!openWeb(context, item.link)) message = text("Der Link konnte nicht geöffnet werden.", "Could not open the link.")
            Opens.WEB -> onOpen(EduvidualPage(item.title, item.id, view = EduView.Web(item.link)))
            else -> onOpen(EduvidualPage(item.title, item.id, view = EduView.Activity(item, page.id)))
        }
    }
    /** Sofort sichtbar; lehnt der Server ab, springt das Häkchen zurück, bei offenem Ausgang entscheidet der Stand am Server. */
    fun tick(item: CourseItem) {
        if ("tick:${item.id}" in hub.sending) return
        message = ""
        fun show(done: Boolean) = session.store.edit(edu.scope, key) { EduCourse.withTick(it, item.id, done) }
        show(!item.done)
        hub.send("tick:${item.id}") {
            try {
                val answer = session.store.request { session.repository.eduPost(EduResource.TICK, mapOf("cmid" to "${item.id}", "completed" to if (item.done) "0" else "1")) }
                check((answer as? JSONObject)?.opt("status") != false)
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: EduWriteUncertain) {
                message = text("Unklar, ob das Häkchen angekommen ist. Der Kurs wird neu geladen.", "Unclear whether the tick arrived. The course is being reloaded.")
                if (session.eduResource(edu, what, afterWrite = true).failure != null) show(item.done)
            } catch (_: Exception) {
                show(item.done)
                message = text("Das Häkchen konnte nicht gesetzt werden.", "Could not change the tick.")
            }
        }
    }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(EduCourse.plain(page.title), standText(contents.at, text)) {
            IconButton(onBack) { Icon(Ico.back, text("Zurück", "Back"), tint = sp.onHeader) }
            IconButton({ refresh++ }) { Icon(Ico.refresh, text("Aktualisieren", "Refresh"), tint = sp.onHeader) }
        }
        LazyColumn(Modifier.weight(1f).fillMaxWidth(), contentPadding = sp.page(top = 12.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item {
                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(EduvidualList.ASSIGNMENTS to Ico.homework, EduvidualList.QUIZZES to Ico.quiz, EduvidualList.FORUMS to Ico.forum, EduvidualList.GRADES to Ico.grades, EduvidualList.MATERIALS to Ico.file).forEach { (list, icon) ->
                        SoftButton(list.label(text), { onOpen(EduvidualPage(list.label(text), page.id, list)) }, icon = icon)
                    }
                }
            }
            if (message.isNotEmpty()) item { Banner(message, error = true) }
            contents.hint(text)?.let { item { Text(it, Modifier.padding(vertical = 8.dp), color = sp.text2) } }
            if (contents.entry.failure == LoadFailure.NETWORK && contents.value != null) item { Banner(text("Aktualisierung fehlgeschlagen.", "Refresh failed."), error = true) }
            val sections = contents.value.takeUnless { contents.forbidden }
            if (sections != null && sections.all { it.items.isEmpty() && it.html.isBlank() && it.hint.isEmpty() }) item { EmptyStateCard(Ico.edu, text("Dieser Kurs hat keine sichtbaren Inhalte", "This course has no visible content")) }
            sections?.forEachIndexed { index, section ->
                if (section.items.isEmpty() && section.html.isBlank() && section.hint.isEmpty()) return@forEachIndexed
                item("section:$index") {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        SectionLabel(section.title.ifBlank { text("Abschnitt ${index + 1}", "Section ${index + 1}") })
                        if (section.hint.isNotEmpty()) Text(locked(section.hint, text), Modifier.padding(horizontal = 4.dp), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                        HtmlText(section.html, Modifier.padding(horizontal = 4.dp), color = sp.text2)
                    }
                }
                items(section.items, key = { "$index:${it.id}" }) { item ->
                    if (item.opens == Opens.TEXT) TextItem(item, text) { onOpen(EduvidualPage(section.title, item.id, view = EduView.Activity(item, page.id))) }
                    else ActivityRow(item, text, "tick:${item.id}" !in hub.sending && session.eduAllows(edu, EduResource.TICK), { tick(item) }) { open(item) }
                }
            }
        }
    }
}

private fun locked(hint: String, text: Copy) = if (hint == "-" || hint.isEmpty()) text("Für dich gesperrt.", "Locked for you.") else hint

@Composable
private fun ActivityRow(item: CourseItem, text: Copy, canTick: Boolean, onTick: () -> Unit, onOpen: () -> Unit) {
    val isLocked = item.opens == Opens.LOCKED
    SpCard(Modifier.fillMaxWidth(), onClick = onOpen.takeUnless { isLocked }) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            IconBadge(item.icon, if (isLocked) sp.text2 else sp.accent, 40.dp)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(item.title.ifBlank { text("Ohne Titel", "Untitled") }, style = MaterialTheme.typography.titleMedium, color = if (isLocked) sp.text2 else sp.text1)
                if (isLocked || item.hint.isNotEmpty()) Text(locked(item.hint, text), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                if (item.opens == Opens.WEB) Text(text("Öffnet als Seite von Eduvidual", "Opens as an Eduvidual page"), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                if (!isLocked) HtmlText(item.html, style = MaterialTheme.typography.bodySmall, color = sp.text2)
            }
            when (item.tick) {
                Tick.MANUAL -> CheckRing(item.done, onTick, Modifier.semantics { contentDescription = text("Erledigt: ${item.title}", "Done: ${item.title}") }, enabled = canTick)
                Tick.AUTO -> if (item.done) Icon(Ico.checkCircle, text("Erledigt", "Done"), tint = sp.success) else Unit
                Tick.NONE -> Unit
            }
        }
    }
}

/** Textfeld im Kurs. Mit Bildern lässt es sich als ganze Seite öffnen. */
@Composable
private fun TextItem(item: CourseItem, text: Copy, onOpen: () -> Unit) {
    val pictures = remember(item) { SafePage.imageSources(item.html).isNotEmpty() }
    Column(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 4.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        if (item.html.isBlank()) Text(item.title, color = sp.text1) else HtmlText(item.html)
        if (pictures) SoftButton(text("Mit Bildern ansehen", "View with images"), onOpen)
    }
}
