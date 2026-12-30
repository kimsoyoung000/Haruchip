package com.haruchip.app

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.CheckBox
import android.widget.LinearLayout
import android.widget.RemoteViews
import android.widget.TextView
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider
import java.util.Calendar

/**
 * 위젯 ②: 오늘 일정 위젯 (2x2).
 * - 오늘 요일 + 큰 일자 + 오늘 일정 최대 3건 (시간 포함)
 * - 앱 기본 프리셋 또는 위젯별 '내 일정만 보기' 설정 반영
 */
class HaruchipTodayWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val validIds = HaruchipWidgetSupport.filterOwnedWidgetIds(
            context,
            appWidgetManager,
            HaruchipTodayWidget::class.java,
            appWidgetIds,
        )
        for (id in validIds) {
            updateSingleWidget(context, appWidgetManager, id, widgetData)
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        cleanupCalendarWidgetPrefs(context, appWidgetIds)
    }

    companion object {
        fun updateSingleWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            widgetData: SharedPreferences,
        ) {
            try {
                val perWidgetStyle = widgetData.getString(
                    HaruchipWidgetKeys.widgetStylePrefKey(appWidgetId),
                    null,
                )
                val style = HaruchipWidgetSupport.loadStyleForWidget(
                    widgetData = widgetData,
                    appWidgetId = appWidgetId,
                    sizeKey = HaruchipWidgetKeys.SIZE_2X2,
                    perWidgetStyleOverride = perWidgetStyle,
                )
                val now = Calendar.getInstance()
                val todayIso = HaruchipWidgetSupport.todayIso(now)
                val events = HaruchipWidgetSupport.loadCalendarEvents(
                    widgetData = widgetData,
                    appWidgetId = appWidgetId,
                    defaultMyEventsOnly = style.myEventsOnly,
                ).filter { it.occursOnIso(todayIso) }.take(3)

                val textColor = style.resolvedTextColor()
                val mutedColor = style.resolvedMutedColor()
                val accentColor = style.resolvedAccentColor()

                val views = RemoteViews(context.packageName, R.layout.haruchip_widget_today).apply {
                    HaruchipWidgetSupport.applyStyleBackground(
                        views = this,
                        style = style,
                        rootId = R.id.widget_root,
                        bgPhotoImageId = R.id.widget_bg_image,
                        scrimImageId = R.id.widget_bg_scrim,
                    )
                    HaruchipWidgetSupport.createLaunchPendingIntent(context)?.let { pending ->
                        setOnClickPendingIntent(R.id.widget_root, pending)
                    }

                    setTextViewText(R.id.widget_weekday, HaruchipWidgetSupport.todayWeekdayKo(now))
                    setTextColor(R.id.widget_weekday, mutedColor)
                    setTextViewText(R.id.widget_day_num, now.get(Calendar.DAY_OF_MONTH).toString())
                    setTextColor(R.id.widget_day_num, textColor)

                    setTextColor(R.id.widget_empty, mutedColor)
                    setViewVisibility(R.id.widget_empty, if (events.isEmpty()) View.VISIBLE else View.GONE)

                    val rowIds = intArrayOf(R.id.today_row0, R.id.today_row1, R.id.today_row2)
                    val dotIds = intArrayOf(R.id.today_row0_dot, R.id.today_row1_dot, R.id.today_row2_dot)
                    val titleIds = intArrayOf(R.id.today_row0_title, R.id.today_row1_title, R.id.today_row2_title)
                    val timeIds = intArrayOf(R.id.today_row0_time, R.id.today_row1_time, R.id.today_row2_time)

                    for (i in rowIds.indices) {
                        val ev = events.getOrNull(i)
                        if (ev == null) {
                            setViewVisibility(rowIds[i], View.GONE)
                        } else {
                            setViewVisibility(rowIds[i], View.VISIBLE)
                            val evColor = HaruchipWidgetSupport.parseColorSafe(ev.accentColorHex, accentColor)
                            HaruchipWidgetSupport.createDotBitmap(evColor)?.let {
                                setImageViewBitmap(dotIds[i], it)
                            }
                            setTextViewText(titleIds[i], ev.title)
                            setTextColor(titleIds[i], textColor)
                            if (!ev.timeLabel.isNullOrBlank()) {
                                setTextViewText(timeIds[i], ev.timeLabel)
                                setTextColor(timeIds[i], mutedColor)
                                setViewVisibility(timeIds[i], View.VISIBLE)
                            } else {
                                setViewVisibility(timeIds[i], View.GONE)
                            }
                        }
                    }
                }
                appWidgetManager.updateAppWidget(appWidgetId, views)
            } catch (_: Throwable) {
                try {
                    appWidgetManager.updateAppWidget(
                        appWidgetId,
                        RemoteViews(context.packageName, R.layout.haruchip_widget_today),
                    )
                } catch (_: Throwable) {
                }
            }
        }
    }
}

