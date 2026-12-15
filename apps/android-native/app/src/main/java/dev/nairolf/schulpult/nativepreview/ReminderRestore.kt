package dev.nairolf.schulpult.nativepreview

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest

internal object ReminderRestorePolicy {
    fun eligible(enabled: Boolean, member: Boolean, at: Long, now: Long, expiresAt: Long = Long.MAX_VALUE): Boolean =
        enabled && member && at > now && expiresAt > now
}

/** Stores only the already planned notification payloads, never credentials. */
internal object ReminderRestore {
    private const val PREFS = "reminder_restore"
    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private fun credentialToken(context: Context): String? {
        val encrypted = context.getSharedPreferences("native_credentials", Context.MODE_PRIVATE).getString("data", null) ?: return null
        return MessageDigest.getInstance("SHA-256").digest(encrypted.toByteArray()).joinToString("") { "%02x".format(it) }
    }
    fun save(context: Context, type: String, account: Credentials, entries: JSONArray) {
        val remembered = CredentialVault(context).load()
        val token = credentialToken(context)
        if (remembered == null || token == null || remembered.server != account.server || remembered.school != account.school || remembered.username != account.username) {
            clear(context, type); return
        }
        prefs(context).edit().putString(type, JSONObject().put("account", token).put("entries", entries).toString()).commit()
    }
    fun clear(context: Context, type: String) { prefs(context).edit().remove(type).commit() }
    fun load(context: Context, type: String): JSONArray? {
        return try {
            val data = JSONObject(prefs(context).getString(type, null) ?: return null)
            val token = credentialToken(context) ?: return null
            if (data.optString("account") != token) null else data.optJSONArray("entries")
        } catch (_: Exception) { null }
    }
}

class ReminderBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        val completion = goAsync()
        val app = context.applicationContext
        Thread {
            try {
                if (CredentialVault(app).load() != null) {
                    PlannerReminderScheduler.restore(app)
                    NextLessonReminderScheduler.restore(app)
                }
            } finally { completion.finish() }
        }.start()
    }
}
