package com.sira.orbit

import android.Manifest
import android.app.DownloadManager
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File

/// Downloads the arm64 release APK through DownloadManager (its own
/// progress notification covers "show download progress") and hands the
/// finished file to the system installer through a FileProvider content
/// URI. When "Install unknown apps" is not allowed for Orbit the system
/// settings screen opens first; on any failure the caller falls back to
/// opening the release page. Never uninstalls, never touches app data —
/// Android's installer keeps data on a same-key update.
object UpdateInstaller {
    const val APK_MIME = "application/vnd.android.package-archive"
    const val PREFS_DOWNLOAD_ID = "download_id"
    const val PREFS_DOWNLOAD_TAG = "download_tag"
    const val PREFS_PENDING_TAG = "pending_tag"

    private const val RELEASES_URL =
        "https://github.com/skltn-ez/orbit/releases"
    private const val APK_FILE = "app-arm64-v8a-release.apk"
    private const val READY_NOTIFICATION_ID = 4204

    private val tagPattern = Regex("^v?\\d+\\.\\d+\\.\\d+([\\-+.][0-9A-Za-z.\\-]+)?$")

    fun isValidTag(tag: String): Boolean =
        tag.length <= 100 && tagPattern.matches(tag)

    fun apkUrl(tag: String): String = "$RELEASES_URL/download/$tag/$APK_FILE"

    fun releasePageUrl(tag: String): String = "$RELEASES_URL/tag/$tag"

