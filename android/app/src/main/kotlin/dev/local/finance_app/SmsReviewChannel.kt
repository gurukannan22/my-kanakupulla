package dev.local.finance_app

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.provider.Telephony
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

internal class SmsReviewChannel(private val activity: Activity) {
    private var pending: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, "kanakupulla/sms").setMethodCallHandler { call, result ->
            when (call.method) {
                "review" -> scan(result, askPermission = true)
                "scanIfAllowed" -> scan(result, askPermission = false)
                else -> result.notImplemented()
            }
        }
    }

    private fun scan(result: MethodChannel.Result, askPermission: Boolean) {
        val allowed = activity.checkSelfPermission(Manifest.permission.READ_SMS) ==
            PackageManager.PERMISSION_GRANTED
        when {
            !askPermission && !allowed -> result.success(emptyList<Any>())
            pending != null -> result.error("busy", "Already reading", null)
            else -> {
                pending = result
                if (allowed) readInbox()
                else activity.requestPermissions(arrayOf(Manifest.permission.READ_SMS), PERMISSION_REQUEST)
            }
        }
    }

    fun onPermissionResult(requestCode: Int, grantResults: IntArray) {
        if (requestCode != PERMISSION_REQUEST) return
        if (grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED) {
            readInbox()
        } else {
            finish { it.error("denied", "SMS access was declined", null) }
        }
    }

    fun cancel() = finish { it.error("cancelled", "Activity closed", null) }

    private fun finish(reply: (MethodChannel.Result) -> Unit) {
        val result = pending ?: return
        pending = null
        reply(result)
    }

    private fun readInbox() {
        Thread {
            try {
                val rows = candidates()
                activity.runOnUiThread { finish { it.success(rows) } }
            } catch (_: Exception) {
                activity.runOnUiThread {
                    finish { it.error("unavailable", "Could not read messages", null) }
                }
            }
        }.start()
    }

    private fun candidates(): List<Map<String, Any>> {
        val rows = mutableListOf<Map<String, Any>>()
        val cutoff = System.currentTimeMillis() - 30L * 86_400_000
        activity.contentResolver.query(
            Telephony.Sms.Inbox.CONTENT_URI,
            arrayOf("_id", "date", "body", "address"),
            "date >= ?",
            arrayOf(cutoff.toString()),
            "date DESC",
        )?.use { cursor ->
            while (cursor.moveToNext() && rows.size < 250) {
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
        return rows
    }

    private companion object {
        const val PERMISSION_REQUEST = 3941
    }
}
