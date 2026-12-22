package dev.nairolf.schulpult.nativepreview

import android.content.Context
import android.net.ConnectivityManager
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.time.temporal.TemporalAdjusters
import java.util.concurrent.atomic.AtomicInteger

internal fun mondayOf(day: LocalDate): LocalDate = day.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))

/**
 * Ein angemeldetes Profil: Zugang und Zwischenspeicher gehören fest zusammen. Alle Ladewege laufen hier durch den
 * [SchoolStore]; Seiten zeigen nur, was dort liegt. Neue Datensätze: Schlüssel, Frist und Abruf ergänzen, fertig.
 */
internal class SchoolSession(
    val credentials: Credentials,
    val keep: Boolean,
    val store: SchoolStore,
    val repository: SchoolRepository = SchoolRepository(credentials),
    private val clean: (String) -> String = EduvidualCache::clean,
) {
    val scope = (if (keep) "" else SchoolStore.VOLATILE) + credentials.scopeId()
    /** Verbundenes Eduvidual-Konto; null, wenn keines verbunden ist. */
    var edu by mutableStateOf<EduvidualCache.Scope?>(null)

    // ---- WebUntis
    fun lessons(week: LocalDate): Pair<List<Lesson>, Instant>? =
        store.peek(scope, weekKey(week))?.let { saved -> runCatching { LessonJson.decode(saved.json) to saved.at }.getOrNull() }
    fun items(part: SchoolPart): JSONArray? = ModuleSnapshots.read(store, scope, part.key)?.optJSONArray("items")

    suspend fun week(week: LocalDate, force: Boolean = false) =
        store.refresh(scope, weekKey(week), CachePolicy.TIMETABLE, force) { LessonJson.encode(repository.timetable(week, week.plusDays(6))) }

    suspend fun part(part: SchoolPart, force: Boolean = false, today: LocalDate = LocalDate.now()) =
        store.refresh(scope, part.key, part.policy, force) { repository.part(part, today, yearStart(today)) }

    private fun yearStart(today: LocalDate): LocalDate? = store.peek(scope, SchoolPart.YEAR.key)
        ?.let { runCatching { NativeAbsenceStats.calendar(today, JSONObject(it.json), null, null).takeUnless { c -> c.yearFallback }?.start }.getOrNull() }

    /** Fehlzeiten brauchen den Beginn des Schuljahres, darum zuerst dieses. */
    suspend fun absences(force: Boolean = false) { part(SchoolPart.YEAR); part(SchoolPart.ABSENCES, force) }
    suspend fun absencesAfterReport(today: LocalDate = LocalDate.now()) =
        store.refreshAfterWrite(scope, SchoolPart.ABSENCES.key, CachePolicy.SCHOOL) { repository.part(SchoolPart.ABSENCES, today, yearStart(today)) }

    /** Alles Sichtbare, was älter als seine Frist ist; jeder Teil für sich, kein Fehler hält einen anderen auf. */
    suspend fun update(week: LocalDate, force: Boolean = false, today: LocalDate = LocalDate.now()) = coroutineScope {
        launch { week(week, force) }
        if (week != mondayOf(today)) launch { week(mondayOf(today), force) }
        launch { absences(force) }
        if (store.state(scope, UntisResource.unread.key).value.failure != LoadFailure.FORBIDDEN) launch { untisResource(UntisResource.unread, force) }
        SchoolPart.entries.filter { it.policy == CachePolicy.SCHOOL && it != SchoolPart.ABSENCES }.forEach { launch { part(it, force, today) } }
    }

    private fun loaded(week: LocalDate) = store.peek(scope, weekKey(week)) != null

    /** Wochen −1 bis +4 und Stammdaten im Voraus. Was die Schule nicht erlaubt, wird je Start nur einmal versucht. */
    suspend fun prefetch(today: LocalDate = LocalDate.now()) {
        for (offset in -CacheRules.WEEKS_BEFORE..CacheRules.WEEKS_AFTER) {
            val week = mondayOf(today).plusWeeks(offset.toLong())
            // Ohne Netz nicht weiter die Plätze belegen.
            if (store.prefetchDue(scope, weekKey(week), CachePolicy.TIMETABLE) && week(week).failure == LoadFailure.NETWORK && !loaded(week)) return
        }
        // Ob es die Bereiche überhaupt gibt, entscheidet über die Einträge unter „Mehr“ und bei den Nachrichten.
        for (what in listOf(UntisResource.permissions, UntisResource.officeClasses)) {
            if (store.state(scope, what.key).value.failure != LoadFailure.FORBIDDEN) untisResource(what)
        }
        SchoolPart.entries.filter { it.policy == CachePolicy.MASTER }.forEach {
            if (store.prefetchDue(scope, it.key, it.policy) && store.state(scope, it.key).value.failure != LoadFailure.FORBIDDEN) part(it, today = today)
        }
        loadServices(today)
    }

    fun entities(type: Int): List<SchoolEntity>? = SchoolPart.entries.first { it.entity == type }.let { part ->
        items(part)?.let { rows -> SchoolParsers.entities(rows, type) }
    }
    fun timeSlots(): List<Pair<Int, Int>> = items(SchoolPart.GRID)?.let(SchoolParsers::timeSlots).orEmpty()

    fun foreignKey(entity: SchoolEntity, week: LocalDate) = "foreign:${entity.type}:${entity.id}:$week"
    suspend fun foreignWeek(entity: SchoolEntity, week: LocalDate, force: Boolean = false) =
        store.refresh(scope, foreignKey(entity, week), CachePolicy.FOREIGN, force) { LessonJson.encode(repository.entityTimetable(entity.type, entity.id, week, week.plusDays(6))) }

    /** Klassendienste und Befreiungen ab heute für vier Wochen. */
    suspend fun loadServices(today: LocalDate = LocalDate.now(), force: Boolean = false) {
        fun day(date: LocalDate) = date.toString().replace("-", "")
        val person = try { repository.person() } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled } catch (_: Exception) { return }
        val (from, to) = day(today) to day(today.plusWeeks(4))
        if (force || store.state(scope, "exemptions").value.failure != LoadFailure.FORBIDDEN) untisResource(UntisResource.exemptions(person.id, from, to), force)
        val own = ownClass() ?: return
        if (force || store.state(scope, "classServices").value.failure != LoadFailure.FORBIDDEN) untisResource(UntisResource.services(own, from, to), force)
    }
    /** Nummer der eigenen Klasse, soweit WebUntis sie nennt. */
    fun ownClass(): Int? = NativeProfileDetails.classId(store.peek(scope, SchoolPart.PAGE_CONFIG.key)?.let { runCatching { JSONObject(it.json) }.getOrNull() }, items(SchoolPart.CLASSES))

    fun messageKey(id: Long) = "message:$id"
    /** Nur beim Öffnen: Der Abruf markiert die Nachricht in WebUntis als gelesen. Der Text ändert sich danach nicht mehr. */
    suspend fun message(id: Long, force: Boolean = false) = store.refresh(scope, messageKey(id), CachePolicy.MASTER, force || store.peek(scope, messageKey(id))?.let { NativeMessages.outdated(it.json) } == true) { NativeMessages.stored(repository.messageDetail(id)) }.also { entry ->
        if (entry.failure == null) {
            store.edit(scope, SchoolPart.MESSAGES.key) { NativeMessages.markRead(JSONArray(it), id).toString() }
            if (store.peek(scope, UntisResource.unread.key) != null) untisResource(UntisResource.unread, afterWrite = true)
        }
    }
    /** Ungelesene laut WebUntis; kennt die Schule die Zählung nicht, zählt der gespeicherte Posteingang. */
    fun unreadMessages(): Int = store.peek(scope, UntisResource.unread.key)?.let { runCatching { UntisExtras.unread(JSONObject(it.json)) }.getOrNull() }
        ?: items(SchoolPart.MESSAGES).objects().count(NativeHome::unread)
    fun unreadTalks(): Int = edu?.let { account -> store.peek(account.scope, account.key(EduResource.unreadTalks.key))?.json?.trim()?.toIntOrNull()?.coerceAtLeast(0) } ?: 0
    fun forbidden(key: String) = store.state(scope, key).value.failure == LoadFailure.FORBIDDEN

    // ---- Eduvidual
    /** [edu] ist das Konto, für das geladen wird; wechselt es inzwischen, wird das Ergebnis verworfen. */
    private suspend fun eduFetch(edu: EduvidualCache.Scope, block: suspend () -> String): String {
        check(this.edu === edu)
        return block().also { check(this.edu === edu) }
    }
    suspend fun eduCourses(edu: EduvidualCache.Scope, force: Boolean = false) =
        store.refresh(edu.scope, edu.coursesKey, CachePolicy.EDUVIDUAL, force) { eduFetch(edu) { EduvidualCodec.courses(repository.eduCourses(), clean) } }
    suspend fun eduDeadlines(edu: EduvidualCache.Scope, force: Boolean = false): SchoolStore.Entry =
        store.refresh(edu.scope, edu.deadlinesKey, CachePolicy.EDUVIDUAL, force) { eduFetch(edu) { EduvidualCodec.deadlines(repository.eduDeadlines(Instant.now()), clean) } }

    /** Zustand der Fristen; „Keine offenen Abgaben“ steht nur bei geladenen Daten. */
    fun deadlineState(edu: EduvidualCache.Scope, now: Instant = Instant.now()): LoadState {
        fun state(key: String) = store.state(edu.scope, key).value.state
        if (WearExtras.openDeadlines(edu, now).isNotEmpty()) return LoadState.CONTENT
        return WearExtras.deadlineState(state(edu.deadlinesKey), state(edu.coursesKey), edu.courses()?.value?.map { state(edu.listKey(EduvidualList.ASSIGNMENTS, it.id)) })
    }

    suspend fun eduList(edu: EduvidualCache.Scope, list: EduvidualList, id: Long, courseId: Long = 0, force: Boolean = false, afterWrite: Boolean = false): SchoolStore.Entry {
        val fetch: suspend () -> String = { eduFetch(edu) { EduvidualCodec.page(repository.eduActivities(list, id, courseId), clean) } }
        val key = edu.listKey(list, id)
        return if (afterWrite) store.refreshAfterWrite(edu.scope, key, CachePolicy.EDUVIDUAL, fetch) else store.refresh(edu.scope, key, CachePolicy.EDUVIDUAL, force, fetch)
    }
    suspend fun eduSubmission(edu: EduvidualCache.Scope, id: Long, force: Boolean = false, afterWrite: Boolean = false): SchoolStore.Entry {
        val fetch: suspend () -> String = { eduFetch(edu) { EduvidualCodec.submission(repository.eduSubmission(id), clean) } }
        val key = edu.submissionKey(id)
        return if (afterWrite) store.refreshAfterWrite(edu.scope, key, CachePolicy.EDUVIDUAL, fetch) else store.refresh(edu.scope, key, CachePolicy.EDUVIDUAL, force, fetch)
    }

    /** Bereich ohne eigene Methode, siehe [EduResource]. */
    suspend fun eduResource(edu: EduvidualCache.Scope, what: EduResource, force: Boolean = false, afterWrite: Boolean = false): SchoolStore.Entry {
        val fetch: suspend () -> String = { eduFetch(edu) {
            val (me, answer) = repository.eduGetAs(what.function, what.params)
            (SafePage.scrub(answer) as Any).also { if (it is JSONObject) it.put("me", me) }.toString()
        } }
        return if (afterWrite) store.refreshAfterWrite(edu.scope, edu.key(what.key), what.policy, fetch) else store.refresh(edu.scope, edu.key(what.key), what.policy, force, fetch)
    }
    fun chapterKey(edu: EduvidualCache.Scope, item: EduvidualItem) = edu.key("chapter:${item.id}:${sha256("${EduvidualCodec.fileAddress(item.fileUrl)}|${item.at}|${item.size}").take(16)}")
    suspend fun eduChapter(edu: EduvidualCache.Scope, item: EduvidualItem, force: Boolean = false) =
        store.refresh(edu.scope, chapterKey(edu, item), CachePolicy.EDUVIDUAL, force) { eduFetch(edu) { JSONObject().put("html", SafePage.withoutToken(repository.eduChapter(item))).toString() } }
    /** Die freigegebenen Funktionen liegen auch im Zwischenspeicher, damit die Einträge ohne Netz stehen bleiben. */
    fun eduAllows(edu: EduvidualCache.Scope, function: String): Boolean =
        store.peek(edu.scope, edu.functionsKey)?.let { saved -> runCatching { JSONArray(saved.json) }.getOrNull() }?.let { a -> a.length() == 0 || (0 until a.length()).any { a.optString(it) == function } } ?: true

    suspend fun untisResource(what: UntisResource, force: Boolean = false, afterWrite: Boolean = false): SchoolStore.Entry {
        val fetch: suspend () -> String = { SafePage.scrub(repository.untisGet(what.path, what.params)).toString() }
        return if (afterWrite) store.refreshAfterWrite(scope, what.key, what.policy, fetch) else store.refresh(scope, what.key, what.policy, force, fetch)
    }

    suspend fun eduUpdate(force: Boolean = false) {
        val account = edu ?: return
        coroutineScope {
            launch { store.refresh(account.scope, account.functionsKey, CachePolicy.EDUVIDUAL, force) { eduFetch(account) { JSONArray(repository.eduFunctions().toList()).toString() } } }
            launch { eduResource(account, EduResource.unreadTalks, force) }
            launch { eduCourses(account, force) }
            launch { eduDeadlines(account, force) }
            launch { eduList(account, EduvidualList.NOTIFICATIONS, 0, force = force) }
        }
    }

    /** Inhalte aller Kurse, höchstens alle sechs Stunden und mit zwei Plätzen, damit Angetipptes nicht wartet. */
    suspend fun eduPrefetch() {
        val account = edu ?: return
        val slots = Semaphore(2)
        val failures = AtomicInteger()
        val lists = listOf(EduvidualList.ASSIGNMENTS, EduvidualList.MATERIALS, EduvidualList.FORUMS, EduvidualList.QUIZZES, EduvidualList.GRADES)
        val more = listOf<(Long) -> EduResource>(EduResource::contents, EduResource::quizzes, EduResource::page)
        coroutineScope {
            for (what in more) for (course in account.courses()?.value.orEmpty()) launch {
                slots.withPermit {
                    val resource = what(course.id)
                    if (failures.get() < 3 && edu === account && store.prefetchDue(account.scope, account.key(resource.key), resource.policy) &&
                        store.state(account.scope, account.key(resource.key)).value.failure != LoadFailure.FORBIDDEN &&
                        eduResource(account, resource).failure == LoadFailure.NETWORK) failures.incrementAndGet()
                }
            }
            for (list in lists) for (course in account.courses()?.value.orEmpty()) launch {
                slots.withPermit {
                    val key = account.listKey(list, course.id)
                    if (failures.get() < 3 && edu === account && store.prefetchDue(account.scope, key, CachePolicy.EDUVIDUAL) &&
                        store.state(account.scope, key).value.failure != LoadFailure.FORBIDDEN &&
                        eduList(account, list, course.id).failure == LoadFailure.NETWORK) failures.incrementAndGet() // kein Netz: nicht alle Kurse durchprobieren
                }
            }
        }
        // Abgabestatus der offenen Aufgaben, damit Erledigtes nicht als offen erscheint.
        for (due in WearExtras.assignmentDeadlines(account, Instant.now())) {
            if (edu !== account || failures.get() >= 3) return
            if (store.prefetchDue(account.scope, account.submissionKey(due.id), CachePolicy.EDUVIDUAL) &&
                eduSubmission(account, due.id).failure == LoadFailure.NETWORK) failures.incrementAndGet()
        }
    }

    companion object {
        fun weekKey(week: Any) = "timetable:$week"
    }
}

