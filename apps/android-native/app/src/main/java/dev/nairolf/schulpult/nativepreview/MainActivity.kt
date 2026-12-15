package dev.nairolf.schulpult.nativepreview

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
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
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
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

class MainActivity : ComponentActivity() {
    private var timetableRequest by mutableIntStateOf(0)
    private var plannerRequest by mutableIntStateOf(0)
    private var plannerRequestedSection by mutableStateOf(SchoolSection.PLANNER)
    private var eduTarget by mutableStateOf<Pair<Long, Long>?>(null)
    private var absenceExport by mutableStateOf(false)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (intent?.action == NextLessonReminderScheduler.OPEN_TIMETABLE) timetableRequest++ // shortcut or tile on a cold start
        handlePlannerIntent(intent)
        val repository = SchoolRepository()
        val vault = CredentialVault(this)
        setContent {
            MaterialTheme(colorScheme = schulpultLightColors) {
                SchoolApp(repository, vault, timetableRequest, plannerRequest, plannerRequestedSection, eduTarget, { eduTarget = null }, absenceExport) { absenceExport = false }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == NextLessonReminderScheduler.OPEN_TIMETABLE) timetableRequest++
        handlePlannerIntent(intent)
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

private data class Copy(val english: Boolean) {
    operator fun invoke(german: String, english: String): String = if (this.english) english else german
    val locale: Locale get() = if (english) Locale.UK else Locale.GERMANY
}

private enum class LanguageSyncStatus { UPDATED, SIGN_IN_FAILED, UPDATE_FAILED }
private enum class SchoolSection { HOME, TIMETABLE, COURSES, PLANNER, GRADES, ABSENCES, MESSAGES, SEARCH }

private fun currentWeek() = LocalDate.now().with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))

