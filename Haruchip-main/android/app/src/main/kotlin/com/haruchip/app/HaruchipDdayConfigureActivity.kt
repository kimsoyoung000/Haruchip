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
import android.widget.LinearLayout
import android.widget.ListView
import android.widget.Switch
import android.widget.TextView
import es.antonborri.home_widget.HomeWidgetPlugin

/**
 * 홈·잠금화면 디데이 위젯 설정 화면 (`AppWidgetConfigureActivity`).
 *
 * - 1순위(기본값): `[앱에서 꾸민 스타일 그대로 가져오기]` ON — 앱 시뮬레이터의 배경색·사진·카테고리 테마·투명도·글자색을 100% 그대로 반영
 * - 2순위(더데이비포 스타일 간결 선택): `디데이 선택` 1행 피커 탭 시 깔끔한 D-Day 리스트 표시 + 배경(`앱 설정 유지 | 화이트 | 투명`) 간편 전환
 * - 하단 `앱에서 더 꾸미기` 버튼 탭 시 앱 내 `모바일 위젯 시뮬레이터` 화면으로 딥링크 이동
 */
class HaruchipDdayConfigureActivity : Activity() {

    private var appWidgetId: Int = AppWidgetManager.INVALID_APPWIDGET_ID
    private var selectedItemId: String? = null // null = 앱 설정 자동 연동
    private var selectedStyleOverride: String? = null // null = 앱 설정 유지
    private var isPickerExpanded: Boolean = false

    private data class ChoiceRow(
        val itemId: String?, // null = 앱 기본 설정 자동 연동
        val categoryId: String?,
        val categoryLabel: String,
        val title: String,
        val dateLabel: String,
        val ddayLabel: String,
        val dotColor: Int,
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)

        appWidgetId = intent?.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID

        if (!HaruchipWidgetSupport.isOwnedWidgetId(this, appWidgetId)) {
            finish()
            return
        }

