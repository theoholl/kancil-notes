// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

package org.kancil.kancil

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.io.OutputStream
import java.util.concurrent.Executors

/**
 * Opens Android's own file pickers for backups, so a backup can be saved
 * to, or opened from, Drive, Downloads, a USB stick or any app that
 * offers storage. Kancil needs no storage permission for this.
 *
 * "save" copies a backup that Kancil wrote to a temporary file to the
 * place picked. "open" copies the file picked to Kancil's cache and
 * returns its path. Both return null when the picker is cancelled.
 *
 * Sharing a note goes through here too. "share" offers a Kancil file that
 * Kancil wrote to its cache to other apps, through the system's share
 * sheet. When another app opens a Kancil file with Kancil, "takeOpened"
 * copies it to Kancil's cache and returns its path, as "open" does; while
 * Kancil runs, "fileOpened" tells Flutter that one is waiting.
 */
class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var pendingPath: String? = null
    private val io = Executors.newSingleThreadExecutor()
    private var channel: MethodChannel? = null

    /** A file another app opened Kancil with, not yet taken by Flutter. */
    private var opened: Uri? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Not again when the activity is only recreated.
        if (savedInstanceState == null) takeOpenedFile(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (takeOpenedFile(intent)) channel?.invokeMethod("fileOpened", null)
    }

    /** Keeps the file [intent] opens, if it opens one. */
    private fun takeOpenedFile(intent: Intent?): Boolean {
        if (intent == null || intent.action != Intent.ACTION_VIEW) return false
        // Reopened from the recent apps: that file was handled already.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) {
            return false
        }
        opened = intent.data ?: return false
        return true
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .also { channel = it }
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "share" -> {
                        share(
                            File(call.argument<String>("path")!!),
                            call.argument<String>("name")!!,
                            call.argument<String>("title") ?: "",
                            result,
                        )
                        return@setMethodCallHandler
                    }
                    "takeOpened" -> {
                        takeOpened(result)
                        return@setMethodCallHandler
                    }
                }
                if (pending != null) {
                    result.error("busy", "A file picker is already open", null)
                    return@setMethodCallHandler
                }
                val intent = when (call.method) {
                    "save" -> Intent(Intent.ACTION_CREATE_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        // Any type, so the picker keeps the .kancil name.
                        .setType("application/octet-stream")
                        .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                    "open" -> Intent(Intent.ACTION_OPEN_DOCUMENT)
                        .addCategory(Intent.CATEGORY_OPENABLE)
                        // Apps label .kancil files differently, so show all.
                        .setType("*/*")
                    else -> {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                }
                pending = result
                pendingPath = call.argument<String>("path")
                try {
                    startActivityForResult(
                        intent,
                        if (call.method == "save") SAVE else OPEN,
                    )
                } catch (e: ActivityNotFoundException) {
                    pending = null
                    result.error("no_picker", "No app can pick files", null)
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE && requestCode != OPEN) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        val path = pendingPath
        // Copying a large backup takes a moment: not on the main thread.
        io.execute {
            try {
                val reply = if (requestCode == SAVE) {
                    copyToUri(File(path!!), uri)
                    mapOf("place" to placeOf(uri))
                } else {
                    val name = displayName(uri) ?: "backup.kancil"
                    val file = copyFromUri(uri, "restore")
                    mapOf("path" to file.path, "name" to name)
                }
                runOnUiThread { result.success(reply) }
            } catch (e: Exception) {
                runOnUiThread { result.error("io", e.message, null) }
            }
        }
    }

    /** Offers [file] to other apps, with [title] as its message. */
    private fun share(file: File, name: String, title: String, result: MethodChannel.Result) {
        try {
            val uri = FileProvider.getUriForFile(this, "$packageName.share", file, name)
            val send = Intent(Intent.ACTION_SEND)
                .setType("application/octet-stream")
                .putExtra(Intent.EXTRA_STREAM, uri)
                .putExtra(Intent.EXTRA_TEXT, title)
                .putExtra(Intent.EXTRA_SUBJECT, title)
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            // The share sheet shows a preview of the file from this.
            send.clipData = ClipData.newRawUri(name, uri)
            startActivity(Intent.createChooser(send, null))
            result.success(null)
        } catch (e: ActivityNotFoundException) {
            result.error("no_app", "No app can take the file", null)
        } catch (e: IllegalArgumentException) {
            result.error("io", e.message, null)
        }
    }

    /** Copies the file another app opened Kancil with to Kancil's cache. */
    private fun takeOpened(result: MethodChannel.Result) {
        val uri = opened
        opened = null
        if (uri == null) {
            result.success(null)
            return
        }
        io.execute {
            try {
                val name = displayName(uri) ?: uri.lastPathSegment ?: "note.kancil"
                val file = copyFromUri(uri, "opened")
                val reply = mapOf("path" to file.path, "name" to name)
                runOnUiThread { result.success(reply) }
            } catch (e: Exception) {
                runOnUiThread { result.error("io", e.message, null) }
            }
        }
    }

    private fun copyToUri(file: File, uri: Uri) {
        file.inputStream().use { input ->
            openForWriting(uri).use { output -> input.copyTo(output) }
        }
    }

    /** Truncates a file that is replaced, where the app holding it can. */
    private fun openForWriting(uri: Uri): OutputStream =
        try {
            contentResolver.openOutputStream(uri, "wt")
        } catch (e: FileNotFoundException) {
            null
        } catch (e: IllegalArgumentException) {
            null
        } ?: contentResolver.openOutputStream(uri, "w")
            ?: throw FileNotFoundException("Can't write $uri")

    private fun copyFromUri(uri: Uri, folder: String): File {
        val dir = File(cacheDir, folder).apply { mkdirs() }
        dir.listFiles()?.forEach { it.delete() }
        val file = File(dir, "backup.kancil")
        val input = contentResolver.openInputStream(uri)
            ?: throw FileNotFoundException("Can't read $uri")
        input.use { i -> file.outputStream().use { o -> i.copyTo(o) } }
        return file
    }

    private fun displayName(uri: Uri): String? =
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { c -> if (c.moveToFirst()) c.getString(0) else null }

    /** The name of the app that took the file, such as "Drive". */
    private fun placeOf(uri: Uri): String? {
        val authority = uri.authority ?: return null
        return try {
            packageManager.resolveContentProvider(authority, 0)
                ?.loadLabel(packageManager)
                ?.toString()
                ?.takeIf { it.isNotBlank() }
        } catch (e: Exception) {
            null
        }
    }

    companion object {
        private const val CHANNEL = "org.kancil/backup"
        private const val SAVE = 4201
        private const val OPEN = 4202
    }
}
