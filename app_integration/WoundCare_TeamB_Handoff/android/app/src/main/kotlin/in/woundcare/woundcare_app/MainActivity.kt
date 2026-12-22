package `in`.woundcare.woundcare_app

import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Adds one small native feature: playing prerecorded voice clips that are
 * bundled as Flutter assets, using Android's built-in MediaPlayer.
 * (Avoids adding a whole audio package to the APK.)
 *
 * Dart side: NativeClipPlayer in lib/services/voice_service.dart.
 */
class MainActivity : FlutterActivity() {
    private var player: MediaPlayer? = null
    private var channel: MethodChannel? = null
    private var onnxEngine: WoundOnnxEngine? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "woundcare/audio_clips")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> {
                    val asset = call.argument<String>("asset")
                    result.success(asset != null && play(asset))
                }
                "stop" -> {
                    stopPlayer()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        // On-device TWA ONNX model pipeline (offline). Runs on a worker thread.
        val modelChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "woundcare/onnx_model")
        val engine = WoundOnnxEngine(applicationContext)
        onnxEngine = engine
        modelChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "analyze" -> {
                    val images = call.argument<List<ByteArray>>("images")
                    val tta = call.argument<Boolean>("tta") ?: false
                    if (images.isNullOrEmpty()) {
                        result.error("BAD_ARGS", "No photos supplied", null)
                        return@setMethodCallHandler
                    }
                    Thread {
                        try {
                            val out = engine.analyze(images, tta)
                            mainHandler.post { result.success(out) }
                        } catch (t: Throwable) {
                            mainHandler.post {
                                result.error("ONNX_ERROR", t.message ?: t.javaClass.simpleName, null)
                            }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun play(asset: String): Boolean {
        stopPlayer()
        return try {
            val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(asset)
            val mp = MediaPlayer()
            assets.openFd(key).use { fd -> mp.setDataSource(fd.fileDescriptor, fd.startOffset, fd.length) }
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_ACCESSIBILITY)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            mp.setOnCompletionListener {
                it.release()
                if (player === it) player = null
                channel?.invokeMethod("completed", null)
            }
            mp.prepare()
            mp.start()
            player = mp
            true
        } catch (e: Exception) {
            stopPlayer()
            false
        }
    }

    private fun stopPlayer() {
        player?.let {
            try {
                if (it.isPlaying) it.stop()
            } catch (_: IllegalStateException) {
            }
            it.release()
        }
        player = null
    }

    override fun onDestroy() {
        stopPlayer()
        super.onDestroy()
    }
}
