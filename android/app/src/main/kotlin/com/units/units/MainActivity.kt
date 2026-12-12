package com.units.units

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FragmentActivity is required by local_auth (app lock prompt).
class MainActivity : FlutterFragmentActivity() {
    private val calendar = CalendarBridge(this)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "schulpult/calendar").setMethodCallHandler(calendar)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "schulpult/files").setMethodCallHandler(FilesBridge(this))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "schulpult/watch").setMethodCallHandler(WatchBridge(this))
    }

    @Deprecated("Still the callback ActivityCompat.requestPermissions reports to")
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        calendar.onPermissionResult(requestCode, grantResults)
    }
}
