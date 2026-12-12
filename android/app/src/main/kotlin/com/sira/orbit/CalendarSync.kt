package com.sira.orbit

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.pm.PackageManager
import android.provider.CalendarContract

/// CalendarContract bridge for the `orbit/calendar` MethodChannel.
/// Pure data movement: list writable calendars, read events in a UTC-ms
/// window, insert/update/delete events stamped with Orbit's
/// CUSTOM_APP_PACKAGE / CUSTOM_APP_URI. Every entry point returns null /
/// false / empty on failure — the Dart side turns that into messages.
/// DESCRIPTION is never read or written (plan notes stay in Orbit).
object CalendarSync {
    const val PACKAGE = "com.sira.orbit"

    fun hasPermissions(context: Context): Boolean {
        return context.checkSelfPermission(Manifest.permission.READ_CALENDAR) ==
            PackageManager.PERMISSION_GRANTED &&
            context.checkSelfPermission(Manifest.permission.WRITE_CALENDAR) ==
            PackageManager.PERMISSION_GRANTED
    }

    /// Writable calendars (access level contributor or better), visible
    /// only. Returns maps with id/account/name/color/primary.
    fun listCalendars(context: Context): List<Map<String, Any>> {
        if (!hasPermissions(context)) return emptyList()
        val out = mutableListOf<Map<String, Any>>()
        val projection = arrayOf(
            CalendarContract.Calendars._ID,
            CalendarContract.Calendars.ACCOUNT_NAME,
            CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
            CalendarContract.Calendars.CALENDAR_COLOR,
            CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL,
            CalendarContract.Calendars.IS_PRIMARY,
            CalendarContract.Calendars.VISIBLE,
        )
        val selection =
            "${CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL} >= ? AND " +
                "${CalendarContract.Calendars.VISIBLE} = 1"
        val args = arrayOf("500") // CALENDAR_ACCESS_CONTRIBUTOR
        try {
            context.contentResolver.query(
                CalendarContract.Calendars.CONTENT_URI,
                projection,
                selection,
                args,
                "${CalendarContract.Calendars.CALENDAR_DISPLAY_NAME} ASC"
            )?.use { cursor ->
                val iId = cursor.getColumnIndexOrThrow(CalendarContract.Calendars._ID)
                val iAccount = cursor.getColumnIndexOrThrow(CalendarContract.Calendars.ACCOUNT_NAME)
                val iName = cursor.getColumnIndexOrThrow(CalendarContract.Calendars.CALENDAR_DISPLAY_NAME)
                val iColor = cursor.getColumnIndexOrThrow(CalendarContract.Calendars.CALENDAR_COLOR)
                val iPrimary = cursor.getColumnIndexOrThrow(CalendarContract.Calendars.IS_PRIMARY)
                while (cursor.moveToNext()) {
                    out.add(
                        mapOf(
                            "id" to cursor.getLong(iId),
                            "account" to (cursor.getString(iAccount) ?: ""),
                            "name" to (cursor.getString(iName) ?: ""),
                            "color" to cursor.getInt(iColor),
                            "primary" to (cursor.getInt(iPrimary) != 0),
                        )
                    )
                }
            }
        } catch (e: Exception) {
            return emptyList()
        }
        return out
    }

