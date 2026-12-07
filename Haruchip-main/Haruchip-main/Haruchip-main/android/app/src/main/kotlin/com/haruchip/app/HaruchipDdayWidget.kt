package com.haruchip.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** 홈 화면 2x2 — 대표 D-Day 1개 + 사용자가 고른 아이콘(또는 사진) + 배경 사진 (soyung.md §26) */
class HaruchipDdayWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val title = widgetData.getString(HaruchipWidgetKeys.TITLE, null)
        val date = widgetData.getString(HaruchipWidgetKeys.DATE, null)
        val icon = HaruchipWidgetSupport.decodeSampled(widgetData.getString(HaruchipWidgetKeys.ICON_PATH, null), 192)
        val photo = HaruchipWidgetSupport.decodeSampled(widgetData.getString(HaruchipWidgetKeys.PHOTO_PATH, null), 600)

        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.haruchip_widget_dday).apply {
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
                )
                if (title == null) {
                    setTextViewText(R.id.widget_title, context.getString(R.string.haruchip_widget_empty))
                    setTextViewText(R.id.widget_dday, "")
                } else {
                    setTextViewText(R.id.widget_title, title)
                    setTextViewText(R.id.widget_dday, HaruchipWidgetSupport.ddayLabel(date))
                }
                if (icon != null) {
                    setImageViewBitmap(R.id.widget_icon, icon)
                } else {
                    setImageViewResource(R.id.widget_icon, R.mipmap.ic_launcher)
                }
                if (photo != null) {
                    setImageViewBitmap(R.id.widget_photo, photo)
                    setViewVisibility(R.id.widget_photo, View.VISIBLE)
                    setViewVisibility(R.id.widget_scrim, View.VISIBLE)
                    setTextColor(R.id.widget_title, 0xFFFFFFFF.toInt())
                    setTextColor(R.id.widget_dday, 0xFFFFFFFF.toInt())
                } else {
                    setViewVisibility(R.id.widget_photo, View.GONE)
                    setViewVisibility(R.id.widget_scrim, View.GONE)
                    setTextColor(R.id.widget_title, 0xFF2B2320.toInt()) // AppColors.textPrimary
                    setTextColor(R.id.widget_dday, 0xFFFF7A59.toInt()) // AppColors.primary
                }
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