    /// Starts the install flow for release [tag] (e.g. `v0.24.0`).
    /// Returns true when the flow was started — download queued, or the
    /// "install unknown apps" screen opened — and false when nothing could
    /// start so Dart can fall back to the browser. Never throws.
    fun install(context: Context, tag: String): Boolean {
        if (!isValidTag(tag)) return false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !context.packageManager.canRequestPackageInstalls()
        ) {
            UpdateJob.prefs(context).edit()
                .putString(PREFS_PENDING_TAG, tag)
                .apply()
            openUnknownSourcesSettings(context)
            return true
        }
        return enqueue(context, tag)
    }

    /// App-resume hook: when the "install unknown apps" settings screen
    /// was opened earlier and the permission is now granted, the stored
    /// tag starts downloading without a second tap. Returns true when a
    /// download was queued. Never throws.
    fun resumePendingInstall(context: Context): Boolean {
        val prefs = UpdateJob.prefs(context)
        val tag = prefs.getString(PREFS_PENDING_TAG, null) ?: return false
        if (!isValidTag(tag)) {
            prefs.edit().remove(PREFS_PENDING_TAG).apply()
            return false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !context.packageManager.canRequestPackageInstalls()
        ) {
            return false
        }
        prefs.edit().remove(PREFS_PENDING_TAG).apply()
        return enqueue(context, tag)
    }

    /// DownloadManager completion entry point: verifies the broadcast
    /// belongs to Orbit's queued download, then hands the finished APK to
    /// the system installer — directly when Orbit is in front, and always
    /// through an "Updates" notification whose tap re-opens the installer.
    /// Never throws.
    fun downloadCompleted(context: Context, downloadId: Long) {
        val prefs = UpdateJob.prefs(context)
        val storedId = prefs.getLong(PREFS_DOWNLOAD_ID, -1L)
        // The broadcast comes from the system DownloadProvider (another
        // UID): act only on the download Orbit itself queued.
        if (storedId == -1L || downloadId != storedId) return
        val tag = prefs.getString(PREFS_DOWNLOAD_TAG, null)
        if (tag == null || !isValidTag(tag)) {
            prefs.edit()
                .remove(PREFS_DOWNLOAD_ID)
                .remove(PREFS_DOWNLOAD_TAG)
                .apply()
            return
        }
        val uri = successfulApkUri(context, storedId)
        prefs.edit()
            .remove(PREFS_DOWNLOAD_ID)
            .remove(PREFS_DOWNLOAD_TAG)
            .apply()
        if (uri == null) {
            openReleasePage(context, tag)
            return
        }
        val canNotify = notificationsAllowed(context)
        if (canNotify) {
            postReadyNotification(context, tag, uri)
        }
        // A background startActivity is blocked on Android 10+, but the
        // notification tap still reaches the installer; when Orbit is in
        // front the direct launch works and the notification is harmless.
        if (!launchInstaller(context, uri) && !canNotify) {
            openReleasePage(context, tag)
        }
    }

    /// Opens the release page in the browser — the fallback for every
    /// install failure, matching the pre-native behaviour.
    fun openReleasePage(context: Context, tag: String) {
        if (!isValidTag(tag)) return
        try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(releasePageUrl(tag)))
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
        } catch (e: Exception) {
            // No browser or OEM quirk: nothing more to try.
        }
    }

    private fun enqueue(context: Context, tag: String): Boolean {
        return try {
            val prefs = UpdateJob.prefs(context)
            val previous = prefs.getLong(PREFS_DOWNLOAD_ID, -1L)
            if (previous != -1L) {
                try {
                    downloadManager(context).remove(previous)
                } catch (e: Exception) {
                    // A stale id is not worth failing the new download.
                }
            }
            // Removing the previously queued id also deletes its file —
            // only downloads Orbit itself queued are ever touched.
            val request = DownloadManager.Request(Uri.parse(apkUrl(tag)))
                .setTitle("Orbit $tag")
                .setDescription("Downloading Orbit update")
                .setMimeType(APK_MIME)
                .setNotificationVisibility(
                    DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED
                )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                // Public Downloads needs no storage permission through
                // DownloadManager and keeps the finished APK visible in
                // the Downloads app and the notification shade.
                request.setDestinationInExternalPublicDir(
                    Environment.DIRECTORY_DOWNLOADS,
                    "orbit-$tag.apk"
                )
            } else {
                @Suppress("DEPRECATION")
                request.setDestinationInExternalFilesDir(
                    context,
                    Environment.DIRECTORY_DOWNLOADS,
                    "orbit-$tag.apk"
                )
            }
            val id = downloadManager(context).enqueue(request)
            prefs.edit()
                .putLong(PREFS_DOWNLOAD_ID, id)
                .putString(PREFS_DOWNLOAD_TAG, tag)
                .apply()
            true
        } catch (e: Exception) {
            false
        }
    }

    /// The installer-readable URI of a successfully finished download,
    /// or null. Prefers the `content://` URI DownloadManager serves for
    /// the id; the FileProvider path is only a fallback for `file://`
    /// results. Never throws.
    private fun successfulApkUri(context: Context, id: Long): Uri? {
        return try {
            val manager = downloadManager(context)
            manager
                .query(DownloadManager.Query().setFilterById(id))
                .use { cursor ->
                    if (!cursor.moveToFirst()) return null
                    val status = cursor.getColumnIndexOrThrow(
                        DownloadManager.COLUMN_STATUS
                    )
                    if (cursor.getInt(status) != DownloadManager.STATUS_SUCCESSFUL) {
                        return null
                    }
                    try {
                        manager.getUriForDownloadedFile(id)?.let { return it }
                    } catch (e: Exception) {
                        // Fall through to the file-path fallback.
                    }
                    val localUri = cursor.getString(
                        cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_LOCAL_URI)
                    )
                    if (!localUri.isNullOrEmpty()) {
                        val uri = Uri.parse(localUri)
                        if (uri.scheme == "content") return uri
                        uri.path?.let { return fileProviderUri(context, File(it)) }
                    }
                    val filename = cursor.getString(
                        cursor.getColumnIndexOrThrow(
                            DownloadManager.COLUMN_LOCAL_FILENAME
                        )
                    )
                    if (!filename.isNullOrEmpty()) {
                        return fileProviderUri(context, File(filename))
                    }
                    null
                }
        } catch (e: Exception) {
            null
        }
    }

    private fun notificationsAllowed(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return true
        return context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
    }

    /// Posts "Orbit <tag> is ready / Tap to install" on the shared
    /// "Updates" channel; the tap PendingIntent opens the system
    /// installer directly. Never throws.
    private fun postReadyNotification(context: Context, tag: String, uri: Uri) {
        try {
            UpdateJob.ensureChannel(context)
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val install = Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, APK_MIME)
                .addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            val pending = PendingIntent.getActivity(
                context,
                READY_NOTIFICATION_ID,
                install,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val icon = context.applicationInfo.icon
                .takeIf { it != 0 }
                ?: android.R.drawable.ic_dialog_info
            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Notification.Builder(context, UpdateJob.CHANNEL_ID)
            } else {
                @Suppress("DEPRECATION")
                Notification.Builder(context)
            }
            builder
                .setSmallIcon(icon)
                .setContentTitle("Orbit $tag is ready")
                .setContentText("Tap to install")
                .setAutoCancel(true)
                .setPriority(Notification.PRIORITY_HIGH)
                .setContentIntent(pending)
            manager.notify(READY_NOTIFICATION_ID, builder.build())
        } catch (e: Exception) {
            // Notification permission denied or OEM quirk: nothing to do.
        }
    }

    private fun fileProviderUri(context: Context, file: File): Uri? = try {
        // Follows the app id: Android refuses to install Orbit Dev next to
        // Orbit when both declare the same provider.
        FileProvider.getUriForFile(
            context, "${context.packageName}.fileprovider", file
        )
    } catch (e: Exception) {
        null
    }

    private fun launchInstaller(context: Context, uri: Uri): Boolean {
        return try {
            val intent = Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, APK_MIME)
                .addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            context.startActivity(intent)
            true
        } catch (e: Exception) {
            false
        }
    }

    /// Android 8+ gates APK installs behind a per-app "Install unknown
    /// apps" toggle; open Orbit's page in system settings when missing.
    private fun openUnknownSourcesSettings(context: Context) {
        try {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:${context.packageName}")
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(intent)
        } catch (e: Exception) {
            // Settings refused: the caller still reports handled.
        }
    }

    private fun downloadManager(context: Context): DownloadManager =
        context.getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
}

/// Notification tap target: starts the download+install flow for the tag
/// the "Updates" notification carried, or opens the release page when
/// the native install cannot start.
class UpdateInstallReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val tag = intent.getStringExtra(UpdateJob.EXTRA_TAG) ?: return
        if (!UpdateInstaller.isValidTag(tag)) return
        if (!UpdateInstaller.install(context.applicationContext, tag)) {
            UpdateInstaller.openReleasePage(context.applicationContext, tag)
        }
    }
}

/// DownloadManager completion: hands the finished APK to the system
/// installer, or opens the release page on any failure. The broadcast is
/// exported because it comes from the system DownloadProvider (another
/// UID); UpdateInstaller.downloadCompleted ignores ids Orbit did not queue.
class UpdateDownloadReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != DownloadManager.ACTION_DOWNLOAD_COMPLETE) return
        val id = intent.getLongExtra(DownloadManager.EXTRA_DOWNLOAD_ID, -1L)
        UpdateInstaller.downloadCompleted(context.applicationContext, id)
    }
}