    /// Events overlapping [startUtcMs, endUtcMs): single events by their
    /// own bounds, recurring series by DTSTART < end (the Dart engine
    /// decides whether a series still has occurrences in the window).
    /// Never selects DESCRIPTION. Returns null on failure — an empty
    /// list means "calendar read fine, no events", and the Dart side
    /// must never confuse the two (a failed read that looked empty
    /// would archive every paired Orbit row).
    fun readEvents(
        context: Context,
        calendarId: Long,
        startUtcMs: Long,
        endUtcMs: Long
    ): List<Map<String, Any?>>? {
        if (!hasPermissions(context)) return null
        val projection = arrayOf(
            CalendarContract.Events._ID,
            CalendarContract.Events.TITLE,
            CalendarContract.Events.DTSTART,
            CalendarContract.Events.DTEND,
            CalendarContract.Events.DURATION,
            CalendarContract.Events.ALL_DAY,
            CalendarContract.Events.EVENT_TIMEZONE,
            CalendarContract.Events.EVENT_LOCATION,
            CalendarContract.Events.RRULE,
            CalendarContract.Events.EXDATE,
            CalendarContract.Events.RDATE,
            CalendarContract.Events.ORIGINAL_INSTANCE_TIME,
            CalendarContract.Events.ORIGINAL_ID,
            CalendarContract.Events.CUSTOM_APP_PACKAGE,
            CalendarContract.Events.CUSTOM_APP_URI,
        )
        val selection =
            "${CalendarContract.Events.CALENDAR_ID} = ? AND " +
                "${CalendarContract.Events.DTSTART} < ? AND " +
                "(" +
                "${CalendarContract.Events.RRULE} IS NOT NULL OR " +
                "(${CalendarContract.Events.DTEND} IS NOT NULL AND " +
                "${CalendarContract.Events.DTEND} > ?) OR " +
                "${CalendarContract.Events.DTEND} IS NULL" +
                ")"
        val args = arrayOf(
            calendarId.toString(),
            endUtcMs.toString(),
            startUtcMs.toString(),
        )
        val out = mutableListOf<Map<String, Any?>>()
        try {
            context.contentResolver.query(
                CalendarContract.Events.CONTENT_URI,
                projection,
                selection,
                args,
                "${CalendarContract.Events.DTSTART} ASC"
            )?.use { cursor ->
                while (cursor.moveToNext()) {
                    val dtstart = cursor.getLong(
                        cursor.getColumnIndexOrThrow(CalendarContract.Events.DTSTART)
                    )
                    val dtendCol = cursor.getColumnIndexOrThrow(CalendarContract.Events.DTEND)
                    var dtend = if (cursor.isNull(dtendCol)) null else cursor.getLong(dtendCol)
                    if (dtend == null) {
                        dtend = parseDurationEnd(
                            cursor.getString(
                                cursor.getColumnIndexOrThrow(CalendarContract.Events.DURATION)
                            ),
                            dtstart
                        )
                    }
                    val durationMin = if (dtend != null) {
                        ((dtend - dtstart) / 60000L).toInt()
                    } else {
                        null
                    }
                    out.add(
                        mapOf(
                            "id" to cursor.getLong(
                                cursor.getColumnIndexOrThrow(CalendarContract.Events._ID)
                            ),
                            "title" to (cursor.getString(
                                cursor.getColumnIndexOrThrow(CalendarContract.Events.TITLE)
                            ) ?: ""),
                            "dtstart" to dtstart,
                            "dtend" to dtend,
                            "durationMinutes" to durationMin,
                            "allDay" to (cursor.getInt(
                                cursor.getColumnIndexOrThrow(CalendarContract.Events.ALL_DAY)
                            ) != 0),
                            "timeZone" to cursor.getString(
                                cursor.getColumnIndexOrThrow(CalendarContract.Events.EVENT_TIMEZONE)
                            ),
                            "location" to cursor.getString(
                                cursor.getColumnIndexOrThrow(CalendarContract.Events.EVENT_LOCATION)
                            ),
                            "rrule" to cursor.getString(
                                cursor.getColumnIndexOrThrow(CalendarContract.Events.RRULE)
                            ),
                            "hasExdate" to (
                                !cursor.isNull(
                                    cursor.getColumnIndexOrThrow(CalendarContract.Events.EXDATE)
                                ) && !cursor.getString(
                                    cursor.getColumnIndexOrThrow(CalendarContract.Events.EXDATE)
                                ).isNullOrEmpty()
                                ),
                            "hasRdate" to (
                                !cursor.isNull(
                                    cursor.getColumnIndexOrThrow(CalendarContract.Events.RDATE)
                                ) && !cursor.getString(
                                    cursor.getColumnIndexOrThrow(CalendarContract.Events.RDATE)
                                ).isNullOrEmpty()
                                ),
                            // Exception instances carry ORIGINAL_INSTANCE_TIME
                            // (the RFC 5545 RECURRENCE-ID value); the Dart
                            // engine only needs to know it is non-null.
                            "recurrenceId" to if (cursor.isNull(
                                    cursor.getColumnIndexOrThrow(
                                        CalendarContract.Events.ORIGINAL_INSTANCE_TIME
                                    )
                                )
                            ) {
                                null
                            } else {
                                cursor.getLong(
                                    cursor.getColumnIndexOrThrow(
                                        CalendarContract.Events.ORIGINAL_INSTANCE_TIME
                                    )
                                ).toString()
                            },
                            "originalId" to if (cursor.isNull(
                                    cursor.getColumnIndexOrThrow(CalendarContract.Events.ORIGINAL_ID)
                                )
                            ) {
                                null
                            } else {
                                cursor.getLong(
                                    cursor.getColumnIndexOrThrow(CalendarContract.Events.ORIGINAL_ID)
                                )
                            },
                            "customAppPackage" to cursor.getString(
                                cursor.getColumnIndexOrThrow(CalendarContract.Events.CUSTOM_APP_PACKAGE)
                            ),
                            "customAppUri" to cursor.getString(
                                cursor.getColumnIndexOrThrow(CalendarContract.Events.CUSTOM_APP_URI)
                            ),
                        )
                    )
                }
            }
        } catch (e: Exception) {
            return null
        }
        return out
    }