/**
 * 위젯 ③: 오늘 일정 + 미니 달력 위젯 (4x2).
 * - 좌측: 오늘 날짜 + 오늘 일정 최대 3건
 * - 우측: 이번 달 미니 달력 (Canvas 비트맵으로 RemoteViews 뷰 제한 없이 선명하게 렌더링)
 */
class HaruchipTodayMiniCalWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val validIds = HaruchipWidgetSupport.filterOwnedWidgetIds(
            context,
            appWidgetManager,
            HaruchipTodayMiniCalWidget::class.java,
            appWidgetIds,
        )
        for (id in validIds) {
            updateSingleWidget(context, appWidgetManager, id, widgetData)
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        cleanupCalendarWidgetPrefs(context, appWidgetIds)
    }

    companion object {
        fun updateSingleWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            widgetData: SharedPreferences,
        ) {
            try {
                val perWidgetStyle = widgetData.getString(
                    HaruchipWidgetKeys.widgetStylePrefKey(appWidgetId),
                    null,
                )
                val style = HaruchipWidgetSupport.loadStyleForWidget(
                    widgetData = widgetData,
                    appWidgetId = appWidgetId,
                    sizeKey = HaruchipWidgetKeys.SIZE_4X2,
                    perWidgetStyleOverride = perWidgetStyle,
                )
                val now = Calendar.getInstance()
                val todayIso = HaruchipWidgetSupport.todayIso(now)
                val allEvents = HaruchipWidgetSupport.loadCalendarEvents(
                    widgetData = widgetData,
                    appWidgetId = appWidgetId,
                    defaultMyEventsOnly = style.myEventsOnly,
                )
                val todayEvents = allEvents.filter { it.occursOnIso(todayIso) }.take(3)

                val textColor = style.resolvedTextColor()
                val mutedColor = style.resolvedMutedColor()
                val accentColor = style.resolvedAccentColor()

                val views = RemoteViews(context.packageName, R.layout.haruchip_widget_today_minical).apply {
                    HaruchipWidgetSupport.applyStyleBackground(
                        views = this,
                        style = style,
                        rootId = R.id.widget_root,
                        bgPhotoImageId = R.id.widget_bg_image,
                        scrimImageId = R.id.widget_bg_scrim,
                    )
                    HaruchipWidgetSupport.createLaunchPendingIntent(context)?.let { pending ->
                        setOnClickPendingIntent(R.id.widget_root, pending)
                    }

                    setTextViewText(R.id.widget_weekday, HaruchipWidgetSupport.todayWeekdayKo(now))
                    setTextColor(R.id.widget_weekday, mutedColor)
                    setTextViewText(R.id.widget_day_num, now.get(Calendar.DAY_OF_MONTH).toString())
                    setTextColor(R.id.widget_day_num, textColor)

                    setTextColor(R.id.widget_empty, mutedColor)
                    setViewVisibility(R.id.widget_empty, if (todayEvents.isEmpty()) View.VISIBLE else View.GONE)

                    val rowIds = intArrayOf(R.id.mini_row0, R.id.mini_row1, R.id.mini_row2)
                    val dotIds = intArrayOf(R.id.mini_row0_dot, R.id.mini_row1_dot, R.id.mini_row2_dot)
                    val titleIds = intArrayOf(R.id.mini_row0_title, R.id.mini_row1_title, R.id.mini_row2_title)
                    val timeIds = intArrayOf(R.id.mini_row0_time, R.id.mini_row1_time, R.id.mini_row2_time)

                    for (i in rowIds.indices) {
                        val ev = todayEvents.getOrNull(i)
                        if (ev == null) {
                            setViewVisibility(rowIds[i], View.GONE)
                        } else {
                            setViewVisibility(rowIds[i], View.VISIBLE)
                            val evColor = HaruchipWidgetSupport.parseColorSafe(ev.accentColorHex, accentColor)
                            HaruchipWidgetSupport.createDotBitmap(evColor)?.let {
                                setImageViewBitmap(dotIds[i], it)
                            }
                            setTextViewText(titleIds[i], ev.title)
                            setTextColor(titleIds[i], textColor)
                            if (!ev.timeLabel.isNullOrBlank()) {
                                setTextViewText(timeIds[i], ev.timeLabel)
                                setTextColor(timeIds[i], mutedColor)
                                setViewVisibility(timeIds[i], View.VISIBLE)
                            } else {
                                setViewVisibility(timeIds[i], View.GONE)
                            }
                        }
                    }

                    val miniCalBmp = HaruchipWidgetSupport.renderMiniMonthBitmap(now, allEvents, style)
                    if (miniCalBmp != null) {
                        setImageViewBitmap(R.id.widget_minical_image, miniCalBmp)
                        setViewVisibility(R.id.widget_minical_image, View.VISIBLE)
                    } else {
                        setViewVisibility(R.id.widget_minical_image, View.GONE)
                    }
                }
                appWidgetManager.updateAppWidget(appWidgetId, views)
            } catch (_: Throwable) {
                try {
                    appWidgetManager.updateAppWidget(
                        appWidgetId,
                        RemoteViews(context.packageName, R.layout.haruchip_widget_today_minical),
                    )
                } catch (_: Throwable) {
                }
            }
        }
    }
}

