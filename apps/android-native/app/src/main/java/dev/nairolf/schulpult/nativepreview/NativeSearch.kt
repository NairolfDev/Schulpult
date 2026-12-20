package dev.nairolf.schulpult.nativepreview

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import org.json.JSONObject
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter
import java.time.temporal.IsoFields
import java.time.temporal.TemporalAdjusters

/** Globale Suche wie lib/core/services/search_index.dart: Umlaute normalisiert, jedes Wort muss treffen, Rang exakt > Präfix > Wortanfang > Teilstring. */
internal object NativeSearch {
    const val FREE_ROOM_SCAN_LIMIT = 40

    /** Reihenfolge der Gruppen wie SearchKind in Flutter. */
    enum class Kind { TODO, EXAM, HOMEWORK, COURSE, SUBJECT, TEACHER, ROOM, MESSAGE, NOTE, GRADE, SETTING }
    /** [target] ist ein Bereich der App (timetable, courses, planner, grades, absences); [date] springt im Stundenplan zur Woche. */
    data class Hit(val kind: Kind, val title: String, val subtitle: String, val score: Int, val target: String, val date: Int? = null, val id: String = "")
    data class Todo(val id: String, val title: String, val subject: String, val note: String, val done: Boolean)
    data class Shortcut(val title: String, val target: String, val keywords: String = "")
    data class Sources(
        val todos: List<Todo> = emptyList(), val lessons: List<Lesson> = emptyList(), val courses: List<SchoolEntry> = emptyList(),
        val notes: Map<String, String> = emptyMap(), val grades: List<JSONObject> = emptyList(), val shortcuts: List<Shortcut> = emptyList(),
        val exams: List<NativeStudyPlan.Exam> = emptyList(), val homework: List<JSONObject> = emptyList(), val messages: List<JSONObject> = emptyList(),
    )

    fun normalize(text: String): String = buildString {
        text.lowercase().forEach { c ->
            append(when (c) {
                'ä', 'á', 'à', 'â' -> "a"; 'ö', 'ó', 'ò', 'ô' -> "o"; 'ü', 'ú', 'ù', 'û' -> "u"
                'é', 'è', 'ê', 'ë' -> "e"; 'í', 'ì', 'î', 'ï' -> "i"; 'ß' -> "ss"; else -> c.toString()
            })
        }
    }

    /** 0 = kein Treffer; Felder nach Wichtigkeit (erstes zählt dreifach, zweites doppelt). */
    fun score(query: String, fields: List<String>): Int {
        val words = normalize(query).split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (words.isEmpty()) return 0
        val normalized = fields.map(::normalize)
        var total = 0
        for (word in words) {
            var best = 0
            normalized.forEachIndexed { i, field ->
                if (field.isEmpty()) return@forEachIndexed
                val weight = if (i == 0) 3 else if (i == 1) 2 else 1
                val s = when {
                    field == word -> 100
                    field.startsWith(word) -> 60
                    Regex("(^|[^a-z0-9])" + Regex.escape(word)).containsMatchIn(field) -> 40
                    word.length >= 2 && field.contains(word) -> 20
                    else -> 0
                }
                if (s * weight > best) best = s * weight
            }
            if (best == 0) return 0
            total += best
        }
        return total
    }