        try {
            setContentView(R.layout.haruchip_widget_configure)
            // Android 15/16 Edge-to-Edge 환경에서 하단 저장 버튼이 네비게이션 바에 가려지지 않게 인셋 패딩 적용
            findViewById<View>(R.id.configure_root)?.let { rootView ->
                HaruchipWidgetSupport.applySystemBarInsetsPadding(
                    view = rootView,
                    baseLeftDp = 20,
                    baseTopDp = 20,
                    baseRightDp = 20,
                    baseBottomDp = 20,
                )
            }

            val prefs = HomeWidgetPlugin.getData(this)
            val appWidgetManager = AppWidgetManager.getInstance(this)
            val widgetSizeKey = HaruchipWidgetSupport.resolveWidgetSizeKey(
                appWidgetManager = appWidgetManager,
                appWidgetId = appWidgetId,
                fallbackSizeKey = HaruchipWidgetKeys.SIZE_2X1,
            )
            val appStyle = HaruchipWidgetSupport.loadStyleForWidget(
                widgetData = prefs,
                appWidgetId = appWidgetId,
                sizeKey = widgetSizeKey,
                perWidgetStyleOverride = null,
            )
            val existingItemId = prefs.getString(
                HaruchipWidgetKeys.widgetPinnedItemPrefKey(appWidgetId),
                null,
            )
            val existingStyle = prefs.getString(
                HaruchipWidgetKeys.widgetStylePrefKey(appWidgetId),
                null,
            )

            selectedItemId = existingItemId?.ifBlank { null }
            selectedStyleOverride = existingStyle?.ifBlank { null }

            val allDdays = HaruchipWidgetSupport.parseAllDdays(
                prefs.getString(HaruchipWidgetKeys.ALL_DDAYS_PAYLOAD, null),
            )

            val rows = mutableListOf(
                ChoiceRow(
                    itemId = null,
                    categoryId = null,
                    categoryLabel = "자동 연동",
                    title = getString(R.string.haruchip_widget_configure_auto),
                    dateLabel = "앱 시뮬레이터에서 고른 D-Day 자동 반영",
                    ddayLabel = "자동",
                    dotColor = 0xFF1E293B.toInt(),
                ),
            )

            for (item in allDdays) {
                rows.add(
                    ChoiceRow(
                        itemId = item.id,
                        categoryId = item.categoryId,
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

            val closeBtn = findViewById<TextView>(R.id.configure_close_btn)
            val styleSummaryTv = findViewById<TextView>(R.id.app_style_summary)
            val useAppStyleSwitch = findViewById<Switch>(R.id.switch_use_app_style)
            val pickerRow = findViewById<LinearLayout>(R.id.dday_picker_row)
            val selectedValueTv = findViewById<TextView>(R.id.dday_selected_value)
            val appStyleBtn = findViewById<TextView>(R.id.style_option_app)
            val whiteBtn = findViewById<TextView>(R.id.style_option_white)
            val glassBtn = findViewById<TextView>(R.id.style_option_glass)
            val emptyView = findViewById<TextView>(R.id.configure_empty)
            val listView = findViewById<ListView>(R.id.configure_list)
            val spacer = findViewById<View>(R.id.configure_spacer)
            val openStudioBtn = findViewById<TextView>(R.id.btn_open_studio)
            val applyBtn = findViewById<TextView>(R.id.btn_apply_widget)

            closeBtn.background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(0xFFE5E8EB.toInt())
            }
            closeBtn.setOnClickListener { finish() }

            val sizeLabel = HaruchipWidgetKeys.sizeDisplayLabel(widgetSizeKey)
            styleSummaryTv.text = "현재 앱 설정 ($sizeLabel): ${HaruchipWidgetSupport.describeStyle(appStyle)}"

            fun updateSelectedDdayLabel() {
                val chosen = rows.firstOrNull { it.itemId == selectedItemId } ?: rows.first()
                selectedValueTv.text = if (chosen.itemId == null) {
                    getString(R.string.haruchip_widget_configure_auto)
                } else {
                    "${chosen.title} · ${chosen.ddayLabel}"
                }
            }

            fun stylePill(view: TextView, selected: Boolean, bgColor: Int) {
                view.background = GradientDrawable().apply {
                    shape = GradientDrawable.RECTANGLE
                    cornerRadius = 26f
                    setColor(bgColor)
                    setStroke(
                        if (selected) 5 else 2,
                        if (selected) 0xFF1E293B.toInt() else 0xFFE5E8EB.toInt(),
                    )
                }
                view.setTextColor(
                    if (selected) 0xFF191F28.toInt() else 0xFF6B7684.toInt(),
                )
            }

            fun updateStyleUi() {
                val useApp = selectedStyleOverride == null
                if (useAppStyleSwitch.isChecked != useApp) {
                    useAppStyleSwitch.isChecked = useApp
                }
                stylePill(appStyleBtn, useApp, 0xFFFFF8E1.toInt())
                stylePill(whiteBtn, selectedStyleOverride == HaruchipWidgetKeys.STYLE_WHITE, 0xFFFFFFFF.toInt())
                stylePill(glassBtn, selectedStyleOverride == HaruchipWidgetKeys.STYLE_GLASS, 0x80FFFFFF.toInt())
            }

            fun updatePickerVisibility() {
                if (allDdays.isEmpty()) {
                    emptyView.visibility = View.VISIBLE
                    listView.visibility = View.GONE
                    spacer.visibility = View.VISIBLE
                } else {
                    emptyView.visibility = View.GONE
                    listView.visibility = if (isPickerExpanded) View.VISIBLE else View.GONE
                    spacer.visibility = if (isPickerExpanded) View.GONE else View.VISIBLE
                }
            }

            // 하단 버튼 스타일
            openStudioBtn.background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = 28f
                setColor(0xFFFFE699.toInt())
                setStroke(2, 0xFFE8C468.toInt())
            }
            applyBtn.background = GradientDrawable().apply {
                shape = GradientDrawable.RECTANGLE
                cornerRadius = 28f
                setColor(0xFF191F28.toInt())
            }

            updateSelectedDdayLabel()
            updateStyleUi()
            updatePickerVisibility()

            useAppStyleSwitch.setOnCheckedChangeListener { _, isChecked ->
                selectedStyleOverride = if (isChecked) {
                    null
                } else {
                    selectedStyleOverride ?: HaruchipWidgetKeys.STYLE_WHITE
                }
                updateStyleUi()
            }

            appStyleBtn.setOnClickListener {
                selectedStyleOverride = null
                updateStyleUi()
            }
            whiteBtn.setOnClickListener {
                selectedStyleOverride = HaruchipWidgetKeys.STYLE_WHITE
                updateStyleUi()
            }
            glassBtn.setOnClickListener {
                selectedStyleOverride = HaruchipWidgetKeys.STYLE_GLASS
                updateStyleUi()
            }

            pickerRow.setOnClickListener {
                if (allDdays.isEmpty()) return@setOnClickListener
                isPickerExpanded = !isPickerExpanded
                updatePickerVisibility()
            }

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

                    val isChosen = row.itemId == selectedItemId
                    view.setBackgroundColor(if (isChosen) 0xFFFFFBEB.toInt() else 0xFFFFFFFF.toInt())
                    return view
                }
            }