/**
 * 위젯 ④: 이번 주 캘린더 위젯 (4x2).
 */
class HaruchipWeekWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val validIds = HaruchipWidgetSupport.filterOwnedWidgetIds(
            context,
            appWidgetManager,
            HaruchipWeekWidget::class.java,
            appWidgetIds,
        )
        for (id in validIds) {
            updateSingleWidget(context, appWidgetManager, id, widgetData)
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        cleanupCalendarWidgetPrefs(context, appWidgetIds)
    }

    companion object {
        fun updateSingleWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            widgetData: SharedPreferences,
        ) {
            try {
                val perWidgetStyle = widgetData.getString(
                    HaruchipWidgetKeys.widgetStylePrefKey(appWidgetId),
                    null,
                )
                val style = HaruchipWidgetSupport.loadStyleForWidget(
                    widgetData = widgetData,
                    appWidgetId = appWidgetId,
                    sizeKey = HaruchipWidgetKeys.SIZE_4X2,
                    perWidgetStyleOverride = perWidgetStyle,
                )
                val now = Calendar.getInstance()
                val events = HaruchipWidgetSupport.loadCalendarEvents(
                    widgetData = widgetData,
                    appWidgetId = appWidgetId,
                    defaultMyEventsOnly = style.myEventsOnly,
                )
                val textColor = style.resolvedTextColor()
                val mutedColor = style.resolvedMutedColor()

                val views = RemoteViews(context.packageName, R.layout.haruchip_widget_calendar_canvas).apply {
                    HaruchipWidgetSupport.applyStyleBackground(
                        views = this,
                        style = style,
                        rootId = R.id.widget_root,
                        bgPhotoImageId = R.id.widget_bg_image,
                        scrimImageId = R.id.widget_bg_scrim,
                    )
                    HaruchipWidgetSupport.createLaunchPendingIntent(context)?.let { pending ->
                        setOnClickPendingIntent(R.id.widget_root, pending)
                    }

                    val header = "${now.get(Calendar.YEAR)}년 ${now.get(Calendar.MONTH) + 1}월 · 이번 주"
                    setTextViewText(R.id.widget_cal_header, header)
                    setTextColor(R.id.widget_cal_header, textColor)
                    setTextViewText(R.id.widget_cal_brand, "하루칩")
                    setTextColor(R.id.widget_cal_brand, mutedColor)

                    val bmp = HaruchipWidgetSupport.renderWeekStripBitmap(now, events, style)
                    if (bmp != null) {
                        setImageViewBitmap(R.id.widget_cal_canvas, bmp)
                        setViewVisibility(R.id.widget_cal_canvas, View.VISIBLE)
                        setViewVisibility(R.id.widget_cal_fallback, View.GONE)
                    } else {
                        setViewVisibility(R.id.widget_cal_canvas, View.GONE)
                        setTextViewText(R.id.widget_cal_fallback, "이번 주 일정을 불러오는 중이에요")
                        setTextColor(R.id.widget_cal_fallback, mutedColor)
                        setViewVisibility(R.id.widget_cal_fallback, View.VISIBLE)
                    }
                }
                appWidgetManager.updateAppWidget(appWidgetId, views)
            } catch (_: Throwable) {
                try {
                    appWidgetManager.updateAppWidget(
                        appWidgetId,
                        RemoteViews(context.packageName, R.layout.haruchip_widget_calendar_canvas),
                    )
                } catch (_: Throwable) {
                }
            }
        }
    }
}

