package io.github.saadrafeque.expenses

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject

/**
 * The widgets about this month. They read what the app saved for
 * [ExpenseWidget], so the month rolls over without the app being opened.
 */
abstract class MonthWidget(private val layout: Int) : AppWidgetProvider() {
    /** Fills in the views from the totals of today. */
    protected abstract fun fill(v: RemoteViews, day: JSONObject, locked: Boolean, density: Float, look: WidgetLook, size: WidgetSize)

    protected open val defaultWidth = 160

    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        val data = ExpenseWidget.data(ctx)
        val look = WidgetLook(ctx, data)
        for (id in ids) {
            val size = WidgetSize(mgr, id, defaultWidth, 170)
            val v = RemoteViews(ctx.packageName, layout)
            v.setOnClickPendingIntent(R.id.root, ExpenseWidget.open(ctx, "lifesync://home", 1))
            look.background(v, size)
            fill(v, ExpenseWidget.today(data), data.optBoolean("locked"), ctx.resources.displayMetrics.density, look, size)
            mgr.updateAppWidget(id, v)
        }
    }

    /** Resized: a bigger widget shows more. */
    override fun onAppWidgetOptionsChanged(ctx: Context, mgr: AppWidgetManager, id: Int, options: Bundle) = onUpdate(ctx, mgr, intArrayOf(id))

    /** Clock or time zone changed: it may be another month now. */
    override fun onReceive(ctx: Context, intent: Intent) {
        super.onReceive(ctx, intent)
        if (intent.action == Intent.ACTION_TIME_CHANGED || intent.action == Intent.ACTION_TIMEZONE_CHANGED) refresh(ctx)
    }

    private fun refresh(ctx: Context) {
        val mgr = AppWidgetManager.getInstance(ctx)
        val ids = mgr.getAppWidgetIds(ComponentName(ctx, javaClass))
        if (ids.isNotEmpty()) onUpdate(ctx, mgr, ids)
    }

    companion object {
        fun refreshAll(ctx: Context) = listOf(TotalWidget(), CategoryWidget(), BudgetWidget()).forEach { it.refresh(ctx) }

        /** A ring of [parts] (share of the circle, colour) that starts at the top. */
        fun ring(parts: List<Pair<Float, Int>>, density: Float, sizeDp: Int, strokeDp: Int): Bitmap {
            val size = (sizeDp * density).toInt()
            val stroke = strokeDp * density
            val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            val box = RectF(stroke / 2, stroke / 2, size - stroke / 2, size - stroke / 2)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeWidth = stroke; color = 0x24FFFFFF }
            canvas.drawOval(box, paint)
            var from = -90f
            val gap = if (parts.size > 1) 3f else 0f
            for ((share, color) in parts) {
                val sweep = 360 * share
                paint.color = color
                canvas.drawArc(box, from, maxOf(sweep - gap, 1f), false, paint)
                from += sweep
            }
            return bmp
        }
    }
}

/** Keeps "Rs. 500" together, so a long amount shrinks instead of losing its number. */
private fun String.oneLine() = replace(' ', '\u00A0')

/** 2x2 and up: the month, today and the last 7 days in turn, over a line of the last 14 days. */
class TotalWidget : MonthWidget(R.layout.widget_total) {
    override fun fill(v: RemoteViews, day: JSONObject, locked: Boolean, density: Float, look: WidgetLook, size: WidgetSize) {
        fun amount(name: String) = if (locked) ExpenseWidget.HIDDEN else day.optString(name, "–").oneLine()
        v.setTextViewText(R.id.month_label, day.optString("monthName", "This month"))
        v.setTextViewText(R.id.month, amount("month"))
        v.setTextViewText(R.id.today, amount("today"))
        v.setTextViewText(R.id.week, amount("weekTotal"))
        val list = day.optJSONArray("line") ?: JSONArray()
        v.setImageViewBitmap(R.id.line, look.line(LongArray(list.length()) { list.optLong(it) }, size.width - 30, (size.height - 36) / 2))
    }
}

