package dev.local.finance_app

import android.content.Context
import android.content.Intent
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat

/**
 * What holding the app icon offers. The ids are the names of `AppShortcut` in
 * `device_services.dart`. They carry nothing from the book, and Dart opens the
 * page only after the app is unlocked.
 */
internal object AppShortcuts {
    private const val ACTION = "dev.local.finance_app.SHORTCUT"
    private const val EXTRA_ID = "shortcut_id"

    private data class Entry(val id: String, val short: Int, val long: Int, val icon: Int)

    private val entries = listOf(
        Entry("expense", R.string.shortcut_expense, R.string.shortcut_expense_long, R.drawable.shortcut_expense),
        Entry("income", R.string.shortcut_income, R.string.shortcut_income_long, R.drawable.shortcut_income),
        Entry("transfer", R.string.shortcut_transfer, R.string.shortcut_transfer_long, R.drawable.shortcut_transfer),
        Entry("shopping", R.string.shortcut_shopping, R.string.shortcut_shopping_long, R.drawable.shortcut_shopping),
    )

    private var opened: String? = null

    /** Set from code, because the app ID differs between released and test builds. */
    fun publish(context: Context) {
        val shortcuts = entries.mapIndexed { rank, entry ->
            ShortcutInfoCompat.Builder(context, entry.id)
                .setShortLabel(context.getString(entry.short))
                .setLongLabel(context.getString(entry.long))
                .setIcon(IconCompat.createWithResource(context, entry.icon))
                .setRank(rank)
                .setIntent(
                    Intent(context, MainActivity::class.java)
                        .setAction(ACTION)
                        .putExtra(EXTRA_ID, entry.id)
                        .addFlags(
                            Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP,
                        ),
                )
                .build()
        }
        try {
            ShortcutManagerCompat.setDynamicShortcuts(context, shortcuts)
        } catch (_: RuntimeException) {
            // Some launchers refuse shortcuts. The app works the same without them.
        }
    }

    /** Remembers which shortcut opened the app. */
    fun handleIntent(intent: Intent?) {
        if (intent?.action != ACTION) return
        val id = intent.getStringExtra(EXTRA_ID)
        if (entries.any { it.id == id }) opened = id
        // Handle it once, even after a configuration change.
        intent.action = Intent.ACTION_MAIN
    }

    fun take(): String? = opened.also { opened = null }
}
