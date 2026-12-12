package com.sira.orbit

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        FocusAlarm.ensureChannel(this)
        UpdateJob.ensureChannel(this)
        UpdateJob.syncFromPrefs(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "orbit/open_url")
            .setMethodCallHandler { call, result ->
                if (call.method == "open") {
                    val url = call.arguments as? String
                    if (url != null && url.startsWith("https://github.com/skltn-ez/orbit/")) {
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    } else {
                        result.success(false)
                    }
                } else {
                    result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "orbit/focus_alarm")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "schedule" -> {
                        val args = call.arguments as? Map<*, *>
                        val id = (args?.get("id") as? Number)?.toInt()
                        val at = (args?.get("at") as? Number)?.toLong()
                        val title = args?.get("title") as? String ?: "Focus done"
                        val body = args?.get("body") as? String ?: ""
                        if (id == null || at == null) {
                            result.success(false)
                        } else {
                            result.success(FocusAlarm.schedule(this, id, at, title, body))
                        }
                    }
                    "cancel" -> {
                        val id = (call.arguments as? Number)?.toInt()
                        if (id == null) {
                            result.success(false)
                        } else {
                            result.success(FocusAlarm.cancel(this, id))
                        }
                    }
                    "cancelAll" -> result.success(FocusAlarm.cancelAll(this))
                    "requestNotificationPermission" -> {
                        result.success(requestNotificationPermission())
                    }
                    "canScheduleExact" -> result.success(FocusAlarm.canScheduleExact(this))
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "orbit/update")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "install" -> {
                        val tag = call.arguments as? String
                        result.success(
                            tag != null && UpdateInstaller.install(this, tag)
                        )
                    }
                    "setBackgroundChecks" -> {
                        val enabled = call.arguments as? Boolean ?: true
                        UpdateJob.setBackgroundChecks(this, enabled)
                        result.success(true)
                    }
                    "resumePendingInstall" -> {
                        result.success(UpdateInstaller.resumePendingInstall(this))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /// Android 13+ needs the POST_NOTIFICATIONS runtime grant before any
    /// notification (including alarm-fired ones) is shown. Below API 33 the
    /// permission is install-time, so the call always succeeds. Returns
    /// true when notifications are allowed or the prompt was just shown.
    private fun requestNotificationPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            return true
        }
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQUEST_POST_NOTIFICATIONS
        )
        return true
    }

    companion object {
        private const val REQUEST_POST_NOTIFICATIONS = 4101
    }
}
