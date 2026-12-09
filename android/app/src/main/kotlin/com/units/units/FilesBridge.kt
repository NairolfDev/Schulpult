package com.units.units

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.view.Display
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.IOException
import java.util.concurrent.Executors

/** Schulpult's own provider, so it never clashes with a plugin's FileProvider. */
class SchulpultFileProvider : FileProvider()

/**
 * Channel `schulpult/files`: is this a desktop (Chromebook/Googlebook, a phone
 * on an external monitor), opening downloaded course files in other apps, and
 * the Unterlagen-Ordner picked through the system (SAF).
 */
class FilesBridge(private val activity: Activity) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isDesktop" -> result.success(isDesktop())
            "open" -> open(call.argument<String>("path")!!, call.argument<String>("mime"), result)
            "docsList", "docsRead", "docsWrite", "docsDelete", "docsCheck" -> docs(call, result)
            else -> result.notImplemented()
        }
    }

    private fun isDesktop(): Boolean {
        val pm = activity.packageManager
        if (pm.hasSystemFeature(PackageManager.FEATURE_PC)) return true
        if (pm.systemAvailableFeatures.any { it.name?.startsWith("org.chromium.arc") == true }) return true
        // A phone on an external monitor shows the app on another display.
        val display = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            activity.display
        } else {
            @Suppress("DEPRECATION")
            activity.windowManager.defaultDisplay
        }
        return display != null && display.displayId != Display.DEFAULT_DISPLAY
    }

    private fun open(path: String, mime: String?, result: MethodChannel.Result) {
        val file = File(path)
        val type = mime?.takeIf { it.isNotEmpty() }
            ?: MimeTypeMap.getSingleton().getMimeTypeFromExtension(file.extension.lowercase())
            ?: "application/octet-stream"
        try {
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.files", file)
            val intent = Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, type)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            activity.startActivity(intent)
            result.success(null)
        } catch (e: ActivityNotFoundException) {
            result.error("no_app", "No app opens $type", null)
        } catch (e: IllegalArgumentException) {
            result.error("denied", "Not a downloaded course file", null)
        }
    }

    // ---- Unterlagen-Ordner (SAF) ------------------------------------------
    // Relative paths with '/'. Runs on its own thread: a cloud folder can be
    // slow. Errors: no_access (the permission is gone), not_writable (rest).

    private val resolver get() = activity.contentResolver

    private fun docs(call: MethodCall, result: MethodChannel.Result) {
        val tree = Uri.parse(call.argument<String>("tree")!!)
        val rel = call.argument<String>("rel") ?: ""
        io.execute {
            try {
                val value: Any? = when (call.method) {
                    "docsList" -> list(tree)
                    "docsRead" -> idOf(tree, rel)?.let { read(docUri(tree, it)) }
                    "docsWrite" -> {
                        write(tree, rel, call.argument<String>("path"), call.argument<ByteArray>("bytes"))
                        null
                    }
                    "docsDelete" -> {
                        delete(tree, rel)
                        null
                    }
                    else -> {
                        check(tree)
                        null
                    }
                }
                activity.runOnUiThread { result.success(value) }
            } catch (e: SecurityException) {
                activity.runOnUiThread { result.error("no_access", e.message, null) }
            } catch (e: Exception) {
                activity.runOnUiThread { result.error("not_writable", e.message, null) }
            }
        }
    }

    private class Child(val id: String, val name: String, val dir: Boolean, val size: Long?, val modified: Long?)

    private fun rootId(tree: Uri): String = DocumentsContract.getTreeDocumentId(tree)

    private fun docUri(tree: Uri, id: String): Uri = DocumentsContract.buildDocumentUriUsingTree(tree, id)

    private fun children(tree: Uri, parent: String): List<Child> {
        val cols = arrayOf(
            Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_MIME_TYPE,
            Document.COLUMN_SIZE, Document.COLUMN_LAST_MODIFIED,
        )
        val cursor = resolver.query(DocumentsContract.buildChildDocumentsUriUsingTree(tree, parent), cols, null, null, null)
            ?: throw IOException("cannot list the folder")
        return cursor.use { c ->
            buildList {
                while (c.moveToNext()) {
                    add(Child(
                        c.getString(0),
                        c.getString(1) ?: "",
                        c.getString(2) == Document.MIME_TYPE_DIR,
                        if (c.isNull(3)) null else c.getLong(3),
                        if (c.isNull(4)) null else c.getLong(4).takeIf { it > 0 },
                    ))
                }
            }
        }
    }

    /**
     * Document id at [rel], null if there is none. After [list] the cache answers alone.
     * Case is ignored, like the phone's storage does ("woche 3" is "Woche 3").
     */
    private fun idOf(tree: Uri, rel: String): String? {
        if (rel.isEmpty()) return rootId(tree)
        if (idsTree == tree.toString()) return ids[rel]
        val parent = idOf(tree, rel.substringBeforeLast('/', "")) ?: return null
        val name = rel.substringAfterLast('/')
        return children(tree, parent).firstOrNull { it.name.equals(name, ignoreCase = true) }?.id
    }

    /** Every file: rel → [size, last change or null]. */
    private fun list(tree: Uri): Map<String, List<Long?>> {
        val found = HashMap<String, String>()
        val out = HashMap<String, List<Long?>>()
        fun walk(id: String, prefix: String) {
            for (c in children(tree, id)) {
                val rel = prefix + c.name
                found[rel] = c.id
                if (c.dir) walk(c.id, "$rel/") else out[rel] = listOf(c.size ?: 0L, c.modified)
            }
        }
        walk(rootId(tree), "")
        ids.clear()
        ids.putAll(found)
        idsTree = tree.toString()
        return out
    }

    private fun read(uri: Uri): ByteArray =
        resolver.openInputStream(uri)?.use { it.readBytes() } ?: throw IOException("cannot read $uri")

    /**
     * Overwrites in place ("wt"), so no "(1)" copies. A failed write leaves a half file until the
     * next sync replaces it; a document made for it goes again.
     */
    private fun write(tree: Uri, rel: String, path: String?, bytes: ByteArray?) {
        var parent = rootId(tree)
        var at = ""
        for (name in rel.split('/').dropLast(1)) {
            at = if (at.isEmpty()) name else "$at/$name"
            parent = idOf(tree, at) ?: create(tree, parent, at, Document.MIME_TYPE_DIR)
        }
        val existing = idOf(tree, rel)
        val id = existing ?: create(tree, parent, rel, mimeOf(rel))
        try {
            val out = resolver.openOutputStream(docUri(tree, id), "wt") ?: throw IOException("cannot write $rel")
            out.use { sink ->
                if (path != null) FileInputStream(path).use { it.copyTo(sink) } else sink.write(bytes ?: ByteArray(0))
            }
        } catch (e: Exception) {
            if (existing == null) {
                runCatching { DocumentsContract.deleteDocument(resolver, docUri(tree, id)) }
                ids.remove(rel)
            }
            throw e
        }
    }

    /** Creates [rel] in [parent]. A provider that changes the name would make the next list miss it. */
    private fun create(tree: Uri, parent: String, rel: String, mime: String): String {
        val name = rel.substringAfterLast('/')
        var uri = DocumentsContract.createDocument(resolver, docUri(tree, parent), mime, name)
            ?: throw IOException("cannot create $rel")
        if (displayName(uri) != name) {
            uri = runCatching { DocumentsContract.renameDocument(resolver, uri, name) }.getOrNull() ?: uri
            if (displayName(uri) != name) {
                runCatching { DocumentsContract.deleteDocument(resolver, uri) }
                // Taken in other case, or made by another app since the list: use that one.
                val same = children(tree, parent).firstOrNull { it.name.equals(name, ignoreCase = true) }
                    ?: throw IOException("the folder renamed $rel")
                if (idsTree == tree.toString()) ids[rel] = same.id
                return same.id
            }
        }
        val id = DocumentsContract.getDocumentId(uri)
        if (idsTree == tree.toString()) ids[rel] = id
        return id
    }

    private fun displayName(uri: Uri): String? =
        resolver.query(uri, arrayOf(Document.COLUMN_DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        }

    private fun mimeOf(name: String): String =
        MimeTypeMap.getSingleton().getMimeTypeFromExtension(name.substringAfterLast('.', "").lowercase())
            ?: "application/octet-stream"

    private fun delete(tree: Uri, rel: String) {
        if (rel.isEmpty()) return // never the picked folder itself
        val id = idOf(tree, rel) ?: return
        DocumentsContract.deleteDocument(resolver, docUri(tree, id))
        ids.remove(rel)
    }

    /** The lasting permission is there and a test folder with a file can be written. */
    private fun check(tree: Uri) {
        val wanted = Uri.decode(tree.toString())
        val granted = resolver.persistedUriPermissions.any {
            Uri.decode(it.uri.toString()) == wanted && it.isReadPermission && it.isWritePermission
        }
        if (!granted) throw SecurityException("no lasting permission")
        val dir = DocumentsContract.createDocument(resolver, docUri(tree, rootId(tree)), Document.MIME_TYPE_DIR, ".schulpult-test")
            ?: throw IOException("cannot create a folder")
        try {
            val file = DocumentsContract.createDocument(resolver, dir, "text/plain", "test.txt")
                ?: throw IOException("cannot create a file")
            resolver.openOutputStream(file, "wt")?.use { it.write("ok".toByteArray()) } ?: throw IOException("cannot write")
        } finally {
            runCatching { DocumentsContract.deleteDocument(resolver, dir) }
        }
    }

    companion object {
        // One thread for the app's lifetime, shared by recreated activities.
        private val io = Executors.newSingleThreadExecutor()

        // rel → document id in [idsTree], from the last list and later writes,
        // case ignored. Only touched on [io].
        private val ids = java.util.TreeMap<String, String>(String.CASE_INSENSITIVE_ORDER)
        private var idsTree: String? = null
    }
}
