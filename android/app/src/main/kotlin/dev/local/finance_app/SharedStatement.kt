package dev.local.finance_app

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream

/**
 * A statement shared from a mail, chat or file app. Only its address is kept
 * until the app is unlocked and Dart asks for it. Nothing is copied to disk.
 */
internal object SharedStatement {
    const val ACTION = "dev.local.finance_app.SHARED_STATEMENT"
    private const val MAX_BYTES = 8_000_000

    private var waiting: Uri? = null

    fun handleIntent(activity: Activity, intent: Intent?) {
        if (intent?.action != ACTION) return
        val uri = intent.data
        // Another app must not make this one read its own private files.
        if (uri?.scheme == "content" && uri.authority?.startsWith(activity.packageName) != true) {
            waiting = uri
        }
        // Handle it once, even after a configuration change.
        intent.action = Intent.ACTION_MAIN
        intent.data = null
    }

    /** Answers with the file's name and bytes, or null when nothing waits. */
    fun take(activity: Activity, result: MethodChannel.Result) {
        val uri = waiting
        waiting = null
        if (uri == null) {
            result.success(null)
            return
        }
        Thread {
            val file = try {
                read(activity, uri)
            } catch (_: Exception) {
                // The other app closed the file or withdrew it.
                null
            }
            activity.runOnUiThread {
                if (file == null) {
                    result.error("unreadable", null, null)
                } else {
                    result.success(file)
                }
            }
        }.start()
    }

    private fun read(activity: Activity, uri: Uri): Map<String, Any>? {
        val resolver = activity.contentResolver
        val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
        val bytes = resolver.openInputStream(uri)?.use { input ->
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                out.write(buffer, 0, count)
                // One byte more tells Dart that the file is too large.
                if (out.size() > MAX_BYTES) break
            }
            out.toByteArray()
        } ?: return null
        return mapOf("name" to (name ?: "Statement"), "bytes" to bytes)
    }
}

/**
 * Takes a shared file and hands it to the one app window. Sharing straight to
 * [MainActivity] would open a second copy of the app inside the other app.
 */
class ShareStatementActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val uri = if (intent?.action != Intent.ACTION_SEND) {
            null
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
        }
        if (uri?.scheme == "content") {
            try {
                startActivity(
                    Intent(this, MainActivity::class.java)
                        .setAction(SharedStatement.ACTION)
                        .setData(uri)
                        .apply { clipData = ClipData.newRawUri(null, uri) }
                        .addFlags(
                            Intent.FLAG_ACTIVITY_NEW_TASK or
                                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                                Intent.FLAG_GRANT_READ_URI_PERMISSION,
                        ),
                )
            } catch (_: RuntimeException) {
                // The other app did not allow the file to be read.
            }
        }
        finish()
    }
}