    /// Provider-expanded instances of recurring events overlapping
    /// [startUtcMs, endUtcMs) in [calendarId]. Instances already applies
    /// EXDATE, RDATE and moved occurrences, so the Dart engine can turn
    /// every occurrence into a one-off row. Returns null on failure —
    /// same contract as [readEvents].
    fun readInstances(
        context: Context,
        calendarId: Long,
        startUtcMs: Long,
        endUtcMs: Long
    ): List<Map<String, Any?>>? {
        if (!hasPermissions(context)) return null
        val uri = CalendarContract.Instances.CONTENT_URI.buildUpon()
            .appendPath(startUtcMs.toString())
            .appendPath(endUtcMs.toString())
            .build()
        val projection = arrayOf(
            CalendarContract.Instances.EVENT_ID,
            CalendarContract.Instances.BEGIN,
            CalendarContract.Instances.END,
            CalendarContract.Instances.TITLE,
            CalendarContract.Instances.ALL_DAY,
            CalendarContract.Instances.EVENT_LOCATION,
        )
        val selection = "${CalendarContract.Events.CALENDAR_ID} = ?"
        val args = arrayOf(calendarId.toString())
        val out = mutableListOf<Map<String, Any?>>()
        try {
            context.contentResolver.query(
                uri,
                projection,
                selection,
                args,
                "${CalendarContract.Instances.BEGIN} ASC"
            )?.use { cursor ->
                val iEvent = cursor.getColumnIndexOrThrow(CalendarContract.Instances.EVENT_ID)
                val iBegin = cursor.getColumnIndexOrThrow(CalendarContract.Instances.BEGIN)
                val iEnd = cursor.getColumnIndexOrThrow(CalendarContract.Instances.END)
                val iTitle = cursor.getColumnIndexOrThrow(CalendarContract.Instances.TITLE)
                val iAllDay = cursor.getColumnIndexOrThrow(CalendarContract.Instances.ALL_DAY)
                val iLocation = cursor.getColumnIndexOrThrow(CalendarContract.Instances.EVENT_LOCATION)
                while (cursor.moveToNext()) {
                    out.add(
                        mapOf(
                            "eventId" to cursor.getLong(iEvent),
                            "begin" to cursor.getLong(iBegin),
                            "end" to if (cursor.isNull(iEnd)) null else cursor.getLong(iEnd),
                            "title" to (cursor.getString(iTitle) ?: ""),
                            "allDay" to (cursor.getInt(iAllDay) != 0),
                            "location" to cursor.getString(iLocation),
                        )
                    )
                }
            }
        } catch (e: Exception) {
            return null
        }
        return out
    }

