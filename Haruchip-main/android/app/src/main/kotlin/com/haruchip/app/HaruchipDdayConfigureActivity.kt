package com.haruchip.app

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.ImageView
import android.widget.ListView
import android.widget.TextView
import es.antonborri.home_widget.HomeWidgetPlugin

/**
 * 고정 D-Day 위젯 추가·편집 시 실행되는 위젯별 D-Day 선택 설정 화면 (`AppWidgetConfigureActivity`).
 *
 * - 2가지 카드 스타일(순백 화이트 / 투명 유리) 선택 지원
 * - 항목 선택 시 SharedPreferences 저장 후 `AppWidgetManager.updateAppWidget` 즉시 호출,
 *   `RESULT_OK` + `EXTRA_APPWIDGET_ID` 반환 후 `finish()`.
 */
class HaruchipDdayConfigureActivity : Activity() {

    private var appWidgetId: Int = AppWidgetManager.INVALID_APPWIDGET_ID
    private var selectedStyle: String? = null // null = 앱 기본 테마 따르기

    private data class ChoiceRow(
        val itemId: String?, // null = 앱 기본 설정 따르기 (자동)
        val categoryLabel: String,
        val title: String,
        val dateLabel: String,
        val ddayLabel: String,
        val dotColor: Int,
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 사용자가 선택하지 않고 뒤로 나가면 위젯 추가 취소
        setResult(RESULT_CANCELED)

        appWidgetId = intent?.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID

        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        try {
            setContentView(R.layout.haruchip_widget_configure)

            val prefs = HomeWidgetPlugin.getData(this)
            val appTheme = HaruchipWidgetSupport.parseTheme(
                HaruchipWidgetSupport.parseJsonObjectSafe(
                    prefs.getString(HaruchipWidgetKeys.WIDGET_THEME_CONFIG, null),
                ),
            )
            val existingStyle = prefs.getString(
                HaruchipWidgetKeys.widgetStylePrefKey(appWidgetId),
                null,
            )
            selectedStyle = existingStyle
            var isGlassSelected = when (existingStyle) {
                HaruchipWidgetKeys.STYLE_GLASS -> true
                HaruchipWidgetKeys.STYLE_WHITE -> false
                else -> appTheme.isGlass
            }

            val whiteBtn = findViewById<TextView>(R.id.style_option_white)
            val glassBtn = findViewById<TextView>(R.id.style_option_glass)

            fun updateStyleButtons() {
                whiteBtn.background = GradientDrawable().apply {
                    shape = GradientDrawable.RECTANGLE
                    cornerRadius = 32f
                    setColor(0xFFFFFFFF.toInt())
                    setStroke(
                        if (!isGlassSelected) 5 else 2,
                        if (!isGlassSelected) 0xFF1E293B.toInt() else 0xFFE5E8EB.toInt(),
                    )
                }
                whiteBtn.setTextColor(
                    if (!isGlassSelected) 0xFF191F28.toInt() else 0xFF6B7684.toInt(),
                )

                glassBtn.background = GradientDrawable().apply {
                    shape = GradientDrawable.RECTANGLE
                    cornerRadius = 32f
                    setColor(0x80FFFFFF.toInt())
                    setStroke(
                        if (isGlassSelected) 5 else 2,
                        if (isGlassSelected) 0xFF1E293B.toInt() else 0xFFD1D5DB.toInt(),
                    )
                }
                glassBtn.setTextColor(
                    if (isGlassSelected) 0xFF191F28.toInt() else 0xFF6B7684.toInt(),
                )
            }

            updateStyleButtons()

            whiteBtn.setOnClickListener {
                isGlassSelected = false
                selectedStyle = HaruchipWidgetKeys.STYLE_WHITE
                updateStyleButtons()
            }
            glassBtn.setOnClickListener {
                isGlassSelected = true
                selectedStyle = HaruchipWidgetKeys.STYLE_GLASS
                updateStyleButtons()
            }

            val allDdays = HaruchipWidgetSupport.parseAllDdays(
                prefs.getString(HaruchipWidgetKeys.ALL_DDAYS_PAYLOAD, null),
            )

            val rows = mutableListOf(
                ChoiceRow(
                    itemId = null,
                    categoryLabel = "자동 연동",
                    title = getString(R.string.haruchip_widget_configure_auto),
                    dateLabel = "앱 내 위젯 설정과 동기화",
                    ddayLabel = "자동",
                    dotColor = 0xFF1E293B.toInt(),
                ),
            )

            for (item in allDdays) {
                rows.add(
                    ChoiceRow(
                        itemId = item.id,
                        categoryLabel = item.categoryName,
                        title = item.title,
                        dateLabel = HaruchipWidgetSupport.formatDotDate(item.targetDateIso),
                        ddayLabel = HaruchipWidgetSupport.ddayLabel(
                            isoDate = item.targetDateIso,
                            isCountUp = item.isCountUp,
                            fallbackText = item.ddayText,
                        ),
                        dotColor = HaruchipWidgetSupport.parseColorSafe(
                            item.accentColorHex,
                            0xFF1E293B.toInt(),
                        ),
                    ),
                )
            }

            val emptyView = findViewById<TextView>(R.id.configure_empty)
            val listView = findViewById<ListView>(R.id.configure_list)
            emptyView.visibility = if (allDdays.isEmpty()) View.VISIBLE else View.GONE

            listView.adapter = object : BaseAdapter() {
                override fun getCount(): Int = rows.size
                override fun getItem(position: Int): ChoiceRow = rows[position]
                override fun getItemId(position: Int): Long = position.toLong()

                override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
                    val view = convertView ?: LayoutInflater.from(this@HaruchipDdayConfigureActivity)
                        .inflate(R.layout.haruchip_widget_configure_item, parent, false)
                    val row = rows[position]

                    val dotView = view.findViewById<ImageView>(R.id.item_dot)
                    val dotBmp = HaruchipWidgetSupport.createDotBitmap(row.dotColor)
                    if (dotBmp != null) {
                        dotView.setImageBitmap(dotBmp)
                    } else {
                        dotView.setImageResource(R.drawable.haruchip_widget_dot)
                    }

                    view.findViewById<TextView>(R.id.item_category).text = row.categoryLabel
                    view.findViewById<TextView>(R.id.item_title).text = row.title
                    view.findViewById<TextView>(R.id.item_date).text = row.dateLabel
                    val ddayTv = view.findViewById<TextView>(R.id.item_dday)
                    ddayTv.text = row.ddayLabel
                    ddayTv.setTextColor(row.dotColor)
                    return view
                }
            }

            listView.setOnItemClickListener { _, _, position, _ ->
                try {
                    val selected = rows[position]
                    val itemPrefKey = HaruchipWidgetKeys.widgetPinnedItemPrefKey(appWidgetId)
                    val stylePrefKey = HaruchipWidgetKeys.widgetStylePrefKey(appWidgetId)
                    val editor = prefs.edit()
                    if (selected.itemId == null) {
                        editor.remove(itemPrefKey)
                    } else {
                        editor.putString(itemPrefKey, selected.itemId)
                    }
                    if (selectedStyle != null) {
                        editor.putString(stylePrefKey, selectedStyle)
                    }
                    editor.commit()

                    val appWidgetManager = AppWidgetManager.getInstance(this)
                    val views = HaruchipDdayWidget.buildRemoteViews(this, appWidgetId, prefs)
                    appWidgetManager.updateAppWidget(appWidgetId, views)
                } catch (_: Throwable) {
                    try {
                        val appWidgetManager = AppWidgetManager.getInstance(this)
                        HaruchipDdayWidget.updateSingleWidget(this, appWidgetManager, appWidgetId, prefs)
                    } catch (_: Throwable) {
                    }
                }

                val resultValue = Intent().apply {
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                }
                setResult(RESULT_OK, resultValue)
                finish()
            }
        } catch (_: Throwable) {
            finish()
        }
    }
}
