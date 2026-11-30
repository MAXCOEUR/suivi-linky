package fr.maxence.linky_suivi

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.TemporalAdjusters

/**
 * Widget d'écran d'accueil : barres HC/HP de la semaine, navigation
 * semaine précédente / suivante, bouton actualiser et bouton « + ».
 *
 * Les données (12 dernières semaines) sont préparées par l'app Flutter dans
 * « weeks_json » ; le widget ne fait que les afficher.
 */
class WeekWidgetProvider : HomeWidgetProvider() {

  companion object {
    const val ACTION_PREV = "fr.maxence.linky_suivi.widget.PREV"
    const val ACTION_NEXT = "fr.maxence.linky_suivi.widget.NEXT"
    const val ACTION_REFRESH = "fr.maxence.linky_suivi.widget.REFRESH"
    private const val STATE = "linky_widget_state"
    private const val OFFSET = "offset"
    private val LETTERS = arrayOf("L", "M", "M", "J", "V", "S", "D")
  }

  override fun onReceive(context: Context, intent: Intent) {
    super.onReceive(context, intent)
    val state = context.getSharedPreferences(STATE, Context.MODE_PRIVATE)
    val offset = state.getInt(OFFSET, 0)
    val newOffset =
        when (intent.action) {
          ACTION_PREV -> offset + 1
          ACTION_NEXT -> maxOf(0, offset - 1)
          ACTION_REFRESH -> 0
          else -> return
        }
    state.edit().putInt(OFFSET, newOffset).apply()
    val manager = AppWidgetManager.getInstance(context)
    val ids = manager.getAppWidgetIds(ComponentName(context, WeekWidgetProvider::class.java))
    onUpdate(context, manager, ids, HomeWidgetPlugin.getData(context))
  }

  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    val weeks =
        try {
          JSONArray(widgetData.getString("weeks_json", null) ?: "[]")
        } catch (e: Exception) {
          JSONArray()
        }
    val state = context.getSharedPreferences(STATE, Context.MODE_PRIVATE)
    var offset = state.getInt(OFFSET, 0)
    if (weeks.length() > 0 && offset > weeks.length() - 1) {
      offset = weeks.length() - 1
      state.edit().putInt(OFFSET, offset).apply()
    }
    val week: JSONObject? = if (weeks.length() == 0) null else weeks.getJSONObject(weeks.length() - 1 - offset)

