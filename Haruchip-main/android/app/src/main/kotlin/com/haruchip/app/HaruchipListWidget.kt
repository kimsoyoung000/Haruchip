package com.haruchip.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray

/** 홈 화면 4x2 — 다가오는 D-Day 최대 4개 + 사용자가 고른 아이콘 (soyung.md §26) */
class HaruchipListWidget : HomeWidgetProvider() {

    private val rowIds = intArrayOf(R.id.widget_row0, R.id.widget_row1, R.id.widget_row2, R.id.widget_row3)
    private val titleIds = intArrayOf(R.id.widget_row0_title, R.id.widget_row1_title, R.id.widget_row2_title, R.id.widget_row3_title)
    private val ddayIds = intArrayOf(R.id.widget_row0_dday, R.id.widget_row1_dday, R.id.widget_row2_dday, R.id.widget_row3_dday)

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val entries = parse(widgetData.getString(HaruchipWidgetKeys.LIST, null))
        val icon = HaruchipWidgetSupport.decodeSampled(widgetData.getString(HaruchipWidgetKeys.ICON_PATH, null), 128)

        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.haruchip_widget_list).apply {
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
                )
                if (icon != null) {
                    setImageViewBitmap(R.id.widget_icon, icon)
                } else {
                    setImageViewResource(R.id.widget_icon, R.mipmap.ic_launcher)
                }
                setViewVisibility(R.id.widget_empty, if (entries.isEmpty()) View.VISIBLE else View.GONE)
                for (i in rowIds.indices) {
                    val e = entries.getOrNull(i)
                    if (e == null) {
                        setViewVisibility(rowIds[i], View.GONE)
                    } else {
                        setViewVisibility(rowIds[i], View.VISIBLE)
                        setTextViewText(titleIds[i], e.first)
                        setTextViewText(ddayIds[i], HaruchipWidgetSupport.ddayLabel(e.second))
                    }
                }
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    /** [{"t":제목,"d":"yyyy-MM-dd"}, ...] — 깨진 값은 빈 목록 */
    private fun parse(raw: String?): List<Pair<String, String>> {
        if (raw.isNullOrBlank()) return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until minOf(arr.length(), 4)).mapNotNull { i ->
                val o = arr.optJSONObject(i) ?: return@mapNotNull null
                val t = o.optString("t", "")
                val d = o.optString("d", "")
                if (d.isBlank()) null else Pair(t, d)
            }
        } catch (e: Exception) {
            emptyList()
        }
    }
}
