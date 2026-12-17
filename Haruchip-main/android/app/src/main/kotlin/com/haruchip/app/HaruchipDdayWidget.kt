package com.haruchip.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * 위젯 ①: 고정 D-Day 위젯 (2x2 · 4x2 반응형).
 *
 * - 커스텀 제목(이모지 지원, 예: 🐻♥🐰) 우선 표시
 * - 4종 테마 프리셋(화이트 / 블랙 / 투명 글래스+투명도 / 사진 배경+어둡기) 및 글자색 커스텀 반영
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
            val perWidgetStyle = widgetData.getString(
                HaruchipWidgetKeys.widgetStylePrefKey(appWidgetId),
                null,
            )
            val style = HaruchipWidgetSupport.loadStyle(widgetData, perWidgetStyle)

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

            val item = perWidgetItem ?: HaruchipWidgetSupport.parseItem(pinnedObj?.optJSONObject("item"))
            val payloadCustomTitle = pinnedObj?.optString("customTitle", "")?.trim()?.ifBlank { null }
            val effectiveCustomTitle = style.customTitle ?: payloadCustomTitle
            val legacyTitle = widgetData.getString(HaruchipWidgetKeys.TITLE, null)
            val legacyDate = widgetData.getString(HaruchipWidgetKeys.DATE, null)
            val icon = HaruchipWidgetSupport.decodeSampled(
                widgetData.getString(HaruchipWidgetKeys.ICON_PATH, null),
                128,
            )

            val titleColor = style.resolvedTextColor()
            val mutedColor = style.resolvedMutedColor()
            val accentColor = style.resolvedAccentColor(item?.accentColorHex)

            return RemoteViews(context.packageName, R.layout.haruchip_widget_dday).apply {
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
                        setImageViewResource(R.id.widget_icon, R.mipmap.ic_launcher)
                    }
                } catch (_: Throwable) {
                    setImageViewResource(R.id.widget_icon, R.mipmap.ic_launcher)
                }

                when {
                    item != null -> {
                        setTextViewText(R.id.widget_category, item.categoryName)
                        setViewVisibility(R.id.widget_category, View.VISIBLE)
                        // 개별 항목을 위젯에서 직접 고른 경우엔 그 항목 제목, 앱 기본 연동이면 커스텀 제목 우선
                        val shownTitle = if (perWidgetItem != null) {
                            item.title
                        } else {
                            effectiveCustomTitle ?: item.title
                        }
                        setTextViewText(R.id.widget_title, shownTitle)
                        setTextViewText(
                            R.id.widget_dday,
                            HaruchipWidgetSupport.ddayLabel(
                                isoDate = item.targetDateIso,
                                isCountUp = item.isCountUp,
                                fallbackText = item.ddayText,
                            ),
                        )
                        if (style.showDate && item.targetDateIso.isNotBlank()) {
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
                        setTextViewText(R.id.widget_title, effectiveCustomTitle ?: legacyTitle)
                        setTextViewText(R.id.widget_dday, HaruchipWidgetSupport.ddayLabel(legacyDate))
                        if (style.showDate && !legacyDate.isNullOrBlank()) {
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
                            effectiveCustomTitle ?: context.getString(R.string.haruchip_widget_dday_empty),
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
