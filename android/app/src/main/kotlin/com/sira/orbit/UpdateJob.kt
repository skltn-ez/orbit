package com.sira.orbit

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.os.Build
import java.net.HttpURLConnection
import java.net.URL
import java.util.regex.Pattern

/// Periodic background update check, scheduled through JobScheduler (no
/// package). Every ~12 hours with network required it fetches the GitHub
/// Atom feed (not the rate-limited API), compares the newest x.y.z tag
/// with the installed versionName and posts ONE "Updates" notification
/// per new version. The last notified version lives in SharedPreferences
/// so it never repeats; the Dart `update.enabled` pref is mirrored into
/// the same file (`setBackgroundChecks`) — Off cancels the job. The job
/// is persisted, so it survives reboot without a boot receiver.
/// Every entry point swallows errors: a denied permission or OEM quirk
/// can never crash the app.
object UpdateJob {
    const val JOB_ID = 4203
    const val CHANNEL_ID = "updates"
    const val CHANNEL_NAME = "Updates"
    const val NOTIFICATION_ID = 4203
    const val PREFS_NAME = "orbit_update"
    const val PREFS_ENABLED = "background_enabled"
    const val PREFS_LAST_NOTIFIED_VERSION = "last_notified_version"
    const val PREFS_LAST_NOTIFIED_TAG = "last_notified_tag"
    const val EXTRA_TAG = "orbit.update.tag"

    private const val ATOM_URL =
        "https://github.com/skltn-ez/orbit/releases.atom"
    private const val PERIOD_MS = 12L * 60 * 60 * 1000
    private const val FLEX_MS = 15L * 60 * 1000
    private const val TIMEOUT_MS = 8000

    private val entryPattern = Pattern.compile("<entry>([\\s\\S]*?)</entry>")
    private val tagLinkPattern = Pattern.compile(
        "href=\"(?:https://github\\.com)?/skltn-ez/orbit/releases/tag/([^\"]+)\""
    )
    private val versionPattern = Pattern.compile("^v?(\\d+)\\.(\\d+)\\.(\\d+)")

    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun isEnabled(context: Context): Boolean =
        prefs(context).getBoolean(PREFS_ENABLED, true)

    /// Mirrors the Dart `update.enabled` setting: writes it to
    /// SharedPreferences, then schedules or cancels the job to match.
    fun setBackgroundChecks(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(PREFS_ENABLED, enabled).apply()
        if (enabled) schedule(context) else cancel(context)
    }

    /// Re-applies the persisted enabled flag at engine start so the job
    /// exists (or stays cancelled) even when Dart never toggles anything.
    fun syncFromPrefs(context: Context) {
        if (isEnabled(context)) schedule(context) else cancel(context)
    }