@Composable
private fun SchoolApp(repository: SchoolRepository, vault: CredentialVault, timetableRequest: Int, plannerRequest: Int, plannerRequestedSection: SchoolSection, eduTarget: Pair<Long, Long>?, onEduTargetOpened: () -> Unit, openAbsenceExport: Boolean = false, onAbsenceExportOpened: () -> Unit = {}) {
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
    var reminderRefresh by remember { mutableIntStateOf(0) }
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
    var reminderLessons by remember { mutableStateOf<List<Lesson>>(emptyList()) }
    var plannerRevision by remember { mutableIntStateOf(0) }
    var noteLesson by remember { mutableStateOf<Lesson?>(null) }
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
    val firebase = remember { FirebaseLanguageClient() }
    var settingsVisible by remember { mutableStateOf(false) }
    var syncUid by remember { mutableStateOf<String?>(null) }
    val syncConnected = syncUid != null
    val syncRequests = remember { Channel<Unit>(Channel.CONFLATED) }
    var syncedRevision by remember { mutableIntStateOf(0) }
    var syncBusy by remember { mutableStateOf(false) }
    var syncStatus by remember { mutableStateOf<LanguageSyncStatus?>(null) }
    var syncNotifyBlocked by remember { mutableStateOf(false) }
    var syncEmail by remember { mutableStateOf("") }
    var syncPassword by remember { mutableStateOf("") }
    var connected by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf("") }
    var keepLogin by remember { mutableStateOf(false) }
    var background by remember { mutableStateOf(PlatformHooks.backgroundEnabled(context)) }
    var wearTransfer by remember { mutableStateOf(PlatformHooks.wearTransferEnabled(context)) }
    var section by remember { mutableStateOf(SchoolSection.HOME) }
    var homeRevision by remember { mutableIntStateOf(0) }
    var promptsShown by rememberSaveable { mutableStateOf(false) }
    val homeCards = remember(preferences) { NativeHomeCards(object : NativeHomeCards.Storage {
        override fun read() = preferences.getString("homeCardsSync", null)
        override fun write(value: String) { preferences.edit().putString("homeCardsSync", value).apply() }
    }) }
    var week by remember { mutableStateOf(currentWeek()) }
    var lessons by remember { mutableStateOf<List<Lesson>>(emptyList()) }
    var courses by remember { mutableStateOf<List<SchoolEntry>?>(null) }
    val cache = remember { WeeklyTimetableCache(context) }
    val eduVault = remember { EduvidualVault(context) }
    val eduCache = remember { EduvidualCache(context) }
    var eduCacheScope by remember { mutableStateOf<EduvidualCache.Scope?>(null) }
    var eduConnected by remember { mutableStateOf(false) }
    var eduBusy by remember { mutableStateOf(false) }
    var eduFailed by remember { mutableStateOf(false) }
    var eduSaveFailed by remember { mutableStateOf(false) }
    var eduLoadedAt by remember { mutableStateOf<Instant?>(null) }
    var eduStale by remember { mutableStateOf(false) }
    var eduJob by remember { mutableStateOf<Job?>(null) }
    var profile by remember { mutableStateOf<Credentials?>(null) }
    var authenticated by remember { mutableStateOf(false) }
    val profileStores = remember(profile, syncUid) { profile?.let { NativeProfileStores(context, it, syncUid) } }
    val activeSyncStores by rememberUpdatedState(profileStores.takeIf { authenticated })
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
                    settingsResult.writes.filterKeys { it !in NativeSettingsSync.LOCAL_SWITCHES }.forEach { (k, v) -> if (v is Boolean) edit.putBoolean(k, v) else edit.putInt(k, v as Int) }
                    edit.putString("settingsSyncEntries", NativeSettingsSync.encode(settingsResult.entries))
                }.apply()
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
                    reminderRefresh++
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

    DisposableEffect(lifecycle, firebase) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) {
                requestSync()
                reminderRefresh++
            }
        }
        lifecycle.addObserver(observer)
        onDispose {
            lifecycle.removeObserver(observer)
            firebase.disconnect()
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
                val today = LocalDate.now()
                val nextWeek = week.plusDays(7)
                val following = try {
                    repository.timetable(nextWeek, nextWeek.plusDays(6))
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    if (keepLogin) cache.load(credentials, nextWeek)?.lessons.orEmpty() else emptyList()
                }
                val modules = repository.modules(today)
                if (profile !== credentials) return
                ModuleSnapshots.save(context, credentials, modules)
                reminderLessons = lessons + following
                reminderRefresh++
                try {
                    val snapshot = PlatformHooks.buildWearPayload(lessons + following, modules["exams"], if (english) "en" else "de", today)
                    PlatformHooks.wearAbsence(context, repository, credentials, today)?.let { snapshot.put("abs", it) }
                    PlatformHooks.publishTimetable(context, snapshot, PlatformHooks.buildWeeklyPayload(lessons))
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

    var savedProfiles by remember { mutableStateOf(ProfileBook()) }
    var addingProfile by remember { mutableStateOf(false) }
    var setupStep by remember { mutableStateOf(0) } // 1 = Eduvidual, 2 = Schulpult-Konto (beide optional)
    var profileToRemove by remember { mutableStateOf<Credentials?>(null) }

    // Clears everything that belongs to the previous profile; saved data stays under its own key.
    fun resetSession() {
        eduJob?.cancel()
        eduJob = null
        repository.eduDisconnect()
        scope.launch { PlatformHooks.updateWearExtras(context, "due", null) }
        eduCacheScope?.invalidate()
        eduCacheScope = null
        eduConnected = false; eduBusy = false; eduFailed = false; eduSaveFailed = false
        eduLoadedAt = null; eduStale = false; courses = null
        lessons = emptyList(); reminderLessons = emptyList(); cacheTime = null; loadFailed = false
        PlannerReminderScheduler.clear(context)
        // The previous profile's lesson reminders, notification, widget timetable and watch copy must not outlive the switch.
        NextLessonReminderScheduler.clear(context)
        LessonNotification.clear(context)
        PlatformHooks.clearTimetable(context)
        scope.launch { try { PlatformHooks.clearWearTimetable(context) } catch (c: CancellationException) { throw c } catch (_: Exception) { /* no watch */ } }
        plannerScheduled = 0
        week = currentWeek()
        section = SchoolSection.HOME
        promptsShown = false
    }

    suspend fun authenticate(credentials: Credentials, rememberLogin: Boolean) {
        try {
            repository.login(credentials)
            val id = ProfileBook.idOf(credentials)
            val book = vault.loadBook()
            if (profile?.let { ProfileBook.idOf(it) } != id) resetSession()
            vault.saveBook(if (rememberLogin) book.add(credentials) else book.remove(id))
            savedProfiles = vault.loadBook()
            addingProfile = false
            keepLogin = rememberLogin
            profile = credentials
            ModuleSnapshots.activate(context, credentials)
            reminderRefresh++ // re-plan reminders for the new profile right away
            authenticated = true
            connected = true
            showCachedWeek(week)
            loadWeek()
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            repository.clear()
            authenticated = false
            error = text("Anmeldung fehlgeschlagen.", "Sign-in failed.")
        } finally {
            busy = false
        }
    }

    LaunchedEffect(Unit) {
        savedProfiles = vault.loadBook()
        val saved = savedProfiles.active ?: return@LaunchedEffect
        profile = saved
        ModuleSnapshots.activate(context, saved)
        keepLogin = true
        connected = true
        showCachedWeek(week)
        busy = true
        try { loadWeek() } finally { busy = false }
    }

    fun disconnectEduvidual() {
        eduJob?.cancel()
        eduJob = null
        repository.eduDisconnect()
        scope.launch { PlatformHooks.updateWearExtras(context, "due", null) }
        eduCacheScope?.invalidate()
        profile?.let {
            eduCache.clear(it)
            eduVault.clear(it)
        }
        eduCacheScope = null
        eduConnected = false
        eduBusy = false
        eduFailed = false
        eduSaveFailed = false
        eduLoadedAt = null
        eduStale = false
        courses = null
    }

    fun loadEduvidual(account: Pair<String, String>? = null, restoring: Boolean = false) {
        val selected = profile ?: return
        val storage = if (keepLogin && account != null) eduCache.scope(selected, account.first) else eduCacheScope
        if (restoring) {
            eduCacheScope = storage
            storage?.courses()?.let {
                courses = it.value
                eduLoadedAt = it.at
                eduStale = true
            }
            eduConnected = true
        }
        eduBusy = true
        eduFailed = false
        eduJob = scope.launch {
            try {
                if (account != null) {
                    repository.eduLogin(account.first, account.second)
                    if (!restoring && storage != null) {
                        eduSaveFailed = runCatching { eduVault.save(selected, account.first, account.second) }.isFailure
                    }
                    eduCacheScope = storage?.takeUnless { eduSaveFailed }
                    eduConnected = true
                }
                val loaded = repository.eduCourses()
                eduCacheScope?.saveCourses(loaded)
                courses = loaded
                eduLoadedAt = Instant.now()
                eduStale = false
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (_: Exception) {
                if (!eduConnected) repository.eduDisconnect()
                eduFailed = true
                eduStale = eduLoadedAt != null
            } finally {
                eduBusy = false
            }
        }
    }

    LaunchedEffect(profile, keepLogin) {
        val selected = profile ?: return@LaunchedEffect
        if (!keepLogin) return@LaunchedEffect
        eduVault.load(selected)?.let { loadEduvidual(it, restoring = true) }
    }

    LaunchedEffect(lessonNotifications, connected, authenticated, week, lessons, cacheTime, loadFailed, english) {
        if (!lessonNotifications || !connected || !authenticated || week != currentWeek() || cacheTime != null || loadFailed) {
            LessonNotification.clear(context)
        } else {
            while (isActive) delay(LessonNotification.update(context, lessons, english))
        }
    }

    LaunchedEffect(nextLessonReminders, authenticated, profile, busy, english, reminderLead, reminderRefresh) {
        if (!nextLessonReminders || !authenticated || busy) return@LaunchedEffect
        val selectedProfile = profile ?: return@LaunchedEffect
        val today = LocalDate.now()
        try {
            val upcoming = repository.timetable(today, today.plusDays(1))
            if (profile == selectedProfile && nextLessonReminders) {
                NextLessonReminderScheduler.reschedule(context, upcoming, english, reminderLead, selectedProfile)
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            // A failed refresh leaves the previous reminder plan in place.
        }
    }

    LaunchedEffect(plannerEnabled, authenticated, profileStores, busy, english, reminderRefresh, plannerRevision,
        briefingMinute, eveningMinute, examDays, courses, eduCacheScope) {
        if (!authenticated || busy) return@LaunchedEffect
        if (plannerEnabled.values.none { it }) {
            PlannerReminderScheduler.clear(context)
            plannerScheduled = 0
            return@LaunchedEffect
        }
        try {
            val selected = profile ?: return@LaunchedEffect
            val id = NativeProfileSync.profileId(selected.server, selected.school, selected.username)
            val settings = PlannerReminders.Settings(
                briefing = plannerEnabled["briefing"] == true, exams = plannerEnabled["exams"] == true,
                homework = plannerEnabled["homework"] == true, todos = plannerEnabled["todos"] == true,
                briefingTime = minuteTime(briefingMinute), eveningTime = minuteTime(eveningMinute), examDays = examDays.toLong(),
                excuse = plannerEnabled["excuse"] == true, edu = plannerEnabled["edu"] == true,
                excuseDays = preferences.getInt("excuseDeadlineDays:$id", 7).coerceIn(1, 60).toLong(),
            )
            val input = PlannerReminderInput.build(java.time.ZonedDateTime.now(), english, settings, reminderLessons,
                ModuleSnapshots.load(context, "exams")?.optJSONArray("items"),
                ModuleSnapshots.load(context, "homework")?.optJSONArray("items"),
                profileStores?.planner?.snapshot() ?: return@LaunchedEffect,
                (ModuleSnapshots.load(context, "absence_ledger") ?: ModuleSnapshots.load(context, "absences"))?.optJSONArray("items"),
                eduDue = eduCacheScope?.let { saved ->
                    WearExtras.openDeadlines(courses.orEmpty(), java.time.Instant.now(), { saved.activities(EduvidualList.ASSIGNMENTS, it)?.value }, { saved.submission(it)?.value })
                        .map { PlannerReminders.EduDue(it.id, it.course, it.title, it.at, it.courseId) }
                }.orEmpty())
            PlannerReminderScheduler.reschedule(context, input, selected)
            plannerScheduled = PlannerReminderScheduler.scheduledCount(context)
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            // Preserve the last successful plan when refresh fails.
        }
    }

    // Schulpult's own device calendar (only with the switch and the calendar permission); never blocks a refresh.
    LaunchedEffect(calendarSync, authenticated, profile, busy, english, reminderRefresh, reminderLessons, courses, eduCacheScope) {
        if (!calendarSync || !authenticated || busy || reminderLessons.isEmpty()) return@LaunchedEffect
        val selected = profile ?: return@LaunchedEffect
        val id = NativeProfileSync.profileId(selected.server, selected.school, selected.username)
        val lessonsNow = reminderLessons
        val edu = eduCacheScope?.let { saved ->
            courses.orEmpty().flatMap { course ->
                saved.activities(EduvidualList.ASSIGNMENTS, course.id)?.value.orEmpty().mapNotNull { item ->
                    item.at?.let { WearExtras.Due(course.title, item.title, it, item.id, course.id) }
                }
            }
        }.orEmpty()
        val exams = ModuleSnapshots.load(context, "exams")?.optJSONArray("items")
        val homework = ModuleSnapshots.load(context, "homework")?.optJSONArray("items")
        withContext(kotlinx.coroutines.Dispatchers.IO) {
            val wanted = CalendarSync.desired(Instant.now(), !english, lessonsNow, exams, homework, edu)
            DeviceCalendar.sync(context, id, wanted, lessonsNow.map { it.date }.toSet(), !english)
        }
    }

    LaunchedEffect(section) { if (section != SchoolSection.COURSES && eduTarget != null) onEduTargetOpened() }

    LaunchedEffect(plannerRequest, busy) {
        if (plannerRequest != handledPlannerRequest && !busy) {
            handledPlannerRequest = plannerRequest
            section = plannerRequestedSection
        }
    }

    LaunchedEffect(timetableRequest, busy) {
        if (timetableRequest == handledTimetableRequest || busy) return@LaunchedEffect
        handledTimetableRequest = timetableRequest
        section = SchoolSection.TIMETABLE
        val current = currentWeek()
        if (connected && week != current) {
            week = current
            showCachedWeek(current)
            busy = true
            scope.launch { try { loadWeek() } finally { busy = false } }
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
                TextButton(onClick = { changeLanguage(if (english) LanguageSync.Language.de else LanguageSync.Language.en) }, enabled = !syncBusy) {
                    Text(if (english) "DE" else "EN")
                }
                TextButton(onClick = { settingsVisible = true }) { Text(text("Einstellungen", "Settings")) }
            }
            if (error.isNotEmpty()) {
                Text(error, Modifier.padding(horizontal = 22.dp), color = MaterialTheme.colorScheme.error)
            }
            if (!connected || addingProfile) {
                if (addingProfile) TextButton(onClick = { addingProfile = false; error = "" }, enabled = !busy) {
                    Text(text("Abbrechen", "Cancel"))
                }
                LoginForm(text, busy) { credential, persist ->
                    busy = true
                    error = ""
                    scope.launch { authenticate(credential, persist); if (connected) setupStep = 1 }
                }
            } else if (setupStep == 1 && !eduConnected) {
                Column(Modifier.padding(horizontal = 22.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(text("Eduvidual verbinden (optional)", "Connect Eduvidual (optional)"), style = MaterialTheme.typography.headlineSmall)
                    Text(text("Für Abgaben, Tests und Unterlagen. Geht auch später in den Einstellungen.", "For assignments, quizzes and materials. You can also do this later."))
                    TextButton(onClick = { setupStep = 2 }, enabled = !eduBusy) { Text(text("Überspringen", "Skip")) }
                }
                EduvidualLogin(text, eduBusy) { username, password -> loadEduvidual(username to password) }
            } else if (setupStep in 1..2 && !syncConnected) {
                Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 22.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(text("Schulpult-Konto (optional)", "Schulpult account (optional)"), style = MaterialTheme.typography.headlineSmall)
                    Text(text("Gleicht Sprache, Notenbuch und Planer mit deinen anderen Geräten ab.", "Syncs language, grade book, and planner with your other devices."))
                    SchoolField(syncEmail, { syncEmail = it }, text("E-Mail-Adresse", "Email address"), keyboardType = KeyboardType.Email, enabled = !syncBusy)
                    SchoolField(syncPassword, { syncPassword = it }, text("Passwort", "Password"), secret = true, enabled = !syncBusy)
                    if (syncStatus == LanguageSyncStatus.SIGN_IN_FAILED) Text(text("Das Konto konnte nicht verbunden werden.", "Could not connect the account."), color = MaterialTheme.colorScheme.error)
                    Button(modifier = Modifier.fillMaxWidth(), enabled = !syncBusy && syncEmail.isNotBlank() && syncPassword.isNotEmpty(), onClick = {
                        syncBusy = true
                        syncStatus = null
                        scope.launch {
                            try {
                                applyLanguage(firebase.connect(syncEmail, syncPassword, language))
                                syncUid = firebase.userId()
                                syncStatus = LanguageSyncStatus.UPDATED
                                setupStep = 0
                            } catch (cancelled: CancellationException) {
                                throw cancelled
                            } catch (_: Exception) {
                                syncStatus = LanguageSyncStatus.SIGN_IN_FAILED
                            } finally {
                                syncBusy = false
                                syncPassword = ""
                            }
                        }
                    }) { Text(text("Verbinden", "Connect")) }
                    TextButton(onClick = { setupStep = 0; syncPassword = "" }, enabled = !syncBusy) { Text(text("Überspringen", "Skip")) }
                    if (syncBusy) LinearProgressIndicator(Modifier.fillMaxWidth())
                }
            } else {
                Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()).padding(horizontal = 10.dp)) {
                    TextButton(onClick = { section = SchoolSection.HOME }, enabled = !busy) { Text(text("Start", "Home")) }
                    TextButton(onClick = { section = SchoolSection.TIMETABLE }, enabled = !busy) {
                        Text(text("Stundenplan", "Timetable"))
                    }
                    TextButton(onClick = { section = SchoolSection.COURSES }, enabled = !busy) { Text("Eduvidual") }
                    TextButton(onClick = { section = SchoolSection.PLANNER }, enabled = !busy) {
                        Text(text("Planer", "Planner"))
                    }
                    TextButton(onClick = { section = SchoolSection.GRADES }, enabled = !busy) {
                        Text(text("Noten", "Grades"))
                    }
                    TextButton(onClick = { section = SchoolSection.ABSENCES }, enabled = !busy) {
                        Text(text("Fehlzeiten", "Absences"))
                    }
                    TextButton(onClick = { section = SchoolSection.MESSAGES }, enabled = !busy) {
                        Text(text("Nachrichten", "Messages"))
                    }
                    TextButton(onClick = { section = SchoolSection.SEARCH }, enabled = !busy) {
                        Text(text("Suche", "Search"))
                    }
                    TextButton(enabled = !busy, onClick = {
                        profile?.let { cache.clear(it) }
                        disconnectEduvidual()
                        profile = null
                        authenticated = false
                        cacheTime = null
                        loadFailed = false
                        week = currentWeek()
                        repository.clear()
                        profile?.let { vault.saveBook(vault.loadBook().remove(ProfileBook.idOf(it))) }
                        savedProfiles = vault.loadBook()
                        addingProfile = false
                        LessonNotification.setEnabled(context, false)
                        lessonNotifications = false
                        NextLessonReminderScheduler.setEnabled(context, false)
                        nextLessonReminders = false
                        PlannerReminderScheduler.clear(context)
                        plannerScheduled = 0
                        reminderTestSent = null
                        reminderLessons = emptyList()
                        pendingPlannerPermission = null
                        plannerEnabled = plannerKeys.associateWith { false }
                        preferences.edit().also { edit -> plannerKeys.forEach { edit.remove("plannerReminder_$it") } }.apply()
                        PlatformHooks.cancelSync(context)
                        DeviceCalendar.setEnabled(context, false)
                        calendarSync = false
                        scope.launch(kotlinx.coroutines.Dispatchers.IO) { DeviceCalendar.remove(context) }
                        ModuleSnapshots.clear(context)
                        PlatformHooks.clearTimetable(context)
                        background = false
                        keepLogin = false
                        connected = false
                        courses = null
                        lessons = emptyList()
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
                    }) { Text(text("Abmelden", "Sign out")) }
                }
                if (busy) LinearProgressIndicator(Modifier.fillMaxWidth())
                // Prüfungsfragen einmal pro Start, sobald Stundenplan und Notenbuch bereit sind.
                val promptStore = profileStores?.book
                if (promptStore != null && authenticated && !busy && !promptsShown && homeRevision >= 0 && homeCards.gradePromptsEnabled()) {
                    val open = remember(promptStore, lessons, reminderLessons) { NativeGradeImport.pending(promptStore.entries(), lessons + reminderLessons, java.time.LocalDateTime.now()).isNotEmpty() }
                    if (open) NativeGradePromptDialog(promptStore, lessons + reminderLessons, english, ::requestSync) { promptsShown = true }
                    else if (lessons.isNotEmpty()) LaunchedEffect(Unit) { promptsShown = true }
                }
                if (section == SchoolSection.HOME) {
                    val content = remember(lessons, reminderLessons, reminderRefresh, plannerRevision, profileStores, english) {
                        NativeHome.build(
                            lessons + reminderLessons, ModuleSnapshots.load(context, "exams")?.optJSONArray("items"), ModuleSnapshots.load(context, "homework")?.optJSONArray("items"),
                            profileStores?.planner?.snapshot()?.optJSONArray("homeworkDone")?.let { a -> (0 until a.length()).map { a.optString(it) }.toSet() }.orEmpty(),
                            java.time.LocalDateTime.now(), english,
                            news = ModuleSnapshots.load(context, "news")?.optJSONArray("items"),
                            holidays = ModuleSnapshots.load(context, "holidays")?.optJSONArray("items"),
                            messages = ModuleSnapshots.load(context, "messages")?.optJSONArray("items"),
                        )
                    }
                    NativeHomeScreen(homeCards, content, english, homeRevision, onOpen = { target ->
                        section = when (target) { "courses" -> SchoolSection.COURSES; "absences" -> SchoolSection.ABSENCES; "messages" -> SchoolSection.MESSAGES; else -> SchoolSection.TIMETABLE }
                    }, onChanged = ::requestSync)
                } else if (section == SchoolSection.SEARCH) {
                    profileStores?.let { stores ->
                        val sources = remember(stores, lessons, courses, plannerRevision, syncedRevision, english) {
                            NativeSearch.Sources(
                                todos = stores.planner.tasks().map { NativeSearch.Todo(it.optString("id"), it.optString("title"), it.optString("subject"), it.optString("note"), it.optBoolean("done")) },
                                lessons = lessons, courses = courses.orEmpty(), notes = stores.planner.notes().filterKeys(NativeNotes::isNote), grades = stores.book.entries(),
                                exams = NativeStudyPlan.exams(ModuleSnapshots.load(context, "exams")?.optJSONArray("items")),
                                homework = ModuleSnapshots.load(context, "homework")?.optJSONArray("items")?.let { a -> (0 until a.length()).mapNotNull { a.optJSONObject(it) } }.orEmpty(),
                                messages = ModuleSnapshots.load(context, "messages")?.optJSONArray("items")?.let { a -> (0 until a.length()).mapNotNull { a.optJSONObject(it) } }.orEmpty(),
                                shortcuts = listOf(
                                    NativeSearch.Shortcut(text("Stundenplan", "Timetable"), "timetable"), NativeSearch.Shortcut("Eduvidual", "courses"),
                                    NativeSearch.Shortcut(text("Planer", "Planner"), "planner", "aufgaben tasks notizen notes"),
                                    NativeSearch.Shortcut(text("Noten", "Grades"), "grades", "notenverlauf csv schluessel"),
                                    NativeSearch.Shortcut(text("Fehlzeiten", "Absences"), "absences", "entschuldigung"),
                                ),
                            )
                        }
                        NativeSearchScreen(sources, english) { hit ->
                            section = when (hit.target) {
                                "courses" -> SchoolSection.COURSES; "planner" -> SchoolSection.PLANNER
                                "grades" -> SchoolSection.GRADES; "absences" -> SchoolSection.ABSENCES; "messages" -> SchoolSection.MESSAGES; "home" -> SchoolSection.HOME; else -> SchoolSection.TIMETABLE
                            }
                            val day = hit.date?.let { runCatching { LocalDate.parse(it.toString(), java.time.format.DateTimeFormatter.BASIC_ISO_DATE) }.getOrNull() }
                            if (day != null && section == SchoolSection.TIMETABLE) {
                                val selected = day.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
                                if (selected != week) {
                                    week = selected
                                    showCachedWeek(selected)
                                    busy = true
                                    error = ""
                                    scope.launch { try { loadWeek() } finally { busy = false } }
                                }
                            }
                        }
                    }
                } else if (section == SchoolSection.PLANNER) {
                    profileStores?.let { stores ->
                        val examRows = remember(reminderRefresh, lessons) { NativeStudyPlan.exams(ModuleSnapshots.load(context, "exams")?.optJSONArray("items")) }
                        val classbookRows = remember(reminderRefresh, lessons) { NativeStudyPlan.classbook(ModuleSnapshots.load(context, "classreg")?.optJSONArray("items")) }
                        val materialRows = remember(courses, eduCacheScope, section) { courses.orEmpty().map { it to eduCacheScope?.activities(EduvidualList.MATERIALS, it.id)?.value.orEmpty() } }
                        NativePlannerScreen(
                            stores.planner, english, syncedRevision, lessons,
                            exams = examRows, classbook = classbookRows, materials = materialRows,
                            subjectNames = (lessons + reminderLessons).filter { it.subject.isNotBlank() && it.longName.isNotBlank() }.associate { it.subject.uppercase() to it.longName },
                            homework = remember(reminderRefresh, lessons) { ModuleSnapshots.load(context, "homework")?.optJSONArray("items") },
                            book = stores.book,
                            edu = remember(courses, eduCacheScope, section) {
                                courses.orEmpty().flatMap { c ->
                                    eduCacheScope?.activities(EduvidualList.ASSIGNMENTS, c.id)?.value.orEmpty().map { a ->
                                        NativeHomework.Edu(a.id, c.title, a.title, a.at?.let { java.time.LocalDateTime.ofInstant(it, java.time.ZoneId.systemDefault()) },
                                            eduCacheScope?.submission(a.id)?.value?.state in setOf("submitted"))
                                    }
                                }
                            },
                            eduConnected = eduConnected, onOpenEdu = { section = SchoolSection.COURSES },
                        ) { plannerRevision++; requestSync() }
                    }
                } else if (section == SchoolSection.GRADES) {
                    profileStores?.let { stores ->
                        // Notenimport und Prüfungsfragen aus dem gespeicherten WebUntis-Stand, auch offline.
                        LaunchedEffect(stores, reminderRefresh, section) {
                            val upcoming = ModuleSnapshots.load(context, "exams")?.optJSONArray("items")
                            val year = ModuleSnapshots.load(context, "examsYear")?.optJSONArray("items")
                            val exams = org.json.JSONArray().also { all -> listOfNotNull(year, upcoming).forEach { a -> for (i in 0 until a.length()) all.put(a.get(i)) } }
                            val names = (lessons + reminderLessons).filter { it.subject.isNotBlank() && it.longName.isNotBlank() }.associate { it.subject.uppercase() to it.longName }
                            val changes = NativeGradeImport.changes(stores.book, exams, ModuleSnapshots.load(context, "grades")?.optJSONArray("items"), java.time.LocalDateTime.now(), names)
                            if (changes.isNotEmpty() && runCatching { stores.book.upsertAll(changes) }.isSuccess) { gradeImports++; requestSync() }
                        }
                        NativeGradeBookScreen(stores.book, english, syncedRevision + gradeImports, ::requestSync, lessons + reminderLessons, homeCards.gradePromptsEnabled())
                    }
                } else if (section == SchoolSection.MESSAGES) {
                    profile?.let { NativeMessagesScreen(repository, it, authenticated, english) }
                } else if (section == SchoolSection.ABSENCES) {
                    profile?.let { NativeAbsenceScreen(repository, it, authenticated, english, openAbsenceExport, onAbsenceExportOpened) { plannerRevision++; requestSync() } }
                } else if (section == SchoolSection.COURSES) {
                    if (!eduConnected) {
                        if (eduFailed) Text(
                            text("Eduvidual konnte nicht verbunden werden.", "Could not connect to Eduvidual."),
                            Modifier.padding(horizontal = 22.dp),
                            color = MaterialTheme.colorScheme.error,
                        )
                        EduvidualLogin(text, eduBusy) { username, password -> loadEduvidual(username to password) }
                    } else {
                        EduvidualScreen(
                            repository, courses, eduCacheScope, eduLoadedAt?.takeIf { eduStale },
                            eduBusy, eduFailed, eduSaveFailed, english,
                            onRefresh = { loadEduvidual() },
                            onDisconnect = ::disconnectEduvidual,
                            onDeadlinesChanged = { reminderRefresh++ },
                            openAssignment = eduTarget, onAssignmentOpened = onEduTargetOpened,
                        )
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
                                lessonNotifications = enabled; requestSync()
                            }
                        })
                    }
                    Row(Modifier.fillMaxWidth().padding(horizontal = 22.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(text("Nach Prüfungen fragen", "Ask after exams"))
                            Text(text("Beim Start und im Notenbuch. Wird mit anderen Geräten abgeglichen.", "At start and in the grade book. Synced with other devices."), style = MaterialTheme.typography.bodySmall)
                        }
                        Switch(checked = homeCards.gradePromptsEnabled(), onCheckedChange = { on ->
                            homeCards.setGradePromptsEnabled(on); homeRevision++; requestSync()
                        })
                    }
                    Row(Modifier.fillMaxWidth().padding(horizontal = 22.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(text("Daten an die Uhr senden", "Send data to the watch"))
                            Text(text("Nur auf diesem Gerät. Aus: die Uhr zeigt an, dass die Übertragung ausgeschaltet ist.", "This device only. Off: the watch shows that the transfer is turned off."), style = MaterialTheme.typography.bodySmall)
                        }
                        Switch(checked = wearTransfer, onCheckedChange = { enabled ->
                            wearTransfer = enabled
                            scope.launch { PlatformHooks.setWearTransfer(context, enabled) }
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
                        if (background) {
                            val kindLabels = listOf(text("Entfall", "Cancellations"), text("Supplierungen", "Substitutions"), text("Raumänderungen", "Room changes"), text("Neue Prüfungen", "New exams"))
                            notifyKeys.forEachIndexed { index, key ->
                                Row(Modifier.fillMaxWidth().padding(horizontal = 22.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Text(text("Benachrichtigen: ", "Notify: ") + kindLabels[index], Modifier.weight(1f))
                                    Switch(checked = notifyKinds[key] == true, onCheckedChange = { enabled ->
                                        preferences.edit().putBoolean(key, enabled).apply()
                                        notifyKinds = notifyKinds + (key to enabled)
                                        requestSync()
                                    })
                                }
                            }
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
                    }, hasNote = { lesson -> plannerRevision >= 0 && profileStores?.planner?.noteFor(NativeNotes.lesson(lesson))?.isNotEmpty() == true },
                        onNote = if (profileStores != null) ({ lesson -> noteLesson = lesson }) else null)
                    val noteStore = profileStores?.planner
                    noteLesson?.let { lesson ->
                        if (noteStore != null) LessonNoteDialog(noteStore, lesson, english) { changed ->
                            noteLesson = null
                            if (changed) { plannerRevision++; requestSync() }
                        }
                    }
                }
            }
        }
    }

    profileToRemove?.let { target ->
        AlertDialog(
            onDismissRequest = { profileToRemove = null },
            title = { Text(text("Profil entfernen?", "Remove profile?")) },
            text = { Text(text(
                "Anmeldung, gespeicherte Stundenpläne und Eduvidual-Daten von ${target.username} werden von diesem Gerät gelöscht. Noten und Planer bleiben für eine spätere Anmeldung erhalten.",
                "Sign-in, saved timetables and Eduvidual data of ${target.username} will be deleted from this device. Grades and planner stay for a later sign-in.",
            )) },
            confirmButton = {
                TextButton(onClick = {
                    cache.clear(target)
                    eduCache.clear(target)
                    eduVault.clear(target)
                    EduFileDrafts(java.io.File(context.filesDir, "edu_file_drafts"), keystoreDraftSealer()).clearScope(eduCache.profileKey(target))
                    vault.saveBook(vault.loadBook().remove(ProfileBook.idOf(target)))
                    savedProfiles = vault.loadBook()
                    profileToRemove = null
                    reminderRefresh++ // the vault changed: re-save the reminder plan for the active profile
                }) { Text(text("Entfernen", "Remove")) }
            },
            dismissButton = { TextButton(onClick = { profileToRemove = null }) { Text(text("Abbrechen", "Cancel")) } },
        )
    }

    if (settingsVisible) {
        AlertDialog(
            onDismissRequest = { if (!syncBusy) { settingsVisible = false; syncPassword = "" } },
            title = { Text(text("Einstellungen", "Settings")) },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(text("Sprache", "Language"), style = MaterialTheme.typography.titleSmall)
                    Column(Modifier.selectableGroup()) {
                        LanguageSync.Language.entries.forEach { option ->
                            val label = when (option) {
                                LanguageSync.Language.de -> "Deutsch"
                                LanguageSync.Language.en -> "English"
                                LanguageSync.Language.system -> "System"
                            }
                            val selected = language == option
                            Row(
                                Modifier.fillMaxWidth().heightIn(min = 48.dp).selectable(
                                    selected = selected,
                                    enabled = !syncBusy,
                                    role = Role.RadioButton,
                                    onClick = { changeLanguage(option) },
                                ),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                            ) {
                                RadioButton(selected = selected, onClick = null, enabled = !syncBusy)
                                Text(label)
                            }
                        }
                    }
                    HorizontalDivider()
                    Text(text("Profile", "Profiles"), fontWeight = FontWeight.Bold)
                    savedProfiles.profiles.forEach { saved ->
                        val id = ProfileBook.idOf(saved)
                        val isActive = connected && profile?.let { ProfileBook.idOf(it) } == id
                        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(saved.username)
                                Text(saved.school + if (isActive) " · " + text("aktiv", "active") else "", style = MaterialTheme.typography.bodySmall)
                            }
                            if (!isActive) TextButton(enabled = !busy, onClick = {
                                settingsVisible = false
                                busy = true
                                error = ""
                                scope.launch { authenticate(saved, true) }
                            }) { Text(text("Wechseln", "Switch")) }
                            if (!isActive) TextButton(enabled = !busy, onClick = { profileToRemove = saved }) {
                                Text(text("Entfernen", "Remove"))
                            }
                        }
                    }
                    TextButton(enabled = !busy, onClick = { settingsVisible = false; addingProfile = connected }) {
                        Text(text("Profil hinzufügen", "Add profile"))
                    }
                    HorizontalDivider()
                    Text(text("Speicher", "Storage"), fontWeight = FontWeight.Bold)
                    var storageBytes by remember(settingsVisible) { mutableStateOf(StorageUsage.bytes(context)) }
                    Text(text("Zwischenspeicher: ", "Cache: ") + StorageUsage.format(storageBytes, text.locale), style = MaterialTheme.typography.bodySmall)
                    Text(text("Gespeicherte Stundenpläne und Eduvidual-Daten. Anmeldungen, Noten und Planer bleiben.", "Saved timetables and Eduvidual data. Sign-ins, grades and planner stay."), style = MaterialTheme.typography.bodySmall)
                    TextButton(enabled = !busy && storageBytes > 0, onClick = {
                        StorageUsage.clear(context)
                        eduCacheScope?.invalidate()
                        cacheTime = null
                        storageBytes = StorageUsage.bytes(context)
                    }) { Text(text("Zwischenspeicher leeren", "Clear cache")) }
                    if (connected) {
                        HorizontalDivider()
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(text("Eigenen Kalender „Schulpult“ pflegen", "Keep a \"Schulpult\" calendar"), Modifier.weight(1f))
                            Switch(checked = calendarSync, onCheckedChange = { enabled ->
                                if (!enabled) {
                                    DeviceCalendar.setEnabled(context, false)
                                    scope.launch(kotlinx.coroutines.Dispatchers.IO) { DeviceCalendar.remove(context) }
                                    calendarSync = false
                                } else if (DeviceCalendar.hasAccess(context)) {
                                    DeviceCalendar.setEnabled(context, true)
                                    calendarSync = true
                                } else calendarPermission.launch(DeviceCalendar.PERMISSIONS)
                            })
                        }
                        Text(text("Prüfungen, Entfall, Supplierungen, Abgaben. Nur dieser eigene Kalender wird geändert; beim Ausschalten wird er gelöscht.", "Exams, cancellations, substitutions, due dates. Only this own calendar is changed; turning it off deletes it."), style = MaterialTheme.typography.bodySmall)
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(text("Vor der nächsten Stunde erinnern", "Remind me before class"), Modifier.weight(1f))
                            Switch(checked = nextLessonReminders, onCheckedChange = { enabled ->
                                if (enabled && Build.VERSION.SDK_INT >= 33) {
                                    nextLessonPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                                } else {
                                    NextLessonReminderScheduler.setEnabled(context, enabled)
                                    nextLessonReminders = enabled; requestSync()
                                }
                            })
                        }
                        if (nextLessonReminders) {
                            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                for (minutes in reminderLeadOptions) {
                                    FilterChip(
                                        selected = reminderLead == minutes,
                                        onClick = {
                                            reminderLead = minutes
                                            preferences.edit().putInt("remindNextLessonLead", minutes).apply(); requestSync()
                                        },
                                        label = { Text(text("$minutes Min.", "$minutes min")) },
                                    )
                                }
                            }
                        }
                        HorizontalDivider()
                        val plannerLabels = listOf(
                            text("Tagesübersicht", "Daily briefing"), text("Prüfungen", "Exams"),
                            text("Hausaufgaben", "Homework"), text("Aufgaben", "Tasks"), text("Entschuldigungsfrist", "Excuse deadline"), text("Eduvidual-Abgaben", "Eduvidual deadlines"),
                        )
                        plannerKeys.forEachIndexed { index, key ->
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(plannerLabels[index], Modifier.weight(1f))
                                Switch(checked = plannerEnabled[key] == true, onCheckedChange = { enabled ->
                                    if (enabled && Build.VERSION.SDK_INT >= 33 &&
                                        androidx.core.content.ContextCompat.checkSelfPermission(context, android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                                        pendingPlannerPermission = key
                                        plannerPermission.launch(android.Manifest.permission.POST_NOTIFICATIONS)
                                    } else {
                                        preferences.edit().putBoolean("plannerReminder_$key", enabled).apply(); requestSync()
                                        if (!enabled) PlannerReminderScheduler.clear(context)
                                        plannerEnabled = plannerEnabled + (key to enabled)
                                    }
                                })
                            }
                        }
                        if (plannerEnabled["briefing"] == true) TextButton(onClick = {
                            chooseReminderTime(briefingMinute) { value ->
                                briefingMinute = value
                                preferences.edit().putInt("remindBriefingMinutes", value).apply(); requestSync()
                            }
                        }) { Text(text("Morgenübersicht", "Morning briefing") + " · ${minuteTime(briefingMinute)}") }
                        if (plannerEnabled["homework"] == true || plannerEnabled["exams"] == true || plannerEnabled["excuse"] == true || plannerEnabled["edu"] == true) TextButton(onClick = {
                            chooseReminderTime(eveningMinute) { value ->
                                eveningMinute = value
                                preferences.edit().putInt("remindEveningMinutes", value).apply(); requestSync()
                            }
                        }) { Text(text("Erinnerungszeit am Abend", "Evening reminder time") + " · ${minuteTime(eveningMinute)}") }
                        if (plannerEnabled["exams"] == true) {
                            Text(text("Vorlauf für Prüfungen", "Advance notice for exams"))
                            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                for (days in listOf(1, 2, 3, 5, 7)) {
                                    FilterChip(selected = examDays == days, onClick = {
                                        examDays = days
                                        preferences.edit().putInt("remindExamDays", days).apply(); requestSync()
                                    }, label = { Text(if (days == 1) text("1 Tag", "1 day") else text("$days Tage", "$days days")) })
                                }
                            }
                        }
                        Text(text("Geplante Planererinnerungen", "Scheduled planner reminders") + " · $plannerScheduled")
                        TextButton(onClick = { reminderTestSent = PlannerReminderScheduler.sendTest(context, english) }) {
                            Text(text("Test-Erinnerung senden", "Send test reminder"))
                        }
                        if (reminderTestSent == false) Text(text("Mitteilungen müssen in Android erlaubt sein.", "Android notifications must be enabled."))
                        HorizontalDivider()
                    }
                    Text(text("Schulpult-Gerätesync", "Schulpult device sync"), style = MaterialTheme.typography.titleSmall)
                    Text(text("Gleicht Sprache, Notenbuch und Planer mit deinen anderen Geräten ab.", "Syncs language, grade book, and planner with your other devices."))
                    if (syncConnected) {
                        TextButton(onClick = ::requestSync, enabled = !syncBusy) { Text(text("Jetzt abgleichen", "Sync now")) }
                        TextButton(onClick = {
                            firebase.disconnect()
                            syncUid = null
                            syncStatus = null
                            syncEmail = ""
                        }, enabled = !syncBusy) { Text(text("Sync-Konto abmelden", "Sign out of sync")) }
                    } else {
                        SchoolField(syncEmail, { syncEmail = it }, text("E-Mail-Adresse", "Email address"), keyboardType = KeyboardType.Email, enabled = !syncBusy)
                        SchoolField(syncPassword, { syncPassword = it }, text("Passwort für Schulpult-Sync", "Schulpult sync password"), secret = true, enabled = !syncBusy)
                        TextButton(onClick = {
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
                        }, enabled = !syncBusy && syncEmail.isNotBlank() && syncPassword.isNotEmpty()) {
                            Text(text("Sync-Konto verbinden", "Connect sync account"))
                        }
                    }
                    if (syncBusy) LinearProgressIndicator(Modifier.fillMaxWidth())
                    if (syncNotifyBlocked) Text(text("Erinnerungen von einem anderen Gerät bleiben aus, bis die Benachrichtigungs-Berechtigung erteilt ist.", "Reminders from another device stay off until notification permission is granted."), style = MaterialTheme.typography.bodySmall)
                    when (syncStatus) {
                        LanguageSyncStatus.UPDATED -> Text(text("Geräteabgleich abgeschlossen.", "Device sync complete."))
                        LanguageSyncStatus.SIGN_IN_FAILED -> Text(text("Das Sync-Konto konnte nicht verbunden werden.", "Could not connect the sync account."), color = MaterialTheme.colorScheme.error)
                        LanguageSyncStatus.UPDATE_FAILED -> Text(text("Der Geräteabgleich ist fehlgeschlagen. Du kannst es erneut versuchen.", "Device sync failed. You can try again."), color = MaterialTheme.colorScheme.error)
                        null -> Unit
                    }
                    profileStores?.let { stores ->
                        HorizontalDivider()
                        BackupSection(stores, english) { plannerRevision++; gradeImports++; requestSync() }
                    }
                }
            },
            confirmButton = {
                TextButton(enabled = !syncBusy, onClick = { settingsVisible = false; syncPassword = "" }) {
                    Text(text("Schließen", "Close"))
                }
            },
        )
    }
}

