package com.deshbanglapatente.patentebquiz

import android.annotation.SuppressLint
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val deviceChannel = "com.deshbanglapatente.patentebquiz/device"

    @SuppressLint("HardwareIds")
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, deviceChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // ANDROID_ID survives app reinstalls (it is scoped to the
                    // signing key + device + user since Android 8), so a
                    // student who reinstalls the app is not locked out.
                    "getDeviceInfo" -> {
                        val androidId = Settings.Secure.getString(
                            contentResolver,
                            Settings.Secure.ANDROID_ID,
                        )
                        val manufacturer = Build.MANUFACTURER
                            .replaceFirstChar { it.uppercase() }
                        val model = Build.MODEL
                        val name = if (model.startsWith(manufacturer, ignoreCase = true)) {
                            model
                        } else {
                            "$manufacturer $model"
                        }
                        result.success(
                            mapOf(
                                "id" to androidId,
                                "name" to name,
                                "platform" to "android",
                            ),
                        )
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