/**
 * Anwendungsweiter Halter für Zwischenspeicher und Sitzung. Er überlebt Drehen und Hell/Dunkel-Wechsel und wird vom
 * Hintergrundabgleich und den Widgets mitbenutzt.
 */
internal class SchoolHub private constructor(context: Context) {
    private val app = context.applicationContext
    private val work = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val files = FileStorage(storeDir(app), keystoreDraftSealer())
    val store = SchoolStore(files, Instant::now)
    val edu = EduvidualCache(app, store)
    val vault = CredentialVault(app)
    val eduVault = EduvidualVault(app)
    val firebase by lazy { FirebaseLanguageClient() }
    var syncUid by mutableStateOf<String?>(null)
    var session by mutableStateOf<SchoolSession?>(null)
        private set
    var eduSaveFailed by mutableStateOf(false)
    private var refreshJob: Job? = null
    private var aheadJob: Job? = null

    init {
        LegacyCache.migrate(app, store)
        session = vault.loadBook().active?.let(::saved)
        session?.let { ModuleSnapshots.activate(app, it.scope, it.credentials) }
        work.launch(Dispatchers.IO) { files.prune(Instant.now().minus(CacheRules.KEEP_WEEKS * 7L, ChronoUnit.DAYS)) }
    }

    /** Gemerktes Profil: sofort mit gespeichertem Stand, angemeldet wird mit der ersten Anfrage. */
    private fun saved(credentials: Credentials) = SchoolSession(credentials, keep = true, store).also { session ->
        eduVault.load(credentials)?.let { session.connect(it) }
    }
    private fun SchoolSession.connect(saved: EduvidualVault.Saved) {
        if (saved.token.isEmpty()) repository.eduConnect(saved.username, saved.password) else repository.eduConnectToken(saved.token)
        edu = this@SchoolHub.edu.scope(credentials, saved.username)
    }
    /** Dieselbe Sitzung wie in der App, damit Hintergrund und App sich Anfragen teilen. */
    fun sessionFor(credentials: Credentials): SchoolSession = session?.takeIf {
        it.keep && ProfileBook.idOf(it.credentials) == ProfileBook.idOf(credentials) && it.credentials.password == credentials.password && it.credentials.secret == credentials.secret
    } ?: saved(credentials)

