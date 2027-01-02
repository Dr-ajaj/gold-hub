package app.goldhub.gold_hub

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    // True when Android brings back an app it had closed behind others.
    private var restored = false

    override fun onCreate(savedInstanceState: Bundle?) {
        restored = savedInstanceState != null
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hub/app")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "restored" -> result.success(restored)
                    "toBack" -> {
                        moveTaskToBack(true)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onResume() {
        super.onResume()
        preferFastScreen()
    }

    // Many phones hold an app at 60 pictures a second until it asks for more:
    // ask for the fastest mode the screen has at its present size.
    private fun preferFastScreen() {
        @Suppress("DEPRECATION")
        val display =
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) display
             else windowManager.defaultDisplay) ?: return
        val now = display.mode
        val best = display.supportedModes
            .filter {
                it.physicalWidth == now.physicalWidth &&
                    it.physicalHeight == now.physicalHeight
            }
            .maxByOrNull { it.refreshRate } ?: return
        val attributes = window.attributes
        if (attributes.preferredDisplayModeId != best.modeId) {
            attributes.preferredDisplayModeId = best.modeId
            window.attributes = attributes
        }
    }
}
