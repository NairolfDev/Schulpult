package dev.nairolf.schulpult.nativepreview

import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import dev.nairolf.schulpult.nativepreview.platform.CalendarExport
import dev.nairolf.schulpult.nativepreview.platform.UntisQr
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.withContext
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.time.temporal.TemporalAdjusters
import java.util.Locale

private val Blue = Color(0xFF2563EB)
private val Teal = Color(0xFF0D9488)
private val DarkBlue = Color(0xFF1D4ED8)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val repository = SchoolRepository()
        val vault = CredentialVault(this)
        setContent {
            MaterialTheme(colorScheme = lightColorScheme(primary = Blue, secondary = Teal, tertiary = DarkBlue)) {
                SchoolApp(repository, vault)
            }
        }
    }
}

private data class Copy(val english: Boolean) {
    operator fun invoke(german: String, english: String): String = if (this.english) english else german
    val locale: Locale get() = if (english) Locale.UK else Locale.GERMANY
}

private fun currentWeek() = LocalDate.now().with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))

@Composable
private fun SchoolApp(repository: SchoolRepository, vault: CredentialVault) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val notificationPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }
    var lessonNotifications by remember { mutableStateOf(LessonNotification.enabled(context)) }
    val lessonPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        LessonNotification.setEnabled(context, granted)
        lessonNotifications = granted
    }
    var english by remember { mutableStateOf(false) }
    val text = Copy(english)
    var connected by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    var keepLogin by remember { mutableStateOf(false) }
    var background by remember { mutableStateOf(PlatformHooks.backgroundEnabled(context)) }
    var showCourses by remember { mutableStateOf(false) }
    var week by remember { mutableStateOf(currentWeek()) }
    var lessons by remember { mutableStateOf<List<Lesson>>(emptyList()) }
    var courses by remember { mutableStateOf<List<SchoolEntry>?>(null) }
    val cache = remember { WeeklyTimetableCache(context) }
    var profile by remember { mutableStateOf<Credentials?>(null) }
    var authenticated by remember { mutableStateOf(false) }
    var cacheTime by remember { mutableStateOf<Instant?>(null) }
    var loadFailed by remember { mutableStateOf(false) }
    var pendingIcs by rememberSaveable { mutableStateOf<String?>(null) }
    val saveWeek = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/calendar")) { uri ->
        val content = pendingIcs
        pendingIcs = null
        if (uri != null && content != null) {
            scope.launch {
                try {
                    withContext(Dispatchers.IO) {
                        val stream = context.contentResolver.openOutputStream(uri) ?: throw java.io.IOException("Cannot open document")
                        stream.use { it.write(content.toByteArray(Charsets.UTF_8)) }
                    }
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    error = text("Kalenderdatei konnte nicht gespeichert werden.", "Could not save the calendar file.")
                }
            }
        }
    }

    fun showCachedWeek(selected: LocalDate) {
        val snapshot = profile?.takeIf { keepLogin }?.let { cache.load(it, selected) }
        lessons = snapshot?.lessons.orEmpty()
        cacheTime = snapshot?.fetchedAt
        loadFailed = false
    }

    suspend fun loadWeek() {
        try {
            val credentials = profile ?: return
            if (!authenticated) {
                repository.login(credentials)
                authenticated = true
            }
            lessons = repository.timetable(week, week.plusDays(6))
            if (keepLogin) cache.save(credentials, week, lessons)
            cacheTime = null
            loadFailed = false
            if (week == currentWeek()) {
                try {
                    PlatformHooks.publishTimetable(context, PlatformHooks.buildWearPayload(lessons))
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    // The timetable and local widget are still usable without a paired watch.
                }
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            authenticated = false
            loadFailed = true
        }
    }

    suspend fun authenticate(credentials: Credentials, rememberLogin: Boolean) {
        try {
            repository.login(credentials)
            if (rememberLogin) vault.save(credentials) else vault.clear()
            keepLogin = rememberLogin
            profile = credentials
            authenticated = true
            connected = true
            showCachedWeek(week)
            loadWeek()
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            repository.clear()
            error = text("Anmeldung fehlgeschlagen.", "Sign-in failed.")
        } finally {
            busy = false
        }
    }

    LaunchedEffect(Unit) {
        val saved = vault.load() ?: return@LaunchedEffect
        profile = saved
        keepLogin = true
        connected = true
        showCachedWeek(week)
        busy = true
        try { loadWeek() } finally { busy = false }
    }

    LaunchedEffect(lessonNotifications, connected, authenticated, week, lessons, cacheTime, loadFailed, english) {
        if (!lessonNotifications || !connected || !authenticated || week != currentWeek() || cacheTime != null || loadFailed) {
            LessonNotification.clear(context)
        } else {
            while (isActive) delay(LessonNotification.update(context, lessons, english))
        }
    }

    Surface(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding()) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 22.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text("Schulpult", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
                Spacer(Modifier.weight(1f))
                TextButton(onClick = { english = !english }) { Text(if (english) "DE" else "EN") }
            }
            if (error.isNotEmpty()) {
                Text(error, Modifier.padding(horizontal = 22.dp), color = MaterialTheme.colorScheme.error)
            }
            if (!connected) {
                LoginForm(text, busy) { credential, persist ->
                    busy = true
                    error = ""
                    scope.launch { authenticate(credential, persist) }
                }
            } else {
                Row(Modifier.fillMaxWidth().padding(horizontal = 10.dp)) {
                    TextButton(onClick = { showCourses = false }, enabled = !busy) {
                        Text(text("Stundenplan", "Timetable"))
                    }
                    TextButton(onClick = { showCourses = true }, enabled = !busy) { Text("Eduvidual") }
                    Spacer(Modifier.weight(1f))
                    TextButton(enabled = !busy, onClick = {
                        profile?.let { cache.clear(it) }
                        profile = null
                        authenticated = false
                        cacheTime = null
                        loadFailed = false
                        week = currentWeek()
                        repository.clear()
                        vault.clear()
                        LessonNotification.setEnabled(context, false)
                        lessonNotifications = false
                        PlatformHooks.cancelSync(context)
                        PlatformHooks.clearTimetable(context)
                        background = false
                        keepLogin = false
                        connected = false
                        courses = null
                        lessons = emptyList()
                        showCourses = false
                        error = ""
                        scope.launch {
                            try {
                                PlatformHooks.clearWearTimetable(context)
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                // The local logout does not depend on Wear connectivity.
                            }
                        }
                    }) { Text(text("Abmelden", "Sign out")) }
                }
                if (busy) LinearProgressIndicator(Modifier.fillMaxWidth())
                if (showCourses) {
                    CourseList(text, courses, busy) { username, password ->
                        busy = true
                        error = ""
                        scope.launch {
                            try {
                                courses = repository.eduLogin(username, password)
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                error = text("Eduvidual konnte nicht verbunden werden.", "Could not connect to Eduvidual.")
                            } finally {
                                busy = false
                            }
                        }
                    }
                } else {
                    Row(Modifier.fillMaxWidth().padding(horizontal = 22.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(text("Aktuelle Stunde anzeigen", "Show current lesson"))
                            Text(text("Nur während die App läuft; endet automatisch.", "Only while the app is running; ends automatically."), style = MaterialTheme.typography.bodySmall)
                        }
                        Switch(checked = lessonNotifications, onCheckedChange = { enabled ->
                            if (enabled && Build.VERSION.SDK_INT >= 33) {
                                lessonPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                            } else {
                                LessonNotification.setEnabled(context, enabled)
                                lessonNotifications = enabled
                            }
                        })
                    }
                    if (keepLogin) {
                        Row(
                            Modifier.fillMaxWidth().padding(horizontal = 22.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(text("Hintergrundabgleich", "Background sync"), modifier = Modifier.weight(1f))
                            Switch(checked = background, onCheckedChange = { enabled ->
                                background = enabled
                                if (enabled) {
                                    PlatformHooks.scheduleSync(context)
                                    if (Build.VERSION.SDK_INT >= 33) {
                                        notificationPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                                    }
                                } else {
                                    PlatformHooks.cancelSync(context)
                                }
                            })
                        }
                    }
                    cacheTime?.let { cachedAt ->
                        val stamp = DateTimeFormatter.ofLocalizedDateTime(FormatStyle.SHORT)
                            .withLocale(text.locale).withZone(ZoneId.systemDefault()).format(cachedAt)
                        Text(text("Gespeicherter Stand vom $stamp", "Saved snapshot from $stamp"), Modifier.padding(horizontal = 22.dp))
                    }
                    if (loadFailed) {
                        if (cacheTime != null) {
                            Text(text("Aktualisierung fehlgeschlagen.", "Refresh failed."), Modifier.padding(horizontal = 22.dp))
                        } else {
                            Text(text("Aktualisierung fehlgeschlagen. Für diese Woche gibt es keinen gespeicherten Stand.", "Refresh failed. There is no saved snapshot for this week."), Modifier.padding(horizontal = 22.dp))
                        }
                        TextButton(enabled = !busy, onClick = {
                            busy = true
                            loadFailed = false
                            scope.launch { try { loadWeek() } finally { busy = false } }
                        }) { Text(text("Erneut versuchen", "Try again")) }
                    }
                    Timetable(text, week, lessons, busy, onWeek = { selected ->
                        week = selected
                        showCachedWeek(selected)
                        busy = true
                        error = ""
                        scope.launch { try { loadWeek() } finally { busy = false } }
                    }, onExportWeek = {
                        try {
                            pendingIcs = WeekIcsExport.build(lessons)
                            saveWeek.launch("schulpult-$week.ics")
                        } catch (_: Exception) {
                            pendingIcs = null
                            error = text("Kalenderdatei konnte nicht erstellt werden.", "Could not create the calendar file.")
                        }
                    }, onCalendar = { lesson ->
                        if (!exportLesson(context, lesson)) {
                            error = text("Kalender konnte nicht geöffnet werden.", "Could not open the calendar.")
                        }
                    })
                }
            }
        }
    }
}