@Composable
private fun LoginForm(text: Copy, busy: Boolean, onLogin: (Credentials, Boolean) -> Unit) {
    var server by remember { mutableStateOf("") }
    var school by remember { mutableStateOf("") }
    var schoolName by remember { mutableStateOf("") }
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
        } else if (school.isBlank()) {
            var query by remember { mutableStateOf("") }
            var hits by remember { mutableStateOf<List<SchoolHit>>(emptyList()) }
            var searchNote by remember { mutableStateOf("") }
            LaunchedEffect(query) {
                hits = emptyList(); searchNote = ""
                if (query.trim().length < 3) return@LaunchedEffect
                delay(350)
                try {
                    hits = withContext(Dispatchers.IO) { SchoolSearch.search(query) }
                    if (hits.isEmpty()) searchNote = text("Keine Schule gefunden.", "No school found.")
                } catch (cancelled: CancellationException) { throw cancelled
                } catch (_: SchoolSearch.TooMany) { searchNote = text("Zu viele Treffer – bitte genauer suchen.", "Too many results – please be more specific.")
                } catch (_: Exception) { searchNote = text("Schulsuche nicht erreichbar.", "School search unavailable.") }
            }
            SchoolField(query, { query = it }, text("Schule suchen (Name oder Ort)", "Search school (name or city)"), enabled = !busy)
            if (searchNote.isNotEmpty()) Text(searchNote)
            hits.forEach { hit ->
                Card(Modifier.fillMaxWidth().clickable(enabled = !busy) { server = hit.server; school = hit.loginName; schoolName = hit.name }) {
                    Column(Modifier.padding(14.dp)) {
                        Text(hit.name, fontWeight = FontWeight.Bold)
                        if (hit.address.isNotBlank()) Text(hit.address, style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
        } else {
            Card(Modifier.fillMaxWidth()) {
                Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(schoolName.ifBlank { school }, Modifier.weight(1f), fontWeight = FontWeight.Bold)
                    TextButton(onClick = { school = ""; server = ""; password = "" }, enabled = !busy) { Text(text("Ändern", "Change")) }
                }
            }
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
private fun SchoolField(
    value: String,
    change: (String) -> Unit,
    label: String,
    secret: Boolean = false,
    enabled: Boolean,
    keyboardType: KeyboardType = if (secret) KeyboardType.Password else KeyboardType.Text,
) {
    OutlinedTextField(
        value, change, modifier = Modifier.fillMaxWidth(), label = { Text(label) }, singleLine = true,
        enabled = enabled,
        visualTransformation = if (secret) PasswordVisualTransformation() else androidx.compose.ui.text.input.VisualTransformation.None,
        keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
    )
}

@Composable
private fun Timetable(text: Copy, week: LocalDate, lessons: List<Lesson>, busy: Boolean, onWeek: (LocalDate) -> Unit, onExportWeek: () -> Unit, onCalendar: (Lesson) -> Unit, hasNote: (Lesson) -> Boolean = { false }, onNote: ((Lesson) -> Unit)? = null) {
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
                        if (onNote != null && lesson.subject.isNotBlank()) TextButton(onClick = { onNote(lesson) }) {
                            Text(text("Notiz", "Note") + if (hasNote(lesson)) " ✓" else "")
                        }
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
private fun EduvidualLogin(text: Copy, busy: Boolean, connect: (String, String) -> Unit) {
    var username by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 22.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        item {
            SchoolField(username, { username = it }, text("Benutzername", "Username"), enabled = !busy)
            SchoolField(password, { password = it }, text("Passwort", "Password"), secret = true, enabled = !busy)
            Button(enabled = !busy && username.isNotBlank() && password.isNotBlank(), onClick = {
                val input = password
                password = ""
                connect(username.trim(), input)
            }) { Text(text("Eduvidual verbinden", "Connect Eduvidual")) }
        }
    }
}
