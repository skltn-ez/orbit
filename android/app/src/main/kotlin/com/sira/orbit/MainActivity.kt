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
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "orbit/calendar")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasPermissions" -> result.success(CalendarSync.hasPermissions(this))
                    "requestPermissions" -> requestCalendarPermissions(result)
                    "listCalendars" -> result.success(CalendarSync.listCalendars(this))
                    "readEvents" -> {
                        val args = call.arguments as? Map<*, *>
                        val calendarId = (args?.get("calendarId") as? Number)?.toLong()
                        val start = (args?.get("startUtcMs") as? Number)?.toLong()
                        val end = (args?.get("endUtcMs") as? Number)?.toLong()
                        if (calendarId == null || start == null || end == null) {
                            result.success(null)
                        } else {
                            result.success(
                                CalendarSync.readEvents(this, calendarId, start, end)
                            )
                        }
                    }
                    "readInstances" -> {
                        val args = call.arguments as? Map<*, *>
                        val calendarId = (args?.get("calendarId") as? Number)?.toLong()
                        val start = (args?.get("startUtcMs") as? Number)?.toLong()
                        val end = (args?.get("endUtcMs") as? Number)?.toLong()
                        if (calendarId == null || start == null || end == null) {
                            result.success(null)
                        } else {
                            result.success(
                                CalendarSync.readInstances(this, calendarId, start, end)
                            )
                        }
                    }
                    "upsertEvent" -> {
                        val args = call.arguments as? Map<*, *>
                        if (args == null) {
                            result.success(-1L)
                        } else {
                            result.success(CalendarSync.upsertEvent(this, args))
                        }
                    }
                    "deleteEvent" -> {
                        val id = (call.arguments as? Number)?.toLong()
                        result.success(
                            id != null && CalendarSync.deleteEvent(this, id)
                        )
                    }
                    "setSyncJob" -> {
                        val enabled = call.arguments as? Boolean ?: true
                        CalendarSyncJob.setEnabled(this, enabled)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        CalendarSyncJob.syncFromPrefs(this)
        AutoBackupJob.syncFromPrefs(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "orbit/auto_backup")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickFolder" -> pickBackupFolder(result)
                    "folderWritable" -> {
                        val uri = call.arguments as? String
                        result.success(
                            uri != null && AutoBackup.folderWritable(this, uri)
                        )
                    }
                    "writeFile" -> {
                        val args = call.arguments as? Map<*, *>
                        val tree = args?.get("treeUri") as? String
                        val name = args?.get("fileName") as? String
                        val path = args?.get("localPath") as? String
                        result.success(
                            tree != null && name != null && path != null &&
                                AutoBackup.writeFile(this, tree, name, path)
                        )
                    }
                    "listAutoFiles" -> {
                        val uri = call.arguments as? String
                        result.success(
                            uri?.let { AutoBackup.listAutoFiles(this, it) }
                        )
                    }
                    "deleteFile" -> {
                        val args = call.arguments as? Map<*, *>
                        val tree = args?.get("treeUri") as? String
                        val name = args?.get("name") as? String
                        result.success(
                            tree != null && name != null &&
                                AutoBackup.deleteFile(this, tree, name)
                        )
                    }
                    "setBackupJob" -> {
                        val enabled = call.arguments as? Boolean ?: true
                        AutoBackupJob.setEnabled(this, enabled)
                        result.success(true)
                    }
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

    /// SAF folder picker for auto backup. The result completes from
    /// [onActivityResult]; a second call while one is pending reports
    /// cancel so Dart never waits forever.
    private var pendingBackupFolder: MethodChannel.Result? = null

    private fun pickBackupFolder(result: MethodChannel.Result) {
        if (pendingBackupFolder != null) {
            result.success(null)
            return
        }
        pendingBackupFolder = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            addFlags(
                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_PREFIX_URI_PERMISSION
            )
        }
        try {
            startActivityForResult(intent, REQUEST_BACKUP_FOLDER)
        } catch (e: Exception) {
            pendingBackupFolder = null
            result.success(null)
        }
    }

    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?
    ) {
        if (requestCode == REQUEST_BACKUP_FOLDER) {
            val pending = pendingBackupFolder
            pendingBackupFolder = null
            val uri = if (resultCode == RESULT_OK) data?.data else null
            if (uri == null) {
                pending?.success(null)
                return
            }
            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                        Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                )
            } catch (e: SecurityException) {
                // Permission cannot be persisted: the folder would stop
                // working after reboot, so treat the pick as cancelled.
                pending?.success(null)
                return
            }
            pending?.success(
                mapOf(
                    "uri" to uri.toString(),
                    "name" to (
                        AutoBackup.treeName(this, uri.toString())
                            ?: uri.lastPathSegment
                            ?: "Folder"
                        )
                )
            )
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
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

    /// Runtime grant for READ_CALENDAR + WRITE_CALENDAR, requested only
    /// when the user turns sync on. The pending result completes from
    /// [onRequestPermissionsResult]; a second call while one is pending
    /// just reports current state.
    private var pendingCalendarPermission: MethodChannel.Result? = null

    private fun requestCalendarPermissions(result: MethodChannel.Result) {
        if (CalendarSync.hasPermissions(this)) {
            result.success(true)
            return
        }
        if (pendingCalendarPermission != null) {
            result.success(false)
            return
        }
        pendingCalendarPermission = result
        requestPermissions(
            arrayOf(
                Manifest.permission.READ_CALENDAR,
                Manifest.permission.WRITE_CALENDAR
            ),
            REQUEST_CALENDAR_PERMISSIONS
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQUEST_CALENDAR_PERMISSIONS) return
        val pending = pendingCalendarPermission
        pendingCalendarPermission = null
        pending?.success(CalendarSync.hasPermissions(this))
    }

    companion object {
        private const val REQUEST_POST_NOTIFICATIONS = 4101
        private const val REQUEST_CALENDAR_PERMISSIONS = 4102
        private const val REQUEST_BACKUP_FOLDER = 4103
    }
}
