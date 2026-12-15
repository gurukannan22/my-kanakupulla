package dev.local.finance_app

import android.app.Activity
import android.app.AppOpsManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Process

/**
 * Autostart on Xiaomi, Oppo, Vivo, Realme and Huawei phones. While it is off
 * the system drops SMS broadcasts to a closed app and refuses to bind its
 * notification listener, so no payment reaches the prompt.
 */
internal object AutostartSettings {
    /** MIUI's private app op for Autostart. */
    private const val MIUI_OP_AUTO_START = 10008

    private val screens: Map<String, List<ComponentName>> = mapOf(
        "xiaomi" to listOf(
            ComponentName(
                "com.miui.securitycenter",
                "com.miui.permcenter.autostart.AutoStartManagementActivity",
            ),
        ),
        "oppo" to listOf(
            ComponentName(
                "com.coloros.safecenter",
                "com.coloros.safecenter.permission.startup.StartupAppListActivity",
            ),
            ComponentName(
                "com.coloros.safecenter",
                "com.coloros.safecenter.startupapp.StartupAppListActivity",
            ),
            ComponentName(
                "com.oppo.safe",
                "com.oppo.safe.permission.startup.StartupAppListActivity",
            ),
        ),
        "vivo" to listOf(
            ComponentName(
                "com.vivo.permissionmanager",
                "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
            ),
            ComponentName(
                "com.iqoo.secure",
                "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity",
            ),
        ),
        "huawei" to listOf(
            ComponentName(
                "com.huawei.systemmanager",
                "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
            ),
        ),
    )

    private val brands = mapOf(
        "xiaomi" to "xiaomi", "redmi" to "xiaomi", "poco" to "xiaomi",
        "oppo" to "oppo", "realme" to "oppo", "oneplus" to "oppo",
        "vivo" to "vivo", "iqoo" to "vivo",
        "huawei" to "huawei", "honor" to "huawei",
    )

    private val family: String? =
        brands[Build.MANUFACTURER.lowercase()] ?: brands[Build.BRAND.lowercase()]

    /** "none" where the phone has no Autostart switch, else on, off or unknown. */
    fun state(context: Context): String = when {
        family == null -> "none"
        family == "xiaomi" -> when (miuiAllowed(context)) {
            true -> "on"
            false -> "off"
            null -> "unknown"
        }
        else -> "unknown"
    }

    /** Opens the phone's Autostart list, else the app's settings. */
    fun open(activity: Activity, fallback: Intent): Boolean {
        for (component in screens[family].orEmpty()) {
            try {
                activity.startActivity(
                    Intent().setComponent(component).putExtra("package_name", activity.packageName),
                )
                return true
            } catch (_: Exception) {
                // Try the next known screen.
            }
        }
        return try {
            activity.startActivity(fallback)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun miuiAllowed(context: Context): Boolean? = try {
        val ops = context.getSystemService(AppOpsManager::class.java)
        val check = AppOpsManager::class.java.getMethod(
            "checkOpNoThrow",
            Int::class.javaPrimitiveType,
            Int::class.javaPrimitiveType,
            String::class.java,
        )
        val mode = check.invoke(ops, MIUI_OP_AUTO_START, Process.myUid(), context.packageName) as Int
        mode == AppOpsManager.MODE_ALLOWED
    } catch (_: Exception) {
        null
    }
}