/** 4x2: a ring and up to four rows, one per category; seven when it is taller. */
class CategoryWidget : MonthWidget(R.layout.widget_categories) {
    override val defaultWidth = 330

    override fun fill(v: RemoteViews, day: JSONObject, locked: Boolean, density: Float, look: WidgetLook, size: WidgetSize) {
        val list = (if (size.height >= 200) day.optJSONArray("more") else null) ?: day.optJSONArray("categories") ?: JSONArray()
        val cats = List(minOf(list.length(), rows.size)) { list.getJSONObject(it) }
        v.setTextViewText(R.id.month_name, day.optString("monthName", "This month"))
        v.setTextViewText(R.id.month, if (locked) ExpenseWidget.HIDDEN else day.optString("month", "–").oneLine())
        v.setImageViewBitmap(R.id.ring, ring(cats.map { it.optDouble("share").toFloat() to it.optInt("color") }, density, 116, 11))
        rows.forEachIndexed { i, row ->
            val c = cats.getOrNull(i)
            v.setViewVisibility(row, if (c == null) View.GONE else View.VISIBLE)
            if (c == null) return@forEachIndexed
            v.setInt(dots[i], "setColorFilter", c.optInt("color"))
            v.setTextViewText(names[i], c.optString("name"))
            v.setTextViewText(amounts[i], c.optString("amount").oneLine())
        }
        v.setTextViewText(R.id.empty, if (locked) "App lock is on" else if (day.has("categories")) "No spending yet" else "Tap to open")
        v.setViewVisibility(R.id.empty, if (cats.isEmpty()) View.VISIBLE else View.GONE)
    }

    private companion object {
        val rows = intArrayOf(R.id.row0, R.id.row1, R.id.row2, R.id.row3, R.id.row4, R.id.row5, R.id.row6)
        val dots = intArrayOf(R.id.dot0, R.id.dot1, R.id.dot2, R.id.dot3, R.id.dot4, R.id.dot5, R.id.dot6)
        val names = intArrayOf(R.id.name0, R.id.name1, R.id.name2, R.id.name3, R.id.name4, R.id.name5, R.id.name6)
        val amounts = intArrayOf(R.id.amount0, R.id.amount1, R.id.amount2, R.id.amount3, R.id.amount4, R.id.amount5, R.id.amount6)
    }
}

/** 2x2: how much of the month's budget is left; taller, also how much that is a day. */
class BudgetWidget : MonthWidget(R.layout.widget_budget) {
    override fun fill(v: RemoteViews, day: JSONObject, locked: Boolean, density: Float, look: WidgetLook, size: WidgetSize) {
        val b = day.optJSONObject("budget")
        val share = b?.optDouble("share") ?: 0.0
        val over = b?.optBoolean("over") ?: false
        val color = if (over) 0xFFFFA79D.toInt() else if (b?.optBoolean("near") == true) 0xFFF3C3A7.toInt() else look.chart
        v.setImageViewBitmap(R.id.ring, ring(if (share > 0) listOf(minOf(share, 1.0).toFloat() to color) else emptyList(), density, 72, 8))
        v.setTextViewText(R.id.percent, if (b == null) "–" else if (share > 9.99) ">999%" else "${(share * 100).toInt()}%")
        v.setTextViewText(R.id.left, if (locked) ExpenseWidget.HIDDEN else b?.optString("left")?.oneLine() ?: "Set a budget")
        val perDay = day.optString("perDay")
        v.setViewVisibility(R.id.per_day, if (perDay.isNotEmpty() && size.height >= 200) View.VISIBLE else View.GONE)
        v.setTextViewText(R.id.per_day, "$perDay a day until the month ends")
        v.setTextViewText(
            R.id.of,
            when {
                locked -> "App lock is on"
                b == null -> "Tap to open SpendJar"
                over -> "over ${b.optString("limit")}"
                else -> "left of ${b.optString("limit")}"
            },
        )
    }
}
