package dev.nairolf.schulpult.nativepreview

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.material.icons.outlined.Check
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import dev.nairolf.schulpult.nativepreview.platform.CalendarExport
import dev.nairolf.schulpult.nativepreview.platform.DeviceCalendar
import dev.nairolf.schulpult.nativepreview.platform.UntisQr
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

class MainActivity : ComponentActivity() {
    private var timetableRequest by mutableIntStateOf(0)
    private var plannerRequest by mutableIntStateOf(0)
    private var plannerRequestedSection by mutableStateOf(SchoolSection.PLANNER)
    private var eduTarget by mutableStateOf<Pair<Long, Long>?>(null)
    private var absenceExport by mutableStateOf(false)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        // Beim Drehen oder Hell/Dunkel-Wechsel wurde dieser Aufruf schon erledigt.
        if (savedInstanceState == null) {
            if (intent?.action == NextLessonReminderScheduler.OPEN_TIMETABLE) timetableRequest++ // shortcut or tile on a cold start
            handlePlannerIntent(intent)
        }
        UiPrefs.load(this)
        val hub = SchoolHub.get(this)
        // Android hat die App während der Anmeldung im Browser beendet: dort weitermachen, wo die Anmeldung begann.
        if (savedInstanceState == null && finishSso(intent)) { plannerRequestedSection = SchoolSection.COURSES; plannerRequest++ }
        setContent {
            SchulpultTheme {
                androidx.compose.runtime.CompositionLocalProvider(LocalSchoolSession provides hub.session) { SchoolApp(hub, timetableRequest, plannerRequest, plannerRequestedSection, eduTarget, { eduTarget = null }, absenceExport) { absenceExport = false } }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == NextLessonReminderScheduler.OPEN_TIMETABLE) timetableRequest++
        handlePlannerIntent(intent)
        finishSso(intent)
    }

    private fun finishSso(intent: Intent?): Boolean {
        val link = intent?.takeIf { it.action == Intent.ACTION_VIEW && it.data?.scheme == EduvidualSso.SCHEME }?.dataString ?: return false
        SchoolHub.get(this).finishSso(link)
        return true
    }

    private fun handlePlannerIntent(intent: Intent?) {
        plannerRequestedSection = when (intent?.action) {
            PlannerReminderScheduler.OPEN_PLANNER -> SchoolSection.PLANNER
            PlannerReminderScheduler.OPEN_ABSENCES -> SchoolSection.ABSENCES
            PlannerReminderScheduler.OPEN_EDUVIDUAL -> SchoolSection.COURSES
            else -> return
        }
        eduTarget = if (plannerRequestedSection == SchoolSection.COURSES) intent?.let { i ->
            (i.getLongExtra(PlannerReminderScheduler.EXTRA_COURSE, 0) to i.getLongExtra(PlannerReminderScheduler.EXTRA_ASSIGNMENT, 0)).takeIf { it.first > 0 && it.second > 0 }
        } else null
        absenceExport = plannerRequestedSection == SchoolSection.ABSENCES && intent?.getBooleanExtra(PlannerReminderScheduler.EXTRA_EXPORT, false) == true
        plannerRequest++
    }
}

private enum class LanguageSyncStatus { UPDATED, SIGN_IN_FAILED, UPDATE_FAILED }

