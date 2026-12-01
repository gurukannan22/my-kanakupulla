package dev.local.finance_app

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.provider.Telephony
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var pending: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Allow screenshots in the app without exposing balances in Recents.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        }
    }

    override fun onDestroy() {
        pending?.error("cancelled", "Activity closed", null)
        pending = null
        super.onDestroy()
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kanakupulla/pdf").setMethodCallHandler { call, result ->
            val bytes = call.arguments as? ByteArray
            if (call.method != "extract" || bytes == null || bytes.size > 8000000) {
                result.error("unsupported", "Unsupported document", null)
                return@setMethodCallHandler
            }
            Thread {
                try {
                    com.tom_roush.pdfbox.android.PDFBoxResourceLoader.init(applicationContext)
                    val text = com.tom_roush.pdfbox.pdmodel.PDDocument.load(bytes).use { document ->
                        require(document.numberOfPages <= 200)
                        com.tom_roush.pdfbox.text.PDFTextStripper().apply { sortByPosition = true }.getText(document)
                    }
                    runOnUiThread { result.success(text) }
                } catch (e: Exception) {
                    runOnUiThread { result.error("pdf", "Unable to read this PDF", null) }
                }
            }.start()
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger,"kanakupulla/sms").setMethodCallHandler { call, result ->
            when {
                call.method !in setOf("review","scanIfAllowed") -> result.notImplemented()
                call.method == "scanIfAllowed" && checkSelfPermission(Manifest.permission.READ_SMS) != PackageManager.PERMISSION_GRANTED -> result.success(emptyList<Any>())
                pending != null -> result.error("busy","Already reading",null)
                else -> {
                    pending = result
                    if (checkSelfPermission(Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED) readInbox()
                    else requestPermissions(arrayOf(Manifest.permission.READ_SMS), 3941)
                }
            }
        }
    }
    override fun onRequestPermissionsResult(requestCode:Int, permissions:Array<out String>, grantResults:IntArray){
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if(requestCode != 3941) return
        if(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) readInbox()
        else { pending?.error("denied","SMS access was declined",null); pending=null }
    }
    private fun readInbox() {
        Thread {
            try {
                val rows = mutableListOf<Map<String,Any>>()
                val cutoff = System.currentTimeMillis() - 30L*86400000
                contentResolver.query(Telephony.Sms.Inbox.CONTENT_URI,arrayOf("_id","date","body","address"),"date >= ?",arrayOf(cutoff.toString()),"date DESC")?.use { cursor ->
                    while(cursor.moveToNext() && rows.size < 250){
                        val body = cursor.getString(2) ?: continue
                        val candidate = BankMessageParser.parse(body, cursor.getString(3)) ?: continue
                        rows.add(buildMap {
                            put("id", cursor.getString(0))
                            put("date", cursor.getLong(1))
                            put("amount", candidate.amount)
                            put("income", candidate.income)
                            candidate.lastFour?.let { put("hdfcLastFour", it) }
                            candidate.bankDate?.let { put("hdfcDate", it) }
                            candidate.reference?.let { put("hdfcRef", it) }
                        })
                    }
                }
                runOnUiThread { pending?.success(rows); pending=null }
            } catch(e:Exception) {
                runOnUiThread { pending?.error("unavailable","Could not read messages",null); pending=null }
            }
        }.start()
    }
}
