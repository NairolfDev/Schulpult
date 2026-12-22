package dev.nairolf.schulpult.nativepreview

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyStore
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey

/** Non-exportable Android Keystore key for queued Eduvidual files. */
internal fun keystoreDraftSealer(): DraftSealer = AesDraftSealer { draftKey }

// Der Schlüsselzugriff ist langsam; der Verweis darauf reicht einmal je Prozess.
private val draftKey: SecretKey by lazy {
    val alias = "schulpult.eduvidual.filedrafts.v1"
    val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
    (store.getKey(alias, null) as? SecretKey) ?: KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
        init(KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
    }.generateKey()
}
