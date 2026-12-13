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

/// Daily auto backup while the app is closed. JobScheduler fires the
/// persisted job roughly every 24 h (battery-not-low allowed); the Dart
/// side re-checks the real 20 h due rule, so an early or late fire is
/// harmless. Enabled state is mirrored from Dart (`setBackupJob`) into
/// SharedPreferences because the job must exist even when Dart never
/// runs. Every entry point swallows errors.
object AutoBackupJob {
    const val JOB_ID = 4205
    const val PREFS_NAME = "orbit_auto_backup"
    const val PREFS_ENABLED = "job_enabled"
    const val CHANNEL_BG = "orbit/auto_backup_bg"

    private const val PERIOD_MS = 24L * 60 * 60 * 1000
    private const val FLEX_MS = 60L * 60 * 1000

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
        val scheduler =
            context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
        val job = JobInfo.Builder(
            JOB_ID,
            ComponentName(context, AutoBackupJobService::class.java)
        )
            .setPeriodic(PERIOD_MS, FLEX_MS)
            .setRequiresBatteryNotLow(true)
            .setPersisted(true)
            .build()
        try {
            scheduler.schedule(job)
        } catch (e: Exception) {
            // JobScheduler refused (OEM quirk): nothing to do.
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

/// Runs one auto-backup attempt when the daily job fires. Starts a
/// headless FlutterEngine, waits for the Dart side's 'finished'
/// callback (or a 90 s guard), then disposes everything. Never throws.
class AutoBackupJobService : JobService() {
    private var engine: FlutterEngine? = null

    override fun onStartJob(params: JobParameters): Boolean {
        val context = applicationContext
        Thread {
            try {
                runBackup(context, params)
            } catch (e: Exception) {
                jobFinished(params, false)
            }
        }.start()
        return true
    }

    private fun runBackup(context: Context, params: JobParameters) {
        val flutterEngine = FlutterEngine(context)
        engine = flutterEngine
        try {
            GeneratedPluginRegistrant.registerWith(flutterEngine)
            val messenger = flutterEngine.dartExecutor.binaryMessenger
            MethodChannel(messenger, AutoBackupJob.CHANNEL_BG)
                .setMethodCallHandler { call, _ ->
                    if (call.method == "finished") {
                        finish(params)
                    }
                }
            val loader = FlutterInjector.instance().flutterLoader()
            loader.ensureInitializationComplete(context, null)
            val bundlePath = loader.findAppBundlePath()
            flutterEngine.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(bundlePath, "autoBackupEntry")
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
        // The periodic schedule refires on its own.
        return false
    }

    companion object {
        private const val GUARD_MS = 90_000L
    }
}
