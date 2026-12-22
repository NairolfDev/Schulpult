package dev.nairolf.schulpult.nativepreview

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONObject
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Each WebUntis profile has its own authenticated, encrypted Eduvidual credentials. */
internal class EduvidualVault(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("eduvidual_credentials", Context.MODE_PRIVATE)
    private val alias = "schulpult.eduvidual.credentials.v1"
    private fun profile(c: Credentials): String {
        val identity = listOf(c.server.trim().lowercase().removeSuffix("/"), c.school.trim(), c.username.trim())
            .joinToString("") { "${it.length}:$it" }
        return MessageDigest.getInstance("SHA-256").digest(identity.toByteArray()).joinToString("") { "%02x".format(it) }
    }
    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey(alias, null) as? SecretKey)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
        }.generateKey()
    }
    /** [token] nur nach der Anmeldung im Browser, dann ohne Passwort. */
    class Saved(val username: String, val password: String, val token: String)
    fun save(c: Credentials, username: String, password: String, token: String = "") {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()); updateAAD(profile(c).toByteArray()) }
        val encrypted = cipher.doFinal(JSONObject().put("username", username).put("password", password).put("token", token).toString().toByteArray())
        val value = JSONObject().put("iv", Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
            .put("data", Base64.encodeToString(encrypted, Base64.NO_WRAP)).toString()
        check(prefs.edit().putString(profile(c), value).commit())
    }
    fun load(c: Credentials): Saved? {
        val encrypted = prefs.getString(profile(c), null) ?: return null
        return runCatching {
            val value = JSONObject(encrypted)
            val iv = Base64.decode(value.getString("iv"), Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
                init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, iv))
                updateAAD(profile(c).toByteArray())
            }
            val decoded = cipher.doFinal(Base64.decode(value.getString("data"), Base64.NO_WRAP))
            val data = JSONObject(String(decoded, Charsets.UTF_8))
            Saved(data.getString("username"), data.getString("password"), data.optString("token"))
        }.getOrNull()
    }

    fun clear(c: Credentials) { prefs.edit().remove(profile(c)).apply() }
}
