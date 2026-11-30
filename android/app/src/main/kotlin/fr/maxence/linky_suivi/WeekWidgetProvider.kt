package fr.maxence.linky_suivi

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Widget d'écran d'accueil : consommation de la semaine en cours + bouton « + ». */
class WeekWidgetProvider : HomeWidgetProvider() {

  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    appWidgetIds.forEach { widgetId ->
      val views =
          RemoteViews(context.packageName, R.layout.week_widget).apply {
            setTextViewText(R.id.widget_title, widgetData.getString("week_title", null) ?: "Semaine en cours")
            setTextViewText(R.id.widget_total, widgetData.getString("week_total", null) ?: "—")
            setTextViewText(
                R.id.widget_detail,
                widgetData.getString("week_detail", null) ?: "Ouvrez l'app pour commencer")

            val change = widgetData.getString("week_change", null)
            if (change.isNullOrEmpty()) {
              setViewVisibility(R.id.widget_change, View.GONE)
            } else {
              setViewVisibility(R.id.widget_change, View.VISIBLE)
              setTextViewText(R.id.widget_change, change)
              setTextColor(
                  R.id.widget_change,
                  if (widgetData.getBoolean("week_change_up", false)) 0xFFE57373.toInt()
                  else 0xFF81C784.toInt())
            }
            setTextViewText(R.id.widget_last, widgetData.getString("last_reading", null) ?: "")

            setOnClickPendingIntent(
                R.id.widget_container,
                HomeWidgetLaunchIntent.getActivity(
                    context, MainActivity::class.java, Uri.parse("suivilinky://open")))
            setOnClickPendingIntent(
                R.id.widget_add,
                HomeWidgetLaunchIntent.getActivity(
                    context, MainActivity::class.java, Uri.parse("suivilinky://new")))
          }
      appWidgetManager.updateAppWidget(widgetId, views)
    }
  }
}