    fun search(query: String, sources: Sources, perKind: Int = 6): List<Hit> {
        if (query.isBlank()) return emptyList()
        val hits = mutableListOf<Hit>()
        fun add(fields: List<String>, bonus: Int = 0, build: (Int) -> Hit) { val s = score(query, fields); if (s > 0) hits += build(s + bonus) }
        val names = sources.lessons.filter { it.subject.isNotBlank() }.associate { it.subject.uppercase() to it.longName }
        fun label(code: String) = names[code.uppercase()]?.takeIf { it.isNotEmpty() && it != code }?.let { "$it ($code)" } ?: code
        sources.shortcuts.forEach { s -> add(listOf(s.title, s.keywords)) { Hit(Kind.SETTING, s.title, "", it, s.target) } }
        sources.todos.forEach { t ->
            add(listOf(t.title, t.subject, names[t.subject.uppercase()].orEmpty(), t.note), if (t.done) 0 else 5) { Hit(Kind.TODO, t.title, label(t.subject), it, "planner", id = t.id) }
        }
        sources.exams.forEach { e ->
            val subject = e.subject.uppercase()
            add(listOf(e.title, e.subject, names[subject].orEmpty(), e.text)) {
                Hit(Kind.EXAM, e.title.ifBlank { e.subject }, listOf(e.date.toString(), e.text).filter { s -> s.isNotBlank() }.joinToString(" · "), it, "planner", e.date.format(DateTimeFormatter.BASIC_ISO_DATE).toInt(), e.id.toString())
            }
        }
        sources.homework.forEach { h ->
            val subject = h.optString("subject")
            add(listOf(h.optString("text"), subject, names[subject.uppercase()].orEmpty(), h.optString("remark"))) {
                Hit(Kind.HOMEWORK, listOf(label(subject), h.optString("text")).filter { s -> s.isNotBlank() }.joinToString(" · "), h.optString("dueDate"), it, "planner", id = h.optString("id"))
            }
        }
        sources.messages.forEach { m ->
            add(listOf(m.optString("subject"), NativeHome.sender(m), NativeHome.plain(m.optString("contentPreview").ifBlank { m.optString("content").ifBlank { m.optString("body") } }))) {
                Hit(Kind.MESSAGE, NativeHome.plain(m.optString("subject")).ifBlank { NativeHome.sender(m) }, NativeHome.sender(m), it + if (NativeHome.unread(m)) 5 else 0, "messages", id = m.optString("id"))
            }
        }
        sources.courses.forEach { c -> add(listOf(c.title, c.detail)) { Hit(Kind.COURSE, c.title, c.detail, it, "courses", id = c.id.toString()) } }
        sources.lessons.distinctBy { it.subject }.filter { it.subject.isNotBlank() }.forEach { l ->
            add(listOf(l.subject, l.longName)) { Hit(Kind.SUBJECT, l.longName.ifEmpty { l.subject }, l.subject, it, "timetable") }
        }
        sources.lessons.map { it.teacher }.filter { it.isNotBlank() }.distinct().forEach { n -> add(listOf(n)) { Hit(Kind.TEACHER, n, "", it, "timetable") } }
        sources.lessons.map { it.room }.filter { it.isNotBlank() }.distinct().forEach { n -> add(listOf(n)) { Hit(Kind.ROOM, n, "", it, "timetable") } }
        sources.notes.forEach { (key, text) ->
            val lesson = NativeNotes.parseLesson(key)
            val subject = lesson?.second ?: key.removePrefix("S:").takeIf { key.startsWith("S:") }.orEmpty()
            add(listOf(text, subject, names[subject.uppercase()].orEmpty())) {
                Hit(Kind.NOTE, text.lineSequence().first(), if (lesson == null) label(subject) else "${label(subject)} · ${lesson.first}", it,
                    if (lesson == null) "planner" else "timetable", lesson?.first, key)
            }
        }
        sources.grades.forEach { g ->
            val subject = g.optString("subject"); val title = g.optString("title")
            add(listOf(title, subject, names[subject.uppercase()].orEmpty(), g.optString("note"))) {
                Hit(Kind.GRADE, listOf(label(subject), title).filter { s -> s.isNotEmpty() }.joinToString(" · "), g.optString("category"), it, "grades", id = g.optString("id"))
            }
        }
        return hits.groupBy { it.kind }.toSortedMap().values.flatMap { group -> group.sortedByDescending { it.score }.take(perKind) }
    }

    /** Returns up to [count] upcoming weekdays starting at [today] (weekends skipped). */
    fun freeRoomDates(today: LocalDate, count: Int = 5): List<LocalDate> =
        generateSequence(today) { it.plusDays(1) }
            .filter { it.dayOfWeek != DayOfWeek.SATURDAY && it.dayOfWeek != DayOfWeek.SUNDAY }
            .take(count)
            .toList()