    /// Insert or update one event. [args] carries the Dart
    /// CalEventWrite fields plus calendarId/id. Returns the event _id,
    /// or -1 on failure. DESCRIPTION is never touched.
    fun upsertEvent(context: Context, args: Map<*, *>): Long {
        if (!hasPermissions(context)) return -1
        val calendarId = (args["calendarId"] as? Number)?.toLong() ?: return -1
        val dtstart = (args["dtstartUtcMs"] as? Number)?.toLong() ?: return -1
        val duration = (args["durationMinutes"] as? Number)?.toInt() ?: return -1
        val title = args["title"] as? String ?: ""
        val rrule = args["rrule"] as? String
        val values = ContentValues().apply {
            put(CalendarContract.Events.CALENDAR_ID, calendarId)
            put(CalendarContract.Events.TITLE, title)
            put(CalendarContract.Events.DTSTART, dtstart)
            if (rrule.isNullOrEmpty()) {
                put(CalendarContract.Events.DTEND, dtstart + duration * 60000L)
                putNull(CalendarContract.Events.DURATION)
            } else {
                // Recurring events carry DURATION (RFC 5545), never
                // DTEND: providers and the Instances expansion drop an
                // RRULE row that has no DURATION.
                putNull(CalendarContract.Events.DTEND)
                put(CalendarContract.Events.DURATION, "PT${duration}M")
            }
            put(CalendarContract.Events.ALL_DAY, 0)
            put(CalendarContract.Events.EVENT_TIMEZONE, "Asia/Kathmandu")
            // Null clears the column on update and stores NULL on insert.
            put(
                CalendarContract.Events.EVENT_LOCATION,
                args["location"] as? String
            )
            put(CalendarContract.Events.RRULE, rrule)
            put(CalendarContract.Events.CUSTOM_APP_PACKAGE, PACKAGE)
            (args["customAppUri"] as? String)?.let {
                put(CalendarContract.Events.CUSTOM_APP_URI, it)
            }
            put(CalendarContract.Events.HAS_ALARM, 0)
        }
        val id = (args["id"] as? Number)?.toLong()
        return try {
            if (id != null && id > 0) {
                val updated = context.contentResolver.update(
                    ContentUris.withAppendedId(
                        CalendarContract.Events.CONTENT_URI,
                        id
                    ),
                    values,
                    null,
                    null
                )
                if (updated > 0) id else -1
            } else {
                val uri = context.contentResolver.insert(
                    CalendarContract.Events.CONTENT_URI,
                    values
                ) ?: return -1
                ContentUris.parseId(uri)
            }
        } catch (e: Exception) {
            -1
        }
    }

    /// Deletes the event row plus any exception instances that point
    /// at it (ORIGINAL_ID). Returns true when the delete ran.
    fun deleteEvent(context: Context, eventId: Long): Boolean {
        if (!hasPermissions(context) || eventId <= 0) return false
        return try {
            val base = ContentUris.withAppendedId(
                CalendarContract.Events.CONTENT_URI,
                eventId
            )
            context.contentResolver.delete(base, null, null)
            // Exception instances live as their own rows.
            context.contentResolver.delete(
                CalendarContract.Events.CONTENT_URI,
                "${CalendarContract.Events.ORIGINAL_ID} = ?",
                arrayOf(eventId.toString())
            )
            true
        } catch (e: Exception) {
            false
        }
    }

    /// RFC 5545 duration -> end instant, or null. Google's sync adapter
    /// rewrites durations as seconds without the T ("P5400S"), so accept
    /// weeks, days and an optional time part, not only "PT1H30M".
    private fun parseDurationEnd(duration: String?, dtstart: Long): Long? {
        if (duration.isNullOrEmpty()) return null
        val m = Regex(
            """^\+?P(?:(\d+)W)?(?:(\d+)D)?(?:T?(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$"""
        ).find(duration.trim()) ?: return null
        fun g(i: Int) = m.groupValues[i].toLongOrNull() ?: 0L
        val seconds = g(1) * 604800 + g(2) * 86400 + g(3) * 3600 + g(4) * 60 + g(5)
        if (seconds <= 0L) return null
        return dtstart + seconds * 1000L
    }
}
