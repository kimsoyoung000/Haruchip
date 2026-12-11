package com.haruchip.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * 위젯 ①: 특정 카테고리/항목 1개 고정 D-Day 위젯 (2x2 · 4x2 반응형).
 *
 * 단순 2종 카드 스타일:
 * 1) 순백색 화이트 카드 (기본): @drawable/haruchip_widget_bg (#FFFFFF)
 * 2) 투명 유리(실리콘) 카드: @drawable/bg_widget_glass (#4DFFFFFF + 1dp #80FFFFFF)
 */
class HaruchipDdayWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            updateSingleWidget(context, appWidgetManager, id, widgetData)
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        try {
            val prefs = HomeWidgetPlugin.getData(context)
            val editor = prefs.edit()
            for (id in appWidgetIds) {
                editor.remove(HaruchipWidgetKeys.widgetPinnedItemPrefKey(id))
                editor.remove(HaruchipWidgetKeys.widgetStylePrefKey(id))
            }
            editor.apply()
        } catch (_: Throwable) {
        }
    }

    companion object {
        fun updateSingleWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            widgetData: SharedPreferences,
        ) {
            try {
                val views = buildRemoteViews(context, appWidgetId, widgetData)
                appWidgetManager.updateAppWidget(appWidgetId, views)
            } catch (_: Throwable) {
                // 어떤 예외가 발생해도 'Can't load widget' 대신 안전한 기본 카드 표시
                try {
                    val fallback = RemoteViews(context.packageName, R.layout.haruchip_widget_dday)
                    appWidgetManager.updateAppWidget(appWidgetId, fallback)
                } catch (_: Throwable) {
                }
            }
        }

        fun buildRemoteViews(
            context: Context,
            appWidgetId: Int,
            widgetData: SharedPreferences,
        ): RemoteViews {
            val pinnedObj = HaruchipWidgetSupport.parseJsonObjectSafe(
                widgetData.getString(HaruchipWidgetKeys.PINNED_DDAY_PAYLOAD, null),
            )
            val themeObj = pinnedObj?.optJSONObject("theme")
                ?: HaruchipWidgetSupport.parseJsonObjectSafe(
                    widgetData.getString(HaruchipWidgetKeys.WIDGET_THEME_CONFIG, null),
                )
            val theme = HaruchipWidgetSupport.parseTheme(themeObj)

            // 개별 위젯 스타일 지정이 있으면 우선, 없으면 앱 테마 설정 따름
            val perWidgetStyle = widgetData.getString(
                HaruchipWidgetKeys.widgetStylePrefKey(appWidgetId),
                null,
            )
            val isGlass = when (perWidgetStyle) {
                HaruchipWidgetKeys.STYLE_GLASS -> true
                HaruchipWidgetKeys.STYLE_WHITE -> false
                else -> theme.isGlass
            }

            // 1. 이 위젯(appWidgetId)에 개별 지정된 항목 우선 조회
            val allItems = HaruchipWidgetSupport.parseAllDdays(
                widgetData.getString(HaruchipWidgetKeys.ALL_DDAYS_PAYLOAD, null),
            )
            val perWidgetItemId = widgetData.getString(
                HaruchipWidgetKeys.widgetPinnedItemPrefKey(appWidgetId),
                null,
            )
            val perWidgetItem = if (!perWidgetItemId.isNullOrBlank()) {
                allItems.firstOrNull { it.id == perWidgetItemId }
            } else {
                null
            }

            // 2. 개별 지정이 없으면 앱 기본 고정 페이로드 → 기존 호환 키 순으로 폴백
            val item = perWidgetItem ?: HaruchipWidgetSupport.parseItem(pinnedObj?.optJSONObject("item"))
            val legacyTitle = widgetData.getString(HaruchipWidgetKeys.TITLE, null)
            val legacyDate = widgetData.getString(HaruchipWidgetKeys.DATE, null)
            val icon = HaruchipWidgetSupport.decodeSampled(
                widgetData.getString(HaruchipWidgetKeys.ICON_PATH, null),
                128,
            )

            val bgDrawableRes = HaruchipWidgetSupport.resolveBackgroundDrawable(isGlass)
            val titleColor = 0xFF191F28.toInt()
            val mutedColor = if (isGlass) 0xFF333D4B.toInt() else 0xFF6B7684.toInt()
            val defaultAccent = 0xFF1E293B.toInt()
            val accentColor = HaruchipWidgetSupport.parseColorSafe(
                item?.accentColorHex,
                defaultAccent,
            )

            return RemoteViews(context.packageName, R.layout.haruchip_widget_dday).apply {
                try {
                    setInt(R.id.widget_root, "setBackgroundResource", bgDrawableRes)
                } catch (_: Throwable) {
                }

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
                        setImageViewResource(R.id.widget_icon, R.mipmap.ic_launcher)
                    }
                } catch (_: Throwable) {
                    setImageViewResource(R.id.widget_icon, R.mipmap.ic_launcher)
                }

                when {
                    item != null -> {
                        setTextViewText(R.id.widget_category, item.categoryName)
                        setViewVisibility(R.id.widget_category, View.VISIBLE)
                        setTextViewText(R.id.widget_title, item.title)
                        setTextViewText(
                            R.id.widget_dday,
                            HaruchipWidgetSupport.ddayLabel(
                                isoDate = item.targetDateIso,
                                isCountUp = item.isCountUp,
                                fallbackText = item.ddayText,
                            ),
                        )
                        if (theme.showDate && item.targetDateIso.isNotBlank()) {
                            setTextViewText(
                                R.id.widget_date,
                                HaruchipWidgetSupport.formatDotDate(item.targetDateIso),
                            )
                            setViewVisibility(R.id.widget_date, View.VISIBLE)
                        } else {
                            setViewVisibility(R.id.widget_date, View.GONE)
                        }
                    }

                    !legacyTitle.isNullOrBlank() -> {
                        setTextViewText(R.id.widget_category, "하루칩")
                        setViewVisibility(R.id.widget_category, View.VISIBLE)
                        setTextViewText(R.id.widget_title, legacyTitle)
                        setTextViewText(R.id.widget_dday, HaruchipWidgetSupport.ddayLabel(legacyDate))
                        if (theme.showDate && !legacyDate.isNullOrBlank()) {
                            setTextViewText(
                                R.id.widget_date,
                                HaruchipWidgetSupport.formatDotDate(legacyDate),
                            )
                            setViewVisibility(R.id.widget_date, View.VISIBLE)
                        } else {
                            setViewVisibility(R.id.widget_date, View.GONE)
                        }
                    }

                    else -> {
                        setTextViewText(R.id.widget_category, "하루칩")
                        setViewVisibility(R.id.widget_category, View.VISIBLE)
                        setTextViewText(
                            R.id.widget_title,
                            context.getString(R.string.haruchip_widget_dday_empty),
                        )
                        setTextViewText(R.id.widget_dday, "")
                        setViewVisibility(R.id.widget_date, View.GONE)
                    }
                }

                setTextColor(R.id.widget_category, mutedColor)
                setTextColor(R.id.widget_title, titleColor)
                setTextColor(R.id.widget_dday, accentColor)
                setTextColor(R.id.widget_date, mutedColor)
            }
        }
    }
}
