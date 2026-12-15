package dev.nairolf.schulpult.nativepreview

import android.content.Context
import org.json.JSONObject
import java.security.MessageDigest

/** Keeps the editable cache and Firestore shadow together for one school and sync account. */
internal class NativeProfileStores(
    context: Context,
    credentials: Credentials,
    uid: String?,
) {
    val profileId = NativeProfileSync.profileId(credentials.server, credentials.school, credentials.username)
    private val prefs = context.applicationContext.getSharedPreferences("native_device_profiles", Context.MODE_PRIVATE)
    private val ownerKey = "$profileId:first"
    private val activeKey = "$profileId:active"
    private val cloudScope = uid?.let { user ->
        val hash = MessageDigest.getInstance("SHA-256").digest(user.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it.toInt() and 255) }
        "$profileId:$hash"
    }
    private val cacheScope = cloudScope ?: prefs.getString(activeKey, null)
    val book: NativeGradeBookStore
    val planner: NativePlannerStore

    init {
        if (cacheScope == null) {
            book = NativeGradeBookStore(context, credentials)
            planner = NativePlannerStore(context, credentials)
        } else {
            if (cloudScope != null && prefs.getString(activeKey, null) != cloudScope) {
                val change = prefs.edit().putString(activeKey, cloudScope)
                // The first sync account adopts the pre-sync local data. Other accounts start isolated.
                if (!prefs.contains(ownerKey)) {
                    change.putString(ownerKey, cloudScope)
                    change.putString("$cloudScope:book", NativeGradeBookStore(context, credentials).snapshot().toString())
                    change.putString("$cloudScope:planner", NativePlannerStore(context, credentials).snapshot().toString())
                }
                check(change.commit())
            }
            book = NativeGradeBookStore(object : NativeGradeBookStore.Storage {
                override fun read(key: String) = prefs.getString("$cacheScope:book", null)
                override fun write(key: String, value: String) {
                    check(prefs.edit().putString("$cacheScope:book", value).commit())
                }
            }, credentials)
            planner = NativePlannerStore(object : NativePlannerStore.Storage {
                override fun read(key: String) = prefs.getString("$cacheScope:planner", null)
                override fun write(key: String, value: String) {
                    check(prefs.edit().putString("$cacheScope:planner", value).commit())
                }
            }, credentials)
        }
    }

    class Request(
        val state: NativeProfileSync.State,
        val entries: Map<String, NativeProfileSync.Entry>,
        val stamps: Map<String, Long>,
    )

    fun prepare(): Request {
        val scope = checkNotNull(cloudScope)
        val state = prefs.getString("$scope:state", null)?.let { NativeProfileSync.State.decode(JSONObject(it)) }
            ?: NativeProfileSync.State()
        val gradeData = book.snapshot()
        val plannerData = planner.snapshot()
        val stamps = NativeProfileSync.stamps(gradeData) + NativeProfileSync.stamps(plannerData)
        val entries = state.prepare(NativeProfileSync.values(gradeData, plannerData), stamps)
        check(prefs.edit().putString("$scope:state", state.encode().toString()).commit())
        return Request(state, entries, stamps)
    }

    fun finish(request: Request, merged: Map<String, NativeProfileSync.Entry>): Boolean {
        val scope = checkNotNull(cloudScope)
        val gradeData = book.snapshot()
        val plannerData = planner.snapshot()
        val local = NativeProfileSync.values(gradeData, plannerData)
        val stamps = NativeProfileSync.stamps(gradeData) + NativeProfileSync.stamps(plannerData)
        val values = request.state.finish(merged, local, request.stamps, stamps)
        val (nextBook, nextPlanner) = NativeProfileSync.apply(values, gradeData, plannerData)
        request.state.observe(NativeProfileSync.values(nextBook, nextPlanner))
        check(prefs.edit()
            .putString("$scope:book", nextBook.toString())
            .putString("$scope:planner", nextPlanner.toString())
            .putString("$scope:state", request.state.encode().toString()).commit())
        book.applySynced(nextBook, persist = false)
        planner.applySynced(nextPlanner, persist = false)
        return values != local
    }
}