    fun open(credentials: Credentials, keep: Boolean, repository: SchoolRepository? = null) {
        val next = if (repository == null) saved(credentials) else SchoolSession(credentials, keep, store, repository)
        if (repository != null && keep) eduVault.load(credentials)?.let { next.connect(it) }
        // Daten eines früheren Besuchs ohne „Anmeldung merken“ nie wieder zeigen.
        if (!keep) {
            store.clear(next.scope)
            store.clear(credentials.scopeId())
            store.clear(FileStorage.SEALED + credentials.scopeId())
            offline(credentials).clear()
        }
        refreshJob?.cancel(); aheadJob?.cancel()
        eduSaveFailed = false
        leaveEduWeb()
        session = next
        ModuleSnapshots.activate(app, next.scope, credentials)
    }

    fun close() {
        val old = session ?: return
        refreshJob?.cancel(); aheadJob?.cancel()
        leaveEduWeb()
        session = null
        old.edu = null
        old.repository.eduDisconnect()
        forget(old.credentials)
        ModuleSnapshots.deactivate(app)
    }

    /** Löscht nur dieses Profil. Noten und Planer bleiben für eine spätere Anmeldung. */
    fun forget(credentials: Credentials) {
        store.clear(credentials.scopeId())
        store.clear(SchoolStore.VOLATILE + credentials.scopeId())
        forgetEdu(credentials)
        untisDrafts.clear(FileStorage.SEALED + credentials.scopeId())
        EduFileDrafts(File(app.filesDir, "edu_file_drafts"), keystoreDraftSealer()).clearScope(credentials.scopeId())
    }
    private fun forgetEdu(credentials: Credentials) {
        edu.clear(credentials)
        eduVault.clear(credentials)
        offline(credentials).clear()
    }

