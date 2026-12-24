package dev.local.finance_app

import android.app.Activity
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.time.LocalDate
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/**
 * KANA-89: the home screen widgets. They draw a small board that Dart sends
 * after each save (`home_board.dart`). Dart leaves the amounts out of it unless
 * the owner allows them, so a hidden amount never reaches this file. Ticks on
 * the shopping widget wait here until the app is open and unlocked.
 */
internal object AppWidgets {
    const val ACTION_TICK = "dev.local.finance_app.WIDGET_TICK"
    private const val ACTION_OPEN = "dev.local.finance_app.WIDGET_OPEN"
    private const val EXTRA_PAGE = "widget_page"
    private const val EXTRA_VALUE = "widget_value"
    private const val STORE = "home_widgets"
    private const val BOARD = "board"
    private const val AMOUNTS = "amounts"
    private const val TICKS = "ticks"

    private val providers: Map<String, Class<out AppWidgetProvider>> = mapOf(
        "add" to QuickAddWidget::class.java,
        "left" to LeftToSpendWidget::class.java,
        "due" to DueNextWidget::class.java,
        "shopping" to ShoppingWidget::class.java,
    )

    private var opened: Map<String, String>? = null

    private fun store(context: Context): SharedPreferences =
        context.getSharedPreferences(STORE, Context.MODE_PRIVATE)

    private fun json(text: String?): JSONObject = try {
        JSONObject(text ?: "{}")
    } catch (_: JSONException) {
        JSONObject()
    }

    // What the app asks for.

    fun handles(call: MethodCall): Boolean = call.method.startsWith("widget")

    fun handle(activity: Activity, call: MethodCall, result: MethodChannel.Result) {
        val prefs = store(activity)
        when (call.method) {
            "widgetState" -> result.success(
                mapOf(
                    "amounts" to prefs.getBoolean(AMOUNTS, false),
                    "added" to providers.filter { ids(activity, it.value).isNotEmpty() }.keys.toList(),
                    "canAdd" to canAdd(activity),
                ),
            )
            "widgetAmounts" -> {
                prefs.edit().putBoolean(AMOUNTS, call.arguments == true).apply()
                result.success(null)
            }
            "widgetBoard" -> {
                prefs.edit().putString(BOARD, call.arguments as? String).apply()
                drawAll(activity)
                result.success(null)
            }
            "widgetClear" -> {
                val amounts = call.arguments == true && prefs.getBoolean(AMOUNTS, false)
                prefs.edit().clear().putBoolean(AMOUNTS, amounts).apply()
                drawAll(activity)
                result.success(null)
            }
            "widgetTicks" -> result.success(takeTicks(prefs))
            "widgetOpened" -> result.success(opened.also { opened = null })
            "widgetAdd" -> result.success(add(activity, call.arguments as? String))
            else -> result.notImplemented()
        }
    }

    private fun canAdd(context: Context): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            AppWidgetManager.getInstance(context)?.isRequestPinAppWidgetSupported == true

