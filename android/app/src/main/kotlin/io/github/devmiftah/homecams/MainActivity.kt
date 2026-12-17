package io.github.devmiftah.homecams

import android.content.Context
import android.net.wifi.WifiManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var multicast: WifiManager.MulticastLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "home_cams/system").setMethodCallHandler { call, result ->
            when (call.method) {
                // ONVIF and EZVIZ discovery replies are multicast, which Wi-Fi
                // filters out to save power unless an app holds this lock.
                "multicast" -> {
                    setMulticast(call.argument<Boolean>("on") == true)
                    result.success(true)
                }
                // Back on the camera grid: keep running in the background like
                // Home does, instead of tearing down the players mid-stream.
                "background" -> result.success(moveTaskToBack(true))
                else -> result.notImplemented()
            }
        }
    }

    private fun setMulticast(on: Boolean) {
        if (on && multicast == null) {
            val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            multicast = wifi.createMulticastLock("home_cams_discovery").apply {
                setReferenceCounted(false)
                acquire()
            }
        } else if (!on) {
            multicast?.release()
            multicast = null
        }
    }

    override fun onDestroy() {
        setMulticast(false)
        super.onDestroy()
    }
}
