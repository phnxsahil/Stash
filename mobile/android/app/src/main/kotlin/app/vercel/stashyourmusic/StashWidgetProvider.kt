package app.vercel.stashyourmusic

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray

/**
 * Home screen widget: the last three tracks he stashed. The list lives in the
 * Flutter shared preferences file, so the widget reads it directly and the app
 * just asks for a refresh after every save.
 */
class StashWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val views = buildViews(context)
        for (id in ids) manager.updateAppWidget(id, views)
    }

    companion object {
        private const val PREFS = "FlutterSharedPreferences"
        private const val KEY = "flutter.stash.history.v1"

        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context) ?: return
            val ids = manager.getAppWidgetIds(ComponentName(context, StashWidgetProvider::class.java))
            if (ids.isEmpty()) return
            val views = buildViews(context)
            for (id in ids) manager.updateAppWidget(id, views)
        }

        private fun buildViews(context: Context): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.stash_widget)
            val rows = intArrayOf(R.id.widget_row_1, R.id.widget_row_2, R.id.widget_row_3)
            val titles = intArrayOf(R.id.widget_title_1, R.id.widget_title_2, R.id.widget_title_3)
            val artists = intArrayOf(R.id.widget_artist_1, R.id.widget_artist_2, R.id.widget_artist_3)

            val entries = readHistory(context)
            views.setViewVisibility(
                R.id.widget_empty,
                if (entries.isEmpty()) View.VISIBLE else View.GONE,
            )
            for (i in rows.indices) {
                val entry = entries.getOrNull(i)
                if (entry == null) {
                    views.setViewVisibility(rows[i], View.GONE)
                } else {
                    views.setViewVisibility(rows[i], View.VISIBLE)
                    views.setTextViewText(titles[i], entry.first)
                    views.setTextViewText(artists[i], entry.second)
                }
            }

            val open = Intent(context, MainActivity::class.java)
            val pending = PendingIntent.getActivity(
                context,
                0,
                open,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, pending)
            return views
        }

        private fun readHistory(context: Context): List<Pair<String, String>> {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val raw = prefs.getString(KEY, null) ?: return emptyList()
            return try {
                val array = JSONArray(raw)
                val out = ArrayList<Pair<String, String>>()
                var i = 0
                while (i < array.length() && out.size < 3) {
                    val obj = array.optJSONObject(i)
                    val title = obj?.optString("title").orEmpty()
                    if (title.isNotBlank()) {
                        out.add(title to obj?.optString("artist").orEmpty())
                    }
                    i++
                }
                out
            } catch (e: Exception) {
                emptyList()
            }
        }
    }
}
