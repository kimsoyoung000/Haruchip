package com.haruchip.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * 위젯 ①: 고정 D-Day 위젯 (2x1 · 2x2 · 4x1 · 4x2 반응형).
 *
 * - 위젯 크기(및 appWidgetId)별 독립 스타일·고정 D-Day 지원
 * - 커스텀 제목(이모지 지원, 예: 🐻♥🐰) 우선 표시
 * - 화이트 / 블랙 / 투명 글래스+투명도 / 카테고리 테마 / 사용자 단색 / 사진 배경+오버레이 및 글자색 반영
 */
class HaruchipDdayWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val validIds = HaruchipWidgetSupport.filterOwnedWidgetIds(
            context,
            appWidgetManager,
            HaruchipDdayWidget::class.java,
            appWidgetIds,
        )
        for (id in validIds) {
            updateSingleWidget(context, appWidgetManager, id, widgetData)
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
            updateSingleWidget(context, appWidgetManager, appWidgetId, prefs)
        } catch (_: Throwable) {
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
                editor.remove(HaruchipWidgetKeys.styleConfigKeyForInstance(id))
                editor.remove(HaruchipWidgetKeys.pinnedPayloadKeyForInstance(id))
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
                val views = buildRemoteViews(context, appWidgetManager, appWidgetId, widgetData)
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
            appWidgetManager: AppWidgetManager?,
            appWidgetId: Int,
            widgetData: SharedPreferences,
        ): RemoteViews {
            val sizeKey = HaruchipWidgetSupport.resolveWidgetSizeKey(
                appWidgetManager = appWidgetManager,
                appWidgetId = appWidgetId,
                providerClassName = HaruchipDdayWidget::class.java.name,
                fallbackSizeKey = HaruchipWidgetKeys.SIZE_2X1,
            )
            val pinnedObj = HaruchipWidgetSupport.loadPinnedPayloadForWidget(
                widgetData = widgetData,
                appWidgetId = appWidgetId,
                sizeKey = sizeKey,
            )
            val perWidgetStyle = widgetData.getString(
                HaruchipWidgetKeys.widgetStylePrefKey(appWidgetId),
                null,
            )
            val baseStyle = HaruchipWidgetSupport.loadStyleForWidget(
                widgetData = widgetData,
                appWidgetId = appWidgetId,
                sizeKey = sizeKey,
                perWidgetStyleOverride = perWidgetStyle,
            )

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

            val pinnedItem = HaruchipWidgetSupport.parseItem(pinnedObj?.optJSONObject("item"))
            val item = perWidgetItem ?: pinnedItem
            val style = if (perWidgetItem != null && !perWidgetItem.categoryBgColorHex.isNullOrBlank()) {
                baseStyle.copy(categoryBackgroundColorHex = perWidgetItem.categoryBgColorHex)
            } else {
                baseStyle
            }

            val payloadCustomTitle = pinnedObj?.optString("customTitle", "")?.trim()?.ifBlank { null }
            val effectiveCustomTitle = style.customTitle ?: payloadCustomTitle
            val legacyTitle = widgetData.getString(HaruchipWidgetKeys.TITLE, null)
            val legacyDate = widgetData.getString(HaruchipWidgetKeys.DATE, null)
            val icon = HaruchipWidgetSupport.resolveWidgetIconBitmap(
                widgetData = widgetData,
                item = item,
                isPerWidgetItem = perWidgetItem != null,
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
                        setImageViewResource(R.id.widget_icon, R.drawable.ic_haruchip_widget_mark)
                    }
                } catch (_: Throwable) {
                    setImageViewResource(R.id.widget_icon, R.drawable.ic_haruchip_widget_mark)
                }

                when {
                    item != null -> {
                        val useCustomTitle = perWidgetItem == null || perWidgetItem.id == pinnedItem?.id
                        val shownTitle = if (useCustomTitle) {
                            effectiveCustomTitle ?: item.title
                        } else {
                            item.title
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
                                HaruchipWidgetSupport.formatDotDateWithWeekday(item.targetDateIso),
                            )
                            setViewVisibility(R.id.widget_date, View.VISIBLE)
                        } else {
                            setViewVisibility(R.id.widget_date, View.GONE)
                        }
                    }

                    !legacyTitle.isNullOrBlank() -> {
                        setTextViewText(R.id.widget_title, effectiveCustomTitle ?: legacyTitle)
                        setTextViewText(R.id.widget_dday, HaruchipWidgetSupport.ddayLabel(legacyDate))
                        if (style.showDate && !legacyDate.isNullOrBlank()) {
                            setTextViewText(
                                R.id.widget_date,
                                HaruchipWidgetSupport.formatDotDateWithWeekday(legacyDate),
                            )
                            setViewVisibility(R.id.widget_date, View.VISIBLE)
                        } else {
                            setViewVisibility(R.id.widget_date, View.GONE)
                        }
                    }

                    else -> {
                        setTextViewText(
                            R.id.widget_title,
                            effectiveCustomTitle ?: context.getString(R.string.haruchip_widget_dday_empty),
                        )
                        setTextViewText(R.id.widget_dday, "")
                        setViewVisibility(R.id.widget_date, View.GONE)
                    }
                }

                setTextColor(R.id.widget_title, titleColor)
                setTextColor(R.id.widget_dday, accentColor)
                setTextColor(R.id.widget_date, mutedColor)
            }
        }
    }
}