    /** Returns rooms that have no non-cancelled lesson overlapping [slotStart, slotEnd) on [date]. */
    fun freeRooms(allRooms: List<SchoolEntity>, lessonsByRoomId: Map<Int, List<Lesson>>, date: LocalDate, slotStart: Int, slotEnd: Int): List<SchoolEntity> {
        val dayInt = date.format(DateTimeFormatter.BASIC_ISO_DATE).toInt()
        return allRooms.filter { room ->
            val roomLessons = lessonsByRoomId[room.id] ?: return@filter false
            roomLessons.none { it.date == dayInt && it.status != "cancelled" && it.start < slotEnd && it.end > slotStart }
        }.sortedBy { it.name.lowercase() }
    }
}

@Composable
internal fun NativeSearchScreen(
    sources: NativeSearch.Sources,
    english: Boolean,
    repository: SchoolRepository? = null,
    online: Boolean = false,
    wide: Boolean = false,
    onOpen: (NativeSearch.Hit) -> Unit,
) {
    val text = Copy(english)
    fun t(de: String, en: String) = text(de, en)
    val scope = rememberCoroutineScope()
    var mode by rememberSaveable { mutableIntStateOf(0) } // 0 Suche, 1 Freie Räume, 2 Pläne
    var query by rememberSaveable { mutableStateOf("") }

    // Master data for Free Rooms & Unit Plans
    var entities by remember { mutableStateOf<Map<Int, List<SchoolEntity>>>(emptyMap()) }
    var slots by remember { mutableStateOf<List<Pair<Int, Int>>>(emptyList()) }
    var masterLoading by remember { mutableStateOf(false) }
    var masterLoaded by remember { mutableStateOf(false) }
    var masterError by remember { mutableStateOf(false) }

    LaunchedEffect(mode, online, repository) {
        if ((mode == 1 || mode == 2) && online && repository != null && !masterLoaded && !masterLoading) {
            masterLoading = true
            masterError = false
            try {
                entities = repository.entities()
                slots = repository.timegridUnits()
                masterLoaded = true
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                masterError = true
            } finally {
                masterLoading = false
            }
        }
    }

    // Unit plan state
    var unitCategory by rememberSaveable { mutableIntStateOf(2) } // 2 teacher, 1 class, 4 room, 3 subject
    var unitFilter by rememberSaveable { mutableStateOf("") }
    var selectedEntity by remember { mutableStateOf<SchoolEntity?>(null) }
    var unitWeek by remember { mutableStateOf(LocalDate.now().with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))) }
    var unitLessons by remember { mutableStateOf<List<Lesson>>(emptyList()) }
    var unitLoading by remember { mutableStateOf(false) }
    var unitFailed by remember { mutableStateOf(false) }

    fun loadUnit(entity: SchoolEntity, targetWeek: LocalDate) {
        if (repository == null || !online) return
        selectedEntity = entity
        unitWeek = targetWeek
        unitLoading = true
        unitFailed = false
        scope.launch {
            try {
                val fetched = repository.entityTimetable(entity.type, entity.id, targetWeek, targetWeek.plusDays(6))
                if (selectedEntity == entity && unitWeek == targetWeek) unitLessons = fetched
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                if (selectedEntity == entity && unitWeek == targetWeek) unitFailed = true
            } finally {
                if (selectedEntity == entity && unitWeek == targetWeek) unitLoading = false
            }
        }
    }

    // Free room state
    val today = remember { LocalDate.now() }
    val dateOptions = remember(today) { NativeSearch.freeRoomDates(today, 5) }
    var selectedDateIndex by rememberSaveable { mutableIntStateOf(0) }
    val activeDate = dateOptions.getOrElse(selectedDateIndex) { today }

    var freeRooms by remember { mutableStateOf<List<SchoolEntity>?>(null) }
    var freeChecking by remember { mutableStateOf(false) }
    var freeFailed by remember { mutableStateOf(false) }
    var freePartialFailures by remember { mutableIntStateOf(0) }
    var freeTruncated by remember { mutableStateOf(false) }
    var freeRoomJob by remember { mutableStateOf<Job?>(null) }
    var selectedSlotIndex by rememberSaveable { mutableIntStateOf(-1) }
    val nowClock = LocalDateTime.now().let { it.hour * 100 + it.minute }
    val effectiveSlots = slots.ifEmpty {
        listOf(800 to 850, 855 to 945, 955 to 1045, 1055 to 1145, 1155 to 1245, 1300 to 1350, 1355 to 1445, 1455 to 1545)
    }
    val activeSlot = effectiveSlots.getOrNull(selectedSlotIndex)
        ?: effectiveSlots.firstOrNull { nowClock in it.first until it.second }
        ?: effectiveSlots.firstOrNull { it.first > nowClock }
        ?: effectiveSlots.first()

    fun cancelFreeRoomScan() {
        freeRoomJob?.cancel()
        freeRoomJob = null
        freeChecking = false
    }

    DisposableEffect(Unit) {
        onDispose { cancelFreeRoomScan() }
    }

    LaunchedEffect(mode) {
        if (mode != 1) cancelFreeRoomScan()
    }

    fun checkFreeRooms() {
        val rooms = entities[4].orEmpty()
        if (repository == null || !online || rooms.isEmpty()) return
        cancelFreeRoomScan()
        val slot = activeSlot
        val targetDate = activeDate
        val sample = rooms.take(NativeSearch.FREE_ROOM_SCAN_LIMIT)
        freeTruncated = rooms.size > sample.size
        freePartialFailures = 0
        freeFailed = false
        freeRooms = null
        freeChecking = true
        val job = scope.launch {
            try {
                val semaphore = Semaphore(6)
                val results = coroutineScope {
                    sample.map { room ->
                        async {
                            semaphore.withPermit {
                                try {
                                    room.id to repository.entityTimetable(4, room.id, targetDate, targetDate)
                                } catch (cancelled: CancellationException) {
                                    throw cancelled
                                } catch (_: Exception) {
                                    null
                                }
                            }
                        }
                    }.awaitAll()
                }
                val map = results.filterNotNull().toMap()
                val failed = sample.size - map.size
                freePartialFailures = failed
                if (map.isEmpty()) freeFailed = true
                else freeRooms = NativeSearch.freeRooms(sample, map, targetDate, slot.first, slot.second)
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                freeFailed = true
            } finally {
                freeChecking = false
                freeRoomJob = null
            }
        }
        freeRoomJob = job
    }

    fun groupLabel(kind: NativeSearch.Kind) = when (kind) {
        NativeSearch.Kind.TODO -> t("Aufgaben", "Tasks"); NativeSearch.Kind.EXAM -> t("Prüfungen", "Exams"); NativeSearch.Kind.HOMEWORK -> t("Hausübungen", "Homework")
        NativeSearch.Kind.MESSAGE -> t("Nachrichten", "Messages"); NativeSearch.Kind.COURSE -> t("Kurse", "Courses"); NativeSearch.Kind.SUBJECT -> t("Fächer", "Subjects")
        NativeSearch.Kind.TEACHER -> t("Lehrkräfte", "Teachers"); NativeSearch.Kind.ROOM -> t("Räume", "Rooms"); NativeSearch.Kind.NOTE -> t("Notizen", "Notes")
        NativeSearch.Kind.GRADE -> t("Noten", "Grades"); NativeSearch.Kind.SETTING -> t("Bereiche", "Sections")
    }
    fun groupIcon(kind: NativeSearch.Kind) = when (kind) {
        NativeSearch.Kind.TODO -> Ico.tasks; NativeSearch.Kind.EXAM -> Ico.exam; NativeSearch.Kind.HOMEWORK -> Ico.homework
        NativeSearch.Kind.MESSAGE -> Ico.messages; NativeSearch.Kind.COURSE -> Ico.edu; NativeSearch.Kind.SUBJECT -> Ico.edu
        NativeSearch.Kind.TEACHER -> Ico.person; NativeSearch.Kind.ROOM -> Ico.room; NativeSearch.Kind.NOTE -> Ico.note
        NativeSearch.Kind.GRADE -> Ico.grades; NativeSearch.Kind.SETTING -> Ico.bolt
    }

    // Selected unit timetable sub-view
    val shownEntity = selectedEntity
    if (mode == 2 && shownEntity != null) {
        androidx.activity.compose.BackHandler { selectedEntity = null }
        val dayCount = if (unitLessons.any { lessonDay(it)?.dayOfWeek?.value ?: 0 >= 6 }) 7 else 5
        val dates = (0 until dayCount).map { unitWeek.plusDays(it.toLong()) }
        Column(Modifier.fillMaxSize()) {
            ScreenHeader(shownEntity.longName.ifBlank { shownEntity.name }, "${shownEntity.name} · ${t("KW", "CW")} ${unitWeek.get(IsoFields.WEEK_OF_WEEK_BASED_YEAR)}") {
                IconButton({ selectedEntity = null }) { Icon(Ico.close, t("Schließen", "Close"), tint = sp.text1) }
                IconButton({ loadUnit(shownEntity, unitWeek.minusWeeks(1)) }, enabled = !unitLoading) { Icon(Ico.back, t("Vorherige Woche", "Previous week")) }
                IconButton({ loadUnit(shownEntity, unitWeek.plusWeeks(1)) }, enabled = !unitLoading) { Icon(Ico.next, t("Nächste Woche", "Next week")) }
            }
            if (unitLoading) LinearProgressIndicator(Modifier.fillMaxWidth().padding(horizontal = 20.dp), color = sp.accent, trackColor = sp.nested)
            if (unitFailed) Banner(t("Stundenplan konnte nicht geladen werden.", "Could not load timetable."), error = true, modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp))
            if (!unitLoading && unitLessons.isEmpty() && !unitFailed) {
                Box(Modifier.weight(1f).padding(16.dp)) {
                    EmptyStateCard(Ico.plan, t("Keine Stunden", "No lessons"), t("In dieser Woche gibt es keine Einträge.", "There are no entries for this week."))
                }
            } else {
                WeekGrid(text, dates, unitLessons, LocalDateTime.now(), wide, { false }, {}, Modifier.weight(1f))
            }
        }
        return
    }

    Column(Modifier.fillMaxSize()) {
        ScreenHeader(t("Suche & Räume", "Search & rooms"), t("Alles finden, freie Räume und andere Pläne", "Find everything, free rooms and other timetables"))
        SegmentedPill(
            options = listOf(t("Suche", "Search"), t("Freie Räume", "Free rooms"), t("Pläne", "Timetables")),
            selectedIndex = mode,
            onSelect = { mode = it },
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
            expand = true,
        )
        Spacer(Modifier.height(6.dp))

        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 6.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            when (mode) {
                0 -> {
                    OutlinedTextField(
                        value = query,
                        onValueChange = { query = it },
                        modifier = Modifier.fillMaxWidth(),
                        placeholder = { Text(t("Fächer, Lehrkräfte, Aufgaben, Räume …", "Subjects, teachers, tasks, rooms …"), color = sp.text3) },
                        singleLine = true,
                        leadingIcon = { Icon(Ico.search, null, tint = sp.text2) },
                        trailingIcon = if (query.isNotEmpty()) {
                            { IconButton(onClick = { query = "" }) { Icon(Ico.close, t("Löschen", "Clear"), tint = sp.text2) } }
                        } else null,
                        shape = RoundedCornerShape(16.dp),
                        colors = spFieldColors(),
                    )
                    val hits = remember(query, sources) { NativeSearch.search(query, sources) }
                    if (query.isBlank()) {
                        SectionLabel(t("Schnellzugriff", "Quick access"))
                        SpCard(Modifier.fillMaxWidth()) {
                            Column {
                                sources.shortcuts.forEachIndexed { idx, s ->
                                    if (idx > 0) HorizontalDivider(color = sp.border, thickness = 1.dp, modifier = Modifier.padding(start = 48.dp))
                                    Row(
                                        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable { onOpen(NativeSearch.Hit(NativeSearch.Kind.SETTING, s.title, "", 1, s.target)) }.padding(horizontal = 6.dp, vertical = 10.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                                    ) {
                                        IconBadge(Ico.bolt, sp.accent, 36.dp)
                                        Text(s.title, Modifier.weight(1f), color = sp.text1, fontWeight = FontWeight.Medium)
                                        Icon(Ico.next, null, tint = sp.text3)
                                    }
                                }
                            }
                        }
                    } else if (hits.isEmpty()) {
                        EmptyStateCard(Ico.search, t("Keine Treffer", "No results"), t("Keine Treffer für „${query.trim()}“.", "No results for \"${query.trim()}\"."))
                    } else {
                        var firstHitShown = false
                        hits.groupBy { it.kind }.forEach { (kind, groupHits) ->
                            SectionLabel(groupLabel(kind))
                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                groupHits.forEach { hit ->
                                    val isTop = !firstHitShown
                                    firstHitShown = true
                                    Row(
                                        Modifier
                                            .fillMaxWidth()
                                            .clip(RoundedCornerShape(16.dp))
                                            .background(if (isTop) sp.accent.copy(alpha = if (sp.dark) 0.18f else 0.10f) else androidx.compose.ui.graphics.Color.Transparent)
                                            .clickable { onOpen(hit) }
                                            .padding(horizontal = 12.dp, vertical = 11.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(14.dp),
                                    ) {
                                        Icon(groupIcon(hit.kind), null, Modifier.size(22.dp), tint = if (isTop) sp.accent else sp.text2)
                                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(1.dp)) {
                                            Text(
                                                hit.title,
                                                color = if (isTop) sp.accent else sp.text1,
                                                fontWeight = if (isTop) FontWeight.SemiBold else FontWeight.Medium,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis,
                                            )
                                            if (hit.subtitle.isNotBlank()) Text(hit.subtitle, style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                1 -> {
                    if (!online || repository == null) {
                        EmptyStateCard(Ico.room, t("Offline", "Offline"), t("Verbinde dich mit WebUntis, um freie Räume abzufragen.", "Connect to WebUntis to search for free rooms."))
                    } else {
                        if (masterLoading) LinearProgressIndicator(Modifier.fillMaxWidth(), color = sp.accent, trackColor = sp.nested)
                        if (masterError) Banner(t("Raumliste konnte nicht geladen werden.", "Could not load room list."), error = true)
                        SpCard(Modifier.fillMaxWidth()) {
                            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                Text(t("Tag", "Day"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    dateOptions.forEachIndexed { i, date ->
                                        val label = if (date == today) t("Heute", "Today")
                                        else date.dayOfWeek.getDisplayName(java.time.format.TextStyle.SHORT, text.locale).removeSuffix(".") + " ${date.dayOfMonth}.${date.monthValue}."
                                        Pill(label, date == activeDate, {
                                            cancelFreeRoomScan()
                                            selectedDateIndex = i
                                            freeRooms = null
                                            freeFailed = false
                                            freePartialFailures = 0
                                        })
                                    }
                                }
                                Text(t("Zeitslot", "Time slot"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    effectiveSlots.forEachIndexed { i, slot ->
                                        Pill(
                                            "${clockText(slot.first)}–${clockText(slot.second)}",
                                            slot == activeSlot,
                                            {
                                                cancelFreeRoomScan()
                                                selectedSlotIndex = i
                                                freeRooms = null
                                                freeFailed = false
                                                freePartialFailures = 0
                                            },
                                        )
                                    }
                                }
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    PrimaryButton(
                                        if (freeChecking) t("Prüfe Räume …", "Checking rooms …") else t("Freie Räume suchen", "Find free rooms"),
                                        { checkFreeRooms() },
                                        modifier = Modifier.weight(1f),
                                        enabled = !freeChecking && entities[4].orEmpty().isNotEmpty(),
                                    )
                                    if (freeChecking) SoftButton(t("Abbruch", "Cancel"), { cancelFreeRoomScan() })
                                }
                            }
                        }
                        if (freeChecking) LinearProgressIndicator(Modifier.fillMaxWidth(), color = sp.accent, trackColor = sp.nested)
                        if (freeTruncated && !freeChecking) {
                            Banner(t("Aus Geschwindigkeitsgründen wurden die ersten ${NativeSearch.FREE_ROOM_SCAN_LIMIT} Räume geprüft.", "For speed, the first ${NativeSearch.FREE_ROOM_SCAN_LIMIT} rooms were checked."))
                        }
                        if (freePartialFailures > 0 && !freeFailed && !freeChecking) {
                            Banner(t("$freePartialFailures Räume konnten nicht abgefragt werden.", "$freePartialFailures rooms could not be checked."))
                        }
                        if (freeFailed) Banner(t("Räume konnten nicht geprüft werden (ggf. keine Berechtigung).", "Could not check rooms (school may restrict access)."), error = true)
                        freeRooms?.let { rooms ->
                            if (rooms.isEmpty()) EmptyStateCard(Ico.room, t("Keine freien Räume", "No free rooms"), t("Für diesen Zeitslot ist kein geprüfter Raum frei.", "No checked room is free for this time slot."))
                            else {
                                SectionLabel(t("${rooms.size} freie Räume", "${rooms.size} free rooms"))
                                rooms.forEach { room ->
                                    SpCard(Modifier.fillMaxWidth(), onClick = {
                                        mode = 2
                                        loadUnit(room, activeDate.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY)))
                                    }) {
                                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                            IconBadge(Ico.room, sp.success, 40.dp)
                                            Column(Modifier.weight(1f)) {
                                                Text(room.name, style = MaterialTheme.typography.titleMedium, color = sp.text1)
                                                if (room.longName.isNotBlank() && room.longName != room.name) Text(room.longName, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                            }
                                            StatusPill(t("Frei", "Free"), sp.success)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                else -> {
                    if (!online || repository == null) {
                        EmptyStateCard(Ico.plan, t("Offline", "Offline"), t("Verbinde dich mit WebUntis, um andere Stundenpläne anzuzeigen.", "Connect to WebUntis to view other timetables."))
                    } else {
                        if (masterLoading) LinearProgressIndicator(Modifier.fillMaxWidth(), color = sp.accent, trackColor = sp.nested)
                        if (masterError) Banner(t("Stammdaten konnten nicht geladen werden.", "Could not load school directory."), error = true)
                        Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            listOf(
                                2 to t("Lehrkräfte", "Teachers"),
                                1 to t("Klassen", "Classes"),
                                4 to t("Räume", "Rooms"),
                                3 to t("Fächer", "Subjects"),
                            ).forEach { (type, label) ->
                                Pill(label, unitCategory == type, { unitCategory = type })
                            }
                        }
                        SpField(unitFilter, { unitFilter = it }, t("Filtern …", "Filter …"))
                        val list = entities[unitCategory].orEmpty().filter {
                            unitFilter.isBlank() ||
                                NativeSearch.normalize(it.name).contains(NativeSearch.normalize(unitFilter)) ||
                                NativeSearch.normalize(it.longName).contains(NativeSearch.normalize(unitFilter))
                        }
                        val icon = when (unitCategory) { 2 -> Ico.person; 1 -> Ico.group; 4 -> Ico.room; else -> Ico.edu }
                        if (!masterLoading && list.isEmpty()) {
                            EmptyStateCard(icon, t("Keine Einträge", "No entries"), t("Keine Berechtigung oder keine Treffer.", "No permission or no matching entries."))
                        } else {
                            list.take(60).forEach { entity ->
                                SpCard(Modifier.fillMaxWidth(), onClick = { loadUnit(entity, unitWeek) }) {
                                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                        IconBadge(icon, sp.accent, 38.dp)
                                        Column(Modifier.weight(1f)) {
                                            Text(entity.name, style = MaterialTheme.typography.titleMedium, color = sp.text1)
                                            if (entity.longName.isNotBlank() && entity.longName != entity.name) Text(entity.longName, style = MaterialTheme.typography.bodySmall, color = sp.text2, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        }
                                        Icon(Ico.next, null, tint = sp.text3)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Spacer(Modifier.height(16.dp))
        }
    }
}