    /** Wirft, wenn die Anmeldung scheitert; eine bestehende Verbindung bleibt dann, wie sie war. */
    suspend fun connectEdu(username: String, password: String, remember: Boolean) {
        val session = session ?: return
        session.repository.eduLogin(username, password)
        connected(session, username, password, "", remember)
    }
    private fun connected(session: SchoolSession, username: String, password: String, token: String, remember: Boolean) {
        if (this.session !== session) return
        val keep = remember && session.keep
        eduSaveFailed = keep && runCatching { eduVault.save(session.credentials, username, password, token) }.isFailure
        session.edu = edu.scope(session.credentials, username, keep && !eduSaveFailed)
        sync()
    }

    // ---- Anmeldung im Browser. Der passport liegt am Gerät, weil Android die App währenddessen beenden darf; er gilt genau einmal.
    private val sso = app.getSharedPreferences("eduvidual_sso", Context.MODE_PRIVATE)
    /** Läuft die Prüfung eines Links gerade, und ist die letzte gescheitert? */
    var ssoBusy by mutableStateOf(false)
        private set
    var ssoFailed by mutableStateOf(false)
    /** Adresse für den Browser. */
    fun startSso(remember: Boolean): String? {
        val session = session ?: return null
        val passport = EduvidualSso.passport()
        ssoFailed = false
        sso.edit().putString("passport", passport).putString("profile", session.credentials.scopeId()).putBoolean("remember", remember).apply()
        return EduvidualSso.launchUrl(passport)
    }
    /** Link aus dem Browser. Ohne eigene, zu diesem Profil gehörende Anmeldung geschieht nichts. */
    fun finishSso(link: String) {
        val session = session ?: return
        val passport = sso.getString("passport", null) ?: return
        val remember = sso.getBoolean("remember", false)
        val own = sso.getString("profile", null) == session.credentials.scopeId()
        val token = EduvidualSso.token(link, passport)
        if (!own || token == null) { ssoFailed = true; return }
        sso.edit().clear().apply()
        ssoBusy = true
        ui.launch {
            try { connected(session, session.repository.eduLoginToken(token), "", token, remember); ssoFailed = false }
            catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
            catch (_: Exception) { ssoFailed = true }
            finally { ssoBusy = false }
        }
    }

