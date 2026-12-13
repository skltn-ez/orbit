package com.sira.orbit

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import java.io.File

/// Storage Access Framework bridge for the `orbit/auto_backup`
/// MethodChannel. The owner picks one folder once via
/// ACTION_OPEN_DOCUMENT_TREE; Orbit then writes `orbit-auto-*.db`
/// snapshots into it and prunes to the newest few. Plain
/// DocumentsContract calls only — the androidx documentfile package is
/// deliberately not a dependency. Every entry point returns
/// null/false/empty on failure; the Dart side turns that into messages.
object AutoBackup {
    const val AUTO_PREFIX = "orbit-auto-"
    const val AUTO_SUFFIX = ".db"

    /// Display name of the picked tree, shown on the settings folder
    /// row. Null when the provider cannot answer.
    fun treeName(context: Context, treeUri: String): String? {
        return try {
            val tree = Uri.parse(treeUri)
            val docId = DocumentsContract.getTreeDocumentId(tree)
            val doc = DocumentsContract.buildDocumentUriUsingTree(tree, docId)
            context.contentResolver.query(
                doc,
                arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
                null,
                null,
                null
            )?.use { cursor ->
                if (cursor.moveToFirst()) cursor.getString(0) else null
            }
        } catch (e: Exception) {
            null
        }
    }

    /// True when we still hold read+write persistable permission on the
    /// tree AND a probe document can actually be created and deleted —
    /// a revoked permission or a removed folder both land here.
    fun folderWritable(context: Context, treeUri: String): Boolean {
        val held = context.contentResolver.persistedUriPermissions.any {
            it.uri.toString() == treeUri &&
                it.isReadPermission &&
                it.isWritePermission
        }
        if (!held) return false
        val root = rootDocUri(treeUri) ?: return false
        val doc = try {
            DocumentsContract.createDocument(
                context.contentResolver,
                root,
                "application/octet-stream",
                ".orbit-write-probe"
            )
        } catch (e: Exception) {
            null
        } ?: return false
        return try {
            DocumentsContract.deleteDocument(context.contentResolver, doc)
        } catch (e: Exception) {
            false
        }
    }

    /// Copies [localPath] into the tree root as [fileName]. Returns
    /// false on any failure; a half-written document is deleted
    /// best-effort so it cannot be mistaken for a backup.
    fun writeFile(
        context: Context,
        treeUri: String,
        fileName: String,
        localPath: String
    ): Boolean {
        val source = File(localPath)
        if (!source.isFile) return false
        val root = rootDocUri(treeUri) ?: return false
        val doc = try {
            DocumentsContract.createDocument(
                context.contentResolver,
                root,
                "application/octet-stream",
                fileName
            )
        } catch (e: Exception) {
            null
        } ?: return false
        return try {
            val out = context.contentResolver.openOutputStream(doc, "w")
                ?: return false
            out.use { stream ->
                source.inputStream().use { input -> input.copyTo(stream) }
            }
            // No rename afterwards: document providers do not support
            // ContentResolver.update, and the throw used to delete the
            // finished backup. A provider that dedupes the name ("x (1).db")
            // still keeps the orbit-auto- prefix, so pruning finds it.
            true
        } catch (e: Exception) {
            try {
                DocumentsContract.deleteDocument(context.contentResolver, doc)
            } catch (ignored: Exception) {
                // Best effort — the Dart side records the failure either way.
            }
            false
        }
    }

    /// `orbit-auto-*.db` children of the tree root with their sizes.
    /// Files without the prefix are never listed, so the Dart pruner can
    /// never touch them.
    fun listAutoFiles(context: Context, treeUri: String): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        val children = childrenUri(treeUri) ?: return out
        try {
            context.contentResolver.query(
                children,
                arrayOf(
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                    DocumentsContract.Document.COLUMN_SIZE
                ),
                "${DocumentsContract.Document.COLUMN_DISPLAY_NAME} LIKE ?",
                arrayOf("$AUTO_PREFIX%$AUTO_SUFFIX"),
                null
            )?.use { cursor ->
                val iName = cursor.getColumnIndexOrThrow(
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME
                )
                val iSize = cursor.getColumnIndexOrThrow(
                    DocumentsContract.Document.COLUMN_SIZE
                )
                while (cursor.moveToNext()) {
                    val name = cursor.getString(iName) ?: continue
                    if (!isAutoName(name)) continue
                    out.add(
                        mapOf(
                            "name" to name,
                            "size" to if (cursor.isNull(iSize)) {
                                0L
                            } else {
                                cursor.getLong(iSize)
                            }
                        )
                    )
                }
            }
        } catch (e: Exception) {
            return emptyList()
        }
        return out
    }

    /// Deletes the tree child named exactly [name]. Refuses anything
    /// that is not an `orbit-auto-*.db` file — pruning must never touch
    /// other files in the owner's folder.
    fun deleteFile(context: Context, treeUri: String, name: String): Boolean {
        if (!isAutoName(name)) return false
        val children = childrenUri(treeUri) ?: return false
        try {
            // Document providers ignore selection/selectionArgs on child
            // queries, so match the exact name row by row. Never trust
            // the first row: it can be any file in the owner's folder.
            context.contentResolver.query(
                children,
                arrayOf(
                    DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME
                ),
                null,
                null,
                null
            )?.use { cursor ->
                while (cursor.moveToNext()) {
                    val rowName = cursor.getString(1) ?: continue
                    if (rowName != name || !isAutoName(rowName)) continue
                    val doc = DocumentsContract.buildDocumentUriUsingTree(
                        Uri.parse(treeUri),
                        cursor.getString(0)
                    )
                    return DocumentsContract.deleteDocument(
                        context.contentResolver,
                        doc
                    )
                }
            }
        } catch (e: Exception) {
            return false
        }
        return false
    }

    private fun isAutoName(name: String): Boolean =
        name.startsWith(AUTO_PREFIX) && name.endsWith(AUTO_SUFFIX)

    /// Document URI of the picked folder itself. createDocument needs
    /// this as the parent; the raw tree URI is not a document and makes
    /// every create throw.
    private fun rootDocUri(treeUri: String): Uri? {
        return try {
            val tree = Uri.parse(treeUri)
            DocumentsContract.buildDocumentUriUsingTree(
                tree,
                DocumentsContract.getTreeDocumentId(tree)
            )
        } catch (e: Exception) {
            null
        }
    }

    private fun childrenUri(treeUri: String): Uri? {
        return try {
            val tree = Uri.parse(treeUri)
            DocumentsContract.buildChildDocumentsUriUsingTree(
                tree,
                DocumentsContract.getTreeDocumentId(tree)
            )
        } catch (e: Exception) {
            null
        }
    }
}
