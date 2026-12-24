package dev.local.finance_app

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import com.tom_roush.pdfbox.android.PDFBoxResourceLoader
import com.tom_roush.pdfbox.pdmodel.PDDocument
import com.tom_roush.pdfbox.pdmodel.encryption.InvalidPasswordException
import com.tom_roush.pdfbox.text.PDFTextStripper
import com.tom_roush.pdfbox.text.TextPosition
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Reads a statement PDF on the phone. `words` returns each word and its place,
 * `scan` draws the pages for text recognition, and `clear` deletes those
 * pictures. A password only opens the file; it is never stored.
 */
internal object StatementPdfChannel {
    private const val MAX_PAGES = 200
    private const val MAX_SCANNED_PAGES = 20
    private const val SCAN_WIDTH = 1700

    fun register(activity: Activity, messenger: BinaryMessenger) {
        val pictures = File(activity.cacheDir, "statement-pages")
        MethodChannel(messenger, "kanakupulla/pdf").setMethodCallHandler { call, result ->
            if (call.method == "clear") {
                pictures.deleteRecursively()
                result.success(null)
                return@setMethodCallHandler
            }
            val bytes = call.argument<ByteArray>("bytes")
            val password = call.argument<String>("password").orEmpty()
            if (call.method !in setOf("words", "scan") || bytes == null || bytes.size > 8_000_000) {
                result.error("unsupported", "Unsupported document", null)
                return@setMethodCallHandler
            }
            Thread {
                try {
                    PDFBoxResourceLoader.init(activity.applicationContext)
                    val answer: Any = PDDocument.load(bytes, password).use { document ->
                        if (call.method == "words") words(document) else scan(document, pictures)
                    }
                    activity.runOnUiThread { result.success(answer) }
                } catch (_: InvalidPasswordException) {
                    activity.runOnUiThread { result.error("password", "Password needed", null) }
                } catch (_: TooManyPages) {
                    activity.runOnUiThread { result.error("pages", "Too many pages", null) }
                } catch (_: Exception) {
                    activity.runOnUiThread { result.error("pdf", "Unable to read this PDF", null) }
                } catch (_: OutOfMemoryError) {
                    activity.runOnUiThread { result.error("pdf", "Unable to read this PDF", null) }
                }
            }.start()
        }
    }

    private class TooManyPages : Exception()

    private fun words(document: PDDocument): Map<String, Any> {
        if (document.numberOfPages > MAX_PAGES) throw TooManyPages()
        val texts = mutableListOf<String>()
        // Page, left, right, middle and height for each word.
        val places = mutableListOf<Double>()
        val stripper = object : PDFTextStripper() {
            override fun writeString(text: String, positions: List<TextPosition>) {
                var from = 0
                for (i in 0..positions.size) {
                    if (i < positions.size && !positions[i].unicode.isNullOrBlank()) continue
                    if (i > from) add(positions.subList(from, i))
                    from = i + 1
                }
            }

            private fun add(letters: List<TextPosition>) {
                val first = letters.first()
                val last = letters.last()
                val height = first.fontSizeInPt.toDouble().takeIf { it > 1 } ?: (first.heightDir * 1.5)
                texts += letters.joinToString("") { it.unicode }
                places += currentPageNo.toDouble()
                places += first.xDirAdj.toDouble()
                places += (last.xDirAdj + last.widthDirAdj).toDouble()
                places += first.yDirAdj.toDouble()
                places += height
            }
        }
        stripper.sortByPosition = true
        stripper.getText(document)
        return mapOf("texts" to texts, "places" to places.toDoubleArray())
    }

    /** Draws each page as a picture and returns their paths. */
    private fun scan(document: PDDocument, folder: File): List<String> {
        if (document.numberOfPages > MAX_SCANNED_PAGES) throw TooManyPages()
        folder.deleteRecursively()
        folder.mkdirs()
        val copy = File(folder, "statement.pdf")
        try {
            // Android's own renderer reads every picture format, but no passwords.
            document.isAllSecurityToBeRemoved = true
            document.save(copy)
            return ParcelFileDescriptor.open(copy, ParcelFileDescriptor.MODE_READ_ONLY).use { file ->
                PdfRenderer(file).use { renderer ->
                    (0 until renderer.pageCount).map { index ->
                        renderer.openPage(index).use { page ->
                            val height = (SCAN_WIDTH.toLong() * page.height / page.width).toInt()
                            val picture = Bitmap.createBitmap(
                                SCAN_WIDTH,
                                height.coerceIn(1, SCAN_WIDTH * 3),
                                Bitmap.Config.ARGB_8888,
                            )
                            try {
                                picture.eraseColor(Color.WHITE)
                                page.render(picture, null, null, PdfRenderer.Page.RENDER_MODE_FOR_PRINT)
                                File(folder, "$index.png").also { target ->
                                    target.outputStream().use {
                                        picture.compress(Bitmap.CompressFormat.PNG, 100, it)
                                    }
                                }.path
                            } finally {
                                picture.recycle()
                            }
                        }
                    }
                }
            }
        } finally {
            copy.delete()
        }
    }
}
