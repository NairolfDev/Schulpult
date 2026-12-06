package dev.nairolf.units.wear

import android.view.InputDevice
import android.view.MotionEvent
import android.view.ViewConfiguration
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Forwards the crown / rotating bezel to Flutter, which does not turn rotary
 * input into scroll events by itself. Dart scrolls the list by the delta.
 * `units/surfaces` lets Dart redraw the tile and the complication after new
 * data arrived.
 */
class MainActivity : FlutterActivity() {
    private var rotarySink: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "units/rotary")
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    rotarySink = events
                }

                override fun onCancel(arguments: Any?) {
                    rotarySink = null
                }
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "units/surfaces")
            .setMethodCallHandler { call, result ->
                if (call.method == "refresh") {
                    Surfaces.refresh(applicationContext)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun dispatchGenericMotionEvent(event: MotionEvent): Boolean {
        val sink = rotarySink
        if (sink != null &&
            event.action == MotionEvent.ACTION_SCROLL &&
            event.isFromSource(InputDevice.SOURCE_ROTARY_ENCODER)
        ) {
            val factor = ViewConfiguration.get(this).scaledVerticalScrollFactor
            val pixels = -event.getAxisValue(MotionEvent.AXIS_SCROLL) * factor
            // Logical pixels for Flutter.
            sink.success((pixels / resources.displayMetrics.density).toDouble())
            return true
        }
        return super.dispatchGenericMotionEvent(event)
    }
}
