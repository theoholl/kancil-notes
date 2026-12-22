// Kancil, a free and open source note app.
// Copyright (C) 2026 The Kancil authors.
// Licensed under the GNU General Public License version 3. See LICENSE.

package org.kancil.kancil

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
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
 */
class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var pendingPath: String? = null
    private val io = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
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
                    val file = copyFromUri(uri)
                    mapOf("path" to file.path, "name" to name)
                }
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

    private fun copyFromUri(uri: Uri): File {
        val dir = File(cacheDir, "restore").apply { mkdirs() }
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
