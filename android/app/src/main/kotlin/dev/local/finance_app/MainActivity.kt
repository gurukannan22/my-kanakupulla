package dev.local.finance_app

import android.content.pm.PackageManager
import android.os.Build
import android.content.Intent
import android.os.Bundle
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val smsChannel by lazy { SmsReviewChannel(this) }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Allow screenshots in the app without exposing balances in Recents.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            setRecentsScreenshotEnabled(false)
        }
        CaptureChannel.handleIntent(this, intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        CaptureChannel.handleIntent(this, intent)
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
                val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    packageManager.getPackageInfo(
                        packageName,
                        PackageManager.PackageInfoFlags.of(0),
                    )
                } else {
                    @Suppress("DEPRECATION")
                    packageManager.getPackageInfo(packageName, 0)
                }
                val name = info.versionName ?: "1.0.0"
                val code = PackageInfoCompat.getLongVersionCode(info)
                result.success("$name ($code)")
            } else if (call.method == "device") {
                val maker = Build.MANUFACTURER.orEmpty().replaceFirstChar { it.uppercase() }
                val model = Build.MODEL.orEmpty()
                result.success(
                    if (model.startsWith(maker, ignoreCase = true)) model else "$maker $model",
                )
            } else if (call.method == "system") {
                result.success("Android ${Build.VERSION.RELEASE}")
            } else {
                result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        smsChannel.onPermissionResult(requestCode, grantResults)
        CaptureChannel.onPermissionResult(requestCode, grantResults)
    }

    override fun onDestroy() {
        smsChannel.cancel()
        CaptureChannel.cancelPermission()
        super.onDestroy()
    }
}