/**
 * 위젯 ⑤: 이번 달 캘린더 위젯 (4x4).
 */
class HaruchipMonthWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val validIds = HaruchipWidgetSupport.filterOwnedWidgetIds(
            context,
            appWidgetManager,
            HaruchipMonthWidget::class.java,
            appWidgetIds,
        )
        for (id in validIds) {
            updateSingleWidget(context, appWidgetManager, id, widgetData)
        }
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        cleanupCalendarWidgetPrefs(context, appWidgetIds)
    }

    companion object {
        fun updateSingleWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            widgetData: SharedPreferences,
        ) {
            try {
                val perWidgetStyle = widgetData.getString(
                    HaruchipWidgetKeys.widgetStylePrefKey(appWidgetId),
                    null,
                )
                val style = HaruchipWidgetSupport.loadStyleForWidget(
                    widgetData = widgetData,
                    appWidgetId = appWidgetId,
                    sizeKey = HaruchipWidgetKeys.SIZE_4X2,
                    perWidgetStyleOverride = perWidgetStyle,
                )
                val now = Calendar.getInstance()
                val events = HaruchipWidgetSupport.loadCalendarEvents(
                    widgetData = widgetData,
                    appWidgetId = appWidgetId,
                    defaultMyEventsOnly = style.myEventsOnly,
                )
                val textColor = style.resolvedTextColor()
                val mutedColor = style.resolvedMutedColor()

                val views = RemoteViews(context.packageName, R.layout.haruchip_widget_calendar_canvas).apply {
                    HaruchipWidgetSupport.applyStyleBackground(
                        views = this,
                        style = style,
                        rootId = R.id.widget_root,
                        bgPhotoImageId = R.id.widget_bg_image,
                        scrimImageId = R.id.widget_bg_scrim,
                    )
                    HaruchipWidgetSupport.createLaunchPendingIntent(context)?.let { pending ->
                        setOnClickPendingIntent(R.id.widget_root, pending)
                    }

                    val header = "${now.get(Calendar.YEAR)}년 ${now.get(Calendar.MONTH) + 1}월"
                    setTextViewText(R.id.widget_cal_header, header)
                    setTextColor(R.id.widget_cal_header, textColor)
                    setTextViewText(R.id.widget_cal_brand, "하루칩")
                    setTextColor(R.id.widget_cal_brand, mutedColor)

                    val bmp = HaruchipWidgetSupport.renderFullMonthBitmap(now, events, style)
                    if (bmp != null) {
                        setImageViewBitmap(R.id.widget_cal_canvas, bmp)
                        setViewVisibility(R.id.widget_cal_canvas, View.VISIBLE)
                        setViewVisibility(R.id.widget_cal_fallback, View.GONE)
                    } else {
                        setViewVisibility(R.id.widget_cal_canvas, View.GONE)
                        setTextViewText(R.id.widget_cal_fallback, "이번 달 일정을 불러오는 중이에요")
                        setTextColor(R.id.widget_cal_fallback, mutedColor)
                        setViewVisibility(R.id.widget_cal_fallback, View.VISIBLE)
                    }
                }
                appWidgetManager.updateAppWidget(appWidgetId, views)
            } catch (_: Throwable) {
                try {
                    appWidgetManager.updateAppWidget(
                        appWidgetId,
                        RemoteViews(context.packageName, R.layout.haruchip_widget_calendar_canvas),
                    )
                } catch (_: Throwable) {
                }
            }
        }
    }
}

