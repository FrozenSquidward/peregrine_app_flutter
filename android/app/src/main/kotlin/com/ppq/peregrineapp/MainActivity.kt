package com.ppq.peregrineapp

import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// local_auth（生物识别审批）要求宿主 Activity 为 FragmentActivity。
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "peregrine/device_info")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getDeviceName" -> result.success(deviceName())
                    else -> result.notImplemented()
                }
            }
    }

    private fun deviceName(): String {
        val manufacturer = Build.MANUFACTURER?.trim().orEmpty()
            .replaceFirstChar { if (it.isLowerCase()) it.titlecase() else it.toString() }
        val model = Build.MODEL?.trim().orEmpty()
        if (model.isEmpty()) return manufacturer
        if (manufacturer.isEmpty() || model.contains(manufacturer, ignoreCase = true)) {
            return model
        }
        return "$manufacturer $model"
    }
}
