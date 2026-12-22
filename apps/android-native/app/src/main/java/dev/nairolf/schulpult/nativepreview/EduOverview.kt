package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.json.JSONObject

/** Verteilt die Seiten mit eigener Ansicht. */
@Composable
internal fun EduViewScreen(hub: SchoolHub, session: SchoolSession, edu: EduvidualCache.Scope, page: EduvidualPage, view: EduView, courses: List<SchoolEntry>, text: Copy, onOpen: (EduvidualPage) -> Unit, onBack: () -> Unit) {
    when (view) {
        is EduView.Activity -> ActivityScreen(hub, session, edu, view, text, onBack)
        is EduView.Quiz -> QuizScreen(hub, session, edu, view, page.title, text, { onOpen(EduvidualPage(page.title, view.id, EduvidualList.ATTEMPTS, quizModule = view.module)) }, onBack)
        is EduView.Web -> EduWebScreen(view.url, page.title, text, onBack)
        is EduView.Courses -> OldCourses(session, edu, view, page.title, text, onOpen, onBack)
        EduView.Upcoming -> Upcoming(session, edu, text, onBack)
        EduView.Grades -> GradeOverview(session, edu, courses, text, onOpen, onBack)
    }
}

@Composable
internal fun CourseCard(course: SchoolEntry, detail: String = course.detail, onClick: (() -> Unit)?) = SpCard(Modifier.fillMaxWidth(), onClick = onClick) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
        IconBadge(Ico.edu, sp.accent, 42.dp)
        Column(Modifier.weight(1f)) {
            Text(course.title, style = MaterialTheme.typography.titleMedium, color = sp.text1, maxLines = 2, overflow = TextOverflow.Ellipsis)
            if (detail.isNotBlank()) Text(detail, style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (onClick != null) Icon(Ico.next, null, tint = sp.text2)
    }
}

@Composable
private fun <T> ListPage(title: String, rows: Loaded<List<T>>, empty: String, text: Copy, onBack: () -> Unit, onRefresh: () -> Unit, row: @Composable (T) -> Unit) = EduFrame(title, standText(rows.at, text), text, "", onBack, onRefresh) {
    LazyColumn(Modifier.fillMaxSize(), contentPadding = sp.page(top = 12.dp, bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        rows.hint(text)?.let { item { Text(it, Modifier.padding(vertical = 8.dp), color = sp.text2) } }
        if (rows.entry.failure == LoadFailure.NETWORK && rows.value != null) item { Banner(text("Aktualisierung fehlgeschlagen.", "Refresh failed."), error = true) }
        val shown = rows.value.takeUnless { rows.forbidden }
        if (shown?.isEmpty() == true) item { EmptyStateCard(Ico.edu, empty) }
        items(shown.orEmpty()) { row(it) }
    }
}

@Composable
private fun OldCourses(session: SchoolSession, edu: EduvidualCache.Scope, view: EduView.Courses, title: String, text: Copy, onOpen: (EduvidualPage) -> Unit, onBack: () -> Unit) {
    var refresh by remember { mutableIntStateOf(0) }
    val rows = rememberEdu(session, edu, EduResource.courses(view.classification), refresh) { SchoolParsers.courses(it.also { json -> json.needed("courses") }) }
    ListPage(title, rows, text("Keine Kurse gefunden", "No courses found"), text, onBack, { refresh++ }) { course -> CourseCard(course.copy(title = EduCourse.plain(course.title))) { onOpen(EduvidualPage(course.title, course.id)) } }
}

@Composable
private fun Upcoming(session: SchoolSession, edu: EduvidualCache.Scope, text: Copy, onBack: () -> Unit) {
    var refresh by remember { mutableIntStateOf(0) }
    val rows = rememberEdu(session, edu, EduResource.upcoming, refresh, EduvidualActivities::deadlines)
    ListPage(text("Kommende Termine", "Upcoming events"), rows, text("Keine kommenden Termine", "No upcoming events"), text, onBack, { refresh++ }) { event ->
        SpCard(Modifier.fillMaxWidth()) {
            Text(EduCourse.plain(event.title), style = MaterialTheme.typography.titleMedium, color = sp.text1)
            Text(listOf(eduvidualDate(event.at, text.english), EduCourse.plain(event.course)).filter(String::isNotBlank).joinToString(" · "), style = MaterialTheme.typography.bodySmall, color = sp.text2)
        }
    }
}

@Composable
private fun GradeOverview(session: SchoolSession, edu: EduvidualCache.Scope, courses: List<SchoolEntry>, text: Copy, onOpen: (EduvidualPage) -> Unit, onBack: () -> Unit) {
    var refresh by remember { mutableIntStateOf(0) }
    val grades = rememberEdu(session, edu, EduResource.grades, refresh, EduCourse::gradeOverview)
    // Namen auch aus den vergangenen Kursen, soweit schon geladen; eine Note ohne bekannten Kurs bleibt sichtbar.
    val names = remember(courses, grades.value) {
        (listOf("past", "future").flatMap { kind -> session.store.peek(edu.scope, edu.key(EduResource.courses(kind).key))?.let { runCatching { SchoolParsers.courses(JSONObject(it.json)) }.getOrNull() }.orEmpty() } + courses).associateBy { it.id }
    }
    val rows = Loaded(grades.entry, grades.value?.map { (id, grade) -> (names[id] ?: SchoolEntry(text("Kurs $id", "Course $id"), id = id)) to grade }?.sortedBy { it.first.title.lowercase() })
    ListPage(text("Noten aller Kurse", "Grades of all courses"), rows, text("Noch keine Noten", "No grades yet"), text, onBack, { refresh++ }) { (course, grade) ->
        SpCard(Modifier.fillMaxWidth(), onClick = { onOpen(EduvidualPage(EduvidualList.GRADES.label(text), course.id, EduvidualList.GRADES)) }) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(EduCourse.plain(course.title), Modifier.weight(1f), color = sp.text1, fontWeight = FontWeight.Medium)
                Text(grade, color = sp.accent, fontWeight = FontWeight.Bold)
                Icon(Ico.next, null, tint = sp.text2)
            }
        }
    }
}
