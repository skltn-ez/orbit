package com.sira.orbit

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build

/// Schedules and cancels "Focus done" / "Break over" notifications through
/// AlarmManager so they still fire while the app is in the background or
/// killed. All entry points return false instead of throwing so a denied
/// permission or an OEM quirk can never crash the app.
object FocusAlarm {
    const val CHANNEL_ID = "focus"
    const val CHANNEL_NAME = "Focus"
    const val PREFS_NAME = "focus_alarm"
    const val PREFS_IDS_KEY = "scheduled_ids"

    const val EXTRA_ID = "orbit.focus.id"
    const val EXTRA_TITLE = "orbit.focus.title"
    const val EXTRA_BODY = "orbit.focus.body"

    /// Creates the high-importance "Focus" channel once. Called from
    /// MainActivity so the channel exists even before the first alarm.
    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val sound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        val channel = NotificationChannel(
            CHANNEL_ID,
            CHANNEL_NAME,
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Focus timer and Pomodoro end alerts"
            enableVibration(true)
            if (sound != null) {
                setSound(
                    sound,
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
            }
        }
        manager.createNotificationChannel(channel)
    }

    /// True when the app may schedule exact alarms. Below Android 12
    /// (API 31) exact alarms never need a runtime grant.
    fun canScheduleExact(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val manager =
            context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        return manager.canScheduleExactAlarms()
    }

    /// Schedules a one-shot alarm at [atMillis] (UTC epoch millis) that
    /// posts a notification with [title]/[body]. Falls back to an inexact
    /// alarm when exact alarms are not allowed. Returns false on failure.
    fun schedule(
        context: Context,
        id: Int,
        atMillis: Long,
        title: String,
        body: String
    ): Boolean {
        ensureChannel(context)
        val manager =
            context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context, FocusAlarmReceiver::class.java).apply {
            putExtra(EXTRA_ID, id)
            putExtra(EXTRA_TITLE, title)
            putExtra(EXTRA_BODY, body)
        }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val pending = PendingIntent.getBroadcast(context, id, intent, flags)
        return try {
            if (canScheduleExact(context)) {
                try {
                    manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, pending)
                } catch (e: SecurityException) {
                    manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, pending)
                }
            } else {
                manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, pending)
            }
            rememberId(context, id)
            true
        } catch (e: Exception) {
            false
        }
    }

    /// Cancels the alarm and notification for [id]. Returns false when the
    /// platform refuses the cancel; missing alarms are not an error.
    fun cancel(context: Context, id: Int): Boolean {
        val manager =
            context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pending = pendingIntent(context, id)
        return try {
            manager.cancel(pending)
            pending.cancel()
            forgetId(context, id)
            true
        } catch (e: Exception) {
            false
        }
    }

    /// Cancels every alarm Orbit scheduled. Ids are persisted in
    /// SharedPreferences because AlarmManager cannot enumerate them.
    fun cancelAll(context: Context): Boolean {
        var ok = true
        for (id in scheduledIds(context)) {
            if (!cancel(context, id)) ok = false
        }
        return ok
    }

    /// Drops [id] from the persisted set after the alarm fired.
    fun forgetId(context: Context, id: Int) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val ids = prefs.getStringSet(PREFS_IDS_KEY, emptySet())!!.toMutableSet()
        if (ids.remove(id.toString())) {
            prefs.edit().putStringSet(PREFS_IDS_KEY, ids).apply()
        }
    }

    private fun pendingIntent(context: Context, id: Int): PendingIntent {
        val intent = Intent(context, FocusAlarmReceiver::class.java)
        val flags = PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        return PendingIntent.getBroadcast(context, id, intent, flags)
            ?: PendingIntent.getBroadcast(
                context,
                id,
                Intent(context, FocusAlarmReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
    }

    private fun scheduledIds(context: Context): Set<Int> {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        return prefs.getStringSet(PREFS_IDS_KEY, emptySet())!!
            .mapNotNull { it.toIntOrNull() }
            .toSet()
    }

    private fun rememberId(context: Context, id: Int) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val ids = prefs.getStringSet(PREFS_IDS_KEY, emptySet())!!.toMutableSet()
        ids.add(id.toString())
        prefs.edit().putStringSet(PREFS_IDS_KEY, ids).apply()
    }
}

/// Posts the "Focus done" notification when an alarm fires. Runs in the
/// app process if it is alive, otherwise in a fresh one started by the
/// system. Never throws.
class FocusAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(FocusAlarm.EXTRA_ID, 0)
        val title = intent.getStringExtra(FocusAlarm.EXTRA_TITLE)
            ?: "Focus done"
        val body = intent.getStringExtra(FocusAlarm.EXTRA_BODY) ?: ""

        FocusAlarm.ensureChannel(context)
        FocusAlarm.forgetId(context, id)

        val manager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val launch = context.packageManager
            .getLaunchIntentForPackage(context.packageName)
            ?.apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        val content = if (launch != null) {
            PendingIntent.getActivity(context, id, launch, flags)
        } else {
            null
        }

        val icon = context.applicationInfo.icon
            .takeIf { it != 0 }
            ?: android.R.drawable.ic_dialog_info

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, FocusAlarm.CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        builder
            .setSmallIcon(icon)
            .setContentTitle(title)
            .setContentText(body)
            .setAutoCancel(true)
            .setPriority(Notification.PRIORITY_HIGH)
        if (content != null) builder.setContentIntent(content)

        try {
            manager.notify(id, builder.build())
        } catch (e: Exception) {
            // Notification permission denied or OEM quirk: nothing to do.
        }
    }
}