    // ---- Tests und Entwürfe
    private val ui = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val untisDrafts = FileStorage(File(app.noBackupFilesDir, "untis_drafts"), keystoreDraftSealer())
    /** Was gerade gesendet wird. Drehen oder Wegtippen bricht nichts ab, sonst bliebe ein schon gesendeter Text als Entwurf stehen. */
    var sending by mutableStateOf(emptySet<String>())
        private set
    fun send(key: String, work: suspend () -> Unit) {
        if (key in sending) return
        sending = sending + key
        ui.launch { try { work() } finally { sending = sending - key } }
    }
    private var unsentMessages: Pair<SchoolSession, LocalDrafts>? = null
    /** Nicht gesendete WebUntis-Nachrichten dieses Profils; dieselbe Ablage für alle Seiten. */
    fun messageDrafts(session: SchoolSession): LocalDrafts = unsentMessages?.takeIf { it.first === session }?.second
        ?: LocalDrafts(untisDrafts, FileStorage.SEALED + session.credentials.scopeId(), session.keep).also { unsentMessages = session to it }
    /** Der laufende Test. Er hängt an der App, nicht an der Seite: Nach dem Drehen gibt es keinen zweiten Schreiber. */
    var quiz by mutableStateOf<QuizRun?>(null)
        private set
    fun quizPort(session: SchoolSession, edu: EduvidualCache.Scope): QuizPort = object : QuizPort {
        override suspend fun read(function: String, params: Map<String, String>) = session.repository.eduGet(function, params) as JSONObject
        override suspend fun write(function: String, params: Map<String, String>): JSONObject {
            check(session.edu === edu)
            return session.repository.eduPost(function, params) as JSONObject
        }
        override fun now() = System.currentTimeMillis()
        override fun later(ms: Long, run: () -> Unit): () -> Unit = ui.launch { delay(ms); run() }.let { job -> { job.cancel() } }
        override fun load(key: String) = edu.unsent.load(edu.draftKey("quiz:$key"))
        override fun keep(key: String, value: String?) { if (session.edu === edu) edu.unsent.keep(edu.draftKey("quiz:$key"), value) }
    }
    fun startQuiz(session: SchoolSession, edu: EduvidualCache.Scope, quiz: EduCourse.Quiz, intro: QuizIntro, password: String): QuizRun =
        QuizRun(quizPort(session, edu), ui, quiz.id, quiz.title, quiz.sequential, password).also { run ->
            this.quiz = run
            run.start(intro.running)
            // Auch auf einer anderen Seite der App: Das Ende der Zeit und die erneuten Versuche hängen nicht an der Testseite.
            ui.launch { while (this@SchoolHub.quiz === run) { delay(1_000); run.tick() } }
        }
    fun leaveQuiz() { quiz = null }
    /** Anmeldungen in der Web-Ansicht gelten für alle Profile, darum bei jedem Wechsel weg damit. */
    private fun leaveEduWeb() {
        quiz = null
        ui.launch { runCatching { android.webkit.CookieManager.getInstance().removeAllCookies(null); android.webkit.WebStorage.getInstance().deleteAllData() } }
    }
    fun disconnectEdu() {
        val session = session ?: return
        session.edu = null
        session.repository.eduDisconnect()
        leaveEduWeb()
        forgetEdu(session.credentials)
        eduSaveFailed = false
        work.launch { PlatformHooks.updateWearExtras(app, "due", null) }
    }