@Composable
private fun LoginForm(text: Copy, busy: Boolean, onLogin: (Credentials, Boolean) -> Unit) {
    var server by remember { mutableStateOf("") }
    var school by remember { mutableStateOf("") }
    var username by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var qr by remember { mutableStateOf("") }
    var qrMode by remember { mutableStateOf(false) }
    var scanning by remember { mutableStateOf(false) }
    var keepLogin by remember { mutableStateOf(false) }
    val qrCredentials = if (qrMode) UntisQr.parse(qr) else null
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(text("Bei WebUntis anmelden", "Sign in to WebUntis"), style = MaterialTheme.typography.headlineMedium)
        TextButton(onClick = { qrMode = !qrMode; scanning = false; qr = ""; password = "" }, enabled = !busy) {
            Text(if (qrMode) text("Mit Passwort anmelden", "Use password") else text("Mit QR-Code anmelden", "Use QR code"))
        }
        if (qrMode) {
            if (scanning) {
                QrCamera(text.english, onResult = { qr = it; scanning = false }, onClose = { scanning = false })
            } else {
                OutlinedButton(onClick = { scanning = true }, enabled = !busy) { Text(text("QR-Code scannen", "Scan QR code")) }
            }
            SchoolField(qr, { qr = it }, text("WebUntis-QR-Link", "WebUntis QR link"), secret = true, enabled = !busy)
            if (qr.isNotEmpty() && qrCredentials == null) {
                Text(text("Der QR-Link ist ungültig.", "The QR link is invalid."), color = MaterialTheme.colorScheme.error)
            }
        } else {
            SchoolField(server, { server = it }, "Server", enabled = !busy)
            SchoolField(school, { school = it }, text("Schule", "School"), enabled = !busy)
            SchoolField(username, { username = it }, text("Benutzername", "Username"), enabled = !busy)
            SchoolField(password, { password = it }, text("Passwort", "Password"), secret = true, enabled = !busy)
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Checkbox(keepLogin, { keepLogin = it }, enabled = !busy)
            Text(text("Zugangsdaten speichern", "Save credentials on this device"))
        }
        val valid = if (qrMode) qrCredentials != null else listOf(server, school, username, password).all(String::isNotBlank)
        Button(enabled = valid && !busy, modifier = Modifier.fillMaxWidth(), onClick = {
            val login = if (qrMode) {
                val parsed = qrCredentials ?: return@Button
                Credentials(parsed.server, parsed.school, parsed.username, "", parsed.secret)
            } else {
                Credentials(server.trim(), school.trim(), username.trim(), password)
            }
            password = ""
            qr = ""
            onLogin(login, keepLogin)
        }) { Text(if (busy) text("Verbindung wird hergestellt …", "Connecting …") else text("Verbinden", "Connect")) }
    }
}

