package com.haruchip.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
import org.json.JSONObject

/**
 * 위젯 ②: 다가오는 일정 요약 리스트 위젯 (4x2 3줄 / 4x4 확장 최대 6줄).
 *
 * 단순 2종 카드 스타일:
 * 1) 순백색 화이트 카드 (기본): @drawable/haruchip_widget_bg (#FFFFFF)
 * 2) 투명 유리(실리콘) 카드: @drawable/bg_widget_glass (#4DFFFFFF + 1dp #80FFFFFF)
 */
class HaruchipListWidget : HomeWidgetProvider() {

    private val rowIds = intArrayOf(
        R.id.widget_row0,
        R.id.widget_row1,
        R.id.widget_row2,
        R.id.widget_row3,
        R.id.widget_row4,
        R.id.widget_row5,
    )
    private val dotIds = intArrayOf(
        R.id.widget_row0_dot,
        R.id.widget_row1_dot,
        R.id.widget_row2_dot,
        R.id.widget_row3_dot,
        R.id.widget_row4_dot,
        R.id.widget_row5_dot,
    )
    private val titleIds = intArrayOf(
        R.id.widget_row0_title,
        R.id.widget_row1_title,
        R.id.widget_row2_title,
        R.id.widget_row3_title,
        R.id.widget_row4_title,
        R.id.widget_row5_title,
    )
    private val dateIds = intArrayOf(
        R.id.widget_row0_date,
        R.id.widget_row1_date,
        R.id.widget_row2_date,
        R.id.widget_row3_date,
        R.id.widget_row4_date,
        R.id.widget_row5_date,
    )
    private val ddayIds = intArrayOf(
        R.id.widget_row0_dday,
        R.id.widget_row1_dday,
        R.id.widget_row2_dday,
        R.id.widget_row3_dday,
        R.id.widget_row4_dday,
        R.id.widget_row5_dday,
    )

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val validIds = HaruchipWidgetSupport.filterOwnedWidgetIds(
            context,
            appWidgetManager,
            HaruchipListWidget::class.java,
            appWidgetIds,
        )
        for (id in validIds) {
            renderWidget(context, appWidgetManager, id, widgetData)
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        try {
            val prefs = HomeWidgetPlugin.getData(context)
            val editor = prefs.edit()
            for (id in appWidgetIds) {
                editor.remove(HaruchipWidgetKeys.widgetStylePrefKey(id))
                editor.remove(HaruchipWidgetKeys.styleConfigKeyForInstance(id))
                editor.remove(HaruchipWidgetKeys.pinnedPayloadKeyForInstance(id))
            }
            editor.apply()
        } catch (_: Throwable) {
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        try {
            val prefs = HomeWidgetPlugin.getData(context)
            renderWidget(context, appWidgetManager, appWidgetId, prefs)
        } catch (_: Throwable) {
        }
    }

    private fun renderWidget(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        widgetData: SharedPreferences,
    ) {
        try {
            val options = try {
                appWidgetManager.getAppWidgetOptions(appWidgetId)
            } catch (_: Throwable) {
                Bundle.EMPTY
            }
            val minHeightDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
            val maxVisibleRows = when {
                minHeightDp >= 240 -> 6
                minHeightDp >= 180 -> 4
                else -> 3
            }

            val payloadObj = HaruchipWidgetSupport.parseJsonObjectSafe(
                widgetData.getString(HaruchipWidgetKeys.UPCOMING_LIST_PAYLOAD, null),
            )
            val perWidgetStyle = widgetData.getString(
                HaruchipWidgetKeys.widgetStylePrefKey(appWidgetId),
                null,
            )
            val style = HaruchipWidgetSupport.loadStyleForWidget(
                widgetData = widgetData,
                appWidgetId = appWidgetId,
                sizeKey = HaruchipWidgetKeys.SIZE_4X1,
                perWidgetStyleOverride = perWidgetStyle,
            )
            val entries = parseUpcomingItems(
                payloadObj,
                widgetData.getString(HaruchipWidgetKeys.LIST, null),
            )
            val icon = HaruchipWidgetSupport.resolveWidgetIconBitmap(
                widgetData = widgetData,
                item = entries.firstOrNull(),
                isPerWidgetItem = false,
            )

            val textColor = style.resolvedTextColor()
            val mutedColor = style.resolvedMutedColor()
            val dividerColor = if (style.isDarkEffectiveBackground) {
                0x33FFFFFF
            } else if (style.isGlass) {
                0x66FFFFFF
            } else {
                0xFFE5E8EB.toInt()
            }

            val views = RemoteViews(context.packageName, R.layout.haruchip_widget_list).apply {
                HaruchipWidgetSupport.applyStyleBackground(
                    views = this,
                    style = style,
                    rootId = R.id.widget_root,
                    bgPhotoImageId = R.id.widget_bg_image,
                    scrimImageId = R.id.widget_bg_scrim,
                )

                HaruchipWidgetSupport.createLaunchPendingIntent(context)?.let { pending ->
                    try {
                        setOnClickPendingIntent(R.id.widget_root, pending)
                    } catch (_: Throwable) {
                    }
                }

                try {
                    if (icon != null) {
                        setImageViewBitmap(R.id.widget_icon, icon)
                    } else {
                        setImageViewResource(R.id.widget_icon, R.drawable.ic_haruchip_widget_mark)
                    }
                } catch (_: Throwable) {
                    setImageViewResource(R.id.widget_icon, R.drawable.ic_haruchip_widget_mark)
                }

                setTextViewText(R.id.widget_today_header, HaruchipWidgetSupport.todayKoreanHeader())
                setTextColor(R.id.widget_today_header, textColor)
                setTextColor(R.id.widget_brand_tag, mutedColor)
                try {
                    setInt(R.id.widget_divider, "setBackgroundColor", dividerColor)
                } catch (_: Throwable) {
                }

                setTextColor(R.id.widget_empty, mutedColor)
                setViewVisibility(R.id.widget_empty, if (entries.isEmpty()) View.VISIBLE else View.GONE)

                for (i in rowIds.indices) {
                    val item = if (i < maxVisibleRows) entries.getOrNull(i) else null
                    if (item == null) {
                        setViewVisibility(rowIds[i], View.GONE)
                    } else {
                        setViewVisibility(rowIds[i], View.VISIBLE)
                        val itemAccent = style.resolvedAccentColor(item.accentColorHex)
                        val dotBmp = HaruchipWidgetSupport.createDotBitmap(itemAccent)
                        if (dotBmp != null) {
                            setImageViewBitmap(dotIds[i], dotBmp)
                        } else {
                            setImageViewResource(dotIds[i], R.drawable.haruchip_widget_dot)
                        }
                        setTextViewText(titleIds[i], item.title)
                        setTextColor(titleIds[i], textColor)
                        if (style.showDate && item.targetDateIso.isNotBlank()) {
                            setTextViewText(
                                dateIds[i],
                                HaruchipWidgetSupport.formatDotDateWithWeekday(item.targetDateIso),
                            )
                            setTextColor(dateIds[i], mutedColor)
                            setViewVisibility(dateIds[i], View.VISIBLE)
                        } else {
                            setViewVisibility(dateIds[i], View.GONE)
                        }
                        setTextViewText(
                            ddayIds[i],
                            HaruchipWidgetSupport.ddayLabel(
                                isoDate = item.targetDateIso,
                                isCountUp = item.isCountUp,
                                fallbackText = item.ddayText,
                            ),
                        )
                        setTextColor(ddayIds[i], itemAccent)
                    }
                }
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        } catch (_: Throwable) {
            try {
                val fallback = RemoteViews(context.packageName, R.layout.haruchip_widget_list)
                appWidgetManager.updateAppWidget(appWidgetId, fallback)
            } catch (_: Throwable) {
            }
        }
    }

    private fun parseUpcomingItems(
        payloadObj: JSONObject?,
        legacyListRaw: String?,
    ): List<HaruchipWidgetDdayItem> {
        return try {
            val arr = payloadObj?.optJSONArray("items")
            if (arr != null) {
                return (0 until minOf(arr.length(), 6)).mapNotNull { i ->
                    HaruchipWidgetSupport.parseItem(arr.optJSONObject(i))
                }
            }
            if (legacyListRaw.isNullOrBlank()) return emptyList()
            val legacy = JSONArray(legacyListRaw)
            (0 until minOf(legacy.length(), 6)).mapNotNull { i ->
                val o = legacy.optJSONObject(i) ?: return@mapNotNull null
                val title = o.optString("t", "")
                val date = o.optString("d", "")
                if (date.isBlank()) {
                    null
                } else {
                    HaruchipWidgetDdayItem(
                        id = "legacy-$i",
                        categoryId = "plan",
                        categoryKey = "plan",
                        categoryName = "일정",
                        title = if (title.isBlank()) "이름 없는 일정" else title,
                        targetDateIso = date,
                        ddayText = HaruchipWidgetSupport.ddayLabel(date),
                        isCountUp = false,
                        accentColorHex = "#1E293B",
                    )
                }
            }
        } catch (_: Throwable) {
            emptyList()
        }
    }
}