    /** Lädt im Hintergrund, was älter als seine Frist ist, danach voraus. Bedienung wartet nie darauf. */
    fun sync(week: LocalDate = mondayOf(LocalDate.now()), force: Boolean = false): Job? {
        val session = session ?: return null
        if (force) session.repository.retryLogin()
        val job = work.launch { refresh(session, week, force) }
        refreshJob = job
        if (aheadJob?.isActive != true) aheadJob = work.launch { job.join(); ahead(session) }
        return job
    }

    suspend fun refresh(session: SchoolSession, week: LocalDate = mondayOf(LocalDate.now()), force: Boolean = false) {
        coroutineScope {
            launch { session.update(week, force) }
            launch { session.eduUpdate(force) }
        }
        publish(session)
    }

    suspend fun ahead(session: SchoolSession) {
        session.prefetch()
        session.eduPrefetch()
        publish(session)
        prefetchFiles(session)
    }

    /** Widgets und Uhr aus dem gespeicherten Stand, mit der Zeit dieses Standes. */
    suspend fun publish(session: SchoolSession, today: LocalDate = LocalDate.now()) {
        PlatformHooks.refreshWidgets(app)
        val snapshot = PlatformHooks.snapshot(app, session, today) ?: return
        val active = this.session
        if (active != null && active !== session) return
        try {
            PlatformHooks.publishTimetable(app, snapshot, PlatformHooks.buildWeeklyPayload(session.lessons(mondayOf(today))!!.first, snapshot.getString("at")))
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            // The timetable and local widget are still usable without a paired watch.
        }
    }