            listView.setOnItemClickListener { _, _, position, _ ->
                val selected = rows[position]
                selectedItemId = selected.itemId
                isPickerExpanded = false
                updateSelectedDdayLabel()
                updatePickerVisibility()
                (listView.adapter as? BaseAdapter)?.notifyDataSetChanged()
            }

            // 앱 내 모바일 위젯 시뮬레이터로 딥링크 이동 (신규 위젯 프리뷰 고착 방지를 위해 먼저 1회 갱신)
            openStudioBtn.setOnClickListener {
                try {
                    val info = appWidgetManager.getAppWidgetInfo(appWidgetId)
                    if (info?.provider?.className == HaruchipLockSummaryWidget::class.java.name) {
                        HaruchipLockSummaryWidget.updateSingleWidget(this, appWidgetManager, appWidgetId, prefs)
                    } else {
                        HaruchipDdayWidget.updateSingleWidget(this, appWidgetManager, appWidgetId, prefs)
                    }
                    val resultValue = Intent().apply {
                        putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                    }
                    setResult(RESULT_OK, resultValue)
                    startActivity(
                        HaruchipWidgetSupport.createWidgetStudioIntent(
                            context = this,
                            appWidgetId = appWidgetId,
                            sizeKey = widgetSizeKey,
                        ),
                    )
                    finish()
                } catch (_: Throwable) {
                }
            }

            // 위젯에 적용
            applyBtn.setOnClickListener {
                try {
                    val itemPrefKey = HaruchipWidgetKeys.widgetPinnedItemPrefKey(appWidgetId)
                    val stylePrefKey = HaruchipWidgetKeys.widgetStylePrefKey(appWidgetId)
                    val editor = prefs.edit()
                    if (selectedItemId == null) {
                        editor.remove(itemPrefKey)
                    } else {
                        editor.putString(itemPrefKey, selectedItemId)
                    }
                    if (selectedStyleOverride == null) {
                        editor.remove(stylePrefKey)
                    } else {
                        editor.putString(stylePrefKey, selectedStyleOverride)
                    }
                    editor.commit()

                    val appWidgetManager = AppWidgetManager.getInstance(this)
                    val info = appWidgetManager.getAppWidgetInfo(appWidgetId)
                    if (info?.provider?.className == HaruchipLockSummaryWidget::class.java.name) {
                        HaruchipLockSummaryWidget.updateSingleWidget(this, appWidgetManager, appWidgetId, prefs)
                    } else {
                        HaruchipDdayWidget.updateSingleWidget(this, appWidgetManager, appWidgetId, prefs)
                    }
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
