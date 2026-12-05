package dev.local.finance_app

import android.app.Activity
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.text.PDFTextStripper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

internal object StatementPdfChannel {
    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "kanakupulla/pdf").setMethodCallHandler { call, result ->
            val bytes = call.arguments as? ByteArray
            if (call.method != "extract" || bytes == null || bytes.size > 8_000_000) {
                result.error("unsupported", "Unsupported document", null)
                return@setMethodCallHandler
            }
            Thread {
                try {
                    PDFBoxResourceLoader.init(activity.applicationContext)
                    val text = PDDocument.load(bytes).use { document ->
                        require(document.numberOfPages <= 200)
                        PDFTextStripper().apply { sortByPosition = true }.getText(document)
                    }
                    activity.runOnUiThread { result.success(text) }
                } catch (_: Exception) {
                    activity.runOnUiThread { result.error("pdf", "Unable to read this PDF", null) }
                }
            }.start()
        }
    }
}
