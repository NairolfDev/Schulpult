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
        enableEdgeToEdge()
        if (intent?.action == NextLessonReminderScheduler.OPEN_TIMETABLE) timetableRequest++ // shortcut or tile on a cold start
        handlePlannerIntent(intent)
        UiPrefs.load(this)
        val repository = SchoolRepository()
        val vault = CredentialVault(this)
        setContent {
            SchulpultTheme {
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

private enum class LanguageSyncStatus { UPDATED, SIGN_IN_FAILED, UPDATE_FAILED }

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
        val requestedWeek = week
        try {
            val credentials = profile ?: return
            if (!authenticated) {
                repository.login(credentials)
                authenticated = true
            }
            val loaded = repository.timetable(requestedWeek, requestedWeek.plusDays(6))
            if (profile !== credentials || week != requestedWeek) return
            lessons = loaded
            if (keepLogin) cache.save(credentials, requestedWeek, loaded)
            cacheTime = null
            loadFailed = false
            if (requestedWeek == currentWeek()) {
                val today = LocalDate.now()
                val nextWeek = requestedWeek.plusDays(7)
                val following = try {
                    repository.timetable(nextWeek, nextWeek.plusDays(6))
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    if (keepLogin) cache.load(credentials, nextWeek)?.lessons.orEmpty() else emptyList()
                }
                val modules = try {
                    repository.modules(today)
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    null
                }
                if (profile !== credentials || week != requestedWeek) return
                if (modules != null) ModuleSnapshots.save(context, credentials, modules)
                reminderLessons = loaded + following
                reminderRefresh++
                try {
                    val snapshot = PlatformHooks.buildWearPayload(loaded + following, modules?.get("exams"), if (english) "en" else "de", today)
                    PlatformHooks.wearAbsence(context, repository, credentials, today)?.let { snapshot.put("abs", it) }
                    PlatformHooks.publishTimetable(context, snapshot, PlatformHooks.buildWeeklyPayload(loaded))
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    // The timetable and local widget are still usable without a paired watch.
                }
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            if (week == requestedWeek) {
                authenticated = false
                loadFailed = true
            }
        }
    }

    var savedProfiles by remember { mutableStateOf(ProfileBook()) }
    var addingProfile by remember { mutableStateOf(false) }
    var setupStep by remember { mutableStateOf(0) } // 1 = Eduvidual, 2 = Schulpult-Konto (beide optional), 3 = Fertig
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

    suspend fun authenticate(credentials: Credentials, rememberLogin: Boolean): Boolean {
        return try {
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
            true
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            repository.clear()
            authenticated = false
            error = text("Anmeldung fehlgeschlagen.", "Sign-in failed.")
            false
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

    val wideLayout = configuration.screenWidthDp >= WIDE_DP
    var messagesRevision by remember { mutableIntStateOf(0) }
    val unread = remember(reminderRefresh, messagesRevision, section, authenticated) {
        ModuleSnapshots.load(context, "messages")?.optJSONArray("items")?.let { a -> (0 until a.length()).count { a.optJSONObject(it)?.let(NativeHome::unread) == true } } ?: 0
    }
    fun signOut() {
        val oldProfile = profile
        oldProfile?.let { cache.clear(it) }
                disconnectEduvidual()
                profile = null
                authenticated = false
                cacheTime = null
                loadFailed = false
                week = currentWeek()
                repository.clear()
                oldProfile?.let { vault.saveBook(vault.loadBook().remove(ProfileBook.idOf(it))) }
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
    }

    fun refreshNow() {
        busy = true
        loadFailed = false
        scope.launch { try { loadWeek() } finally { busy = false } }
    }

    Surface(Modifier.fillMaxSize(), color = sp.canvas) {
        if (!connected || addingProfile) {
            val wasAdding = addingProfile
            LoginFlow(text, busy, error, if (addingProfile) ({ addingProfile = false; error = "" }) else null, { changeLanguage(if (english) LanguageSync.Language.de else LanguageSync.Language.en) }) { credential, persist ->
                busy = true
                error = ""
                scope.launch {
                    val ok = authenticate(credential, persist)
                    if (ok && !wasAdding) setupStep = 1
                }
            }
        } else if (setupStep == 1 && !eduConnected) {
            EduvidualStep(text, eduBusy, eduFailed, { username, password -> loadEduvidual(username to password) }, { setupStep = 2 })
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
            OnboardingDoneStep(text, profile?.username.orEmpty(), profile?.school.orEmpty(), eduConnected, syncConnected) {
                setupStep = 0
            }
        } else {
            androidx.activity.compose.BackHandler(enabled = section != SchoolSection.HOME) {
                section = if (!wideLayout && section in moreSections && section != SchoolSection.MORE) SchoolSection.MORE else SchoolSection.HOME
            }
            AppShell(wideLayout, section, text, unread, initialsOf(profile?.username.orEmpty()), !busy, { section = it }) {
                Column(Modifier.fillMaxSize()) {
                    if (error.isNotEmpty()) Banner(error, error = true, modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp))
                    if (busy && section != SchoolSection.TIMETABLE) LinearProgressIndicator(Modifier.fillMaxWidth(), color = sp.accent, trackColor = sp.nested)
                    // Prüfungsfragen einmal pro Start, sobald Stundenplan und Notenbuch bereit sind.
                    val promptStore = profileStores?.book
                    val pendingQuestions = remember(promptStore, lessons, reminderLessons, homeRevision, gradeImports, syncedRevision) {
                        promptStore?.let { NativeGradeImport.pending(it.entries(), lessons + reminderLessons, java.time.LocalDateTime.now()).size } ?: 0
                    }
                    val questionsOn = homeCards.gradePromptsEnabled()
                    if (promptStore != null && authenticated && !busy && !promptsShown && homeRevision >= 0 && questionsOn) {
                        if (pendingQuestions > 0) NativeGradePromptDialog(promptStore, lessons + reminderLessons, english, ::requestSync) { promptsShown = true; gradeImports++ }
                        else if (lessons.isNotEmpty()) LaunchedEffect(Unit) { promptsShown = true }
                    }
                    when (section) {
                        SchoolSection.HOME -> {
                        val content = remember(lessons, reminderLessons, reminderRefresh, plannerRevision, messagesRevision, profileStores, courses, eduCacheScope, eduLoadedAt, english) {
                        val base = NativeHome.build(
                            lessons + reminderLessons, ModuleSnapshots.load(context, "exams")?.optJSONArray("items"), ModuleSnapshots.load(context, "homework")?.optJSONArray("items"),
                            profileStores?.planner?.snapshot()?.optJSONArray("homeworkDone")?.let { a -> (0 until a.length()).map { a.optString(it) }.toSet() }.orEmpty(),
                            java.time.LocalDateTime.now(), english,
                            news = ModuleSnapshots.load(context, "news")?.optJSONArray("items"),
                            holidays = ModuleSnapshots.load(context, "holidays")?.optJSONArray("items"),
                            messages = ModuleSnapshots.load(context, "messages")?.optJSONArray("items"),
                        )
                        val absLines = profile?.let { p ->
                            val id = NativeProfileSync.profileId(p.server, p.school, p.username)
                            val max = preferences.getInt("absenceThresholdHours:$id", 32)
                            val ledger = ModuleSnapshots.load(context, "absence_ledger")?.optJSONArray("items")
                            val basis = ModuleSnapshots.load(context, "absence_calendar")?.optJSONArray("items")?.optJSONObject(0)
                            WearExtras.absenceJson(ledger, basis, max, LocalDate.now())?.let { abs ->
                                val h = abs.optInt("h")
                                listOf(text("Unentschuldigt: $h / $max Std.", "Unexcused: $h / $max periods"))
                            }
                        }
                        val eduLines = if (eduConnected && eduCacheScope != null) {
                            val open = WearExtras.openDeadlines(
                                courses.orEmpty(), Instant.now(),
                                { eduCacheScope?.activities(EduvidualList.ASSIGNMENTS, it)?.value },
                                { eduCacheScope?.submission(it)?.value },
                            )
                            if (open.isEmpty()) listOf(text("Keine offenen Abgaben.", "No open deadlines."))
                            else open.take(3).map { "${it.course}: ${it.title}" }
                        } else null
                        base + listOfNotNull(absLines?.let { "absences" to it }, eduLines?.let { "eduvidual" to it }).toMap()
                    }
                            NativeHomeScreen(
                                homeCards, content, lessons + reminderLessons, text, wideLayout, homeRevision, profile?.username.orEmpty(),
                                stand = cacheTime?.let { text("Stand ", "As of ") + DateTimeFormatter.ofLocalizedDateTime(FormatStyle.SHORT).withLocale(text.locale).withZone(ZoneId.systemDefault()).format(it) }
                                    ?: if (authenticated && !loadFailed) text("Stand gerade eben", "Updated just now") else "",
                                questions = if (questionsOn && promptsShown) pendingQuestions else 0, busy = busy,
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
                        val sources = remember(stores, lessons, courses, plannerRevision, syncedRevision, messagesRevision, english) {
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
                        NativeSearchScreen(sources, english, repository = repository, online = authenticated, wide = wideLayout) { hit ->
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
                        }
                        SchoolSection.PLANNER -> {
                            profileStores?.let { stores ->
                        val examRows = remember(reminderRefresh, lessons) { NativeStudyPlan.exams(ModuleSnapshots.load(context, "exams")?.optJSONArray("items")) }
                        val classbookRows = remember(reminderRefresh, lessons) { NativeStudyPlan.classbook(ModuleSnapshots.load(context, "classreg")?.optJSONArray("items")) }
                        val materialRows = remember(courses, eduCacheScope, eduLoadedAt, section) { courses.orEmpty().map { it to eduCacheScope?.activities(EduvidualList.MATERIALS, it.id)?.value.orEmpty() } }
                        NativePlannerScreen(
                            stores.planner, english, syncedRevision, lessons,
                            exams = examRows, classbook = classbookRows, materials = materialRows,
                            subjectNames = (lessons + reminderLessons).filter { it.subject.isNotBlank() && it.longName.isNotBlank() }.associate { it.subject.uppercase() to it.longName },
                            homework = remember(reminderRefresh, lessons) { ModuleSnapshots.load(context, "homework")?.optJSONArray("items") },
                            book = stores.book,
                            edu = remember(courses, eduCacheScope, eduLoadedAt, section) {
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
                        }
                        SchoolSection.GRADES -> {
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
                        }
                        SchoolSection.MESSAGES -> profile?.let { NativeMessagesScreen(repository, it, authenticated, english, wideLayout, refreshKey = reminderRefresh) { messagesRevision++ } }
                        SchoolSection.ABSENCES -> profile?.let { NativeAbsenceScreen(repository, it, authenticated, english, openAbsenceExport, onAbsenceExportOpened) { plannerRevision++; requestSync() } }
                        SchoolSection.COURSES -> {
                            if (!eduConnected) EduvidualStep(text, eduBusy, eduFailed, { username, password -> loadEduvidual(username to password) }, null)
                            else EduvidualScreen(
                            repository, courses, eduCacheScope, eduLoadedAt?.takeIf { eduStale },
                            eduBusy, eduFailed, eduSaveFailed, english,
                            onRefresh = { loadEduvidual() },
                            onDisconnect = ::disconnectEduvidual,
                            onDeadlinesChanged = { reminderRefresh++ },
                            openAssignment = eduTarget, onAssignmentOpened = onEduTargetOpened,
                        )
                        }
                        SchoolSection.MORE -> MoreScreen(text, unread, profile?.username.orEmpty(), profile?.school.orEmpty()) { section = it }
                        SchoolSection.TIMETABLE -> {
                            TimetableScreen(
                                text, wideLayout, week, lessons, busy, cacheTime, loadFailed,
                                onWeek = { selected ->
                                    week = selected
                                    showCachedWeek(selected)
                                    busy = true
                                    error = ""
                                    scope.launch { try { loadWeek() } finally { busy = false } }
                                },
                                onToday = { if (week != currentWeek()) { week = currentWeek(); showCachedWeek(week); error = ""; refreshNow() } },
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
                    SchoolSection.SETTINGS -> Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
                        ScreenHeader(text("Einstellungen", "Settings"))
                        Column(Modifier.padding(horizontal = 16.dp).widthIn(max = 760.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            SettingsGroup(text("Profil", "Profile")) {
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                    Avatar(initialsOf(profile?.username.orEmpty()), 48.dp)
                                    Column(Modifier.weight(1f)) {
                                        Text(profile?.username.orEmpty(), fontWeight = FontWeight.Bold, color = sp.text1)
                                        Text(profile?.school.orEmpty(), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                    }
                                    SoftButton(text("Abmelden", "Sign out"), { signOut() }, enabled = !busy, contentColor = sp.cancelled)
                                }
                                savedProfiles.profiles.filter { ProfileBook.idOf(it) != profile?.let { p -> ProfileBook.idOf(p) } }.forEach { saved ->
                                    HorizontalDivider(color = sp.border)
                                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        Column(Modifier.weight(1f)) {
                                            Text(saved.username, color = sp.text1, fontWeight = FontWeight.Medium)
                                            Text(saved.school, style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                        }
                                        SoftButton(text("Wechseln", "Switch"), { busy = true; error = ""; scope.launch { authenticate(saved, true) } }, enabled = !busy)
                                        SoftButton(text("Entfernen", "Remove"), { profileToRemove = saved }, enabled = !busy, contentColor = sp.cancelled)
                                    }
                                }
                                HorizontalDivider(color = sp.border)
                                SoftButton(text("Profil hinzufügen", "Add profile"), { addingProfile = connected }, enabled = !busy, icon = Ico.add)
                            }
                            SettingsGroup(text("Darstellung", "Appearance")) {
                                Text(text("Design", "Theme"), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    ThemeMode.entries.forEach { mode ->
                                        Pill(when (mode) { ThemeMode.SYSTEM -> "System"; ThemeMode.LIGHT -> text("Hell", "Light"); ThemeMode.DARK -> text("Dunkel", "Dark"); ThemeMode.AMOLED -> "AMOLED" }, UiPrefs.mode == mode, { UiPrefs.setMode(context, mode) })
                                    }
                                }
                                Text(text("Akzentfarbe", "Accent color"), Modifier.padding(top = 6.dp), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                    accentKeys.forEach { key ->
                                        val picked = UiPrefs.accent == key
                                        Box(Modifier.size(38.dp).clip(CircleShape).background(accentSwatch(key)).border(if (picked) 3.dp else 0.dp, sp.text1, CircleShape).clickable { UiPrefs.setAccent(context, key) }, contentAlignment = Alignment.Center) {
                                            if (picked) Icon(androidx.compose.material.icons.Icons.Outlined.Check, key, tint = Color.White)
                                        }
                                    }
                                }
                                Text(text("Sprache", "Language"), Modifier.padding(top = 6.dp), style = MaterialTheme.typography.titleSmall, color = sp.text1)
                                Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    LanguageSync.Language.entries.forEach { option ->
                                        Pill(when (option) { LanguageSync.Language.de -> "Deutsch"; LanguageSync.Language.en -> "English"; LanguageSync.Language.system -> "System" }, language == option, { if (!syncBusy) changeLanguage(option) })
                                    }
                                }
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
                                            .clip(androidx.compose.foundation.shape.RoundedCornerShape(14.dp))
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
                                        Icon(Ico.next, null, tint = sp.text3)
                                    }
                                }
                                if (plannerEnabled["homework"] == true || plannerEnabled["exams"] == true || plannerEnabled["excuse"] == true || plannerEnabled["edu"] == true) {
                                    Row(
                                        Modifier
                                            .fillMaxWidth()
                                            .clip(androidx.compose.foundation.shape.RoundedCornerShape(14.dp))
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
                                        Icon(Ico.next, null, tint = sp.text3)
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
                                    scope.launch { PlatformHooks.setWearTransfer(context, enabled) }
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
                                Text(text("Gespeicherte Stundenpläne und Eduvidual-Daten. Anmeldungen, Noten und Planer bleiben.", "Saved timetables and Eduvidual data. Sign-ins, grades and planner stay."), style = MaterialTheme.typography.bodySmall, color = sp.text2)
                                SoftButton(text("Zwischenspeicher leeren", "Clear cache"), {
                                    StorageUsage.clear(context)
                                    eduCacheScope?.invalidate()
                                    cacheTime = null
                                    storageBytes = StorageUsage.bytes(context)
                                }, enabled = !busy && storageBytes > 0, icon = Ico.delete)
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
                }
            }
        }
    }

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
                    cache.clear(target)
                    eduCache.clear(target)
                    eduVault.clear(target)
                    EduFileDrafts(java.io.File(context.filesDir, "edu_file_drafts"), keystoreDraftSealer()).clearScope(eduCache.profileKey(target))
                    vault.saveBook(vault.loadBook().remove(ProfileBook.idOf(target)))
                    savedProfiles = vault.loadBook()
                    profileToRemove = null
                    reminderRefresh++ // the vault changed: re-save the reminder plan for the active profile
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

