package com.maadesign.viewstitch

import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.maadesign.viewstitch/file_intent"
    private var methodChannel: MethodChannel? = null

    override fun getInitialRoute(): String? {
        // Prevent FlutterActivity from converting content:// or file:// URI into an initial route
        return "/"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialFile" -> {
                    copyInBackground(intent?.data) { path -> result.success(path) }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        copyInBackground(intent.data) { path ->
            if (path != null) {
                methodChannel?.invokeMethod("onFileOpened", path)
            }
        }
    }

    /** Copies [uri] off the UI thread (large attachments would ANR) and
     *  delivers the local path back on the main thread. */
    private fun copyInBackground(uri: Uri?, onDone: (String?) -> Unit) {
        if (uri == null) {
            onDone(null)
            return
        }
        val main = Handler(Looper.getMainLooper())
        Thread {
            val path = handleIntentUri(uri)
            main.post { onDone(path) }
        }.start()
    }

    /** DISPLAY_NAME comes from the sending app; strip any directory parts so
     *  a name like "../shared_prefs/x.xml" cannot escape the cache folder. */
    private fun sanitizeFileName(raw: String?): String? {
        val base = raw?.substringAfterLast('/')?.substringAfterLast('\\')?.trim()
        if (base.isNullOrEmpty() || base == "." || base == "..") return null
        return base
    }

    private fun handleIntentUri(uri: Uri?): String? {
        if (uri == null) return null
        return try {
            val fileName = sanitizeFileName(getFileName(uri))
                ?: "design_${System.currentTimeMillis()}.dst"
            val outputDir = File(cacheDir, "opened_files")
            if (!outputDir.exists()) {
                outputDir.mkdirs()
            }
            val outputFile = File(outputDir, fileName)
            if (outputFile.canonicalFile.parentFile != outputDir.canonicalFile) {
                return null
            }

            val inputStream = contentResolver.openInputStream(uri) ?: return null
            inputStream.use { input ->
                FileOutputStream(outputFile).use { outputStream ->
                    input.copyTo(outputStream)
                }
            }
            outputFile.absolutePath
        } catch (e: Exception) {
            e.printStackTrace()
            null
        }
    }

    private fun getFileName(uri: Uri): String? {
        var name: String? = null
        if (uri.scheme == "content") {
            try {
                val cursor = contentResolver.query(uri, null, null, null, null)
                cursor?.use {
                    if (it.moveToFirst()) {
                        val nameIndex = it.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (nameIndex != -1) {
                            name = it.getString(nameIndex)
                        }
                    }
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
        if (name == null) {
            name = uri.path
            val cut = name?.lastIndexOf('/') ?: -1
            if (cut != -1) {
                name = name?.substring(cut + 1)
            }
        }
        return name
    }
}
