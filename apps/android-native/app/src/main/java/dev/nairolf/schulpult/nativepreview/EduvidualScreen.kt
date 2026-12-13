package dev.nairolf.schulpult.nativepreview

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.core.text.HtmlCompat
import kotlinx.coroutines.CancellationException
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

private data class EduvidualPage(
    val title: String,
    val id: Long,
    val list: EduvidualList? = null,
    val assignment: EduvidualItem? = null,
)

@Composable
internal fun EduvidualScreen(
    repository: SchoolRepository,
    courses: List<SchoolEntry>,
    english: Boolean,
    onDisconnect: () -> Unit,
) {
    var history by remember(courses) { mutableStateOf(emptyList<EduvidualPage>()) }
    val page = history.lastOrNull()
    fun t(de: String, en: String) = if (english) en else de
    fun push(next: EduvidualPage) { history = history + next }
    fun back() { history = history.dropLast(1) }
    BackHandler(enabled = page != null) { back() }

    key(page) {
        var rows by remember { mutableStateOf<List<EduvidualItem>?>(null) }
        var submission by remember { mutableStateOf<EduvidualSubmission?>(null) }
        var failure by remember { mutableStateOf<String?>(null) }
        var refresh by remember { mutableIntStateOf(0) }
        LaunchedEffect(page, refresh, english) {
            failure = null
            try {
                if (page?.list != null) rows = repository.eduActivities(page.list, page.id)
                if (page?.assignment != null) submission = repository.eduSubmission(page.id)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: EduvidualUnavailable) {
                failure = t("Diese Funktion ist für dein Eduvidual-Konto nicht verfügbar.", "This feature is unavailable for your Eduvidual account.")
            } catch (_: Exception) {
                failure = t("Eduvidual-Daten konnten nicht geladen werden.", "Could not load Eduvidual data.")
            }
        }

        LazyColumn(
            Modifier.fillMaxSize().padding(horizontal = 22.dp),
            contentPadding = PaddingValues(vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            if (page == null) {
                item {
                    Text("Eduvidual", style = MaterialTheme.typography.headlineSmall)
                    TextButton(onClick = {
                        push(EduvidualPage(t("Benachrichtigungen", "Notifications"), 0, EduvidualList.NOTIFICATIONS))
                    }) { Text(t("Benachrichtigungen", "Notifications")) }
                    TextButton(onClick = onDisconnect) { Text(t("Eduvidual trennen", "Disconnect Eduvidual")) }
                }
                if (courses.isEmpty()) item { Text(t("Keine Kurse gefunden.", "No courses found.")) }
                items(courses, key = { it.id }) { course ->
                    Card(onClick = { push(EduvidualPage(course.title, course.id)) }, modifier = Modifier.fillMaxWidth()) {
                        Column(Modifier.padding(14.dp)) {
                            Text(course.title, style = MaterialTheme.typography.titleMedium)
                            if (course.detail.isNotBlank()) Text(course.detail)
                        }
                    }
                }
            } else {
                item {
                    TextButton(onClick = ::back) { Text(t("Zurück", "Back")) }
                    Text(plain(page.title), style = MaterialTheme.typography.headlineSmall)
                }
                if (page.assignment != null) {
                    item {
                        Details(page.assignment, EduvidualList.ASSIGNMENTS, english, title = false)
                        val status = submission
                        if (status != null) {
                            val label = when (status.state) {
                                "submitted" -> t("Eingereicht", "Submitted")
                                "draft" -> t("Entwurf", "Draft")
                                "reopened" -> t("Erneut geöffnet", "Reopened")
                                "new", "" -> t("Keine Abgabe", "No submission")
                                else -> status.state
                            }
                            Text(t("Abgabestatus · $label", "Submission status · $label"))
                            if (status.gradingState == "graded") Text(t("Bewertet", "Graded"))
                            if (status.grade.isNotEmpty()) Text(t("Bewertung · ${plain(status.grade)}", "Grade · ${plain(status.grade)}"))
                        }
                    }
                } else if (page.list == null) {
                    val categories = listOf(EduvidualList.ASSIGNMENTS, EduvidualList.FORUMS, EduvidualList.QUIZZES, EduvidualList.GRADES)
                    items(categories) { category ->
                        val title = category.label(english)
                        OutlinedButton(onClick = { push(EduvidualPage(title, page.id, category)) }, modifier = Modifier.fillMaxWidth()) {
                            Text(title)
                        }
                    }
                }
                if (failure != null) {
                    item {
                        Text(failure.orEmpty(), color = MaterialTheme.colorScheme.error)
                        TextButton(onClick = { refresh++ }) { Text(t("Erneut versuchen", "Try again")) }
                    }
                } else if ((page.list != null && rows == null) || (page.assignment != null && submission == null)) {
                    item { LinearProgressIndicator(Modifier.fillMaxWidth()) }
                }
                val data = rows
                val list = page.list
                if (data != null && list != null) {
                    if (data.isEmpty()) item { Text(t("Keine Einträge gefunden.", "No entries found.")) }
                    items(data, key = { it.id }) { row ->
                        val target = when (list) {
                            EduvidualList.ASSIGNMENTS -> EduvidualPage(row.title, row.id, assignment = row)
                            EduvidualList.FORUMS -> EduvidualPage(row.title, row.id, EduvidualList.DISCUSSIONS)
                            EduvidualList.DISCUSSIONS -> EduvidualPage(row.title, row.id, EduvidualList.POSTS)
                            EduvidualList.QUIZZES -> EduvidualPage(row.title, row.id, EduvidualList.ATTEMPTS)
                            else -> null
                        }
                        if (target == null) {
                            Card(Modifier.fillMaxWidth()) { Column(Modifier.padding(14.dp)) { Details(row, list, english) } }
                        } else {
                            Card(onClick = { push(target) }, modifier = Modifier.fillMaxWidth()) {
                                Column(Modifier.padding(14.dp)) { Details(row, list, english) }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun Details(row: EduvidualItem, list: EduvidualList, english: Boolean, title: Boolean = true) {
    fun t(de: String, en: String) = if (english) en else de
    if (title) {
        val name = if (list == EduvidualList.ATTEMPTS) t("Versuch ${row.title}", "Attempt ${row.title}") else row.title
        Text(plain(name.ifBlank { t("Ohne Titel", "Untitled") }), style = MaterialTheme.typography.titleMedium)
    }
    if (row.author.isNotBlank()) Text(row.author)
    row.at?.let {
        val formatted = eduvidualDate(it, english)
        val date = when (list) {
            EduvidualList.ASSIGNMENTS -> t("Fällig · $formatted", "Due · $formatted")
            EduvidualList.QUIZZES -> t("Endet · $formatted", "Closes · $formatted")
            else -> formatted
        }
        Text(date)
    }
    if (row.state.isNotBlank()) Text(when (row.state) {
        "read" -> t("Gelesen", "Read")
        "unread" -> t("Ungelesen", "Unread")
        "finished" -> t("Abgeschlossen", "Finished")
        "inprogress" -> t("In Bearbeitung", "In progress")
        "overdue" -> t("Überfällig", "Overdue")
        "abandoned" -> t("Abgebrochen", "Abandoned")
        else -> row.state
    })
    if (row.grade.isNotBlank()) Text(plain(row.grade))
    if (row.description.isNotBlank()) Text(plain(row.description))
    for (file in row.files) Text(file, style = MaterialTheme.typography.bodySmall)
}

private fun EduvidualList.label(english: Boolean) = when (this) {
    EduvidualList.ASSIGNMENTS -> if (english) "Assignments" else "Aufgaben"
    EduvidualList.FORUMS -> if (english) "Forums" else "Foren"
    EduvidualList.QUIZZES -> if (english) "Quizzes" else "Tests"
    EduvidualList.GRADES -> if (english) "Grades" else "Noten"
    else -> error("Not a course category")
}

private fun plain(html: String) = HtmlCompat.fromHtml(html, HtmlCompat.FROM_HTML_MODE_COMPACT).toString().trim()

private fun eduvidualDate(at: Instant, english: Boolean) =
    DateTimeFormatter.ofLocalizedDateTime(FormatStyle.SHORT)
        .withLocale(if (english) Locale.UK else Locale.GERMANY)
        .withZone(ZoneId.systemDefault())
        .format(at)
