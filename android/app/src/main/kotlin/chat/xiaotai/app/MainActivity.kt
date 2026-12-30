package chat.xiaotai.app

import android.media.AudioManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "xiaotai/audio_input")
            .setMethodCallHandler { call, result ->
                if (call.method != "inspect") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val snapshot = runCatching {
                    val manager = getSystemService(AudioManager::class.java) ?: return@runCatching null
                    val inputs = manager.getDevices(AudioManager.GET_DEVICES_INPUTS)
                    // Empty channel counts mean arbitrary formats are supported.
                    val channels = inputs.map { it.channelCounts }
                    if (channels.any { it.isEmpty() }) {
                        mapOf("devices" to inputs.size)
                    } else {
                        mapOf("devices" to inputs.size, "channels" to
                            (channels.maxOfOrNull { it.maxOrNull() ?: 0 } ?: 0))
                    }
                }
                result.success(snapshot.getOrNull())
            }
    }
}
