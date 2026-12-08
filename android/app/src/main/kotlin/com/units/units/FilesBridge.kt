package com.units.units

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.view.Display
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Schulpult's own provider, so it never clashes with a plugin's FileProvider. */
class SchulpultFileProvider : FileProvider()

/**
 * Channel `schulpult/files`: is this a desktop (Chromebook/Googlebook, a phone
 * on an external monitor), and opening downloaded course files in other apps.
 */
class FilesBridge(private val activity: Activity) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isDesktop" -> result.success(isDesktop())
            "open" -> open(call.argument<String>("path")!!, call.argument<String>("mime"), result)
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
}