/**
 * 위젯 ⑥: 더데이비포 스타일 잠금화면 · 미니 디데이 위젯 (2x1 · 4x1 · keyguard).
 *
 * - 3줄 미니멀 레이아웃: [아이콘] 제목 / 큰 숫자 D-Day(또는 N일) / YYYY.MM.DD(요일)
 * - 위젯별 고유 D-Day(`widgetPinnedItemPrefKey`) 및 배경(`앱 설정 유지 | 화이트 | 투명`) 독립 지원
 */
class HaruchipLockSummaryWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val validIds = HaruchipWidgetSupport.filterOwnedWidgetIds(
            context,
            appWidgetManager,
            HaruchipLockSummaryWidget::class.java,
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
                val sizeKey = HaruchipWidgetSupport.resolveWidgetSizeKey(
                    appWidgetManager = appWidgetManager,
                    appWidgetId = appWidgetId,
                    providerClassName = HaruchipLockSummaryWidget::class.java.name,
                    fallbackSizeKey = HaruchipWidgetKeys.SIZE_2X1,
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
                val pinnedObj = HaruchipWidgetSupport.loadPinnedPayloadForWidget(
                    widgetData = widgetData,
                    appWidgetId = appWidgetId,
                    sizeKey = sizeKey,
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

                // 앱·네이티브 어디에서도 스타일을 저장한 적이 없는 최초 기본 상태일 때만 반투명 글래스 기본값을 사용
                val hasExplicitStyle = perWidgetStyle != null ||
                    widgetData.contains(HaruchipWidgetKeys.styleConfigKeyForInstance(appWidgetId)) ||
                    widgetData.contains(HaruchipWidgetKeys.styleConfigKeyForSize(sizeKey)) ||
                    widgetData.contains(HaruchipWidgetKeys.WIDGET_STYLE_CONFIG)
                val effectiveBase = if (!hasExplicitStyle &&
                    baseStyle.themePreset == HaruchipWidgetKeys.STYLE_WHITE &&
                    baseStyle.opacity >= 0.99f
                ) {
                    baseStyle.copy(themePreset = HaruchipWidgetKeys.STYLE_GLASS, opacity = 0.78f)
                } else {
                    baseStyle
                }
                val style = if (perWidgetItem != null && !perWidgetItem.categoryBgColorHex.isNullOrBlank()) {
                    effectiveBase.copy(categoryBackgroundColorHex = perWidgetItem.categoryBgColorHex)
                } else {
                    effectiveBase
                }

                val payloadCustomTitle = pinnedObj?.optString("customTitle", "")?.trim()?.ifBlank { null }
                val useCustomTitle = perWidgetItem == null || perWidgetItem.id == pinnedItem?.id
                val title = (if (useCustomTitle) (style.customTitle ?: payloadCustomTitle) else null)
                    ?: item?.title
                    ?: widgetData.getString(HaruchipWidgetKeys.TITLE, null)
                    ?: context.getString(R.string.haruchip_widget_preview_title)

                val dday = when {
                    item != null -> HaruchipWidgetSupport.ddayLabel(
                        isoDate = item.targetDateIso,
                        isCountUp = item.isCountUp,
                        fallbackText = item.ddayText,
                    )
                    else -> HaruchipWidgetSupport.ddayLabel(
                        widgetData.getString(HaruchipWidgetKeys.DATE, null),
                    )
                }

                val icon = HaruchipWidgetSupport.resolveWidgetIconBitmap(
                    widgetData = widgetData,
                    item = item,
                    isPerWidgetItem = perWidgetItem != null,
                )

                val textColor = style.resolvedTextColor()
                val mutedColor = style.resolvedMutedColor()
                val accentColor = style.resolvedAccentColor(item?.accentColorHex)

                val views = RemoteViews(context.packageName, R.layout.haruchip_widget_lock_summary).apply {
                    HaruchipWidgetSupport.applyStyleBackground(
                        views = this,
                        style = style,
                        rootId = R.id.widget_root,
                        bgPhotoImageId = R.id.widget_bg_image,
                        scrimImageId = R.id.widget_bg_scrim,
                    )
                    HaruchipWidgetSupport.createLaunchPendingIntent(context)?.let { pending ->
                        setOnClickPendingIntent(R.id.widget_root, pending)
                    }
                    try {
                        if (icon != null) {
                            setImageViewBitmap(R.id.lock_icon, icon)
                        } else {
                            setImageViewResource(R.id.lock_icon, R.drawable.ic_haruchip_widget_mark)
                        }
                    } catch (_: Throwable) {
                        setImageViewResource(R.id.lock_icon, R.drawable.ic_haruchip_widget_mark)
                    }
                    setTextViewText(R.id.lock_title, title)
                    setTextColor(R.id.lock_title, textColor)
                    setTextViewText(R.id.lock_dday, dday.ifBlank { "D-Day" })
                    setTextColor(R.id.lock_dday, accentColor)
                    val targetIso = item?.targetDateIso?.ifBlank { null }
                        ?: widgetData.getString(HaruchipWidgetKeys.DATE, null)
                    val targetDateLabel = HaruchipWidgetSupport.formatDotDateWithWeekday(targetIso)
                    if (style.showDate && targetDateLabel.isNotBlank()) {
                        setTextViewText(R.id.lock_date, targetDateLabel)
                        setTextColor(R.id.lock_date, mutedColor)
                        setViewVisibility(R.id.lock_date, View.VISIBLE)
                    } else {
                        setViewVisibility(R.id.lock_date, View.GONE)
                    }
                }
                appWidgetManager.updateAppWidget(appWidgetId, views)
            } catch (_: Throwable) {
                try {
                    appWidgetManager.updateAppWidget(
                        appWidgetId,
                        RemoteViews(context.packageName, R.layout.haruchip_widget_lock_summary),
                    )
                } catch (_: Throwable) {
                }
            }
        }
    }
}

