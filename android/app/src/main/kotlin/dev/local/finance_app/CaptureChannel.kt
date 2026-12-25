package dev.local.finance_app

import android.Manifest
import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** `kanakupulla/capture`: drains waiting payment messages and reports access. */
internal object CaptureChannel {
    private const val PERMISSION_REQUEST = 3942

    /** Time to leave the app before the sample prompt. */
    private const val TEST_DELAY_MS = 5_000L

    /** The permission request waiting for the owner's answer. */
    private var pendingPermission: MethodChannel.Result? = null
    /** The prompt the owner opened, waiting for Dart to ask for it. */
    @Volatile
    private var openedKey: String? = null

    /** Remembers which prompt opened the app. Returns true if [intent] was one. */
    fun handleIntent(activity: Activity, intent: Intent?): Boolean {
        if (intent?.action != PaymentPrompt.ACTION_DETAILS) return false
        val key = intent.getStringExtra(PaymentPrompt.EXTRA_KEY) ?: return false
        openedKey = key
        val id = intent.getIntExtra(PaymentPrompt.EXTRA_NOTIFICATION, 0)
        if (id != 0) PaymentPrompt.cancel(activity, id)
        // Handle each prompt once, even after a configuration change.
        intent.action = Intent.ACTION_MAIN
        return true
    }

    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "kanakupulla/capture").setMethodCallHandler { call, result ->
            when (call.method) {
                "drain" -> Thread {
                    val rows = try {
                        PendingCaptureStore.drain(activity)
                    } catch (_: Exception) {
                        emptyList()
                    }
                    activity.runOnUiThread {
                        PaymentPrompt.cancelAll(activity)
                        result.success(rows)
                    }
                }.start()
                "status" -> result.success(
                    mapOf(
                        "enabled" to PendingCaptureStore.isEnabled(activity),
                        "mail" to PendingCaptureStore.isMailEnabled(activity),
                        "sms" to (activity.checkSelfPermission(Manifest.permission.RECEIVE_SMS) ==
                            PackageManager.PERMISSION_GRANTED),
                        "notifications" to listenerEnabled(activity),
                        "prompts" to promptsAllowed(activity),
                        "battery" to batteryUnrestricted(activity),
                        "autostart" to AutostartSettings.state(activity),
                        "overApps" to PendingCaptureStore.isOverAppsEnabled(activity),
                        "overAppsAllowed" to PaymentOverlay.isAllowed(activity),
                    ),
                )
                "permissionSettings" -> result.success(buildList {
                    if (needsSettings(activity, Manifest.permission.RECEIVE_SMS)) add("sms")
                    val promptSettings = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        val blocked = needsSettings(activity, Manifest.permission.POST_NOTIFICATIONS)
                        blocked || activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                            PackageManager.PERMISSION_GRANTED
                    } else {
                        true
                    }
                    if (!promptsAllowed(activity) && promptSettings) add("prompts")
                })
                "requestSms" -> request(activity, Manifest.permission.RECEIVE_SMS, result)
                "requestPrompts" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                        result.success(promptsAllowed(activity))
                    } else {
                        request(activity, Manifest.permission.POST_NOTIFICATIONS, result)
                    }
                }
                "openBatterySettings" -> result.success(
                    open(activity, Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)) ||
                        open(activity, appDetails(activity)),
                )
                "openAppSettings" -> result.success(open(activity, appDetails(activity)))
                "openAutostartSettings" -> result.success(
                    AutostartSettings.open(activity, appDetails(activity)),
                )
                "setEnabled" -> {
                    PendingCaptureStore.setEnabled(activity, call.arguments == true)
                    result.success(null)
                }
                "setMailEnabled" -> {
                    PendingCaptureStore.setMailEnabled(activity, call.arguments == true)
                    result.success(null)
                }
                "setOverApps" -> {
                    PendingCaptureStore.setOverAppsEnabled(activity, call.arguments == true)
                    if (call.arguments != true) PaymentOverlay.dismiss()
                    result.success(null)
                }
                "openOverlayAccess" -> result.success(
                    open(
                        activity,
                        Intent(
                            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.fromParts("package", activity.packageName, null),
                        ),
                    ) || open(activity, appDetails(activity)),
                )
                "setHints" -> {
                    CaptureHints.save(activity, call.arguments)
                    result.success(null)
                }
                "takeChoices" -> result.success(PendingCaptureStore.takeChoices(activity))
                "sendTest" -> {
                    val app = activity.applicationContext
                    val canShow = promptsAllowed(activity)
                    if (canShow) {
                        Handler(Looper.getMainLooper())
                            .postDelayed({ PaymentPrompt.showTest(app) }, TEST_DELAY_MS)
                    }
                    result.success(canShow)
                }
                "takeOpened" -> {
                    result.success(openedKey)
                    openedKey = null
                }
                "openNotificationAccess" -> result.success(
                    open(activity, Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)),
                )
                else -> result.notImplemented()
            }
        }
    }

    /** Called from `MainActivity.onRequestPermissionsResult`. */
    fun onPermissionResult(
        activity: Activity,
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (requestCode != PERMISSION_REQUEST) return
        val result = pendingPermission ?: return
        pendingPermission = null
        val permission = permissions.firstOrNull()
        val grant = grantResults.firstOrNull()
        val allowed = grant == PackageManager.PERMISSION_GRANTED
        if (permission != null && grant != null) {
            val prefs = activity.getSharedPreferences("payment_permission_denials", Activity.MODE_PRIVATE)
            val denials = if (allowed) 0 else (prefs.getInt(permission, 0) + 1).coerceAtMost(2)
            prefs.edit().putInt(permission, denials).apply()
        }
        result.success(allowed)
    }

    fun cancelPermission() {
        val result = pendingPermission ?: return
        pendingPermission = null
        result.success(false)
    }

    private fun request(activity: Activity, permission: String, result: MethodChannel.Result) {
        when {
            activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED ->
                result.success(true)
            pendingPermission != null -> result.error("busy", "Already asking", null)
            else -> {
                pendingPermission = result
                activity.requestPermissions(arrayOf(permission), PERMISSION_REQUEST)
            }
        }
    }

    private fun needsSettings(activity: Activity, permission: String): Boolean {
        val prefs = activity.getSharedPreferences("payment_permission_denials", Activity.MODE_PRIVATE)
        if (activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED) {
            if (prefs.contains(permission)) prefs.edit().remove(permission).apply()
            return false
        }
        return prefs.getInt(permission, 0) >= 2 &&
            !activity.shouldShowRequestPermissionRationale(permission)
    }

    private fun open(activity: Activity, intent: Intent): Boolean = try {
        activity.startActivity(intent)
        true
    } catch (_: Exception) {
        false
    }

    private fun appDetails(activity: Activity) = Intent(
        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
        Uri.fromParts("package", activity.packageName, null),
    )

    private fun promptsAllowed(activity: Activity): Boolean =
        activity.getSystemService(android.app.NotificationManager::class.java)
            ?.areNotificationsEnabled() == true

    private fun batteryUnrestricted(activity: Activity): Boolean =
        activity.getSystemService(PowerManager::class.java)
            ?.isIgnoringBatteryOptimizations(activity.packageName) == true

    private fun listenerEnabled(activity: Activity): Boolean {
        val enabled = Settings.Secure.getString(
            activity.contentResolver,
            "enabled_notification_listeners",
        ) ?: return false
        val mine = ComponentName(activity, PaymentNotificationListener::class.java)
        return enabled.split(':').any { ComponentName.unflattenFromString(it) == mine }
    }
}
