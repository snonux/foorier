package org.snonux.audio_capture

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import androidx.annotation.RequiresApi
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Starts and stops the capture, asking for what Android requires on the way:
 * the microphone permission, and for playback capture the screen-capture
 * consent. The consent is kept over a pause, so coming back does not ask again, and
 * given back when another source is chosen.
 */
class AudioCapturePlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler {
    private lateinit var context: Context
    private lateinit var methods: MethodChannel
    private lateinit var eventChannel: EventChannel
    private val main = Handler(Looper.getMainLooper())
    private var events: EventChannel.EventSink? = null
    private var binding: ActivityPluginBinding? = null

    private var recorder: PcmRecorder? = null
    private var projection: MediaProjection? = null

    /** The start call waiting for the user's answer, and what follows a yes. */
    private var waiting: MethodChannel.Result? = null
    private var afterPermission: (() -> Unit)? = null

    override fun onAttachedToEngine(engine: FlutterPlugin.FlutterPluginBinding) {
        context = engine.applicationContext
        methods = MethodChannel(engine.binaryMessenger, "org.snonux.audio_capture")
        methods.setMethodCallHandler(this)
        eventChannel = EventChannel(engine.binaryMessenger, "org.snonux.audio_capture/events")
        eventChannel.setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    events = sink
                }

                override fun onCancel(arguments: Any?) {
                    events = null
                }
            },
        )
    }

    override fun onDetachedFromEngine(engine: FlutterPlugin.FlutterPluginBinding) {
        methods.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        events = null
        stopRecorder()
        releaseProjection()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> start(call.argument<String>("source") == "microphone", result)
            "stop" -> {
                stopRecorder()
                result.success(null)
            }
            "release" -> {
                stopRecorder()
                releaseProjection()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun start(microphone: Boolean, result: MethodChannel.Result) {
        finish("failed", "Replaced by a newer request")
        waiting = result
        stopRecorder()
        if (!microphone && Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            finish("unsupported", "Capturing what the phone plays needs Android 10")
            return
        }
        withPermission {
            if (microphone) {
                releaseProjection()
                record("Microphone", output = false) { onAudio, onFailure -> PcmRecorder.microphone(onAudio, onFailure) }
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                withProjection(::recordPlayback)
            }
        }
    }

    private fun withPermission(granted: () -> Unit) {
        if (context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) {
            granted()
            return
        }
        val activity = binding?.activity ?: return finish("failed", "The app is not on screen")
        afterPermission = granted
        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), PERMISSION_REQUEST)
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun withProjection(obtained: (MediaProjection) -> Unit) {
        projection?.let { return obtained(it) }
        val activity = binding?.activity ?: return finish("failed", "The app is not on screen")
        val manager = context.getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        // Android 14 offers to share a single app, which would limit the sound to
        // that app as well: ask for the whole device.
        val ask =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                manager.createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay())
            } else {
                manager.createScreenCaptureIntent()
            }
        activity.startActivityForResult(ask, CONSENT_REQUEST)
    }

    private fun onPermission(requestCode: Int, permissions: Array<out String>, results: IntArray): Boolean {
        if (requestCode != PERMISSION_REQUEST) return false
        val next = afterPermission
        afterPermission = null
        if (results.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            next?.invoke()
        } else {
            finish("denied", "The microphone permission is needed to hear the music")
        }
        return true
    }

    private fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != CONSENT_REQUEST) return false
        if (resultCode != Activity.RESULT_OK || data == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            finish("denied", "Screen-capture consent is needed to hear what the phone plays")
            return true
        }
        CaptureService.start(
            context,
            data,
            ready = {
                projection = it
                if (it == null) finish("failed", "Android refused the capture") else recordPlayback(it)
            },
            ended = {
                projection = null
                stopRecorder()
                events?.success(mapOf("ended" to "Capture was stopped"))
            },
        )
        return true
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun recordPlayback(projection: MediaProjection) =
        record("Phone sound", output = true) { onAudio, onFailure ->
            PcmRecorder.playback(projection, onAudio, onFailure)
        }

    private fun record(
        device: String,
        output: Boolean,
        open: (onAudio: (FloatArray) -> Unit, onFailure: () -> Unit) -> PcmRecorder,
    ) {
        // Sound still queued from an earlier recorder must not follow a stop.
        val number = ++recording
        fun ifCurrent(event: Any) = main.post { if (number == recording) events?.success(event) }
        try {
            recorder = open({ ifCurrent(it) }, { ifCurrent(mapOf("ended" to "The recording failed")) })
        } catch (e: RuntimeException) {
            // AudioRecord throws several kinds when another app holds the
            // microphone or the system refuses the format.
            finish("failed", e.message ?: "Could not open the recording")
            return
        }
        events?.success(mapOf("device" to device, "output" to output))
        finish()
    }

    private var recording = 0

    private fun stopRecorder() {
        recording++
        recorder?.stop()
        recorder = null
    }

    private fun releaseProjection() {
        if (projection == null) return
        projection = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) CaptureService.stop(context)
    }

    /** Answers the waiting start call, if there still is one. */
    private fun finish(error: String? = null, message: String? = null) {
        val result = waiting ?: return
        waiting = null
        if (error == null) result.success(null) else result.error(error, message, null)
    }

    override fun onAttachedToActivity(activityBinding: ActivityPluginBinding) {
        binding = activityBinding
        activityBinding.addRequestPermissionsResultListener(::onPermission)
        activityBinding.addActivityResultListener(::onActivityResult)
    }

    override fun onDetachedFromActivity() {
        binding = null
    }

    override fun onReattachedToActivityForConfigChanges(activityBinding: ActivityPluginBinding) =
        onAttachedToActivity(activityBinding)

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    private companion object {
        const val PERMISSION_REQUEST = 4701
        const val CONSENT_REQUEST = 4702
    }
}