    // ---- Dateien
    private val settings = app.getSharedPreferences("native_settings", Context.MODE_PRIVATE)
    var filePrefetch: FilePrefetch
        get() = FilePrefetch.of(settings.getString("filePrefetch", null))
        set(value) { settings.edit().putString("filePrefetch", value.id).apply() }
    var filePrefetchLimitMb: Int
        get() = settings.getInt("filePrefetchLimitMb", FilePrefetch.DEFAULT_LIMIT_MB).coerceIn(50, 10_000)
        set(value) { settings.edit().putInt("filePrefetchLimitMb", value).apply() }
    private val limitBytes get() = filePrefetchLimitMb * 1024L * 1024
    private fun metered() = (app.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager).isActiveNetworkMetered

    fun offline(credentials: Credentials) = OfflineFiles(OfflineFiles.root(app), credentials)

    /** Die Datei aus dem App-Speicher, sonst frisch geladen und dort abgelegt. */
    suspend fun file(session: SchoolSession, item: EduvidualItem): File {
        val offline = offline(session.credentials)
        return offline.find(item) ?: store.request { offline.save(item) { session.repository.eduSaveMaterial(item, it) } }.also { offline.trim(limitBytes, keep = it) }
    }

    /** Anhang einer WebUntis-Nachricht; liegt danach wie eine Unterlage am Gerät. */
    suspend fun messageFile(session: SchoolSession, id: String, name: String): File {
        val item = EduvidualItem(0, name, fileUrl = "webuntis:$id", fileName = name)
        val offline = offline(session.credentials)
        return offline.find(item) ?: offline.save(item) { session.repository.untisAttachment(id, it) }.also { offline.trim(limitBytes, keep = it) }
    }

