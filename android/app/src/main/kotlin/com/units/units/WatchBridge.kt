package com.units.units

import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.wear.remote.interactions.RemoteActivityHelper
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.CapabilityClient
import com.google.android.gms.wearable.Node
import com.google.android.gms.wearable.Wearable
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Channel `schulpult/watch`: connected Wear OS watches without the Schulpult
 * watch app (it declares the capability `schulpult_wear`), and opening its
 * Play Store page on them.
 */
class WatchBridge(private val context: Context) : MethodChannel.MethodCallHandler {
    private val worker = Executors.newSingleThreadExecutor()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "missing" -> run(result) { missing().size }
            "install" -> run(result) {
                val nodes = missing()
                val intent = Intent(Intent.ACTION_VIEW)
                    .addCategory(Intent.CATEGORY_BROWSABLE)
                    .setData(Uri.parse("market://details?id=${context.packageName}"))
                val helper = RemoteActivityHelper(context, worker)
                for (node in nodes) helper.startRemoteActivity(intent, node.id)
                nodes.size
            }
            else -> result.notImplemented()
        }
    }

    /** Watches connected now that lack the watch app. Blocking: worker only. */
    private fun missing(): List<Node> {
        val connected = Tasks.await(Wearable.getNodeClient(context).connectedNodes)
        val withApp = Tasks.await(
            Wearable.getCapabilityClient(context).getCapability("schulpult_wear", CapabilityClient.FILTER_ALL),
        ).nodes.map { it.id }.toSet()
        return connected.filter { it.id !in withApp }
    }

    /** No Play services / Wearable API: no watch (0), never an error. */
    private fun run(result: MethodChannel.Result, block: () -> Int) {
        worker.execute {
            val value = try { block() } catch (e: Exception) { 0 }
            android.os.Handler(android.os.Looper.getMainLooper()).post { result.success(value) }
        }
    }
}