@Composable
private fun SchoolField(value: String, change: (String) -> Unit, label: String, secret: Boolean = false, enabled: Boolean) {
    OutlinedTextField(
        value, change, modifier = Modifier.fillMaxWidth(), label = { Text(label) }, singleLine = true,
        enabled = enabled,
        visualTransformation = if (secret) PasswordVisualTransformation() else androidx.compose.ui.text.input.VisualTransformation.None,
        keyboardOptions = if (secret) KeyboardOptions(keyboardType = KeyboardType.Password) else KeyboardOptions.Default,
    )
}

@Composable
private fun Timetable(text: Copy, week: LocalDate, lessons: List<Lesson>, busy: Boolean, onWeek: (LocalDate) -> Unit, onExportWeek: () -> Unit, onCalendar: (Lesson) -> Unit) {
    val date = DateTimeFormatter.ofPattern("EEE, d. MMM", text.locale)
    Column(Modifier.fillMaxSize().padding(horizontal = 22.dp)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            OutlinedButton(onClick = { onWeek(week.minusWeeks(1)) }, enabled = !busy) { Text("‹") }
            Text(week.format(date))
            TextButton(onClick = { onWeek(currentWeek()) }, enabled = !busy) { Text(text("Heute", "Today")) }
            OutlinedButton(onClick = { onWeek(week.plusWeeks(1)) }, enabled = !busy) { Text("›") }
        }
        TextButton(onClick = onExportWeek, enabled = !busy && lessons.any { it.status != "cancelled" }) {
            Text(text("Woche als Kalenderdatei speichern", "Save week as calendar file"))
        }
        if (!busy && lessons.isEmpty()) {
            Text(text("Keine Stunden in dieser Woche.", "No lessons this week."), Modifier.padding(top = 20.dp))
        }
        LazyColumn(contentPadding = PaddingValues(vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(lessons) { lesson ->
                Card(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(14.dp)) {
                        Text(lesson.subject.ifBlank { lesson.longName }, fontWeight = FontWeight.Bold)
                        val time = "%02d:%02d".format(Locale.ROOT, lesson.start / 100, lesson.start % 100)
                        val day = runCatching { LocalDate.parse(lesson.date.toString(), DateTimeFormatter.BASIC_ISO_DATE) }.getOrNull()
                        Text(listOfNotNull(day?.format(date), time, lesson.room.ifBlank { null }).joinToString(" · "))
                        if (lesson.status == "cancelled") Text(text("Entfallen", "Cancelled"))
                        else TextButton(onClick = { onCalendar(lesson) }) { Text(text("In Kalender öffnen", "Open in calendar")) }
                    }
                }
            }
        }
    }
}