    fun schedule(context: Context) {
        val scheduler =
            context.getSystemService(Context.JOB_SCHEDULER_SERVICE) as JobScheduler
        val job = JobInfo.Builder(
            JOB_ID,
            ComponentName(context, UpdateCheckJobService::class.java)
        )
            .setPeriodic(PERIOD_MS, FLEX_MS)
            .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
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

    /// Creates the default-importance "Updates" channel once. Called from
    /// MainActivity so the channel exists before the first notification.
    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            CHANNEL_NAME,
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "Orbit update availability"
        }
        manager.createNotificationChannel(channel)
    }

    /// One job run: fetch the Atom feed, compare with the installed
    /// version and notify once per new version. Never throws.
    fun runCheck(context: Context) {
        val latest = fetchLatestRelease() ?: return
        if (compareVersions(latest.version, installedVersion(context)) <= 0) {
            return
        }
        val prefs = prefs(context)
        if (prefs.getString(PREFS_LAST_NOTIFIED_VERSION, null) == latest.version) {
            return
        }
        notify(context, latest)
        prefs.edit()
            .putString(PREFS_LAST_NOTIFIED_VERSION, latest.version)
            .putString(PREFS_LAST_NOTIFIED_TAG, latest.tag)
            .apply()
    }

    private class Release(val tag: String, val version: String)

    private fun fetchLatestRelease(): Release? {
        var connection: HttpURLConnection? = null
        return try {
            connection = URL(ATOM_URL).openConnection() as HttpURLConnection
            connection.connectTimeout = TIMEOUT_MS
            connection.readTimeout = TIMEOUT_MS
            connection.instanceFollowRedirects = true
            connection.setRequestProperty("User-Agent", "Orbit-app")
            if (connection.responseCode != HttpURLConnection.HTTP_OK) return null
            val body = connection.inputStream.bufferedReader().readText()
            pickLatest(body)
        } catch (e: Exception) {
            null
        } finally {
            connection?.disconnect()
        }
    }

    /// Picks the entry whose tag link carries the highest leading x.y.z.
    /// Mirrors the Dart `_pickLatestAtomRelease` in update_checker.dart.
    private fun pickLatest(body: String): Release? {
        var best: Release? = null
        var bestVersion: IntArray? = null
        val entries = entryPattern.matcher(body)
        while (entries.find()) {
            val entry = entries.group(1) ?: continue
            val link = tagLinkPattern.matcher(entry)
            if (!link.find()) continue
            val tag = link.group(1) ?: continue
            val version = parseVersion(tag) ?: continue
            val current = bestVersion
            if (current == null || compareVersions(version, current) > 0) {
                bestVersion = version
                best = Release(tag, versionText(version))
            }
        }
        return best
    }

    /// The leading `x.y.z` of a tag like `v0.16.0` or `v0.9.0-phase6a`,
    /// or null when the tag does not start that way.
    private fun parseVersion(tag: String): IntArray? {
        val match = versionPattern.matcher(tag.trim())
        if (!match.lookingAt()) return null
        return intArrayOf(
            match.group(1).toInt(),
            match.group(2).toInt(),
            match.group(3).toInt()
        )
    }

    private fun versionText(version: IntArray): String =
        "${version[0]}.${version[1]}.${version[2]}"

    private fun compareVersions(a: IntArray, b: IntArray): Int {
        for (i in 0 until 3) {
            val diff = a[i] - b[i]
            if (diff != 0) return diff
        }
        return 0
    }

    private fun installedVersion(context: Context): IntArray {
        val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.packageManager.getPackageInfo(
                context.packageName,
                PackageManager.PackageInfoFlags.of(0)
            )
        } else {
            @Suppress("DEPRECATION")
            context.packageManager.getPackageInfo(context.packageName, 0)
        }
        return parseVersion(info.versionName ?: "") ?: intArrayOf(0, 0, 0)
    }

    private fun notify(context: Context, release: Release) {
        ensureChannel(context)
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val launch = context.packageManager
            .getLaunchIntentForPackage(context.packageName)
            ?.apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val content = launch?.let {
            PendingIntent.getActivity(context, NOTIFICATION_ID, it, flags)
        }

        val icon = context.applicationInfo.icon
            .takeIf { it != 0 }
            ?: android.R.drawable.ic_dialog_info

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        builder
            .setSmallIcon(icon)
            .setContentTitle("Orbit v${release.version} is available")
            .setContentText("Tap to install")
            .setAutoCancel(true)
            .setPriority(Notification.PRIORITY_DEFAULT)
        if (content != null) builder.setContentIntent(content)

        try {
            manager.notify(NOTIFICATION_ID, builder.build())
        } catch (e: Exception) {
            // Notification permission denied or OEM quirk: nothing to do.
        }
    }
}

/// Runs one update check when the system fires the persisted job. Works
/// off the main thread and always reports completion. Never throws.
class UpdateCheckJobService : JobService() {
    override fun onStartJob(params: JobParameters): Boolean {
        Thread {
            try {
                UpdateJob.runCheck(this)
            } catch (e: Exception) {
                // A failed check simply retries at the next period.
            } finally {
                jobFinished(params, false)
            }
        }.start()
        return true
    }

    override fun onStopJob(params: JobParameters): Boolean = false
}