/**
 * 캘린더 계열 위젯(오늘 일정 / 미니 달력 / 이번 주 / 이번 달) 편집 시
 * 위젯별 '내 일정만 보기' 토글을 설정할 수 있는 경량 Configure Activity.
 */
class HaruchipCalendarConfigureActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)

        val appWidgetId = intent?.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID
        if (!HaruchipWidgetSupport.isOwnedWidgetId(this, appWidgetId)) {
            finish()
            return
        }

        try {
            val prefs = HomeWidgetPlugin.getData(this)
            val appWidgetManager = AppWidgetManager.getInstance(this)
            val widgetSizeKey = HaruchipWidgetSupport.resolveWidgetSizeKey(
                appWidgetManager = appWidgetManager,
                appWidgetId = appWidgetId,
                fallbackSizeKey = HaruchipWidgetKeys.SIZE_4X2,
            )
            val appStyle = HaruchipWidgetSupport.loadStyleForWidget(
                widgetData = prefs,
                appWidgetId = appWidgetId,
                sizeKey = widgetSizeKey,
                perWidgetStyleOverride = null,
            )
            val prefKey = HaruchipWidgetKeys.widgetMyEventsOnlyPrefKey(appWidgetId)
            val stylePrefKey = HaruchipWidgetKeys.widgetStylePrefKey(appWidgetId)
            val initialMyOnly = prefs.getBoolean(prefKey, appStyle.myEventsOnly)
            var selectedStyleOverride = prefs.getString(stylePrefKey, null)?.ifBlank { null }

            val root = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                fitsSystemWindows = true
                setBackgroundColor(0xFFF7F8FA.toInt())
            }
            HaruchipWidgetSupport.applySystemBarInsetsPadding(
                view = root,
                baseLeftDp = 20,
                baseTopDp = 24,
                baseRightDp = 20,
                baseBottomDp = 24,
            )

            val card = LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(44, 44, 44, 44)
                background = GradientDrawable().apply {
                    shape = GradientDrawable.RECTANGLE
                    cornerRadius = 36f
                    setColor(Color.WHITE)
                    setStroke(2, 0xFFE5E8EB.toInt())
                }
            }

            val titleTv = TextView(this).apply {
                text = "캘린더 위젯 표시 설정"
                textSize = 18f
                setTextColor(0xFF191F28.toInt())
            }
            val descTv = TextView(this).apply {
                text = "공유 모임·커플 일정을 제외하고 내 개인 일정만 표시할지, 배경 스타일을 이 위젯에만 따로 적용할지 고를 수 있어요."
                textSize = 13f
                setTextColor(0xFF6B7684.toInt())
                setPadding(0, 12, 0, 20)
            }
            val checkBox = CheckBox(this).apply {
                text = "내 일정만 보기"
                textSize = 15f
                setTextColor(0xFF191F28.toInt())
                isChecked = initialMyOnly
                setPadding(12, 16, 12, 16)
            }

            val styleLabel = TextView(this).apply {
                text = "배경 스타일 (현재 앱 설정: ${HaruchipWidgetSupport.describeStyle(appStyle)})"
                textSize = 12.5f
                setTextColor(0xFF4E5968.toInt())
                setPadding(0, 16, 0, 12)
            }
            val styleRow = LinearLayout(this).apply {
                orientation = LinearLayout.HORIZONTAL
            }
            fun makeStyleBtn(label: String): TextView = TextView(this).apply {
                text = label
                textSize = 12.5f
                gravity = Gravity.CENTER
                setPadding(12, 22, 12, 22)
                layoutParams = LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f).apply {
                    marginEnd = 10
                }
            }
            val appBtn = makeStyleBtn("앱 설정 유지")
            val whiteBtn = makeStyleBtn("화이트")
            val glassBtn = makeStyleBtn("투명").apply {
                (layoutParams as LinearLayout.LayoutParams).marginEnd = 0
            }
            fun refreshStylePills() {
                fun paint(v: TextView, selected: Boolean, bg: Int) {
                    v.background = GradientDrawable().apply {
                        shape = GradientDrawable.RECTANGLE
                        cornerRadius = 22f
                        setColor(bg)
                        setStroke(
                            if (selected) 5 else 2,
                            if (selected) 0xFF1E293B.toInt() else 0xFFE5E8EB.toInt(),
                        )
                    }
                    v.setTextColor(if (selected) 0xFF191F28.toInt() else 0xFF6B7684.toInt())
                }
                paint(appBtn, selectedStyleOverride == null, 0xFFFFF8E1.toInt())
                paint(whiteBtn, selectedStyleOverride == HaruchipWidgetKeys.STYLE_WHITE, Color.WHITE)
                paint(glassBtn, selectedStyleOverride == HaruchipWidgetKeys.STYLE_GLASS, 0x80FFFFFF.toInt())
            }
            appBtn.setOnClickListener {
                selectedStyleOverride = null
                refreshStylePills()
            }
            whiteBtn.setOnClickListener {
                selectedStyleOverride = HaruchipWidgetKeys.STYLE_WHITE
                refreshStylePills()
            }
            glassBtn.setOnClickListener {
                selectedStyleOverride = HaruchipWidgetKeys.STYLE_GLASS
                refreshStylePills()
            }
            refreshStylePills()
            styleRow.addView(appBtn)
            styleRow.addView(whiteBtn)
            styleRow.addView(glassBtn)

            val studioBtn = Button(this).apply {
                text = "앱에서 더 꾸미기"
                setTextColor(0xFF3A2E1A.toInt())
                gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                ).apply { topMargin = 28 }
                background = GradientDrawable().apply {
                    shape = GradientDrawable.RECTANGLE
                    cornerRadius = 24f
                    setColor(0xFFFFE699.toInt())
                    setStroke(2, 0xFFE8C468.toInt())
                }
                setOnClickListener {
                    try {
                        val info = appWidgetManager.getAppWidgetInfo(appWidgetId)
                        when (info?.provider?.className) {
                            HaruchipTodayWidget::class.java.name ->
                                HaruchipTodayWidget.updateSingleWidget(this@HaruchipCalendarConfigureActivity, appWidgetManager, appWidgetId, prefs)
                            HaruchipTodayMiniCalWidget::class.java.name ->
                                HaruchipTodayMiniCalWidget.updateSingleWidget(this@HaruchipCalendarConfigureActivity, appWidgetManager, appWidgetId, prefs)
                            HaruchipWeekWidget::class.java.name ->
                                HaruchipWeekWidget.updateSingleWidget(this@HaruchipCalendarConfigureActivity, appWidgetManager, appWidgetId, prefs)
                            HaruchipMonthWidget::class.java.name ->
                                HaruchipMonthWidget.updateSingleWidget(this@HaruchipCalendarConfigureActivity, appWidgetManager, appWidgetId, prefs)
                        }
                        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId))
                        startActivity(
                            HaruchipWidgetSupport.createWidgetStudioIntent(
                                context = this@HaruchipCalendarConfigureActivity,
                                appWidgetId = appWidgetId,
                                sizeKey = widgetSizeKey,
                            ),
                        )
                        finish()
                    } catch (_: Throwable) {
                    }
                }
            }

            val saveBtn = Button(this).apply {
                text = "저장하고 위젯 적용"
                setTextColor(Color.WHITE)
                gravity = Gravity.CENTER
                layoutParams = LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.MATCH_PARENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                ).apply { topMargin = 16 }
                background = GradientDrawable().apply {
                    shape = GradientDrawable.RECTANGLE
                    cornerRadius = 24f
                    setColor(0xFF1E293B.toInt())
                }
                setOnClickListener {
                    try {
                        val editor = prefs.edit().putBoolean(prefKey, checkBox.isChecked)
                        if (selectedStyleOverride == null) {
                            editor.remove(stylePrefKey)
                        } else {
                            editor.putString(stylePrefKey, selectedStyleOverride)
                        }
                        editor.commit()
                        val mgr = AppWidgetManager.getInstance(this@HaruchipCalendarConfigureActivity)
                        val info = mgr.getAppWidgetInfo(appWidgetId)
                        when (info?.provider?.className) {
                            HaruchipTodayWidget::class.java.name ->
                                HaruchipTodayWidget.updateSingleWidget(this@HaruchipCalendarConfigureActivity, mgr, appWidgetId, prefs)
                            HaruchipTodayMiniCalWidget::class.java.name ->
                                HaruchipTodayMiniCalWidget.updateSingleWidget(this@HaruchipCalendarConfigureActivity, mgr, appWidgetId, prefs)
                            HaruchipWeekWidget::class.java.name ->
                                HaruchipWeekWidget.updateSingleWidget(this@HaruchipCalendarConfigureActivity, mgr, appWidgetId, prefs)
                            HaruchipMonthWidget::class.java.name ->
                                HaruchipMonthWidget.updateSingleWidget(this@HaruchipCalendarConfigureActivity, mgr, appWidgetId, prefs)
                        }
                    } catch (_: Throwable) {
                    }
                    setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId))
                    finish()
                }
            }

            card.addView(titleTv)
            card.addView(descTv)
            card.addView(checkBox)
            card.addView(styleLabel)
            card.addView(styleRow)
            card.addView(studioBtn)
            card.addView(saveBtn)
            root.addView(card)
            setContentView(root)
        } catch (_: Throwable) {
            finish()
        }
    }
}

private fun cleanupCalendarWidgetPrefs(context: Context, appWidgetIds: IntArray) {
    try {
        val prefs = HomeWidgetPlugin.getData(context)
        val editor = prefs.edit()
        for (id in appWidgetIds) {
            editor.remove(HaruchipWidgetKeys.widgetMyEventsOnlyPrefKey(id))
            editor.remove(HaruchipWidgetKeys.widgetStylePrefKey(id))
            editor.remove(HaruchipWidgetKeys.styleConfigKeyForInstance(id))
            editor.remove(HaruchipWidgetKeys.pinnedPayloadKeyForInstance(id))
        }
        editor.apply()
    } catch (_: Throwable) {
    }
}