    /** Bilder einer Seite als `data:`; [base] löst relative Adressen auf. Fremde Rechner werden nie gefragt, Fehlendes fehlt einfach. */
    suspend fun images(session: SchoolSession, html: String, base: String = ""): Map<String, String> {
        val found = java.util.concurrent.ConcurrentHashMap<String, String>()
        kotlinx.coroutines.withTimeoutOrNull(20_000) {
            coroutineScope {
                SafePage.imageSources(html).take(60).forEach { source -> launch(Dispatchers.IO) {
                    try {
                        val address = source.replace("/tokenpluginfile.php//", "/pluginfile.php/").let { if (base.isEmpty()) it else java.net.URI(EduvidualCodec.fileAddress(base)).resolve(it).toString() }
                        val file = file(session, EduvidualItem(0, "bild", fileUrl = address, fileName = address.substringBefore('?').substringAfterLast('/')))
                        if (file.length() <= EduFiles.MAX_FILE_BYTES) SafePage.dataUri(file.readBytes())?.let { found[source] = it }
                    } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled } catch (_: Exception) { /* bleibt beim Ersatztext */ }
                } }
            }
        }
        return found
    }

    private suspend fun prefetchFiles(session: SchoolSession) {
        val account = session.edu?.takeIf { it.persistent } ?: return
        val offline = offline(session.credentials)
        val items = account.courses()?.value.orEmpty().flatMap { account.activities(EduvidualList.MATERIALS, it.id)?.value.orEmpty() }
        for (item in OfflineFiles.plan(items, offline::saved, offline.bytes(), limitBytes)) {
            // Vor jeder Datei neu prüfen: WLAN, Einstellung und Konto können sich inzwischen geändert haben.
            if (session.edu !== account || !filePrefetch.allowed(metered())) return
            try {
                store.request { offline.save(item) { session.repository.eduSaveMaterial(item, it) } }
            } catch (cancelled: kotlinx.coroutines.CancellationException) {
                throw cancelled
            } catch (_: Exception) { /* Beim nächsten Mal wieder. */ }
            if (session.edu !== account) { offline.clear(); return }
        }
    }

    companion object {
        @Volatile private var instance: SchoolHub? = null
        fun get(context: Context): SchoolHub = instance ?: synchronized(this) { instance ?: SchoolHub(context).also { instance = it } }
        fun storeDir(context: Context) = File(context.applicationContext.noBackupFilesDir, "store")
    }
}
