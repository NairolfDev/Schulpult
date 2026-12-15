package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import java.io.File
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** Authenticated encryption for queued files; [aad] binds a blob to its place so it cannot be swapped. */
internal interface DraftSealer {
    fun seal(plain: ByteArray, aad: ByteArray): ByteArray
    fun open(blob: ByteArray, aad: ByteArray): ByteArray
}

/** AES-GCM; blob = 12-byte IV + ciphertext. The key comes from the Android Keystore in the app, from a plain key in tests. */
internal class AesDraftSealer(private val key: () -> SecretKey) : DraftSealer {
    override fun seal(plain: ByteArray, aad: ByteArray): ByteArray {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()); updateAAD(aad) }
        return cipher.iv + cipher.doFinal(plain)
    }
    override fun open(blob: ByteArray, aad: ByteArray): ByteArray {
        require(blob.size > 12)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, blob, 0, 12)); updateAAD(aad)
        }
        return cipher.doFinal(blob, 12, blob.size - 12)
    }
}

/**
 * Files queued on this device for an assignment draft. They are only held back: nothing is ever sent
 * from here, the user must save them as a draft on Eduvidual and confirm. Stored in app-private storage;
 * directory names are hashes; file names and contents are encrypted (older unencrypted queues are dropped on load).
 */
internal class EduFileDrafts(private val root: File, private val sealer: DraftSealer) {
    private fun hash(text: String) = MessageDigest.getInstance("SHA-256").digest(text.toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it) }
    // The part before ":" is the profile, so a removed profile takes its queue with it.
    private fun aad(scope: String, assignment: Long, index: Int) = "$scope|$assignment|$index".toByteArray(Charsets.UTF_8)
    private fun scopeDir(scope: String) = File(root, hash(scope.substringBefore(':')))
    private fun dir(scope: String, assignment: Long) = File(scopeDir(scope), hash("$scope|$assignment"))

    /** Replaces the queue; an empty list removes it. */
    fun save(scope: String, assignment: Long, files: List<EduFileAdd>) {
        val target = dir(scope, assignment)
        target.deleteRecursively()
        if (files.isEmpty()) return
        val queue = files.take(EduFiles.MAX_FILES).filter { EduFiles.validName(it.name) && it.bytes.isNotEmpty() && it.bytes.size <= EduFiles.MAX_FILE_BYTES }
        if (queue.isEmpty() || !target.mkdirs()) return
        queue.forEachIndexed { i, f -> File(target, "$i.bin").writeBytes(sealer.seal(f.bytes, aad(scope, assignment, i))) }
        File(target, "index.json").writeBytes(sealer.seal(JSONArray(queue.map { it.name }).toString().toByteArray(Charsets.UTF_8), aad(scope, assignment, -1)))
    }

    fun load(scope: String, assignment: Long): List<EduFileAdd> = runCatching {
        val target = dir(scope, assignment)
        val names = JSONArray(String(sealer.open(File(target, "index.json").readBytes(), aad(scope, assignment, -1)), Charsets.UTF_8))
        (0 until names.length()).mapNotNull { i ->
            val file = File(target, "$i.bin")
            val name = names.getString(i)
            // 28 = IV + GCM tag overhead
            if (EduFiles.validName(name) && file.length() in 1..EduFiles.MAX_FILE_BYTES.toLong() + 28) EduFileAdd(name, sealer.open(file.readBytes(), aad(scope, assignment, i))) else null
        }.take(EduFiles.MAX_FILES)
    }.getOrDefault(emptyList())

    /** [scope] may be a profile id or a full cache scope. */
    fun clearScope(scope: String) { scopeDir(scope).deleteRecursively() }
}
