package io.github.saadrafeque.expenses

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Home-screen widget. One row tall: "+" (Add expense) and a 7-day bar chart
 * (opens the app). Two+ rows tall: also today/month totals and the latest
 * expenses. The app pushes the data as JSON through [save].
 */
class ExpenseWidget : AppWidgetProvider() {
    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        ids.forEach { render(ctx, mgr, it) }
    }

    override fun onAppWidgetOptionsChanged(ctx: Context, mgr: AppWidgetManager, id: Int, options: Bundle) {
        render(ctx, mgr, id)
    }

    /** Clock or time zone changed: "today" may be another day now. */
    override fun onReceive(ctx: Context, intent: Intent) {
        super.onReceive(ctx, intent)
        if (intent.action == Intent.ACTION_TIME_CHANGED || intent.action == Intent.ACTION_TIMEZONE_CHANGED) refresh(ctx)
    }

    companion object {
        /** Shown for every amount while app lock is on. */
        const val HIDDEN = "••••"

        private val recents = intArrayOf(R.id.recent0, R.id.recent1, R.id.recent2)

        private fun prefs(ctx: Context) = ctx.getSharedPreferences("lifesync_widget", Context.MODE_PRIVATE)

        fun save(ctx: Context, json: String) {
            prefs(ctx).edit().putString("data", json).apply()
            refresh(ctx)
            MonthWidget.refreshAll(ctx)
        }

        /** What the app saved last; empty before its first start. */
        fun data(ctx: Context) = JSONObject(prefs(ctx).getString("data", null) ?: "{}")

        private fun refresh(ctx: Context) {
            val mgr = AppWidgetManager.getInstance(ctx)
            mgr.getAppWidgetIds(ComponentName(ctx, ExpenseWidget::class.java)).forEach { render(ctx, mgr, it) }
        }

        private fun render(ctx: Context, mgr: AppWidgetManager, id: Int) {
            val data = data(ctx)
            val locked = data.optBoolean("locked")
            val totals = today(data)
            // ponytail: one size switch at 100dp; Android 12 size-mapped RemoteViews if more sizes are wanted.
            val options = mgr.getAppWidgetOptions(id)
            val big = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT) >= 100
            // Portrait width in dp; 0 until the launcher reports it.
            val widthDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH).takeIf { it > 0 } ?: 330
            val v = RemoteViews(ctx.packageName, if (big) R.layout.widget_large else R.layout.widget_small)
            val look = WidgetLook(ctx, data)
            look.background(v, WidgetSize(mgr, id, 330, 80))
            v.setInt(R.id.add_bg, "setColorFilter", look.accent)
            v.setInt(R.id.plus, "setColorFilter", look.onAccent)

            v.setOnClickPendingIntent(R.id.add, open(ctx, "lifesync://add", 0))
            v.setOnClickPendingIntent(R.id.chart, open(ctx, "lifesync://home", 1))
            val week = totals.optJSONArray("week") ?: JSONArray()
            val days = LongArray(7) { week.optLong(it) }
            val empty = days.all { it == 0L }
            v.setTextViewText(
                R.id.week_label,
                when {
                    locked -> "App lock is on"
                    empty -> "No spending yet"
                    widthDp < 280 -> "7 days"
                    else -> "Last 7 days"
                },
            )
            v.setTextViewText(R.id.week_total, totals.optString("weekTotal", ""))
            // Chart width = widget - padding 2x10 - "+" 50 - gap 8 - tile padding 2x10.
            v.setImageViewBitmap(R.id.bars, bars(ctx, look, days, widthDp - 98))

            if (big) {
                v.setTextViewText(R.id.today, totals.optString("today", if (locked) HIDDEN else "–"))
                v.setTextViewText(R.id.month, totals.optString("month", if (locked) HIDDEN else "–"))
                v.setOnClickPendingIntent(R.id.summary, open(ctx, "lifesync://home", 9))
                val list = data.optJSONArray("recent") ?: JSONArray()
                recents.forEachIndexed { i, row ->
                    val text = list.optString(i, "")
                    v.setViewVisibility(row, if (text.isEmpty()) View.GONE else View.VISIBLE)
                    v.setTextViewText(row, text)
                }
                v.setTextViewText(R.id.empty, if (locked) "Open SpendJar to see your expenses" else "No expenses yet")
                v.setViewVisibility(R.id.empty, if (list.length() == 0) View.VISIBLE else View.GONE)
            }
            mgr.updateAppWidget(id, v)
        }

        /**
         * The app saves the totals as they will read on each of the coming days,
         * so "Today" is right after midnight even if the app wasn't opened.
         */
        fun today(data: JSONObject): JSONObject {
            val days = data.optJSONArray("days") ?: return data // saved by an older version
            val now = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
            for (i in 0 until days.length()) {
                val day = days.getJSONObject(i)
                if (day.optString("date") >= now) return day
            }
            return days.optJSONObject(days.length() - 1) ?: data
        }

        /** 7 bars, oldest first, 4dp apart, 18dp tall; today at full strength. */
        private fun bars(ctx: Context, look: WidgetLook, days: LongArray, widthDp: Int): Bitmap {
            val d = ctx.resources.displayMetrics.density
            val w = (widthDp.coerceAtLeast(60) * d).toInt()
            val h = (18 * d).toInt()
            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            val gap = 4 * d
            val bw = (w - gap * 6) / 7
            val max = days.maxOrNull()?.takeIf { it > 0 }
            days.forEachIndexed { i, v ->
                // 3dp stub for empty days; otherwise scaled to the week's biggest day.
                val bh = if (max == null || v == 0L) 3 * d else maxOf(3 * d, h * v.toFloat() / max)
                val (low, high) = when {
                    max == null -> 0x40FFFFFF to 0x40FFFFFF
                    i == 6 -> look.chart to look.chart2
                    else -> WidgetLook.fade(look.chart, 0x59) to WidgetLook.fade(look.chart, 0xCC)
                }
                paint.shader = LinearGradient(0f, h.toFloat(), 0f, h - bh, low, high, Shader.TileMode.CLAMP)
                val x = i * (bw + gap)
                canvas.drawRoundRect(RectF(x, h - bh, x + bw, h.toFloat()), 2 * d, 2 * d, paint)
            }
            return bmp
        }

        fun open(ctx: Context, link: String, code: Int): PendingIntent = PendingIntent.getActivity(
            ctx, code,
            Intent(Intent.ACTION_VIEW, Uri.parse(link), ctx, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }
}
