package io.github.saadrafeque.expenses

import android.appwidget.AppWidgetManager
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import android.util.Log
import android.widget.RemoteViews
import org.json.JSONObject
import java.lang.ref.SoftReference

/** Size of a widget as it stands on the home screen in portrait, in dp. */
class WidgetSize(mgr: AppWidgetManager, id: Int, defaultWidth: Int, defaultHeight: Int) {
    private val options = mgr.getAppWidgetOptions(id)

    // Launchers report 0 until the widget is laid out.
    val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH).takeIf { it > 0 } ?: defaultWidth
    val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT).takeIf { it > 0 } ?: defaultHeight
}

/** The colours and picture the user chose for the widgets, as saved by the app. */
class WidgetLook(private val ctx: Context, data: JSONObject) {
    private val o = data.optJSONObject("look") ?: JSONObject()
    private val density = ctx.resources.displayMetrics.density
    private val fill = o.optDouble("fill", 0.5).toFloat().coerceIn(0f, 1f)
    private val scene = o.optString("scene")
    private val glow = o.optJSONArray("glow")?.let { a -> IntArray(a.length()) { a.optLong(it).toInt() } }?.takeIf { it.size > 1 }
        ?: intArrayOf(0xFF24408E.toInt(), 0xFF4A2270.toInt(), 0xFF0C4A52.toInt())
    private val bg = color("bg", 0xFF0A0D18)
    val accent = color("accent", 0xFF5DB596)
    val onAccent = color("onAccent", 0xFF0D0F10)
    val chart = color("chart", 0xFF7DB8FF)
    val chart2 = color("chart2", 0xFFC4F1FF)

    private fun color(name: String, default: Long) = o.optLong(name, default).toInt()

    /** Paints the pane behind the widget: the theme, as solid as chosen, over the wallpaper. */
    fun background(v: RemoteViews, size: WidgetSize) {
        // Twice the dp is sharp enough for a soft picture and keeps the widget light.
        val scale = minOf(density, 2f)
        val w = (size.width * scale).toInt().coerceIn(1, 1600)
        val h = (size.height * scale).toInt().coerceIn(1, 1600)
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val box = RectF(0f, 0f, w.toFloat(), h.toFloat())
        val r = 24 * scale
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        fun pane(shader: Shader?, color: Int, alpha: Float) {
            paint.shader = shader
            paint.color = color
            paint.alpha = (alpha * 255).toInt()
            canvas.drawRoundRect(box, r, r, paint)
        }
        if (fill > 0) {
            val picture = picture(ctx, scene)
            if (picture == null) {
                pane(LinearGradient(0f, 0f, w.toFloat(), h.toFloat(), glow, null, Shader.TileMode.CLAMP), Color.BLACK, fill)
            } else {
                // Covers the pane; the planet sits in the top third of the picture.
                val s = maxOf(w.toFloat() / picture.width, h.toFloat() / picture.height)
                val spare = picture.height * s - h
                val at = Matrix().apply { setScale(s, s); postTranslate((w - picture.width * s) / 2, -spare * 0.12f) }
                pane(BitmapShader(picture, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { setLocalMatrix(at) }, Color.BLACK, fill)
            }
            pane(null, bg, 0.3f * fill)
        }
        pane(null, Color.BLACK, 0.26f)
        paint.shader = null
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = scale
        paint.color = 0x38FFFFFF
        box.inset(scale / 2, scale / 2)
        canvas.drawRoundRect(box, r, r, paint)
        v.setImageViewBitmap(R.id.bg, bmp)
    }

    /** A glowing line through [values] that ends in a lit point. */
    fun line(values: LongArray, widthDp: Int, heightDp: Int): Bitmap {
        val w = (widthDp.coerceAtLeast(40) * density).toInt()
        val h = (heightDp.coerceAtLeast(16) * density).toInt()
        val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bmp)
        val max = values.maxOrNull()?.takeIf { it > 0 } ?: return bmp
        val pad = 7 * density
        val step = (w - 2 * pad) / (values.size - 1).coerceAtLeast(1)
        fun x(i: Int) = pad + i * step
        fun y(i: Int) = h - pad - (h - 2 * pad) * values[i] / max
        val path = Path().apply {
            moveTo(x(0), y(0))
            // Eased between the points, never above or below them.
            for (i in 1 until values.size) cubicTo(x(i) - step / 2, y(i - 1), x(i) - step / 2, y(i), x(i), y(i))
        }
        val last = values.size - 1
        val area = Path(path).apply { lineTo(x(last), h.toFloat()); lineTo(x(0), h.toFloat()); close() }
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.shader = LinearGradient(0f, 0f, 0f, h.toFloat(), fade(chart, 0x55), fade(chart, 0), Shader.TileMode.CLAMP)
        canvas.drawPath(area, paint)
        paint.style = Paint.Style.STROKE
        paint.strokeCap = Paint.Cap.ROUND
        paint.strokeJoin = Paint.Join.ROUND
        paint.shader = LinearGradient(0f, 0f, w.toFloat(), 0f, chart, chart2, Shader.TileMode.CLAMP)
        paint.strokeWidth = 5 * density
        paint.alpha = 130
        paint.maskFilter = BlurMaskFilter(5 * density, BlurMaskFilter.Blur.NORMAL)
        canvas.drawPath(path, paint)
        paint.maskFilter = null
        paint.alpha = 255
        paint.strokeWidth = 2.4f * density
        canvas.drawPath(path, paint)
        paint.style = Paint.Style.FILL
        paint.shader = null
        paint.color = fade(chart2, 0x50)
        canvas.drawCircle(x(last), y(last), 6.5f * density, paint)
        paint.color = chart2
        canvas.drawCircle(x(last), y(last), 3.4f * density, paint)
        return bmp
    }

    companion object {
        fun fade(color: Int, alpha: Int) = (color and 0xFFFFFF) or (alpha shl 24)

        // Given back when the phone needs the memory.
        private var kept: SoftReference<Pair<String, Bitmap>>? = null

        /** The app's artwork at half size; null for themes without one. */
        @Synchronized
        private fun picture(ctx: Context, scene: String): Bitmap? {
            if (scene.isEmpty()) return null
            kept?.get()?.let { if (it.first == scene) return it.second }
            return try {
                ctx.assets.open("flutter_assets/assets/scenes/$scene.webp").use {
                    BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = 2; inPreferredConfig = Bitmap.Config.RGB_565 })
                }?.also { kept = SoftReference(scene to it) }
            } catch (e: Exception) {
                Log.w("Widget", "no picture for $scene", e)
                null
            }
        }
    }
}
