package dev.local.finance_app

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** `kanakupulla/share`: shares generated PDF reports or summary text with other apps. */
internal object ShareChannel {
    private const val MAX_PDF_BYTES = 20_000_000
    private const val STALE_MS = 60L * 60L * 1000L

    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "kanakupulla/share").setMethodCallHandler { call, result ->
            when (call.method) {
                "sharePdf" -> sharePdf(activity, call.arguments as? Map<*, *>, result)
                "shareText" -> shareText(activity, call.arguments as? Map<*, *>, result)
                else -> result.notImplemented()
            }
        }
    }

    private fun sharePdf(
        activity: Activity,
        args: Map<*, *>?,
        result: MethodChannel.Result,
    ) {
        val bytes = args?.get("bytes") as? ByteArray
        val rawName = args?.get("fileName") as? String ?: "kanakupulla-split.pdf"
        val subject = args?.get("subject") as? String ?: "Kanakupulla Split Statement"
        if (bytes == null || bytes.isEmpty() || bytes.size > MAX_PDF_BYTES) {
            result.success(false)
            return
        }
        val cleanBase = rawName.substringAfterLast('/')
            .substringAfterLast('\\')
            .replace(Regex("[^a-zA-Z0-9._-]"), "-")
            .trim('-')
        val safeName = when {
            cleanBase.isEmpty() -> "kanakupulla-split.pdf"
            cleanBase.lowercase().endsWith(".pdf") -> cleanBase
            else -> "$cleanBase.pdf"
        }

        Thread {
            try {
                val shareDir = File(activity.cacheDir, "shared_pdfs").apply { mkdirs() }
                val cutoff = System.currentTimeMillis() - STALE_MS
                shareDir.listFiles()?.forEach { old ->
                    if (old.lastModified() < cutoff) old.delete()
                }
                val file = File(shareDir, safeName)
                file.writeBytes(bytes)
                val uri = FileProvider.getUriForFile(
                    activity,
                    "${activity.packageName}.fileprovider",
                    file,
                )
                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                    type = "application/pdf"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    putExtra(Intent.EXTRA_SUBJECT, subject)
                    clipData = ClipData.newRawUri(safeName, uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                val chooser = Intent.createChooser(sendIntent, "Share PDF").apply {
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                activity.runOnUiThread {
                    val launched = try {
                        activity.startActivity(chooser)
                        true
                    } catch (_: Exception) {
                        false
                    }
                    result.success(launched)
                }
            } catch (_: Exception) {
                activity.runOnUiThread { result.success(false) }
            }
        }.start()
    }

    private fun shareText(
        activity: Activity,
        args: Map<*, *>?,
        result: MethodChannel.Result,
    ) {
        val text = (args?.get("text") as? String)?.trim().orEmpty()
        val subject = (args?.get("subject") as? String)?.trim() ?: "Kanakupulla Split Summary"
        if (text.isEmpty()) {
            result.success(false)
            return
        }
        val sendIntent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_SUBJECT, subject)
            putExtra(Intent.EXTRA_TEXT, text)
        }
        val launched = try {
            activity.startActivity(Intent.createChooser(sendIntent, "Share summary"))
            true
        } catch (_: Exception) {
            false
        }
        result.success(launched)
    }
}