    appWidgetIds.forEach { widgetId ->
      val views = RemoteViews(context.packageName, R.layout.week_widget)
      if (week == null) {
        views.setTextViewText(R.id.widget_title, "Suivi Linky")
        views.setTextViewText(R.id.widget_sub, "")
        views.setTextViewText(R.id.widget_total, "—")
        views.setTextViewText(R.id.widget_detail, "Ouvrez l'app et faites un premier relevé")
        views.setViewVisibility(R.id.widget_change, View.GONE)
        views.setViewVisibility(R.id.widget_chart, View.GONE)
      } else {
        views.setTextViewText(R.id.widget_title, week.optString("title"))
        views.setTextViewText(R.id.widget_sub, relativeLabel(week.optString("start")))
        views.setTextViewText(R.id.widget_total, week.optString("total"))
        views.setTextViewText(R.id.widget_detail, week.optString("detail"))
        val change = week.optString("change")
        if (change.isEmpty()) {
          views.setViewVisibility(R.id.widget_change, View.GONE)
        } else {
          views.setViewVisibility(R.id.widget_change, View.VISIBLE)
          views.setTextViewText(R.id.widget_change, change)
          views.setTextColor(
              R.id.widget_change,
              if (week.optBoolean("up")) Color.parseColor("#FCA5A5") else Color.parseColor("#86EFAC"))
        }
        views.setViewVisibility(R.id.widget_chart, View.VISIBLE)
        views.setImageViewBitmap(R.id.widget_chart, drawChart(week))
      }
      views.setTextViewText(R.id.widget_last, widgetData.getString("last_reading", null) ?: "")

      views.setBoolean(R.id.widget_prev, "setEnabled", offset < weeks.length() - 1)
      views.setInt(R.id.widget_prev, "setImageAlpha", if (offset < weeks.length() - 1) 255 else 80)
      views.setBoolean(R.id.widget_next, "setEnabled", offset > 0)
      views.setInt(R.id.widget_next, "setImageAlpha", if (offset > 0) 255 else 80)

      views.setOnClickPendingIntent(R.id.widget_prev, broadcast(context, ACTION_PREV, 1))
      views.setOnClickPendingIntent(R.id.widget_next, broadcast(context, ACTION_NEXT, 2))
      views.setOnClickPendingIntent(R.id.widget_refresh, broadcast(context, ACTION_REFRESH, 3))
      views.setOnClickPendingIntent(
          R.id.widget_container,
          HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("suivilinky://open")))
      views.setOnClickPendingIntent(
          R.id.widget_add,
          HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("suivilinky://new")))
      appWidgetManager.updateAppWidget(widgetId, views)
    }
  }

  private fun broadcast(context: Context, action: String, code: Int): PendingIntent {
    val intent = Intent(context, WeekWidgetProvider::class.java).setAction(action)
    return PendingIntent.getBroadcast(
        context, code, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
  }

  /** « Cette semaine », « Semaine dernière », « Il y a 3 semaines ». */
  private fun relativeLabel(startIso: String): String =
      try {
        val start = LocalDate.parse(startIso)
        val monday = LocalDate.now().with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
        val weeks = ((monday.toEpochDay() - start.toEpochDay()) / 7).toInt()
        when {
          weeks <= 0 -> "Cette semaine"
          weeks == 1 -> "Semaine dernière"
          else -> "Il y a $weeks semaines"
        }
      } catch (e: Exception) {
        ""
      }

  /** Barres empilées HC (indigo clair) / HP (jaune) pour les 7 jours. */
  private fun drawChart(week: JSONObject): Bitmap {
    val w = 700
    val h = 230
    val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
    val c = Canvas(bmp)
    val hc = week.optJSONArray("hc") ?: JSONArray()
    val hp = week.optJSONArray("hp") ?: JSONArray()
    val flags = week.optJSONArray("flag") ?: JSONArray()
    var max = 0.0
    for (i in 0 until 7) max = maxOf(max, hc.optDouble(i, 0.0) + hp.optDouble(i, 0.0))
    val target = week.optDouble("target", 0.0)
    max = maxOf(max, target)
    if (max <= 0) max = 1.0
    val labelH = 40f
    val top = 10f
    val chartH = h - labelH - top
    val col = w / 7f
    val barW = col * 0.52f

    val grid = Paint().apply { color = Color.argb(50, 255, 255, 255); strokeWidth = 2f }
    c.drawLine(0f, top + chartH, w.toFloat(), top + chartH, grid)

    val hcPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    val hpPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    val text = Paint(Paint.ANTI_ALIAS_FLAG).apply {
      color = Color.argb(200, 255, 255, 255)
      textSize = 26f
      textAlign = Paint.Align.CENTER
    }
    for (i in 0 until 7) {
      val x = col * i + (col - barW) / 2
      val flag = flags.optInt(i, 0)
      val alpha = if (flag == 2) 120 else 255
      hcPaint.color = Color.argb(alpha, 0xC7, 0xD2, 0xFE)
      hpPaint.color = Color.argb(alpha, 0xFA, 0xCC, 0x15)
      val vHc = hc.optDouble(i, 0.0)
      val vHp = hp.optDouble(i, 0.0)
      if (flag != 0) {
        val yHc = top + chartH - (vHc / max * chartH).toFloat()
        val yTot = top + chartH - ((vHc + vHp) / max * chartH).toFloat()
        c.drawRoundRect(RectF(x, yTot, x + barW, top + chartH), 8f, 8f, hpPaint)
        c.drawRect(RectF(x, yHc, x + barW, top + chartH), hcPaint)
        if (yHc - yTot > 8f) c.drawRect(RectF(x, yHc - 4f, x + barW, yHc), hpPaint)
      } else {
        val empty = Paint().apply { color = Color.argb(40, 255, 255, 255) }
        c.drawRoundRect(RectF(x, top + chartH - 6f, x + barW, top + chartH), 3f, 3f, empty)
      }
      c.drawText(LETTERS[i], col * i + col / 2, h - 10f, text)
    }
    if (target > 0) {
      val y = top + chartH - (target / max * chartH).toFloat()
      val dash = Paint().apply { color = Color.parseColor("#FCA5A5"); strokeWidth = 3f }
      var x = 0f
      while (x < w) {
        c.drawLine(x, y, minOf(x + 14f, w.toFloat()), y, dash)
        x += 24f
      }
    }
    return bmp
  }
}