private fun exportLesson(context: android.content.Context, lesson: Lesson): Boolean {
    val day = runCatching { LocalDate.parse(lesson.date.toString(), DateTimeFormatter.BASIC_ISO_DATE) }.getOrNull() ?: return false
    val zone = ZoneId.systemDefault()
    val start = runCatching { day.atTime(lesson.start / 100, lesson.start % 100).atZone(zone).toInstant().toEpochMilli() }.getOrNull() ?: return false
    val end = runCatching { day.atTime(lesson.end / 100, lesson.end % 100).atZone(zone).toInstant().toEpochMilli() }.getOrNull() ?: return false
    return CalendarExport.openEventEditor(context, lesson.longName.ifBlank { lesson.subject }, start, end, lesson.room)
}

@Composable
private fun CourseList(text: Copy, courses: List<SchoolEntry>?, busy: Boolean, connect: (String, String) -> Unit) {
    var username by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 22.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        if (courses == null) {
            item {
                SchoolField(username, { username = it }, text("Benutzername", "Username"), enabled = !busy)
                SchoolField(password, { password = it }, text("Passwort", "Password"), secret = true, enabled = !busy)
                Button(enabled = !busy && username.isNotBlank() && password.isNotBlank(), onClick = {
                    val input = password
                    password = ""
                    connect(username.trim(), input)
                }) { Text(text("Eduvidual verbinden", "Connect Eduvidual")) }
            }
        } else if (courses.isEmpty()) {
            item { Text(text("Keine Kurse gefunden.", "No courses found.")) }
        } else {
            items(courses) { course ->
                Card(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(14.dp)) {
                        Text(course.title, fontWeight = FontWeight.Bold)
                        if (course.detail.isNotBlank()) Text(course.detail)
                    }
                }
            }
        }
    }
}
