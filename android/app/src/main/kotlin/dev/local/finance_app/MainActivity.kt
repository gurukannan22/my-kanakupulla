package dev.local.finance_app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val smsChannel by lazy { SmsReviewChannel(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Shared preferences are excluded from both Android backups and device transfer.
        val prefs = getSharedPreferences("start_pages", MODE_PRIVATE)
        if (!prefs.contains("fresh_install")) {
            val info = installedPackage()
            prefs.edit().putBoolean("fresh_install", info.firstInstallTime == info.lastUpdateTime).apply()
        }
        // Allow screenshots in the app without exposing balances in Recents.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        }
        CaptureChannel.handleIntent(this, intent)
        AppShortcuts.handleIntent(intent)
        SharedStatement.handleIntent(this, intent)
        AppWidgets.handleIntent(intent)
        AppShortcuts.publish(this)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        CaptureChannel.handleIntent(this, intent)
        AppShortcuts.handleIntent(intent)
        SharedStatement.handleIntent(this, intent)
        AppWidgets.handleIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        smsChannel.register(messenger)
        StatementPdfChannel.register(this, messenger)
        CaptureChannel.register(this, messenger)
        ShareChannel.register(this, messenger)
        MethodChannel(messenger, "kanakupulla/app").setMethodCallHandler { call, result ->
            if (call.method == "version") {
                val info = installedPackage()
                val name = info.versionName ?: "1.0.0"
                result.success("$name (${PackageInfoCompat.getLongVersionCode(info)})")
            } else if (call.method == "versionCode") {
                result.success(PackageInfoCompat.getLongVersionCode(installedPackage()))
            } else if (call.method == "openUrl") {
                result.success(openInBrowser(call.arguments as? String))
            } else if (call.method == "takeShortcut") {
                result.success(AppShortcuts.take())
            } else if (call.method == "takeSharedStatement") {
                SharedStatement.take(this, result)
            } else if (AppWidgets.handles(call)) {
                AppWidgets.handle(this, call, result)
            } else if (call.method == "device") {
                val maker = Build.MANUFACTURER.orEmpty().replaceFirstChar { it.uppercase() }
                val model = Build.MODEL.orEmpty()
                result.success(
                    if (model.startsWith(maker, ignoreCase = true)) model else "$maker $model",
                )
            } else if (call.method == "startPages") {
                val prefs = getSharedPreferences("start_pages", MODE_PRIVATE)
                val owner = call.arguments as? String
                val versions = if (owner.isNullOrBlank()) {
                    null
                } else {
                    listOf("tutorial", "permissions").associateWith { prefs.getInt("$owner:$it", 0) } +
                        ("fresh" to if (prefs.getBoolean("fresh_install", false)) 1 else 0)
                }
                result.success(versions)
            } else if (call.method == "finishStartPage") {
                val owner = call.argument<String>("owner")
                val page = call.argument<String>("page")
                val version = call.argument<Int>("version")
                if (!owner.isNullOrBlank() && page in listOf("tutorial", "permissions") && version != null) {
                    val prefs = getSharedPreferences("start_pages", MODE_PRIVATE)
                    if (!prefs.edit().putInt("$owner:$page", version).commit()) {
                        result.error("write", "Could not save startup progress", null)
                        return@setMethodCallHandler
                    }
                }
                result.success(null)
            } else if (call.method == "phoneId") {
                val id = Settings.Secure.getString(
                    contentResolver, Settings.Secure.ANDROID_ID,
                )?.trim()
                result.success(id?.takeIf {
                    it.isNotEmpty() && !it.equals("9774d56d682e549c", ignoreCase = true)
                })
            } else if (call.method == "system") {
                result.success("Android ${Build.VERSION.RELEASE}")
            } else {
                result.notImplemented()
            }
        }
    }

    private fun installedPackage(): PackageInfo =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(packageName, PackageManager.PackageInfoFlags.of(0))
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, 0)
        }

    /** Opens the update page. Only https, so a changed link can't start another app. */
    private fun openInBrowser(url: String?): Boolean {
        val uri = url?.let(Uri::parse)
        if (uri?.scheme != "https" || uri.host.isNullOrEmpty()) return false
        return try {
            startActivity(
                Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE),
            )
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        smsChannel.onPermissionResult(requestCode, grantResults)
        CaptureChannel.onPermissionResult(this, requestCode, permissions, grantResults)
    }

    override fun onDestroy() {
        smsChannel.cancel()
        CaptureChannel.cancelPermission()
        super.onDestroy()
    }
}
