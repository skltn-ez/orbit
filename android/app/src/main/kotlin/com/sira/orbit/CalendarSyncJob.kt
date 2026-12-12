package com.sira.orbit

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.GeneratedPluginRegistrant

/// Content-URI triggered sync while the app is closed (spec PART 4).
/// JobScheduler fires on any change under CalendarContract.Events —
/// the job then runs a headless FlutterEngine executing the Dart
/// `calendarSyncEntry` entry point, which runs the same sync engine as
/// the foreground and reports back over `orbit/calendar_bg` so the
/// engine can be disposed. Enabled state is mirrored from Dart
/// (`setSyncJob`); every entry point swallows errors.
object CalendarSyncJob {
    const val JOB_ID = 4204
    const val PREFS_NAME = "orbit_calendar_sync"
    const val PREFS_ENABLED = "job_enabled"
    const val CHANNEL_BG = "orbit/calendar_bg"

    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun setEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(PREFS_ENABLED, enabled).apply()
        if (enabled) schedule(context) else cancel(context)
    }

    /// Re-apply the persisted flag at engine start so the job exists
    /// (or stays cancelled) even when Dart never toggles anything.
    fun syncFromPrefs(context: Context) {
        if (prefs(context).getBoolean(PREFS_ENABLED, false)) {
            schedule(context)
        } else {
            cancel(context)
        }
    }

    fun schedule(context: Context) {
        if (!CalendarSync.hasPermissions(context)) return
        val scheduler =
            context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
        val builder = JobInfo.Builder(
            JOB_ID,
            ComponentName(context, CalendarSyncJobService::class.java)
        )
        try {
            builder.addTriggerContentUri(
                JobInfo.TriggerContentUri(
                    android.provider.CalendarContract.Events.CONTENT_URI,
                    JobInfo.TriggerContentUri.FLAG_NOTIFY_FOR_DESCENDANTS
                )
            )
            builder.setPersisted(true)
            scheduler.schedule(builder.build())
        } catch (e: Exception) {
            // SecurityException (permission revoked) or OEM quirk.
        }
    }

    fun cancel(context: Context) {
        val scheduler =
            context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
        try {
            scheduler.cancel(JOB_ID)
        } catch (e: Exception) {
            // Already gone or refused: nothing to do.
        }
    }
}

/// Runs one background sync when the calendar content URI changes.
/// Starts a headless FlutterEngine, waits for the Dart side's
/// 'finished' callback (or a 90 s guard), then disposes everything.
/// Never throws.
class CalendarSyncJobService : JobService() {
    private var engine: FlutterEngine? = null

    override fun onStartJob(params: JobParameters): Boolean {
        val context = applicationContext
        Thread {
            try {
                runSync(context, params)
            } catch (e: Exception) {
                jobFinished(params, false)
            }
        }.start()
        return true
    }

    private fun runSync(context: Context, params: JobParameters) {
        val flutterEngine = FlutterEngine(context)
        engine = flutterEngine
        try {
            GeneratedPluginRegistrant.registerWith(flutterEngine)
            val messenger = flutterEngine.dartExecutor.binaryMessenger
            MethodChannel(messenger, CalendarSyncJob.CHANNEL_BG)
                .setMethodCallHandler { call, _ ->
                    if (call.method == "finished") {
                        finish(params)
                    }
                }
            val loader = FlutterInjector.instance().flutterLoader()
            loader.ensureInitializationComplete(context, null)
            val bundlePath = loader.findAppBundlePath()
            flutterEngine.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(bundlePath, "calendarSyncEntry")
            )
            // Guard: never hold the job open forever.
            Thread {
                try {
                    Thread.sleep(GUARD_MS)
                    finish(params)
                } catch (e: InterruptedException) {
                    // finished early — fine
                }
            }.start()
        } catch (e: Exception) {
            finish(params)
        }
    }

    @Synchronized
    private fun finish(params: JobParameters) {
        try {
            jobFinished(params, false)
        } catch (e: Exception) {
            // Job already ended.
        }
        try {
            engine?.destroy()
        } catch (e: Exception) {
            // Nothing to destroy.
        }
        engine = null
    }

    override fun onStopJob(params: JobParameters): Boolean {
        // The system reclaimed us; the content trigger will refire.
        return false
    }

    companion object {
        private const val GUARD_MS = 90_000L
    }
}
