package dev.nairolf.schulpult.nativepreview

import org.json.JSONArray
import java.io.File
import java.security.MessageDigest

/**
 * Files queued on this device for an assignment draft. They are only held back: nothing is ever sent
 * from here, the user must save them as a draft on Eduvidual and confirm. Stored in app-private storage;
 * directory names are hashes, file names live only in the index.
 */
internal class EduFileDrafts(private val root: File) {
    private fun hash(text: String) = MessageDigest.getInstance("SHA-256").digest(text.toByteArray(Charsets.UTF_8)).joinToString("") { "%02x".format(it) }
    // The part before ":" is the profile, so a removed profile takes its queue with it.
    private fun scopeDir(scope: String) = File(root, hash(scope.substringBefore(':')))
    private fun dir(scope: String, assignment: Long) = File(scopeDir(scope), hash("$scope|$assignment"))

    /** Replaces the queue; an empty list removes it. */
    fun save(scope: String, assignment: Long, files: List<EduFileAdd>) {
        val target = dir(scope, assignment)
        target.deleteRecursively()
        if (files.isEmpty()) return
        val queue = files.take(EduFiles.MAX_FILES).filter { EduFiles.validName(it.name) && it.bytes.isNotEmpty() && it.bytes.size <= EduFiles.MAX_FILE_BYTES }
        if (queue.isEmpty() || !target.mkdirs()) return
        queue.forEachIndexed { i, f -> File(target, "$i.bin").writeBytes(f.bytes) }
        File(target, "index.json").writeText(JSONArray(queue.map { it.name }).toString(), Charsets.UTF_8)
    }

    fun load(scope: String, assignment: Long): List<EduFileAdd> = runCatching {
        val target = dir(scope, assignment)
        val names = JSONArray(File(target, "index.json").readText(Charsets.UTF_8))
        (0 until names.length()).mapNotNull { i ->
            val file = File(target, "$i.bin")
            val name = names.getString(i)
            if (EduFiles.validName(name) && file.length() in 1..EduFiles.MAX_FILE_BYTES.toLong()) EduFileAdd(name, file.readBytes()) else null
        }.take(EduFiles.MAX_FILES)
    }.getOrDefault(emptyList())

    /** [scope] may be a profile id or a full cache scope. */
    fun clearScope(scope: String) { scopeDir(scope).deleteRecursively() }
}