    private fun add(context: Context, kind: String?): Boolean {
        val provider = providers[kind] ?: return false
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || !canAdd(context)) return false
        return try {
            AppWidgetManager.getInstance(context)
                .requestPinAppWidget(ComponentName(context, provider), null, null)
        } catch (_: RuntimeException) {
            false
        }
    }

    fun handleIntent(intent: Intent?) {
        if (intent?.action != ACTION_OPEN) return
        val page = intent.getStringExtra(EXTRA_PAGE)
        if (page != null) {
            opened = mapOf(
                "page" to page,
                "value" to intent.getStringExtra(EXTRA_VALUE).orEmpty().take(80),
            )
        }
        // Handle it once, even after a configuration change.
        intent.action = Intent.ACTION_MAIN
        intent.data = null
    }

    // Shopping ticks.

    private fun takeTicks(prefs: SharedPreferences): List<Map<String, Any>> {
        val ticks = json(prefs.getString(TICKS, null))
        prefs.edit().remove(TICKS).apply()
        return ticks.keys().asSequence().mapNotNull { list ->
            ticks.optJSONObject(list)?.let { items -> list to items }
        }.flatMap { (list, items) ->
            items.keys().asSequence().map { item ->
                mapOf("list" to list, "item" to item, "ticked" to items.optBoolean(item))
            }
        }.toList()
    }

    fun tick(context: Context, intent: Intent) {
        val list = intent.getStringExtra("list") ?: return
        val item = intent.getStringExtra("item") ?: return
        val prefs = store(context)
        val ticks = json(prefs.getString(TICKS, null))
        val items = ticks.optJSONObject(list) ?: JSONObject().also { ticks.put(list, it) }
        items.put(item, intent.getBooleanExtra("ticked", true))
        // Kept at once: the process may end right after this.
        prefs.edit().putString(TICKS, ticks.toString()).commit()
        draw(context, ShoppingWidget::class.java)
    }

    // Drawing.

    private fun ids(context: Context, provider: Class<out AppWidgetProvider>): IntArray =
        AppWidgetManager.getInstance(context)
            ?.getAppWidgetIds(ComponentName(context, provider)) ?: IntArray(0)

    fun drawAll(context: Context) = providers.values.forEach { draw(context, it) }

    fun draw(
        context: Context,
        provider: Class<out AppWidgetProvider>,
        only: IntArray = ids(context, provider),
    ) {
        val manager = AppWidgetManager.getInstance(context) ?: return
        val prefs = store(context)
        val board = prefs.getString(BOARD, null)?.let(::json)
        for (id in only) {
            try {
                val height = manager.getAppWidgetOptions(id)
                    ?.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT) ?: 0
                val views = when (provider) {
                    QuickAddWidget::class.java -> quickAdd(context, board, height)
                    LeftToSpendWidget::class.java -> leftToSpend(context, board)
                    DueNextWidget::class.java -> dueNext(context, board, height)
                    else -> shopping(context, board, height)
                }
                manager.updateAppWidget(id, views)
            } catch (_: RuntimeException) {
                // A launcher that refuses one widget must not stop the others.
            }
        }
    }

    private fun layout(context: Context, layout: Int) = RemoteViews(context.packageName, layout)

    /**
     * Colours text by name, so it follows dark mode without a redraw. Older
     * phones can't, and keep the layout's colour: the words say it too.
     */
    private fun color(views: RemoteViews, id: Int, color: Int) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) views.setColor(id, "setTextColor", color)
    }

    private fun JSONObject.text(name: String): String? =
        if (isNull(name)) null else optString(name).takeIf { it.isNotEmpty() }

    private fun JSONArray?.objects(): List<JSONObject> =
        if (this == null) emptyList() else (0 until length()).mapNotNull { optJSONObject(it) }

    private fun quickAdd(context: Context, board: JSONObject?, height: Int): RemoteViews {
        val views = layout(context, R.layout.widget_quick_add)
        views.setOnClickPendingIntent(R.id.widget_expense, open(context, "expense"))
        val again = board?.text("repeat")
        views.setTextViewText(
            R.id.widget_repeat,
            if (again == null) {
                context.getString(R.string.shortcut_income)
            } else {
                context.getString(R.string.widget_repeat, again)
            },
        )
        views.setOnClickPendingIntent(
            R.id.widget_repeat,
            open(context, if (again == null) "income" else "repeat"),
        )
        val names = board?.optJSONArray("categories")
        val pills = listOf(
            R.id.widget_category_1,
            R.id.widget_category_2,
            R.id.widget_category_3,
            R.id.widget_category_4,
        )
        pills.forEachIndexed { index, pill ->
            val name = names?.optString(index).orEmpty()
            views.setViewVisibility(pill, if (name.isEmpty()) View.INVISIBLE else View.VISIBLE)
            views.setTextViewText(pill, name)
            views.setOnClickPendingIntent(pill, open(context, "category", name))
        }
        fun row(id: Int, first: Int, needs: Int) = views.setViewVisibility(
            id,
            if ((names?.length() ?: 0) > first && (height == 0 || height >= needs)) {
                View.VISIBLE
            } else {
                View.GONE
            },
        )
        row(R.id.widget_row_1, 0, 110)
        row(R.id.widget_row_2, 2, 160)
        return views
    }

    private fun leftToSpend(context: Context, board: JSONObject?): RemoteViews {
        val views = layout(context, R.layout.widget_left)
        views.setOnClickPendingIntent(android.R.id.background, open(context, "budgets"))
        val budget = board?.optJSONObject("budget")
        val lastDay = budget?.text("until")?.let(LocalDate::parse)
        val days = lastDay?.let { WidgetText.daysLeft(it, LocalDate.now()) } ?: 0L
        if (budget == null || days < 1L) {
            views.setTextViewText(R.id.widget_title, context.getString(R.string.widget_left))
            views.setTextViewText(R.id.widget_figure, "")
            views.setViewVisibility(R.id.widget_figure, View.GONE)
            views.setViewVisibility(R.id.widget_bar, View.GONE)
            views.setTextViewText(
                R.id.widget_note,
                context.getString(
                    when {
                        board == null -> R.string.widget_open_app
                        budget == null -> R.string.widget_no_budget
                        else -> R.string.widget_new_month
                    },
                ),
            )
            return views
        }
        val used = budget.optInt("used")
        val over = budget.optBoolean("over")
        val hidden = budget.isNull("left")
        val left = budget.optLong("left")
        views.setTextViewText(
            R.id.widget_title,
            context.getString(if (over) R.string.widget_over else R.string.widget_left),
        )
        views.setTextViewText(
            R.id.widget_figure,
            if (hidden) {
                context.getString(R.string.widget_used, used)
            } else {
                WidgetText.rupees(if (left < 0) -left else left)
            },
        )
        color(views, R.id.widget_figure, if (over) R.color.widget_late else R.color.widget_text)
        views.setTextViewText(
            R.id.widget_note,
            when {
                hidden && days == 1L -> context.getString(R.string.widget_last_day)
                hidden -> context.getString(R.string.widget_days_left, days)
                over -> context.getString(R.string.widget_used, used)
                else -> WidgetText.perDay(left, days)
            },
        )
        views.setViewVisibility(R.id.widget_figure, View.VISIBLE)
        views.setViewVisibility(R.id.widget_bar, View.VISIBLE)
        views.setProgressBar(R.id.widget_bar, 100, used.coerceIn(0, 100), false)
        return views
    }

    private fun dueNext(context: Context, board: JSONObject?, height: Int): RemoteViews {
        val views = layout(context, R.layout.widget_list)
        views.setTextViewText(R.id.widget_title, context.getString(R.string.widget_due))
        views.setOnClickPendingIntent(android.R.id.background, open(context, "dues"))
        views.removeAllViews(R.id.widget_rows)
        val dues = board?.optJSONArray("dues").objects()
        note(
            context,
            views,
            when {
                board == null -> R.string.widget_open_app
                dues.isEmpty() -> R.string.widget_no_dues
                else -> 0
            },
        )
        val today = LocalDate.now()
        for (due in dues.take(WidgetText.rowsFor(height))) {
            val date = due.text("date")?.let(LocalDate::parse) ?: continue
            val row = layout(context, R.layout.widget_due_row)
            row.setTextViewText(R.id.widget_row_name, due.optString("title"))
            row.setTextViewText(R.id.widget_row_when, WidgetText.dueIn(date, today))
            color(
                row,
                R.id.widget_row_when,
                if (date.isAfter(today)) R.color.widget_muted else R.color.widget_late,
            )
            val amount = due.text("amount").orEmpty()
            row.setTextViewText(R.id.widget_row_amount, amount)
            row.setViewVisibility(
                R.id.widget_row_amount,
                if (amount.isEmpty()) View.GONE else View.VISIBLE,
            )
            views.addView(R.id.widget_rows, row)
        }
        return views
    }

    private fun shopping(context: Context, board: JSONObject?, height: Int): RemoteViews {
        val views = layout(context, R.layout.widget_list)
        val list = board?.optJSONObject("shopping")
        val listId = list?.optString("id").orEmpty()
        views.setTextViewText(
            R.id.widget_title,
            list?.text("name") ?: context.getString(R.string.shortcut_shopping_long),
        )
        views.setOnClickPendingIntent(android.R.id.background, open(context, "shopping", listId))
        views.removeAllViews(R.id.widget_rows)
        val ticks = json(store(context).getString(TICKS, null)).optJSONObject(listId)
        val items = list?.optJSONArray("items").objects()
        note(
            context,
            views,
            when {
                board == null -> R.string.widget_open_app
                list == null -> R.string.widget_no_list
                items.isEmpty() -> R.string.widget_no_items
                else -> 0
            },
        )
        fun ticked(item: JSONObject): Boolean {
            val id = item.optString("id")
            return if (ticks?.has(id) == true) ticks.optBoolean(id) else item.optBoolean("ticked")
        }
        // Things still to buy come first, so a short widget stays useful.
        for (item in items.sortedBy(::ticked).take(WidgetText.rowsFor(height))) {
            val id = item.optString("id")
            val on = ticked(item)
            val row = layout(context, R.layout.widget_item_row)
            row.setTextViewText(R.id.widget_row_name, item.optString("name"))
            color(row, R.id.widget_row_name, if (on) R.color.widget_muted else R.color.widget_text)
            row.setImageViewResource(
                R.id.widget_row_tick,
                if (on) R.drawable.widget_ticked else R.drawable.widget_unticked,
            )
            row.setContentDescription(
                R.id.widget_row_tick,
                context.getString(if (on) R.string.widget_untick else R.string.widget_tick),
            )
            val intent = Intent(context, ShoppingWidget::class.java)
                .setAction(ACTION_TICK)
                .setData(address("tick", listId, id))
                .putExtra("list", listId)
                .putExtra("item", id)
                .putExtra("ticked", !on)
            row.setOnClickPendingIntent(
                R.id.widget_row,
                PendingIntent.getBroadcast(
                    context,
                    0,
                    intent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            views.addView(R.id.widget_rows, row)
        }
        return views
    }

    private fun note(context: Context, views: RemoteViews, text: Int) {
        views.setViewVisibility(R.id.widget_note, if (text == 0) View.GONE else View.VISIBLE)
        if (text != 0) views.setTextViewText(R.id.widget_note, context.getString(text))
    }

    /** Only tells one tap from another; nothing opens this address. */
    private fun address(vararg parts: String): Uri =
        parts.fold(Uri.Builder().scheme("kanakupulla-widget")) { uri, part -> uri.appendPath(part) }
            .build()

    private fun open(context: Context, page: String, value: String = ""): PendingIntent =
        PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java)
                .setAction(ACTION_OPEN)
                .setData(address("open", page, value))
                .putExtra(EXTRA_PAGE, page)
                .putExtra(EXTRA_VALUE, value)
                .addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP,
                ),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
}

/** Redraws when Android asks, which also moves "In 3 days" along. */
abstract class BoardWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        AppWidgets.draw(context, javaClass, ids)

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) = AppWidgets.draw(context, javaClass, intArrayOf(id))
}

class QuickAddWidget : BoardWidget()

class LeftToSpendWidget : BoardWidget()

class DueNextWidget : BoardWidget()

class ShoppingWidget : BoardWidget() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == AppWidgets.ACTION_TICK) {
            AppWidgets.tick(context, intent)
        } else {
            super.onReceive(context, intent)
        }
    }
}
