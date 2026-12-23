package org.snonux.foorier

import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.renderer.FlutterUiDisplayListener
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var engine: FlutterEngine? = null
    private var resumed = false
    private val surfaceListener =
        object : FlutterUiDisplayListener {
            override fun onFlutterUiDisplayed() = tellCanDraw()

            override fun onFlutterUiNoLongerDisplayed() = tellCanDraw()
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Draw beside the camera as well, or landscape has a black bar there.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes =
                window.attributes.apply {
                    layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        engine = flutterEngine
        flutterEngine.renderer.addIsDisplayingFlutterUiListener(surfaceListener)
        val window = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "org.snonux.foorier/window")
        channel = window
        window.setMethodCallHandler { call, result ->
            if (call.method == "setKeepAwake") {
                keepAwake(call.arguments == true)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        flutterEngine.renderer.removeIsDisplayingFlutterUiListener(surfaceListener)
        channel?.setMethodCallHandler(null)
        channel = null
        engine = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onResume() {
        super.onResume()
        resumed = true
        tellCanDraw()
    }

    override fun onPause() {
        resumed = false
        tellCanDraw()
        super.onPause()
    }

    /**
     * Drawing a scene into an image while there is no surface crashes Flutter's
     * OpenGL renderer (seen with 3.47 on Android 10 and 14). The surface goes
     * away some time after onPause and is back with the first frame shown, so
     * scenes are drawn only in between.
     */
    private fun tellCanDraw() {
        val canDraw = resumed && engine?.renderer?.isDisplayingFlutterUi == true
        channel?.invokeMethod("canDraw", canDraw)
    }

    /** While music plays, the screen must not dim or lock. */
    private fun keepAwake(awake: Boolean) {
        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (awake) window.addFlags(flag) else window.clearFlags(flag)
    }
}