private fun currentWeek() = mondayOf(LocalDate.now())

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SchoolApp(hub: SchoolHub, timetableRequest: Int, plannerRequest: Int, plannerRequestedSection: SchoolSection, eduTarget: Pair<Long, Long>?, onEduTargetOpened: () -> Unit, openAbsenceExport: Boolean = false, onAbsenceExportOpened: () -> Unit = {}) {
    val context = LocalContext.current
    val configuration = LocalConfiguration.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val scope = rememberCoroutineScope()
    val notificationPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }
    var lessonNotifications by remember { mutableStateOf(LessonNotification.enabled(context)) }
    val lessonPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        LessonNotification.setEnabled(context, granted)
        lessonNotifications = granted
    }
    val preferences = remember(context) { context.getSharedPreferences("native_settings", Context.MODE_PRIVATE) }
    val reminderLeadOptions = remember { listOf(2, 5, 10, 15) }
    var reminderLead by remember {
        mutableIntStateOf(preferences.getInt("remindNextLessonLead", 5).takeIf { it in reminderLeadOptions } ?: 5)
    }
    var nextLessonReminders by remember { mutableStateOf(NextLessonReminderScheduler.enabled(context)) }
    var calendarSync by remember { mutableStateOf(DeviceCalendar.enabled(context) && DeviceCalendar.hasAccess(context)) }
    val calendarPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { grants ->
        val granted = grants.isNotEmpty() && grants.values.all { it }
        DeviceCalendar.setEnabled(context, granted)
        calendarSync = granted
    }
    val plannerKeys = remember { listOf("briefing", "exams", "homework", "todos", "excuse", "edu") }
    var plannerEnabled by remember { mutableStateOf(plannerKeys.associateWith { preferences.getBoolean("plannerReminder_$it", false) }) }
    val notifyKeys = remember { listOf("notifyCancellations", "notifySubstitutions", "notifyRoomChanges", "notifyNewExams") }
    var notifyKinds by remember { mutableStateOf(notifyKeys.associateWith { preferences.getBoolean(it, true) }) }
    var briefingMinute by remember { mutableIntStateOf(preferences.getInt("remindBriefingMinutes", 405).coerceIn(0, 1439)) }
    var eveningMinute by remember { mutableIntStateOf(preferences.getInt("remindEveningMinutes", 1080).coerceIn(0, 1439)) }
    var examDays by remember { mutableIntStateOf(preferences.getInt("remindExamDays", 1).coerceIn(1, 7)) }
    var plannerScheduled by remember { mutableIntStateOf(PlannerReminderScheduler.scheduledCount(context)) }
    var reminderTestSent by remember { mutableStateOf<Boolean?>(null) }
    fun minuteTime(value: Int): java.time.LocalTime = java.time.LocalTime.of(value / 60, value % 60)
    fun chooseReminderTime(value: Int, save: (Int) -> Unit) {
        android.app.TimePickerDialog(context, { _, hour, minute -> save(hour * 60 + minute) },
            value / 60, value % 60, android.text.format.DateFormat.is24HourFormat(context)).show()
    }
    var pendingPlannerPermission by remember { mutableStateOf<String?>(null) }
    var plannerRevision by remember { mutableIntStateOf(0) }
    var noteLesson by remember { mutableStateOf<Lesson?>(null) }
    var pickingLook by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    var gradeImports by remember { mutableIntStateOf(0) }
    val plannerPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        val key = pendingPlannerPermission
        pendingPlannerPermission = null
        if (granted && key != null) {
            preferences.edit().putBoolean("plannerReminder_$key", true).apply()
            plannerEnabled = plannerEnabled + (key to true)
        }
    }
    var handledPlannerRequest by remember { mutableIntStateOf(0) }
    var handledTimetableRequest by remember { mutableIntStateOf(0) }
    val nextLessonPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        NextLessonReminderScheduler.setEnabled(context, granted)
        nextLessonReminders = granted
    }
    var language by remember {
        val saved = preferences.getString("language", null)
        mutableStateOf(LanguageSync.Language.entries.firstOrNull { it.name == saved } ?: LanguageSync.Language.de)
    }
    val english = language == LanguageSync.Language.en ||
        (language == LanguageSync.Language.system && configuration.locales[0]?.language == "en")
    val text = Copy(english)
    val firebase = hub.firebase
    var syncUid by hub::syncUid
    val syncConnected = syncUid != null
    val syncRequests = remember { Channel<Unit>(Channel.CONFLATED) }
    var syncedRevision by remember { mutableIntStateOf(0) }
    var syncBusy by remember { mutableStateOf(false) }
    var syncStatus by remember { mutableStateOf<LanguageSyncStatus?>(null) }
    var syncNotifyBlocked by remember { mutableStateOf(false) }
    var syncEmail by remember { mutableStateOf("") }
    var syncPassword by remember { mutableStateOf("") }
    var subjectColorSource by remember { mutableStateOf(preferences.getString("subjectColorSource", null) ?: "units") }
    val vault = hub.vault
    val session = hub.session
    val profile = session?.credentials
    val keepLogin = session?.keep == true
    /** Nur für die Anmeldeseite; gespeicherte Daten bleiben beim Laden immer bedienbar. */
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    var background by remember { mutableStateOf(PlatformHooks.backgroundEnabled(context)) }
    var wearTransfer by remember { mutableStateOf(PlatformHooks.wearTransferEnabled(context)) }
    var section by rememberSaveable { mutableStateOf(SchoolSection.HOME) }
    var homeRevision by remember { mutableIntStateOf(0) }
    var promptsShown by rememberSaveable { mutableStateOf(false) }
    val homeCards = remember(preferences) { NativeHomeCards(object : NativeHomeCards.Storage {
        override fun read() = preferences.getString("homeCardsSync", null)
        override fun write(value: String) { preferences.edit().putString("homeCardsSync", value).apply() }
    }) }
    var week by rememberSaveable { mutableStateOf(currentWeek()) }
    var shownToday by rememberSaveable { mutableStateOf(currentWeek()) }
    var pulls by rememberSaveable { mutableIntStateOf(0) }
    var pulling by remember { mutableStateOf(false) }

    // ---- Alles Gezeigte kommt aus dem gemeinsamen Zwischenspeicher; geladen wird nur im Hintergrund.
    val store = hub.store
    // Höchstens viermal je Sekunde neu zeichnen, auch wenn beim Abgleich viele Teile kurz nacheinander eintreffen.
    val revision by produceState(store.revision.value, store) { store.revision.collect { value = it; delay(250) } }
    val settled by produceState(store.revision.value, store) { store.revision.collect { delay(1_500); value = store.revision.value } }
    val weekEntry = session?.let { rememberEntry(store, it.scope, SchoolSession.weekKey(week)) } ?: SchoolStore.Entry()
    val currentEntry = session?.let { rememberEntry(store, it.scope, SchoolSession.weekKey(currentWeek())) } ?: SchoolStore.Entry()
    val nextEntry = session?.let { rememberEntry(store, it.scope, SchoolSession.weekKey(currentWeek().plusWeeks(1))) } ?: SchoolStore.Entry()
    fun decoded(entry: SchoolStore.Entry) = entry.snapshot?.let { runCatching { LessonJson.decode(it.json) }.getOrNull() }.orEmpty()
    val lessons = remember(weekEntry.snapshot) { decoded(weekEntry) }
    val currentLessons = remember(currentEntry.snapshot) { decoded(currentEntry) }
    val reminderLessons = remember(currentEntry.snapshot, nextEntry.snapshot) { decoded(currentEntry) + decoded(nextEntry) }
    fun items(part: SchoolPart) = session?.items(part)
    val subjectsEntry = session?.let { rememberEntry(store, it.scope, SchoolPart.SUBJECTS.key) } ?: SchoolStore.Entry()
    LaunchedEffect(subjectColorSource, session, subjectsEntry.snapshot) {
        val colors = if (subjectColorSource == SubjectColors.WEBUNTIS) SubjectColors.of(items(SchoolPart.SUBJECTS)) else emptyMap()
        if (colors != UiPrefs.subjectColors) { UiPrefs.setSubjectColors(context, colors); PlatformHooks.refreshWidgets(context) }
    }
    val edu = session?.edu
    val coursesEntry = edu?.let { rememberEntry(store, it.scope, it.coursesKey) } ?: SchoolStore.Entry()
    val courses = remember(edu, coursesEntry.snapshot) { edu?.courses()?.value }
    var eduBusy by remember { mutableStateOf(false) }
    var eduFailed by remember { mutableStateOf(false) }
    /** Zugang abgelaufen: Anmeldeseite über den gespeicherten Kursen; verschwindet mit der neuen Verbindung. */
    var eduSignIn by remember(edu) { mutableStateOf(false) }
    var askSignOut by remember { mutableStateOf(false) }
    val profileStores = remember(session, syncUid) { profile?.let { NativeProfileStores(context, it, syncUid) } }
    val activeSyncStores by rememberUpdatedState(profileStores)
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

    fun applyLanguage(value: LanguageSync.Language) {
        language = value
        preferences.edit().putString("language", value.name).apply()
        PlatformHooks.refreshWidgets(context)
    }

    fun requestSync() {
        if (syncUid != null) syncRequests.trySend(Unit)
    }

    LaunchedEffect(firebase) {
        for (request in syncRequests) {
            val user = syncUid ?: continue
            val stores = activeSyncStores
            syncBusy = true
            syncStatus = null
            try {
                val sentLanguage = language
                val syncedLanguage = firebase.sync(sentLanguage)
                if (language == sentLanguage) applyLanguage(syncedLanguage)
                if (homeCards.applyMerged(firebase.syncProfile(user, "settings", homeCards.entries(), NativeHomeCards::accepts))) homeRevision++
                val active = profile?.let { NativeProfileSync.profileId(it.server, it.school, it.username) }
                val settingsLocal = NativeSettingsSync.local(preferences.all + mapOf("remindNextLesson" to NextLessonReminderScheduler.enabled(context), "liveLesson" to LessonNotification.enabled(context)), active)
                val settingsSent = NativeSettingsSync.prepare(settingsLocal, NativeSettingsSync.decode(preferences.getString("settingsSyncEntries", null)), System.currentTimeMillis())
                val settingsMerged = firebase.syncProfile(user, "settings", settingsSent, NativeSettingsSync::accepts)
                val canNotify = Build.VERSION.SDK_INT < 33 || androidx.core.content.ContextCompat.checkSelfPermission(context, android.Manifest.permission.POST_NOTIFICATIONS) == android.content.pm.PackageManager.PERMISSION_GRANTED
                val settingsResult = NativeSettingsSync.apply(settingsMerged, settingsSent, settingsLocal, active, canNotify)
                preferences.edit().also { edit ->
                    settingsResult.writes.filterKeys { it !in NativeSettingsSync.LOCAL_SWITCHES }.forEach { (k, v) -> when (v) { is Boolean -> edit.putBoolean(k, v); is Int -> edit.putInt(k, v); is String -> edit.putString(k, v) } }
                    edit.putString("settingsSyncEntries", NativeSettingsSync.encode(settingsResult.entries))
                }.apply()
                (settingsResult.writes["look"] as? String)?.let { UiPrefs.setLook(context, Look.of(it)); PlatformHooks.lookChanged(context) }
                (settingsResult.writes["subjectColorSource"] as? String)?.let { subjectColorSource = it }
                (settingsResult.writes["remindNextLesson"] as? Boolean)?.let { NextLessonReminderScheduler.setEnabled(context, it); nextLessonReminders = it }
                (settingsResult.writes["liveLesson"] as? Boolean)?.let { LessonNotification.setEnabled(context, it); lessonNotifications = it }
                syncNotifyBlocked = settingsResult.blocked
                if (settingsResult.writes.isNotEmpty()) {
                    plannerEnabled = plannerKeys.associateWith { preferences.getBoolean("plannerReminder_$it", false) }
                    briefingMinute = preferences.getInt("remindBriefingMinutes", 405).coerceIn(0, 1439)
                    eveningMinute = preferences.getInt("remindEveningMinutes", 1080).coerceIn(0, 1439)
                    examDays = preferences.getInt("remindExamDays", 1).coerceIn(1, 7)
                    reminderLead = preferences.getInt("remindNextLessonLead", 5).takeIf { it in reminderLeadOptions } ?: reminderLead
                    notifyKinds = notifyKeys.associateWith { preferences.getBoolean(it, true) }
                    plannerRevision++
                }
                if (stores != null && activeSyncStores === stores && syncUid == user) {
                    val snapshot = stores.prepare()
                    val merged = firebase.syncProfile(user, stores.profileId, snapshot.entries)
                    if (activeSyncStores === stores && syncUid == user && stores.finish(snapshot, merged)) {
                        syncedRevision++
                        plannerRevision++
                    }
                }
                syncStatus = LanguageSyncStatus.UPDATED
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                syncStatus = LanguageSyncStatus.UPDATE_FAILED
            } finally {
                syncBusy = false
            }
        }
    }

    LaunchedEffect(syncUid, activeSyncStores) { requestSync() }

    fun changeLanguage(value: LanguageSync.Language) {
        applyLanguage(value)
        requestSync()
    }

    val selectedWeek by rememberUpdatedState(week)
    DisposableEffect(lifecycle, hub) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) {
                requestSync()
                // Neue Woche seit dem letzten Mal: nicht auf der alten stehen bleiben.
                if (shownToday != currentWeek()) { shownToday = currentWeek(); week = currentWeek() }
                hub.sync(selectedWeek)
            }
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }

    LaunchedEffect(session, week) { session?.week(week) }

    fun refreshNow() { hub.sync(week, force = true) }
    fun pull() {
        pulls++
        pulling = true
        scope.launch { try { hub.sync(week, force = true)?.join() } finally { pulling = false } }
    }

    var savedProfiles by remember { mutableStateOf(vault.loadBook()) }
    var addingProfile by rememberSaveable { mutableStateOf(false) }
    var setupStep by rememberSaveable { mutableIntStateOf(0) } // 1 = Eduvidual, 2 = Schulpult-Konto (beide optional), 3 = Fertig
    var profileToRemove by remember { mutableStateOf<Credentials?>(null) }

    /** Öffnet ein Profil mit seinem gespeicherten Stand. Erinnerungen, Mitteilung, Widget und Uhr des vorigen dürfen nicht bleiben. */
    fun openProfile(credentials: Credentials, keep: Boolean, repository: SchoolRepository? = null) {
        val changed = profile?.let { ProfileBook.idOf(it) } != ProfileBook.idOf(credentials)
        if (changed) {
            PlannerReminderScheduler.clear(context)
            NextLessonReminderScheduler.clear(context)
            LessonNotification.clear(context)
            PlatformHooks.clearTimetable(context)
            plannerScheduled = 0
            week = currentWeek()
            section = SchoolSection.HOME
            promptsShown = false
        }
        val book = vault.loadBook()
        vault.saveBook(if (keep) book.add(credentials) else book.remove(ProfileBook.idOf(credentials)))
        savedProfiles = vault.loadBook()
        hub.open(credentials, keep, repository)
        addingProfile = false
        eduFailed = false
        plannerRevision++ // re-plan reminders for the new profile right away
        scope.launch {
            if (changed) try { PlatformHooks.clearWearTimetable(context) } catch (c: CancellationException) { throw c } catch (_: Exception) { /* no watch */ }
            hub.session?.let { hub.publish(it) }
            // Erzwungen, damit die Uhr einen neueren Stand bekommt als die eben geleerte Ansicht.
            hub.sync(currentWeek(), force = changed)
        }
    }

    suspend fun authenticate(credentials: Credentials, rememberLogin: Boolean): Boolean {
        return try {
            val repository = SchoolRepository(credentials)
            repository.login()
            openProfile(credentials, rememberLogin, repository)
            true
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: LoginRejected) {
            error = text("Anmeldung fehlgeschlagen. Prüfe Benutzername und Passwort.", "Sign-in failed. Check your username and password.")
            false
        } catch (_: Exception) {
            error = text("Anmeldung fehlgeschlagen. Prüfe deine Verbindung.", "Sign-in failed. Check your connection.")
            false
        } finally {
            busy = false
        }
    }

    fun connectEduvidual(username: String, password: String, keep: Boolean) {
        eduBusy = true
        eduFailed = false
        scope.launch {
            try { hub.connectEdu(username, password, keep) }
            catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { eduFailed = true }
            finally { eduBusy = false }
        }
    }

    fun browserSignIn(keep: Boolean) {
        eduFailed = false
        hub.startSso(keep)?.let { if (!openWeb(context, it)) eduFailed = true }
    }

    LaunchedEffect(lessonNotifications, session, currentLessons, currentEntry.snapshot != null, english) {
        if (!lessonNotifications || session == null || currentEntry.snapshot == null) LessonNotification.clear(context)
        else while (isActive) delay(LessonNotification.update(context, currentLessons, english))
    }

    LaunchedEffect(nextLessonReminders, session, english, reminderLead, reminderLessons, currentEntry.snapshot?.at, plannerRevision) { // „at“: am neuen Tag auch bei gleichem Plan neu planen
        // Ohne gespeicherten Plan bleibt die bisherige Planung der Erinnerungen bestehen.
        if (!nextLessonReminders || profile == null || currentEntry.snapshot == null) return@LaunchedEffect
        val today = LocalDate.now()
        val days = setOf(today, today.plusDays(1)).map { it.format(DateTimeFormatter.BASIC_ISO_DATE).toInt() }
        NextLessonReminderScheduler.reschedule(context, reminderLessons.filter { it.date in days }, english, reminderLead, profile)
    }

    LaunchedEffect(plannerEnabled, session, edu, profileStores, english, settled, plannerRevision, briefingMinute, eveningMinute, examDays) {
        if (session == null || profile == null) return@LaunchedEffect
        if (plannerEnabled.values.none { it }) {
            PlannerReminderScheduler.clear(context)
            plannerScheduled = 0
            return@LaunchedEffect
        }
        try {
            if (currentEntry.snapshot == null) return@LaunchedEffect
            val id = ProfileBook.idOf(profile)
            val settings = PlannerReminders.Settings(
                briefing = plannerEnabled["briefing"] == true, exams = plannerEnabled["exams"] == true,
                homework = plannerEnabled["homework"] == true, todos = plannerEnabled["todos"] == true,
                briefingTime = minuteTime(briefingMinute), eveningTime = minuteTime(eveningMinute), examDays = examDays.toLong(),
                excuse = plannerEnabled["excuse"] == true, edu = plannerEnabled["edu"] == true,
                excuseDays = preferences.getInt("excuseDeadlineDays:$id", 7).coerceIn(1, 60).toLong(),
            )
            val input = PlannerReminderInput.build(java.time.ZonedDateTime.now(), english, settings, reminderLessons,
                items(SchoolPart.EXAMS), items(SchoolPart.HOMEWORK),
                profileStores?.planner?.snapshot() ?: return@LaunchedEffect,
                items(SchoolPart.ABSENCES),
                eduDue = edu?.let { saved -> WearExtras.openDeadlines(saved, Instant.now()).map { PlannerReminders.EduDue(it.id, it.course, it.title, it.at, it.courseId) } }.orEmpty())
            PlannerReminderScheduler.reschedule(context, input, profile)
            plannerScheduled = PlannerReminderScheduler.scheduledCount(context)
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            // Preserve the last successful plan when refresh fails.
        }
    }

    // Schulpult's own device calendar (only with the switch and the calendar permission); never blocks a refresh.
    LaunchedEffect(calendarSync, session, edu, english, settled) {
        if (!calendarSync || session == null || profile == null || reminderLessons.isEmpty()) return@LaunchedEffect
        val id = ProfileBook.idOf(profile)
        val lessonsNow = reminderLessons
        val deadlines = edu?.let { WearExtras.openDeadlines(it, Instant.now()) }.orEmpty()
        val exams = items(SchoolPart.EXAMS)
        val homework = items(SchoolPart.HOMEWORK)
        withContext(kotlinx.coroutines.Dispatchers.IO) {
            val wanted = CalendarSync.desired(Instant.now(), !english, lessonsNow, exams, homework, deadlines)
            DeviceCalendar.sync(context, id, wanted, lessonsNow.map { it.date }.toSet(), !english)
        }
    }

    LaunchedEffect(section) { if (section != SchoolSection.COURSES && eduTarget != null) onEduTargetOpened() }

    LaunchedEffect(plannerRequest) {
        if (plannerRequest != handledPlannerRequest) {
            handledPlannerRequest = plannerRequest
            section = plannerRequestedSection
        }
    }

    LaunchedEffect(timetableRequest) {
        if (timetableRequest == handledTimetableRequest) return@LaunchedEffect
        handledTimetableRequest = timetableRequest
        section = SchoolSection.TIMETABLE
        week = currentWeek()
    }

    val wideLayout = configuration.screenWidthDp >= WIDE_DP
    val unread = remember(revision, session, edu) { session?.let { it.unreadMessages() + it.unreadTalks() } ?: 0 }
    // Bereiche, die nicht jede Schule hat, erscheinen erst nach einer gültigen Antwort.
    val hidden = remember(revision, session) {
        fun open(key: String) = session != null && store.peek(session.scope, key) != null && !session.forbidden(key)
        setOfNotNull(SchoolSection.OFFICE.takeUnless { open(UntisResource.officeClasses.key) }, SchoolSection.SERVICES.takeUnless { open("classServices") || open("exemptions") })
    }
    fun signOut() {
        // Erst das Konto vergessen, dann löschen: Ein laufender Hintergrundabgleich veröffentlicht dann nichts mehr.
        profile?.let { vault.saveBook(vault.loadBook().remove(ProfileBook.idOf(it))) }
        hub.close()
        week = currentWeek()
        savedProfiles = vault.loadBook()
        addingProfile = false
        LessonNotification.setEnabled(context, false)
        lessonNotifications = false
        NextLessonReminderScheduler.setEnabled(context, false)
        nextLessonReminders = false
        PlannerReminderScheduler.clear(context)
        plannerScheduled = 0
        reminderTestSent = null
        pendingPlannerPermission = null
        plannerEnabled = plannerKeys.associateWith { false }
        preferences.edit().also { edit -> plannerKeys.forEach { edit.remove("plannerReminder_$it") } }.apply()
        PlatformHooks.cancelSync(context)
        DeviceCalendar.setEnabled(context, false)
        calendarSync = false
        scope.launch(kotlinx.coroutines.Dispatchers.IO) { DeviceCalendar.remove(context) }
        PlatformHooks.clearTimetable(context)
        background = false
        section = SchoolSection.HOME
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
    }

    Surface(Modifier.fillMaxSize(), color = sp.canvas) {
        val picker = pickerMode(UiPrefs.lookChosen, session != null, pickingLook)
        if (picker != PickerMode.NONE) {
            // Erster Start: vor der Schulsuche. Nach dem Update einmal und schließbar; dann gilt der bisherige Stand, also der Linienplan.
            val close = { pickingLook = false; UiPrefs.setLookChosen(context) }
            LookPicker(text, UiPrefs.look, if (picker == PickerMode.FIRST_START) ({ changeLanguage(if (english) LanguageSync.Language.de else LanguageSync.Language.en) }) else null, close.takeIf { picker == PickerMode.CLOSABLE }) { look ->
                UiPrefs.setLook(context, look)
                close()
                scope.launch { PlatformHooks.lookChanged(context) }
                requestSync()
            }
        } else if (session == null || addingProfile) {
            val wasAdding = addingProfile
            LoginFlow(text, busy, error, if (addingProfile) ({ addingProfile = false; error = "" }) else null, { changeLanguage(if (english) LanguageSync.Language.de else LanguageSync.Language.en) }) { credential, persist ->
                busy = true
                error = ""
                scope.launch {
                    val ok = authenticate(credential, persist)
                    if (ok && !wasAdding) setupStep = 1
                }
            }
        } else if (setupStep == 1 && edu == null) {
            EduvidualStep(text, eduBusy || hub.ssoBusy, eduFailed || hub.ssoFailed, ::connectEduvidual, { setupStep = 2 }, canRemember = keepLogin, onBrowser = ::browserSignIn)
        } else if (setupStep in 1..2 && !syncConnected) {
            AccountStep(text, syncBusy, syncStatus == LanguageSyncStatus.SIGN_IN_FAILED, syncEmail, { syncEmail = it }, syncPassword, { syncPassword = it }, onConnect = {
                syncBusy = true
                syncStatus = null
                scope.launch {
                    try {
                        applyLanguage(firebase.connect(syncEmail, syncPassword, language))
                        syncUid = firebase.userId()
                        syncStatus = LanguageSyncStatus.UPDATED
                        setupStep = 3
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (_: Exception) {
                        syncStatus = LanguageSyncStatus.SIGN_IN_FAILED
                    } finally {
                        syncBusy = false
                        syncPassword = ""
                    }
                }
            }, onSkip = { setupStep = 3; syncPassword = "" })
        } else if (setupStep in 1..3) {
            OnboardingDoneStep(text, profile?.username.orEmpty(), profile?.school.orEmpty(), edu != null, syncConnected) {
                setupStep = 0
            }
        } else {
            androidx.activity.compose.BackHandler(enabled = section != SchoolSection.HOME) {
                section = if (!wideLayout && section in moreSections && section != SchoolSection.MORE) SchoolSection.MORE else SchoolSection.HOME
            }
            AppShell(wideLayout, section, text, unread, initialsOf(profile?.username.orEmpty()), hidden, { section = it }) {
                val rejected = remember(revision, session) { session.repository.loginRejected }
                val notice = error.isNotEmpty() || rejected
                // Steht ein Hinweis über dem Kopf, hält er den Abstand zur Statusleiste.
                val content: @Composable () -> Unit = { Column(Modifier.fillMaxSize().then(if (notice) Modifier.background(sp.header).statusBarsPadding() else Modifier)) {
                    if (error.isNotEmpty()) Banner(error, error = true, modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp))
                    if (rejected) Banner(
                        text("WebUntis hat die Anmeldung abgelehnt. Du siehst den gespeicherten Stand.", "WebUntis rejected the sign-in. You are seeing saved data."),
                        error = true, modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
                    ) { TextButton({ error = ""; addingProfile = true }) { Text(text("Neu anmelden", "Sign in again"), color = sp.accent) } }
                    // Prüfungsfragen einmal pro Start, sobald Stundenplan und Notenbuch bereit sind.
                    val promptStore = profileStores?.book
                    val pendingQuestions = remember(promptStore, lessons, reminderLessons, homeRevision, gradeImports, syncedRevision) {
                        promptStore?.let { NativeGradeImport.pending(it.entries(), lessons + reminderLessons, java.time.LocalDateTime.now()).size } ?: 0
                    }
                    val questionsOn = homeCards.gradePromptsEnabled()
                    if (promptStore != null && !promptsShown && homeRevision >= 0 && questionsOn) {
                        if (pendingQuestions > 0) NativeGradePromptDialog(promptStore, lessons + reminderLessons, english, ::requestSync) { promptsShown = true; gradeImports++ }
                        else if (lessons.isNotEmpty()) LaunchedEffect(Unit) { promptsShown = true }
                    }
                    when (section) {
                        SchoolSection.HOME -> {
                        val home = remember(lessons, reminderLessons, revision, plannerRevision, profileStores, courses, edu, english) {
                        val base = NativeHome.build(
                            lessons + reminderLessons, items(SchoolPart.EXAMS), items(SchoolPart.HOMEWORK),
                            profileStores?.planner?.snapshot()?.optJSONArray("homeworkDone")?.let { a -> (0 until a.length()).map { a.optString(it) }.toSet() }.orEmpty(),
                            java.time.LocalDateTime.now(), english,
                            news = items(SchoolPart.NEWS), holidays = items(SchoolPart.HOLIDAYS), messages = items(SchoolPart.MESSAGES),
                        )
                        val absLines = profile?.let { p ->
                            val max = preferences.getInt("absenceThresholdHours:${ProfileBook.idOf(p)}", 32)
                            val basis = ModuleSnapshots.read(store, session.scope, "absence_calendar")?.optJSONArray("items")?.optJSONObject(0)
                            WearExtras.absenceJson(items(SchoolPart.ABSENCES), basis, max, LocalDate.now())?.let { abs ->
                                val h = abs.optInt("h")
                                listOf(text("Unentschuldigt: $h / $max Std.", "Unexcused: $h / $max periods"))
                            }
                        }
                        val eduLines = edu?.let { saved ->
                            val open = WearExtras.openDeadlines(saved, Instant.now())
                            if (open.isEmpty()) listOf(text("Keine offenen Abgaben.", "No open deadlines."))
                            else open.take(3).map { "${it.course}: ${it.title}" }
                        }
                        base + listOfNotNull(absLines?.let { "absences" to it }, eduLines?.let { "eduvidual" to it }).toMap()
                    }
                        // Welche Karte schon Daten hat: Vorher steht dort nie „Keine …“.
                        val states = remember(revision, session, edu, currentEntry) {
                            fun part(part: SchoolPart) = store.state(session.scope, part.key).value.state
                            mapOf("now" to currentEntry.state, "day" to currentEntry.state, "changes" to currentEntry.state, "exams" to part(SchoolPart.EXAMS), "homework" to part(SchoolPart.HOMEWORK),
                                "news" to part(SchoolPart.NEWS), "holidays" to part(SchoolPart.HOLIDAYS), "messages" to part(SchoolPart.MESSAGES), "absences" to part(SchoolPart.ABSENCES)) +
                                (edu?.let { mapOf("eduvidual" to session.deadlineState(it)) }.orEmpty())
                        }
                            NativeHomeScreen(
                                homeCards, home, lessons + reminderLessons, text, wideLayout, homeRevision, profile?.username.orEmpty(),
                                stand = standText(currentEntry.snapshot?.at, text).orEmpty(),
                                questions = if (questionsOn && promptsShown) pendingQuestions else 0, states = states,
                                onOpen = { target -> section = when (target) { "courses" -> SchoolSection.COURSES; "absences" -> SchoolSection.ABSENCES; "messages" -> SchoolSection.MESSAGES; else -> SchoolSection.TIMETABLE } },
                                onSearch = { section = SchoolSection.SEARCH }, onRefresh = ::refreshNow, onQuestions = { promptsShown = false },
                                onProfile = { section = SchoolSection.SETTINGS }, onChanged = ::requestSync,
                                onCalendar = { lesson -> if (!exportLesson(context, lesson)) error = text("Kalender konnte nicht geöffnet werden.", "Could not open the calendar.") },
                                hasNote = { lesson -> plannerRevision >= 0 && profileStores?.planner?.noteFor(NativeNotes.lesson(lesson))?.isNotEmpty() == true },
                                onNote = if (profileStores != null) ({ lesson -> noteLesson = lesson }) else null,
                            )
                        }
                        SchoolSection.SEARCH -> {
                            profileStores?.let { stores ->
                        val sources = remember(stores, lessons, courses, plannerRevision, syncedRevision, revision, english) {
                            NativeSearch.Sources(
                                todos = stores.planner.tasks().map { NativeSearch.Todo(it.optString("id"), it.optString("title"), it.optString("subject"), it.optString("note"), it.optBoolean("done")) },
                                lessons = lessons, courses = courses.orEmpty(), notes = stores.planner.notes().filterKeys(NativeNotes::isNote), grades = stores.book.entries(),
                                exams = NativeStudyPlan.exams(items(SchoolPart.EXAMS)),
                                homework = items(SchoolPart.HOMEWORK)?.let { a -> (0 until a.length()).mapNotNull { a.optJSONObject(it) } }.orEmpty(),
                                messages = items(SchoolPart.MESSAGES)?.let { a -> (0 until a.length()).mapNotNull { a.optJSONObject(it) } }.orEmpty(),
                                shortcuts = listOf(
                                    NativeSearch.Shortcut(text("Stundenplan", "Timetable"), "timetable"), NativeSearch.Shortcut("Eduvidual", "courses"),
                                    NativeSearch.Shortcut(text("Planer", "Planner"), "planner", "aufgaben tasks notizen notes"),
                                    NativeSearch.Shortcut(text("Noten", "Grades"), "grades", "notenverlauf csv schluessel"),
                                    NativeSearch.Shortcut(text("Fehlzeiten", "Absences"), "absences", "entschuldigung"),
                                ),
                            )
                        }
                        NativeSearchScreen(sources, english, session = session, wide = wideLayout, refreshKey = pulls) { hit ->
                            section = when (hit.target) {
                                "courses" -> SchoolSection.COURSES; "planner" -> SchoolSection.PLANNER
                                "grades" -> SchoolSection.GRADES; "absences" -> SchoolSection.ABSENCES; "messages" -> SchoolSection.MESSAGES; "home" -> SchoolSection.HOME; else -> SchoolSection.TIMETABLE
                            }
                            val day = hit.date?.let { runCatching { LocalDate.parse(it.toString(), java.time.format.DateTimeFormatter.BASIC_ISO_DATE) }.getOrNull() }
                            if (day != null && section == SchoolSection.TIMETABLE) {
                                week = mondayOf(day)
                            }
                        }
                    }
                        }
                        SchoolSection.PLANNER -> {
                            profileStores?.let { stores ->
                        val examRows = remember(revision, session) { NativeStudyPlan.exams(items(SchoolPart.EXAMS)) }
                        val classbookRows = remember(revision, session) { NativeStudyPlan.classbook(items(SchoolPart.CLASSREG)) }
                        val materialRows = remember(courses, edu, revision) { courses.orEmpty().map { it to edu?.activities(EduvidualList.MATERIALS, it.id)?.value.orEmpty() } }
                        NativePlannerScreen(
                            stores.planner, english, syncedRevision, lessons,
                            exams = examRows, classbook = classbookRows, materials = materialRows,
                            subjectNames = (lessons + reminderLessons).filter { it.subject.isNotBlank() && it.longName.isNotBlank() }.associate { it.subject.uppercase() to it.longName },
                            homework = remember(revision, session) { items(SchoolPart.HOMEWORK) },
                            book = stores.book,
                            edu = remember(courses, edu, revision) {
                                courses.orEmpty().flatMap { c ->
                                    edu?.activities(EduvidualList.ASSIGNMENTS, c.id)?.value.orEmpty().map { a ->
                                        NativeHomework.Edu(a.id, c.title, a.title, a.at?.let { java.time.LocalDateTime.ofInstant(it, java.time.ZoneId.systemDefault()) },
                                            edu?.submission(a.id)?.value?.state in setOf("submitted"))
                                    }
                                }
                            },
                            eduConnected = edu != null, onOpenEdu = { section = SchoolSection.COURSES },
                        ) { plannerRevision++; requestSync() }
                    }
                        }
                        SchoolSection.GRADES -> {
                            profileStores?.let { stores ->
                        // Notenimport und Prüfungsfragen aus dem gespeicherten WebUntis-Stand, auch offline.
                        LaunchedEffect(stores, settled, section) {
                            val upcoming = items(SchoolPart.EXAMS)
                            val year = items(SchoolPart.EXAMS_YEAR)
                            val exams = org.json.JSONArray().also { all -> listOfNotNull(year, upcoming).forEach { a -> for (i in 0 until a.length()) all.put(a.get(i)) } }
                            val names = (lessons + reminderLessons).filter { it.subject.isNotBlank() && it.longName.isNotBlank() }.associate { it.subject.uppercase() to it.longName }
                            val changes = NativeGradeImport.changes(stores.book, exams, items(SchoolPart.GRADES), java.time.LocalDateTime.now(), names)
                            if (changes.isNotEmpty() && runCatching { stores.book.upsertAll(changes) }.isSuccess) { gradeImports++; requestSync() }
                        }
                        NativeGradeBookScreen(stores.book, english, syncedRevision + gradeImports, ::requestSync, lessons + reminderLessons, homeCards.gradePromptsEnabled())
                    }
                        }
                        SchoolSection.MESSAGES -> NativeMessagesScreen(hub, session, english, wideLayout, pulls)
                        SchoolSection.OFFICE -> OfficeHoursScreen(session, text, pulls)
                        SchoolSection.SERVICES -> ServicesScreen(session, text, pulls)
                        SchoolSection.ABSENCES -> NativeAbsenceScreen(session, english, openAbsenceExport, onAbsenceExportOpened) { plannerRevision++; requestSync() }
                        SchoolSection.COURSES -> {
                            androidx.activity.compose.BackHandler(eduSignIn) { eduSignIn = false }
                            if (edu == null || eduSignIn) EduvidualStep(text, eduBusy || hub.ssoBusy, eduFailed || hub.ssoFailed, ::connectEduvidual, null, canRemember = keepLogin, onBrowser = ::browserSignIn)
                            else EduvidualScreen(hub, session, edu, english, pulls, onDisconnect = hub::disconnectEdu, onSignIn = { eduSignIn = true }, openAssignment = eduTarget, onAssignmentOpened = onEduTargetOpened)
                        }
                        SchoolSection.MORE -> MoreScreen(text, unread, profile?.username.orEmpty(), profile?.school.orEmpty(), hidden) { section = it }
                        SchoolSection.TIMETABLE -> {
                            TimetableScreen(
                                text, wideLayout, week, lessons, weekEntry,
                                onWeek = { week = it; error = "" },
                                onToday = { week = currentWeek(); error = "" },
                                onRetry = ::refreshNow,
                                onExportWeek = {
                                    try {
                                        pendingIcs = WeekIcsExport.build(lessons)
                                        saveWeek.launch("schulpult-$week.ics")
                                    } catch (_: Exception) {
                                        pendingIcs = null
                                        error = text("Kalenderdatei konnte nicht erstellt werden.", "Could not create the calendar file.")
                                    }
                                },
                                onCalendar = { lesson -> if (!exportLesson(context, lesson)) error = text("Kalender konnte nicht geöffnet werden.", "Could not open the calendar.") },
                                hasNote = { lesson -> plannerRevision >= 0 && profileStores?.planner?.noteFor(NativeNotes.lesson(lesson))?.isNotEmpty() == true },
                                onNote = if (profileStores != null) ({ lesson -> noteLesson = lesson }) else null,
                            )
                        }
                    SchoolSection.SETTINGS -> Column(Modifier.fillMaxSize()) {
                        ScreenHeader(text("Einstellungen", "Settings"))
                        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(sp.page(top = 12.dp)).widthIn(max = 760.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            SettingsGroup(text("Profil", "Profile")) {
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                    Avatar(initialsOf(profile?.username.orEmpty()), 48.dp)
                                    Column(Modifier.weight(1f)) {
                                        Text(profile?.username.orEmpty(), fontWeight = FontWeight.Bold, color = sp.text1)
                                        Text(profile?.school.orEmpty(), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                    }
                                    SoftButton(text("Abmelden", "Sign out"), { askSignOut = true }, contentColor = sp.cancelled)
                                }
                                savedProfiles.profiles.filter { ProfileBook.idOf(it) != profile?.let { p -> ProfileBook.idOf(p) } }.forEach { saved ->
                                    HorizontalDivider(color = sp.border)
                                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        Column(Modifier.weight(1f)) {
                                            Text(saved.username, color = sp.text1, fontWeight = FontWeight.Medium)
                                            Text(saved.school, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                        }
                                        SoftButton(text("Wechseln", "Switch"), { error = ""; openProfile(saved, keep = true) })
                                        SoftButton(text("Entfernen", "Remove"), { profileToRemove = saved }, contentColor = sp.cancelled)
                                    }
                                }
                                HorizontalDivider(color = sp.border)
                                SoftButton(text("Profil hinzufügen", "Add profile"), { error = ""; addingProfile = true }, icon = Ico.add)
                            }
                            SettingsGroup(text("Aussehen", "Appearance")) {
                                LookSetting(text) { pickingLook = true }
                                Text(text("Fächerfarben", "Subject colours"), Modifier.padding(top = 6.dp), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    listOf("units" to "Schulpult", SubjectColors.WEBUNTIS to "WebUntis").forEach { (id, name) ->
                                        Pill(name, subjectColorSource == id, { subjectColorSource = id; preferences.edit().putString("subjectColorSource", id).apply(); requestSync() })
                                    }
                                }
                                Text(text("Hell oder dunkel", "Light or dark"), Modifier.padding(top = 6.dp), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    ThemeMode.entries.forEach { mode ->
                                        Pill(when (mode) { ThemeMode.SYSTEM -> "System"; ThemeMode.LIGHT -> text("Hell", "Light"); ThemeMode.DARK -> text("Dunkel", "Dark"); ThemeMode.AMOLED -> "AMOLED" }, UiPrefs.mode == mode, { UiPrefs.setMode(context, mode); PlatformHooks.refreshWidgets(context) })
                                    }
                                }
                                Text(text("Sprache", "Language"), Modifier.padding(top = 6.dp), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    LanguageSync.Language.entries.forEach { option ->
                                        Pill(when (option) { LanguageSync.Language.de -> "Deutsch"; LanguageSync.Language.en -> "English"; LanguageSync.Language.system -> "System" }, language == option, { if (!syncBusy) changeLanguage(option) })
                                    }
                                }
                                FontLicenses(text)
                            }
                            SettingsGroup(text("Benachrichtigungen", "Notifications")) {
                                SwitchRow(text("Aktuelle Stunde anzeigen", "Show current lesson"), text("Nur während die App läuft; endet automatisch.", "Only while the app is running; ends automatically."), lessonNotifications) { enabled ->
                                    if (enabled && Build.VERSION.SDK_INT >= 33) lessonPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                                    else { LessonNotification.setEnabled(context, enabled); lessonNotifications = enabled; requestSync() }
                                }
                                SwitchRow(text("Vor der nächsten Stunde erinnern", "Remind me before class"), null, nextLessonReminders) { enabled ->
                                    if (enabled && Build.VERSION.SDK_INT >= 33) nextLessonPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                                    else { NextLessonReminderScheduler.setEnabled(context, enabled); nextLessonReminders = enabled; requestSync() }
                                }
                                if (nextLessonReminders) Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    for (minutes in reminderLeadOptions) Pill(text("$minutes Min.", "$minutes min"), reminderLead == minutes, {
                                        reminderLead = minutes
                                        preferences.edit().putInt("remindNextLessonLead", minutes).apply(); requestSync()
                                    })
                                }
                                if (keepLogin) {
                                    SwitchRow(text("Hintergrundabgleich", "Background sync"), null, background) { enabled ->
                                        background = enabled
                                        if (enabled) {
                                            PlatformHooks.scheduleSync(context)
                                            if (Build.VERSION.SDK_INT >= 33) notificationPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                                        } else PlatformHooks.cancelSync(context)
                                    }
                                    if (background) {
                                        val kindLabels = listOf(text("Entfall", "Cancellations"), text("Supplierungen", "Substitutions"), text("Raumänderungen", "Room changes"), text("Neue Prüfungen", "New exams"))
                                        notifyKeys.forEachIndexed { index, key ->
                                            SwitchRow(text("Benachrichtigen: ", "Notify: ") + kindLabels[index], null, notifyKinds[key] == true) { enabled ->
                                                preferences.edit().putBoolean(key, enabled).apply()
                                                notifyKinds = notifyKinds + (key to enabled)
                                                requestSync()
                                            }
                                        }
                                    }
                                }
                            }
                            SettingsGroup(text("Planer-Erinnerungen", "Planner reminders")) {
                                val plannerLabels = listOf(
                                    text("Tagesübersicht", "Daily briefing"), text("Prüfungen", "Exams"),
                                    text("Hausaufgaben", "Homework"), text("Aufgaben", "Tasks"), text("Entschuldigungsfrist", "Excuse deadline"), text("Eduvidual-Abgaben", "Eduvidual deadlines"),
                                )
                                plannerKeys.forEachIndexed { index, key ->
                                    SwitchRow(plannerLabels[index], null, plannerEnabled[key] == true) { enabled ->
                                        if (enabled && Build.VERSION.SDK_INT >= 33 &&
                                            androidx.core.content.ContextCompat.checkSelfPermission(context, android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                                            pendingPlannerPermission = key
                                            plannerPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                                        } else {
                                            preferences.edit().putBoolean("plannerReminder_$key", enabled).apply(); requestSync()
                                            if (!enabled) PlannerReminderScheduler.clear(context)
                                            plannerEnabled = plannerEnabled + (key to enabled)
                                        }
                                    }
                                }
                                if (plannerEnabled["briefing"] == true) {
                                    Row(
                                        Modifier
                                            .fillMaxWidth()
                                            .clip(sp.controlShape)
                                            .background(sp.nested)
                                            .clickable {
                                                chooseReminderTime(briefingMinute) { value ->
                                                    briefingMinute = value
                                                    preferences.edit().putInt("remindBriefingMinutes", value).apply(); requestSync()
                                                }
                                            }
                                            .padding(horizontal = 12.dp, vertical = 10.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                                    ) {
                                        IconBadge(Ico.schedule, sp.accent, 36.dp)
                                        Text(text("Morgenübersicht", "Morning briefing"), Modifier.weight(1f), color = sp.text1, fontWeight = FontWeight.Medium)
                                        StatusPill("${minuteTime(briefingMinute)}", sp.accent)
                                        Icon(Ico.next, null, tint = sp.text2)
                                    }
                                }
                                if (plannerEnabled["homework"] == true || plannerEnabled["exams"] == true || plannerEnabled["excuse"] == true || plannerEnabled["edu"] == true) {
                                    Row(
                                        Modifier
                                            .fillMaxWidth()
                                            .clip(sp.controlShape)
                                            .background(sp.nested)
                                            .clickable {
                                                chooseReminderTime(eveningMinute) { value ->
                                                    eveningMinute = value
                                                    preferences.edit().putInt("remindEveningMinutes", value).apply(); requestSync()
                                                }
                                            }
                                            .padding(horizontal = 12.dp, vertical = 10.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                                    ) {
                                        IconBadge(Ico.schedule, sp.accent, 36.dp)
                                        Text(text("Erinnerungszeit am Abend", "Evening reminder time"), Modifier.weight(1f), color = sp.text1, fontWeight = FontWeight.Medium)
                                        StatusPill("${minuteTime(eveningMinute)}", sp.accent)
                                        Icon(Ico.next, null, tint = sp.text2)
                                    }
                                }
                                if (plannerEnabled["exams"] == true) {
                                    Text(text("Vorlauf für Prüfungen", "Advance notice for exams"), color = sp.text1, style = MaterialTheme.typography.titleSmall)
                                    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        for (days in listOf(1, 2, 3, 5, 7)) Pill(if (days == 1) text("1 Tag", "1 day") else text("$days Tage", "$days days"), examDays == days, {
                                            examDays = days
                                            preferences.edit().putInt("remindExamDays", days).apply(); requestSync()
                                        })
                                    }
                                }
                                Text(text("Geplante Planererinnerungen", "Scheduled planner reminders") + " · $plannerScheduled", color = sp.text2, style = MaterialTheme.typography.bodySmall)
                                SoftButton(text("Test-Erinnerung senden", "Send test reminder"), { reminderTestSent = PlannerReminderScheduler.sendTest(context, english) }, icon = Ico.notifications)
                                if (reminderTestSent == false) Text(text("Mitteilungen müssen in Android erlaubt sein.", "Android notifications must be enabled."), color = sp.cancelled, style = MaterialTheme.typography.bodySmall)
                            }
                            SettingsGroup(text("Geräte & Kalender", "Devices & calendar")) {
                                SwitchRow(text("Nach Prüfungen fragen", "Ask after exams"), text("Beim Start und im Notenbuch. Wird mit anderen Geräten abgeglichen.", "At start and in the grade book. Synced with other devices."), homeCards.gradePromptsEnabled()) { on ->
                                    homeCards.setGradePromptsEnabled(on); homeRevision++; requestSync()
                                }
                                SwitchRow(text("Daten an die Uhr senden", "Send data to the watch"), text("Nur auf diesem Gerät. Aus: die Uhr zeigt an, dass die Übertragung ausgeschaltet ist.", "This device only. Off: the watch shows that the transfer is turned off."), wearTransfer) { enabled ->
                                    wearTransfer = enabled
                                    scope.launch {
                                        PlatformHooks.setWearTransfer(context, enabled)
                                        // Die Uhr nimmt nur einen neueren Stand als die Ansicht „ausgeschaltet“ an.
                                        if (enabled) hub.sync(week, force = true)
                                    }
                                }
                                SwitchRow(text("Eigenen Kalender „Schulpult“ pflegen", "Keep a \"Schulpult\" calendar"), text("Prüfungen, Entfall, Supplierungen, Abgaben. Nur dieser eigene Kalender wird geändert; beim Ausschalten wird er gelöscht.", "Exams, cancellations, substitutions, due dates. Only this own calendar is changed; turning it off deletes it."), calendarSync) { enabled ->
                                    if (!enabled) {
                                        DeviceCalendar.setEnabled(context, false)
                                        scope.launch(kotlinx.coroutines.Dispatchers.IO) { DeviceCalendar.remove(context) }
                                        calendarSync = false
                                    } else if (DeviceCalendar.hasAccess(context)) {
                                        DeviceCalendar.setEnabled(context, true)
                                        calendarSync = true
                                    } else calendarPermission.launch(DeviceCalendar.PERMISSIONS)
                                }
                            }
                            SettingsGroup(text("Speicher", "Storage")) {
                                var storageBytes by remember(section) { mutableStateOf(StorageUsage.bytes(context)) }
                                Text(text("Zwischenspeicher: ", "Cache: ") + StorageUsage.format(storageBytes, text.locale), color = sp.text1, fontWeight = FontWeight.Medium)
                                Text(text("Gespeicherte Stundenpläne, Eduvidual-Daten und Dateien. Anmeldungen, Noten, Planer, Notizen und nicht gesendete Entwürfe bleiben.", "Saved timetables, Eduvidual data and files. Sign-ins, grades, planner, notes and unsent drafts stay."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                SoftButton(text("Zwischenspeicher leeren", "Clear cache"), {
                                    scope.launch {
                                        storageBytes = withContext(Dispatchers.IO) { StorageUsage.clear(context); StorageUsage.bytes(context) }
                                        refreshNow()
                                    }
                                }, enabled = storageBytes > 0, icon = Ico.delete)
                                var prefetch by remember { mutableStateOf(hub.filePrefetch) }
                                var limit by remember { mutableIntStateOf(hub.filePrefetchLimitMb) }
                                Text(text("Eduvidual-Dateien im Voraus laden", "Download Eduvidual files ahead of time"), Modifier.padding(top = 6.dp), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    FilePrefetch.entries.forEach { option ->
                                        Pill(when (option) { FilePrefetch.WIFI -> text("Nur WLAN", "Wi-Fi only"); FilePrefetch.ALWAYS -> text("Auch mobil", "Also mobile data"); FilePrefetch.OFF -> text("Aus", "Off") }, prefetch == option, {
                                            prefetch = option
                                            hub.filePrefetch = option
                                            hub.sync(week)
                                        })
                                    }
                                }
                                Text(text("Speicherplatz für Dateien", "Storage for files"), Modifier.padding(top = 6.dp), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    for (mb in listOf(100, 250, FilePrefetch.DEFAULT_LIMIT_MB, 1000, 2000)) Pill(if (mb < 1000) "$mb MB" else "${mb / 1000} GB", limit == mb, {
                                        limit = mb
                                        hub.filePrefetchLimitMb = mb
                                        scope.launch(Dispatchers.IO) { profile?.let { hub.offline(it).trim(mb * 1024L * 1024) } }
                                    })
                                }
                                Text(text("Gilt nur für dieses Gerät.", "Applies to this device only."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                            }
                            SettingsGroup(text("Schulpult-Gerätesync", "Schulpult device sync")) {
                                Text(text("Gleicht Sprache, Notenbuch und Planer mit deinen anderen Geräten ab.", "Syncs language, grade book, and planner with your other devices."), color = sp.text2, style = MaterialTheme.typography.bodySmall)
                                if (syncConnected) {
                                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        SoftButton(text("Jetzt abgleichen", "Sync now"), ::requestSync, enabled = !syncBusy, icon = Ico.refresh)
                                        SoftButton(text("Sync-Konto abmelden", "Sign out of sync"), { firebase.disconnect(); syncUid = null; syncStatus = null; syncEmail = "" }, enabled = !syncBusy, contentColor = sp.cancelled)
                                    }
                                } else {
                                    SpField(syncEmail, { syncEmail = it }, text("E-Mail-Adresse", "Email address"), keyboardType = KeyboardType.Email, enabled = !syncBusy)
                                    SpField(syncPassword, { syncPassword = it }, text("Passwort für Schulpult-Sync", "Schulpult sync password"), secret = true, enabled = !syncBusy)
                                    PrimaryButton(text("Sync-Konto verbinden", "Connect sync account"), enabled = !syncBusy && syncEmail.isNotBlank() && syncPassword.isNotEmpty(), onClick = {
                                        syncBusy = true
                                        syncStatus = null
                                        scope.launch {
                                            try {
                                                applyLanguage(firebase.connect(syncEmail, syncPassword, language))
                                                syncUid = firebase.userId()
                                                syncStatus = LanguageSyncStatus.UPDATED
                                            } catch (cancelled: CancellationException) {
                                                throw cancelled
                                            } catch (_: Exception) {
                                                syncStatus = LanguageSyncStatus.SIGN_IN_FAILED
                                            } finally {
                                                syncBusy = false
                                                syncPassword = ""
                                            }
                                        }
                                    })
                                }
                                if (syncBusy) LinearProgressIndicator(Modifier.fillMaxWidth(), color = sp.accent, trackColor = sp.nested)
                                if (syncNotifyBlocked) Text(text("Erinnerungen von einem anderen Gerät bleiben aus, bis die Benachrichtigungs-Berechtigung erteilt ist.", "Reminders from another device stay off until notification permission is granted."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                when (syncStatus) {
                                    LanguageSyncStatus.UPDATED -> Text(text("Geräteabgleich abgeschlossen.", "Device sync complete."), color = sp.text1)
                                    LanguageSyncStatus.SIGN_IN_FAILED -> Text(text("Das Sync-Konto konnte nicht verbunden werden.", "Could not connect the sync account."), color = sp.cancelled)
                                    LanguageSyncStatus.UPDATE_FAILED -> Text(text("Der Geräteabgleich ist fehlgeschlagen. Du kannst es erneut versuchen.", "Device sync failed. You can try again."), color = sp.cancelled)
                                    null -> Unit
                                }
                            }
                            profileStores?.let { stores ->
                                SettingsGroup(text("Sicherung", "Backup")) { BackupSection(stores, english) { plannerRevision++; gradeImports++; requestSync() } }
                            }
                            Spacer(Modifier.height(24.dp))
                        }
                    }
                    }
                    val noteStore = profileStores?.planner
                    noteLesson?.let { lesson ->
                        if (noteStore != null) LessonNoteDialog(noteStore, lesson, english) { changed ->
                            noteLesson = null
                            if (changed) { plannerRevision++; requestSync() }
                        }
                    }
                } }
                // Nur Seiten mit Schuldaten; der Kreis erscheint allein durch das Herunterziehen.
                if (section in setOf(SchoolSection.MORE, SchoolSection.SETTINGS, SchoolSection.GRADES)) content()
                else PullToRefreshBox(pulling, ::pull, Modifier.fillMaxSize()) { content() }
            }
        }
    }

    if (askSignOut) ConfirmDialog(
        text, text("Abmelden?", "Sign out?"),
        text("Anmeldung, gespeicherte Daten, Dateien und nicht gesendete Entwürfe dieses Profils werden von diesem Gerät gelöscht. Noten und Planer bleiben für eine spätere Anmeldung erhalten.",
            "Sign-in, saved data, files and unsent drafts of this profile will be deleted from this device. Grades and planner stay for a later sign-in."),
        text("Abmelden", "Sign out"), { askSignOut = false },
    ) { askSignOut = false; signOut() }

    profileToRemove?.let { target ->
        SpDialog(
            onDismissRequest = { profileToRemove = null },
            title = { Text(text("Profil entfernen?", "Remove profile?")) },
            text = { Text(text(
                "Anmeldung, gespeicherte Stundenpläne und Eduvidual-Daten von ${target.username} werden von diesem Gerät gelöscht. Noten und Planer bleiben für eine spätere Anmeldung erhalten.",
                "Sign-in, saved timetables and Eduvidual data of ${target.username} will be deleted from this device. Grades and planner stay for a later sign-in.",
            )) },
            confirmButton = {
                TextButton(onClick = {
                    hub.forget(target)
                    vault.saveBook(vault.loadBook().remove(ProfileBook.idOf(target)))
                    savedProfiles = vault.loadBook()
                    profileToRemove = null
                    plannerRevision++ // the vault changed: re-save the reminder plan for the active profile
                }) { Text(text("Entfernen", "Remove"), color = sp.cancelled, fontWeight = FontWeight.SemiBold) }
            },
            dismissButton = { TextButton(onClick = { profileToRemove = null }) { Text(text("Abbrechen", "Cancel"), color = sp.text2) } },
        )
    }

}

private fun exportLesson(context: android.content.Context, lesson: Lesson): Boolean {
    val day = runCatching { LocalDate.parse(lesson.date.toString(), DateTimeFormatter.BASIC_ISO_DATE) }.getOrNull() ?: return false
    val zone = ZoneId.systemDefault()
    val start = runCatching { day.atTime(lesson.start / 100, lesson.start % 100).atZone(zone).toInstant().toEpochMilli() }.getOrNull() ?: return false
    val end = runCatching { day.atTime(lesson.end / 100, lesson.end % 100).atZone(zone).toInstant().toEpochMilli() }.getOrNull() ?: return false
    return CalendarExport.openEventEditor(context, lesson.longName.ifBlank { lesson.subject }, start, end, lesson.room)
}

