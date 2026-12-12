package com.sira.orbit

import android.app.DownloadManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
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
    const val FILE_PROVIDER_AUTHORITY = "com.sira.orbit.fileprovider"
    const val APK_MIME = "application/vnd.android.package-archive"
    const val PREFS_DOWNLOAD_ID = "download_id"
    const val PREFS_DOWNLOAD_TAG = "download_tag"

    private const val RELEASES_URL =
        "https://github.com/skltn-ez/orbit/releases"
    private const val APK_FILE = "app-arm64-v8a-release.apk"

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
            openUnknownSourcesSettings(context)
            return true
        }
        return enqueue(context, tag)
    }

    /// DownloadManager completion entry point: installs the finished APK
    /// or falls back to the release page. Never throws.
    fun installDownloaded(context: Context) {
        val prefs = UpdateJob.prefs(context)
        val tag = prefs.getString(PREFS_DOWNLOAD_TAG, null)
        val id = prefs.getLong(PREFS_DOWNLOAD_ID, -1L)
        if (tag == null || id == -1L) return
        val uri = completedApkUri(context, id)
        prefs.edit()
            .remove(PREFS_DOWNLOAD_ID)
            .remove(PREFS_DOWNLOAD_TAG)
            .apply()
        if (uri != null && launchInstaller(context, uri)) return
        openReleasePage(context, tag)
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
            val request = DownloadManager.Request(Uri.parse(apkUrl(tag)))
                .setTitle("Orbit $tag")
                .setDescription("Downloading Orbit update")
                .setMimeType(APK_MIME)
                .setNotificationVisibility(
                    DownloadManager.Request.VISIBILITY_VISIBLE
                )
                .setDestinationInExternalFilesDir(
                    context,
                    Environment.DIRECTORY_DOWNLOADS,
                    "orbit-$tag.apk"
                )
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

    /// The content URI of a successfully finished download, or null.
    /// DownloadManager may hand back a `content://` URI it serves itself
    /// or a `file://` path; file paths go through the FileProvider.
    private fun completedApkUri(context: Context, id: Long): Uri? {
        return try {
            downloadManager(context)
                .query(DownloadManager.Query().setFilterById(id))
                .use { cursor ->
                    if (!cursor.moveToFirst()) return null
                    val status = cursor.getColumnIndexOrThrow(
                        DownloadManager.COLUMN_STATUS
                    )
                    if (cursor.getInt(status) != DownloadManager.STATUS_SUCCESSFUL) {
                        return null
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

    private fun fileProviderUri(context: Context, file: File): Uri? = try {
        FileProvider.getUriForFile(context, FILE_PROVIDER_AUTHORITY, file)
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
/// installer, or opens the release page on any failure.
class UpdateDownloadReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != DownloadManager.ACTION_DOWNLOAD_COMPLETE) return
        UpdateInstaller.installDownloaded(context.applicationContext)
    }
}
