package com.maadesign.viewstitch

import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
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
                    copyInBackground(fileUriFrom(intent)) { path -> result.success(path) }
                }
                "openWithOtherApp" -> {
                    val path = call.arguments as? String
                    result.success(path != null && openWithOtherApp(path))
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        copyInBackground(fileUriFrom(intent)) { path ->
            if (path != null) {
                methodChannel?.invokeMethod("onFileOpened", path)
            }
        }
    }

    /** Shows Android's chooser so another installed app (e.g. a Wilcom
     *  viewer) can open [path]. View Stitch itself is left out of the list.
     *  Returns false when no other app can take the file. */
    private fun openWithOtherApp(path: String): Boolean {
        return try {
            val source = File(path)
            if (!source.isFile) return false
            val outDir = File(cacheDir, "shared_out").apply { mkdirs() }
            val copy = File(outDir, source.name)
            if (copy.canonicalPath != source.canonicalPath) source.copyTo(copy, overwrite = true)
            val uri = FileProvider.getUriForFile(this, "$packageName.fileprovider", copy)
            val view = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/octet-stream")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            val others = packageManager.queryIntentActivities(view, 0)
                .filter { it.activityInfo.packageName != packageName }
            if (others.isEmpty()) return false
            val chooser = Intent.createChooser(view, "Open ${source.name} with").apply {
                putExtra(
                    Intent.EXTRA_EXCLUDE_COMPONENTS,
                    arrayOf(ComponentName(this@MainActivity, MainActivity::class.java))
                )
            }
            startActivity(chooser)
            true
        } catch (e: Exception) {
            e.printStackTrace()
            false
        }
    }

    /** "Open with" puts the file in data; "Share" puts it in EXTRA_STREAM. */
    private fun fileUriFrom(intent: Intent?): Uri? {
        if (intent == null) return null
        if (intent.action == Intent.ACTION_SEND) {
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(Intent.EXTRA_STREAM)
            }
        }
        return intent.data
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
