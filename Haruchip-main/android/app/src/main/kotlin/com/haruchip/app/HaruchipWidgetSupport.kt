package com.haruchip.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.WindowInsets
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.Calendar
import java.util.Locale
import java.util.concurrent.TimeUnit

/** Flutter `HomeWidgetKeys` 와 같은 저장 키 (lib/core/services/home_widget_sync_service.dart) */
object HaruchipWidgetKeys {
    const val PINNED_DDAY_PAYLOAD = "pinned_dday_payload"
    const val UPCOMING_LIST_PAYLOAD = "upcoming_list_payload"
    const val ALL_DDAYS_PAYLOAD = "all_ddays_payload"
    const val WIDGET_THEME_CONFIG = "widget_theme_config"
    const val WIDGET_STYLE_CONFIG = "widget_style_config"
    const val CALENDAR_EVENTS_PAYLOAD = "calendar_events_payload"

    // 하위 호환 단건 키
    const val TITLE = "haruchip_title"
    const val DATE = "haruchip_date"
    const val ICON_PATH = "haruchip_icon_path"
    const val ICON_KEY = "haruchip_icon_key"
    const val ICON_EMOJI = "haruchip_icon_emoji"
    const val PHOTO_PATH = "haruchip_photo_path"
    const val LIST = "haruchip_list"

    // 카드 스타일 프리셋 식별자
    const val STYLE_WHITE = "white"
    const val STYLE_BLACK = "black"
    const val STYLE_GLASS = "glass"
    const val STYLE_PHOTO = "photo"
    const val STYLE_CATEGORY_COLOR = "category_color"
    const val STYLE_CATEGORY_PHOTO = "category_photo"
    const val STYLE_CUSTOM_COLOR = "custom_color"

    // 딥링크 경로 상수
    const val EXTRA_HARUCHIP_ROUTE = "haruchip_route"
    const val EXTRA_WIDGET_ID = "haruchip_widget_id"
    const val EXTRA_WIDGET_SIZE_KEY = "haruchip_widget_size_key"
    const val ROUTE_WIDGET_STUDIO = "widget_studio"

    // 위젯 크기 규격 키 (Flutter WidgetSizeKeys 와 일치)
    const val SIZE_1X1 = "1x1"
    const val SIZE_2X1 = "2x1"
    const val SIZE_2X2 = "2x2"
    const val SIZE_4X1 = "4x1"
    const val SIZE_4X2 = "4x2"

    fun normalizeSizeKey(raw: String?): String = when (raw?.trim()?.lowercase()) {
        SIZE_1X1 -> SIZE_1X1
        SIZE_2X1 -> SIZE_2X1
        SIZE_2X2 -> SIZE_2X2
        SIZE_4X1 -> SIZE_4X1
        SIZE_4X2 -> SIZE_4X2
        else -> SIZE_2X2
    }

    fun sizeDisplayLabel(sizeKey: String): String = when (normalizeSizeKey(sizeKey)) {
        SIZE_1X1 -> "1×1"
        SIZE_2X1 -> "2×1"
        SIZE_2X2 -> "2×2"
        SIZE_4X1 -> "4×1"
        SIZE_4X2 -> "4×2"
        else -> "2×2"
    }

    fun styleConfigKeyForSize(sizeKey: String): String =
        "widget_style_config_${normalizeSizeKey(sizeKey)}"

    fun pinnedPayloadKeyForSize(sizeKey: String): String =
        "pinned_dday_payload_${normalizeSizeKey(sizeKey)}"

    fun styleConfigKeyForInstance(appWidgetId: Int): String =
        "widget_instance_style_$appWidgetId"

    fun pinnedPayloadKeyForInstance(appWidgetId: Int): String =
        "widget_instance_pinned_$appWidgetId"

    fun widgetPinnedItemPrefKey(appWidgetId: Int): String =
        "haruchip_widget_item_id_$appWidgetId"

    fun widgetStylePrefKey(appWidgetId: Int): String =
        "haruchip_widget_style_$appWidgetId"

    fun widgetMyEventsOnlyPrefKey(appWidgetId: Int): String =
        "haruchip_widget_my_only_$appWidgetId"
}

data class HaruchipWidgetDdayItem(
    val id: String,
    val categoryId: String,
    val categoryKey: String,
    val categoryName: String,
    val title: String,
    val targetDateIso: String,
    val ddayText: String,
    val isCountUp: Boolean,
    val accentColorHex: String,
    val iconKey: String? = null,
    val categoryBgColorHex: String? = null,
    val categoryBgPhotoKey: String? = null,
)

data class HaruchipWidgetCalendarEvent(
    val id: String,
    val title: String,
    val dateIso: String,
    val endDateIso: String?,
    val timeLabel: String?,
    val isAllDay: Boolean,
    val categoryKey: String,
    val accentColorHex: String,
    val isPersonal: Boolean,
) {
    fun occursOnIso(dayIso: String): Boolean {
        val end = if (!endDateIso.isNullOrBlank()) endDateIso else dateIso
        return dayIso >= dateIso && dayIso <= end
    }
}

/** 통합 위젯 스타일 설정 (화이트 / 카테고리 색상 / 카테고리 사진 / 사용자 단색 / 투명·반투명 / 블랙 / 사진 + 투명도 + 글자색 + 필터) */
data class HaruchipWidgetStyle(
    val themePreset: String = HaruchipWidgetKeys.STYLE_WHITE,
    val opacity: Float = 1.0f,
    val textColorMode: String = "auto",
    val customTextColorHex: String = "#1E293B",
    val accentColorHex: String = "#1E293B",
    val backgroundImagePath: String? = null,
    val categoryBackgroundColorHex: String? = null,
    val categoryBackgroundPhotoPath: String? = null,
    val customBackgroundColorHex: String? = null,
    val photoOverlayMode: String = "dark",
    val showDate: Boolean = true,
    val myEventsOnly: Boolean = false,
    val customTitle: String? = null,
) {
    val isGlass: Boolean get() = themePreset == HaruchipWidgetKeys.STYLE_GLASS
    val isBlack: Boolean get() = themePreset == HaruchipWidgetKeys.STYLE_BLACK
    val isCategoryColor: Boolean get() = themePreset == HaruchipWidgetKeys.STYLE_CATEGORY_COLOR
    val isCategoryPhoto: Boolean get() = themePreset == HaruchipWidgetKeys.STYLE_CATEGORY_PHOTO
    val isCustomColor: Boolean get() = themePreset == HaruchipWidgetKeys.STYLE_CUSTOM_COLOR
    val isLightPhotoOverlay: Boolean get() = photoOverlayMode == "light"
    val activePhotoPath: String?
        get() = when (themePreset) {
            HaruchipWidgetKeys.STYLE_CATEGORY_PHOTO -> categoryBackgroundPhotoPath?.ifBlank { null }
            HaruchipWidgetKeys.STYLE_PHOTO -> backgroundImagePath?.ifBlank { null }
            else -> null
        }
    val isPhoto: Boolean get() = !activePhotoPath.isNullOrBlank()
    val effectiveCategoryColorHex: String
        get() = categoryBackgroundColorHex?.trim()?.ifBlank { null } ?: "#F7E4E6"
    val effectiveCustomColorHex: String
        get() = customBackgroundColorHex?.trim()?.ifBlank { null } ?: "#F2F4F8"

    val isDarkEffectiveBackground: Boolean
        get() = when {
            isPhoto -> !isLightPhotoOverlay
            isBlack -> true
            isCustomColor ->
                opacity < 0.35f || HaruchipWidgetSupport.isDarkColorHex(effectiveCustomColorHex)
            isCategoryColor || isCategoryPhoto ->
                opacity < 0.35f || HaruchipWidgetSupport.isDarkColorHex(effectiveCategoryColorHex)
            else -> opacity < 0.35f
        }

    fun resolvedTextColor(): Int {
        return when (textColorMode) {
            "white" -> 0xFFFFFFFF.toInt()
            "black" -> 0xFF191F28.toInt()
            "accent" -> HaruchipWidgetSupport.parseColorSafe(customTextColorHex, 0xFF1E293B.toInt())
            else -> if (isDarkEffectiveBackground) 0xFFFFFFFF.toInt() else 0xFF191F28.toInt()
        }
    }

    fun resolvedMutedColor(): Int {
        return when (textColorMode) {
            "white" -> 0xD9FFFFFF.toInt()
            "black" -> 0xFF4B5563.toInt()
            "accent" -> if (isDarkEffectiveBackground) 0xD9FFFFFF.toInt() else 0xFF5B6472.toInt()
            else -> when {
                isPhoto -> 0xE0FFFFFF.toInt()
                isBlack -> 0xFFB8C0CC.toInt()
                isDarkEffectiveBackground -> 0xE0FFFFFF.toInt()
                isGlass -> 0xFF333D4B.toInt()
                else -> 0xFF5B6472.toInt()
            }
        }
    }

    fun resolvedAccentColor(itemAccentHex: String? = null): Int {
        return when (textColorMode) {
            "white" -> 0xFFFFFFFF.toInt()
            "black" -> 0xFF191F28.toInt()
            "accent" -> HaruchipWidgetSupport.parseColorSafe(customTextColorHex, 0xFF1E293B.toInt())
            else -> when {
                isPhoto -> 0xFFFFFFFF.toInt()
                isBlack -> 0xFF93C5FD.toInt()
                isDarkEffectiveBackground -> 0xFFFFFFFF.toInt()
                else -> HaruchipWidgetSupport.parseColorSafe(itemAccentHex ?: accentColorHex, 0xFF1E293B.toInt())
            }
        }
    }
}

/** 하위 호환 테마 타입 */
data class HaruchipWidgetTheme(
    val isGlass: Boolean = false,
    val showDate: Boolean = true,
)

object HaruchipWidgetSupport {

    fun parseColorSafe(hex: String?, fallback: Int): Int {
        if (hex.isNullOrBlank()) return fallback
        return try {
            val trimmed = hex.trim()
            val normalized = if (trimmed.startsWith("#")) trimmed else "#$trimmed"
            Color.parseColor(normalized)
        } catch (_: Throwable) {
            fallback
        }
    }

    fun isDarkColorInt(colorInt: Int): Boolean {
        return try {
            val r = Color.red(colorInt) / 255.0
            val g = Color.green(colorInt) / 255.0
            val b = Color.blue(colorInt) / 255.0
            val lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
            val contrastWithWhite = (1.0 + 0.05) / (lum + 0.05)
            val contrastWithDark = (lum + 0.05) / (0.0176 + 0.05)
            contrastWithWhite >= contrastWithDark
        } catch (_: Throwable) {
            false
        }
    }

    fun isDarkColorHex(hex: String?): Boolean {
        return try {
            isDarkColorInt(parseColorSafe(hex, Color.WHITE))
        } catch (_: Throwable) {
            false
        }
    }

    /** 전달된 appWidgetId가 실제로 이 앱이 소유한 유효 위젯인지 검증한다. */
    fun isOwnedWidgetId(context: Context, appWidgetId: Int): Boolean {
        if (appWidgetId <= 0 || appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            return false
        }
        return try {
            val info = AppWidgetManager.getInstance(context).getAppWidgetInfo(appWidgetId)
            info?.provider?.packageName == context.packageName
        } catch (_: Throwable) {
            false
        }
    }

    /** 브로드캐스트로 전달된 ID 배열 중 이 프로바이더가 실제로 소유한 ID만 필터링한다. */
    fun filterOwnedWidgetIds(
        context: Context,
        appWidgetManager: AppWidgetManager,
        providerClass: Class<*>,
        appWidgetIds: IntArray,
    ): IntArray {
        return try {
            val owned = appWidgetManager
                .getAppWidgetIds(ComponentName(context, providerClass))
                .toSet()
            if (owned.isEmpty()) return IntArray(0)
            appWidgetIds.filter { it in owned }.toIntArray()
        } catch (_: Throwable) {
            IntArray(0)
        }
    }

    fun parseJsonObjectSafe(raw: String?): JSONObject? {
        if (raw.isNullOrBlank()) return null
        return try {
            JSONObject(raw)
        } catch (_: Throwable) {
            null
        }
    }

    fun resolveBackgroundDrawable(isGlass: Boolean): Int =
        if (isGlass) R.drawable.bg_widget_glass else R.drawable.haruchip_widget_bg

    fun resolveBackgroundDrawable(style: HaruchipWidgetStyle): Int = when {
        style.isBlack || style.isPhoto -> R.drawable.bg_widget_black
        style.isGlass -> R.drawable.bg_widget_glass
        else -> R.drawable.haruchip_widget_bg
    }

    /** 홈 화면 위젯의 실제 배치 크기(1x1 / 2x1 / 2x2 / 4x1 / 4x2)를 판별한다. */
    fun resolveWidgetSizeKey(
        appWidgetManager: AppWidgetManager?,
        appWidgetId: Int,
        providerClassName: String? = null,
        fallbackSizeKey: String = HaruchipWidgetKeys.SIZE_2X2,
    ): String {
        val cls = providerClassName ?: try {
            appWidgetManager?.getAppWidgetInfo(appWidgetId)?.provider?.className
        } catch (_: Throwable) {
            null
        }
        when (cls) {
            HaruchipListWidget::class.java.name -> return HaruchipWidgetKeys.SIZE_4X1
            HaruchipTodayWidget::class.java.name -> return HaruchipWidgetKeys.SIZE_2X2
            HaruchipTodayMiniCalWidget::class.java.name,
            HaruchipWeekWidget::class.java.name,
            HaruchipMonthWidget::class.java.name,
            -> return HaruchipWidgetKeys.SIZE_4X2
        }
        val options = try {
            if (appWidgetManager != null && appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                appWidgetManager.getAppWidgetOptions(appWidgetId)
            } else {
                Bundle.EMPTY
            }
        } catch (_: Throwable) {
            Bundle.EMPTY
        }
        val minW = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
        val minH = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
        if (minW <= 0 || minH <= 0) {
            return HaruchipWidgetKeys.normalizeSizeKey(fallbackSizeKey)
        }
        val cols = ((minW + 30) / 70).coerceAtLeast(1)
        val rows = ((minH + 30) / 70).coerceAtLeast(1)
        return when {
            cols >= 3 && rows >= 2 -> HaruchipWidgetKeys.SIZE_4X2
            cols >= 3 -> HaruchipWidgetKeys.SIZE_4X1
            cols <= 1 && rows <= 1 -> HaruchipWidgetKeys.SIZE_1X1
            rows >= 2 -> HaruchipWidgetKeys.SIZE_2X2
            else -> HaruchipWidgetKeys.SIZE_2X1
        }
    }

    /**
     * 위젯 인스턴스(`appWidgetId`) → 크기별(`sizeKey`) → 전역 폴백 순으로 고정 D-Day 페이로드를 로드한다.
     */
    fun loadPinnedPayloadForWidget(
        widgetData: SharedPreferences,
        appWidgetId: Int,
        sizeKey: String,
    ): JSONObject? {
        if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
            val instanceObj = parseJsonObjectSafe(
                widgetData.getString(HaruchipWidgetKeys.pinnedPayloadKeyForInstance(appWidgetId), null),
            )
            if (instanceObj != null) return instanceObj
        }
        val sizeObj = parseJsonObjectSafe(
            widgetData.getString(HaruchipWidgetKeys.pinnedPayloadKeyForSize(sizeKey), null),
        )
        if (sizeObj != null) return sizeObj
        return parseJsonObjectSafe(
            widgetData.getString(HaruchipWidgetKeys.PINNED_DDAY_PAYLOAD, null),
        )
    }

    /**
     * 위젯 인스턴스(`appWidgetId`) → 크기별(`sizeKey`) → 전역 폴백 순으로 스타일을 로드하고,
     * 네이티브 설정 창에서 고른 개별 배경(`화이트`/`투명`)이 있을 경우 투명도·텍스트 대비까지 정확히 보정한다.
     */
    fun loadStyleForWidget(
        widgetData: SharedPreferences,
        appWidgetId: Int,
        sizeKey: String,
        perWidgetStyleOverride: String? = null,
    ): HaruchipWidgetStyle {
        val instanceObj = if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
            parseJsonObjectSafe(
                widgetData.getString(HaruchipWidgetKeys.styleConfigKeyForInstance(appWidgetId), null),
            )
        } else {
            null
        }
        val sizeObj = parseJsonObjectSafe(
            widgetData.getString(HaruchipWidgetKeys.styleConfigKeyForSize(sizeKey), null),
        )
        val styleObj = instanceObj ?: sizeObj ?: parseJsonObjectSafe(
            widgetData.getString(HaruchipWidgetKeys.WIDGET_STYLE_CONFIG, null),
        )
        val themeObj = parseJsonObjectSafe(
            widgetData.getString(HaruchipWidgetKeys.WIDGET_THEME_CONFIG, null),
        )
        val fallbackPhoto = widgetData.getString(HaruchipWidgetKeys.PHOTO_PATH, null)
        val base = parseStyleObject(styleObj, themeObj, fallbackPhoto)
        return applyNativeStyleOverride(base, perWidgetStyleOverride)
    }

    fun loadStyle(
        widgetData: SharedPreferences,
        perWidgetStyleOverride: String? = null,
    ): HaruchipWidgetStyle {
        val styleObj = parseJsonObjectSafe(
            widgetData.getString(HaruchipWidgetKeys.WIDGET_STYLE_CONFIG, null),
        )
        val themeObj = parseJsonObjectSafe(
            widgetData.getString(HaruchipWidgetKeys.WIDGET_THEME_CONFIG, null),
        )
        val fallbackPhoto = widgetData.getString(HaruchipWidgetKeys.PHOTO_PATH, null)
        val base = parseStyleObject(styleObj, themeObj, fallbackPhoto)
        return applyNativeStyleOverride(base, perWidgetStyleOverride)
    }

    private fun applyNativeStyleOverride(
        base: HaruchipWidgetStyle,
        perWidgetStyleOverride: String?,
    ): HaruchipWidgetStyle {
        val overridePreset = perWidgetStyleOverride?.trim()?.lowercase()?.ifBlank { null }
            ?: return base
        return when (overridePreset) {
            HaruchipWidgetKeys.STYLE_WHITE -> base.copy(
                themePreset = HaruchipWidgetKeys.STYLE_WHITE,
                // 앱 기본 스타일이 투명(opacity=0.0)이었더라도 '화이트' 선택 시 불투명 순백 카드로 강제 복원
                opacity = 1.0f,
                textColorMode = if (base.textColorMode == "white") "auto" else base.textColorMode,
                backgroundImagePath = null,
                categoryBackgroundPhotoPath = null,
            )
            HaruchipWidgetKeys.STYLE_GLASS -> base.copy(
                themePreset = HaruchipWidgetKeys.STYLE_GLASS,
                opacity = if (base.themePreset == HaruchipWidgetKeys.STYLE_GLASS && base.opacity <= 0.85f) {
                    base.opacity
                } else {
                    0.30f
                },
                backgroundImagePath = null,
                categoryBackgroundPhotoPath = null,
            )
            HaruchipWidgetKeys.STYLE_BLACK -> base.copy(
                themePreset = HaruchipWidgetKeys.STYLE_BLACK,
                opacity = 1.0f,
                textColorMode = if (base.textColorMode == "black") "auto" else base.textColorMode,
                backgroundImagePath = null,
                categoryBackgroundPhotoPath = null,
            )
            else -> base.copy(
                themePreset = overridePreset,
                opacity = if (base.opacity <= 0.05f) 1.0f else base.opacity,
            )
        }
    }

    private fun parseStyleObject(
        styleObj: JSONObject?,
        themeObj: JSONObject?,
        fallbackPhoto: String?,
    ): HaruchipWidgetStyle {
        return try {
            if (styleObj != null) {
                HaruchipWidgetStyle(
                    themePreset = styleObj.optString("themePreset", HaruchipWidgetKeys.STYLE_WHITE)
                        .trim().lowercase(),
                    opacity = styleObj.optDouble("opacity", 1.0).toFloat().coerceIn(0.0f, 1.0f),
                    textColorMode = styleObj.optString("textColorMode", "auto").trim().lowercase(),
                    customTextColorHex = styleObj.optString("customTextColorHex", "#1E293B"),
                    accentColorHex = styleObj.optString("accentColorHex", "#1E293B"),
                    backgroundImagePath = styleObj.optString("backgroundImagePath", "")
                        .ifBlank { fallbackPhoto },
                    categoryBackgroundColorHex = styleObj.optString("categoryBackgroundColorHex", "")
                        .trim().ifBlank { null },
                    categoryBackgroundPhotoPath = styleObj.optString("categoryBackgroundPhotoPath", "")
                        .trim().ifBlank { null },
                    customBackgroundColorHex = styleObj.optString("customBackgroundColorHex", "")
                        .trim().ifBlank { null },
                    photoOverlayMode = styleObj.optString("photoOverlayMode", "dark")
                        .trim().lowercase().ifBlank { "dark" },
                    showDate = styleObj.optBoolean("showDate", true),
                    myEventsOnly = styleObj.optBoolean("myEventsOnly", false),
                    customTitle = styleObj.optString("customTitle", "").trim().ifBlank { null },
                )
            } else if (themeObj != null) {
                val bgType = themeObj.optString("backgroundType", "solid").trim().lowercase()
                val themeId = themeObj.optString("themeId", "").trim().lowercase()
                val preset = when {
                    bgType == "category_photo" || themeId == "haruchip_category_photo" ->
                        HaruchipWidgetKeys.STYLE_CATEGORY_PHOTO
                    bgType == "category_color" || themeId == "haruchip_category_color" ->
                        HaruchipWidgetKeys.STYLE_CATEGORY_COLOR
                    bgType == "photo" && !fallbackPhoto.isNullOrBlank() -> HaruchipWidgetKeys.STYLE_PHOTO
                    bgType == "glass" || themeId == "haruchip_glass" -> HaruchipWidgetKeys.STYLE_GLASS
                    themeId == "haruchip_dark_black" -> HaruchipWidgetKeys.STYLE_BLACK
                    else -> HaruchipWidgetKeys.STYLE_WHITE
                }
                HaruchipWidgetStyle(
                    themePreset = preset,
                    opacity = themeObj.optDouble("opacity", 1.0).toFloat().coerceIn(0.0f, 1.0f),
                    textColorMode = themeObj.optString("textColorMode", "auto").trim().lowercase(),
                    customTextColorHex = themeObj.optString("customTextColorHex", "#1E293B"),
                    accentColorHex = themeObj.optString("accentColorHex", "#1E293B"),
                    backgroundImagePath = themeObj.optString("backgroundImagePath", "")
                        .ifBlank { fallbackPhoto },
                    categoryBackgroundColorHex = if (preset == HaruchipWidgetKeys.STYLE_CATEGORY_COLOR ||
                        preset == HaruchipWidgetKeys.STYLE_CATEGORY_PHOTO
                    ) {
                        themeObj.optString("backgroundColorHex", "").trim().ifBlank { null }
                    } else {
                        null
                    },
                    categoryBackgroundPhotoPath = if (preset == HaruchipWidgetKeys.STYLE_CATEGORY_PHOTO) {
                        themeObj.optString("backgroundImagePath", "").trim().ifBlank { fallbackPhoto }
                    } else {
                        null
                    },
                    showDate = themeObj.optBoolean("showDate", true),
                    myEventsOnly = themeObj.optBoolean("myEventsOnly", false),
                    customTitle = themeObj.optString("customTitle", "").trim().ifBlank { null },
                )
            } else {
                HaruchipWidgetStyle()
            }
        } catch (_: Throwable) {
            HaruchipWidgetStyle()
        }
    }

    /**
     * 모든 위젯 배경(화이트 / 카테고리 색상 / 카테고리 사진 / 투명·반투명 / 블랙 / 갤러리 사진)과
     * 투명도 슬라이더 값을 RemoteViews에 일괄 적용한다.
     * 사진 로드 실패 시 카테고리 색상(또는 기본 드로어블)으로 안전 폴백한다.
     */
    fun applyStyleBackground(
        views: RemoteViews,
        style: HaruchipWidgetStyle,
        rootId: Int,
        bgPhotoImageId: Int?,
        scrimImageId: Int?,
    ) {
        try {
            if (bgPhotoImageId != null) {
                views.setViewVisibility(bgPhotoImageId, View.GONE)
            }
            if (scrimImageId != null) {
                views.setViewVisibility(scrimImageId, View.GONE)
            }

            // 1) 사진 배경 (갤러리 사진 또는 카테고리 꾸미기 사진)
            val photoPath = style.activePhotoPath
            if (!photoPath.isNullOrBlank() && bgPhotoImageId != null) {
                val photoBmp = decodeRoundedPhoto(photoPath, 420, 32f)
                if (photoBmp != null) {
                    views.setInt(rootId, "setBackgroundColor", Color.TRANSPARENT)
                    views.setImageViewBitmap(bgPhotoImageId, photoBmp)
                    views.setViewVisibility(bgPhotoImageId, View.VISIBLE)
                    if (scrimImageId != null) {
                        val scrimRgb = if (style.isLightPhotoOverlay) 255 else 0
                        val scrimBmp = createRoundedSolidBitmap(
                            color = Color.argb((style.opacity.coerceIn(0.0f, 0.85f) * 255).toInt(), scrimRgb, scrimRgb, scrimRgb),
                            borderColor = if (style.isLightPhotoOverlay) 0x26000000 else 0x33FFFFFF,
                            cornerRadius = 32f,
                        )
                        if (scrimBmp != null) {
                            views.setImageViewBitmap(scrimImageId, scrimBmp)
                            views.setViewVisibility(scrimImageId, View.VISIBLE)
                        }
                    }
                    return
                }
            }

            val alpha = (style.opacity.coerceIn(0.0f, 1.0f) * 255).toInt()

            // 1.5) 사용자 지정 단색 (6x6 팔레트)
            if (style.isCustomColor && bgPhotoImageId != null) {
                val baseColor = parseColorSafe(style.effectiveCustomColorHex, 0xFFF2F4F8.toInt())
                val fillColor = Color.argb(alpha, Color.red(baseColor), Color.green(baseColor), Color.blue(baseColor))
                val borderCol = if (alpha <= 10 || isDarkColorHex(style.effectiveCustomColorHex)) {
                    0x33FFFFFF
                } else {
                    0x1A000000
                }
                val bmp = createRoundedSolidBitmap(
                    color = fillColor,
                    borderColor = borderCol,
                    cornerRadius = 32f,
                )
                if (bmp != null) {
                    views.setInt(rootId, "setBackgroundColor", Color.TRANSPARENT)
                    views.setImageViewBitmap(bgPhotoImageId, bmp)
                    views.setViewVisibility(bgPhotoImageId, View.VISIBLE)
                    return
                }
            }

            // 2) 카테고리 색상 (또는 카테고리 사진 로드 실패 시 색상 폴백)
            if ((style.isCategoryColor || style.isCategoryPhoto) && bgPhotoImageId != null) {
                val baseColor = parseColorSafe(style.effectiveCategoryColorHex, 0xFFF7E4E6.toInt())
                val fillColor = Color.argb(alpha, Color.red(baseColor), Color.green(baseColor), Color.blue(baseColor))
                val borderCol = if (alpha <= 10) {
                    0x33FFFFFF
                } else if (isDarkColorHex(style.effectiveCategoryColorHex)) {
                    0x33FFFFFF
                } else {
                    0x1A000000
                }
                val bmp = createRoundedSolidBitmap(
                    color = fillColor,
                    borderColor = borderCol,
                    cornerRadius = 32f,
                )
                if (bmp != null) {
                    views.setInt(rootId, "setBackgroundColor", Color.TRANSPARENT)
                    views.setImageViewBitmap(bgPhotoImageId, bmp)
                    views.setViewVisibility(bgPhotoImageId, View.VISIBLE)
                    return
                }
            }

            // 3) 투명 / 반투명 (글래스)
            if (style.isGlass && bgPhotoImageId != null) {
                if (alpha <= 4) {
                    views.setInt(rootId, "setBackgroundColor", Color.TRANSPARENT)
                    return
                }
                val glassBmp = createRoundedSolidBitmap(
                    color = Color.argb(alpha, 255, 255, 255),
                    borderColor = if (alpha < 40) 0x40FFFFFF else 0xB3FFFFFF.toInt(),
                    cornerRadius = 32f,
                )
                if (glassBmp != null) {
                    views.setInt(rootId, "setBackgroundColor", Color.TRANSPARENT)
                    views.setImageViewBitmap(bgPhotoImageId, glassBmp)
                    views.setViewVisibility(bgPhotoImageId, View.VISIBLE)
                    return
                }
            }

            // 4) 블랙 또는 화이트에 투명도 슬라이더가 적용된 경우
            if (alpha < 252 && bgPhotoImageId != null) {
                if (alpha <= 4) {
                    views.setInt(rootId, "setBackgroundColor", Color.TRANSPARENT)
                    return
                }
                val baseColor = if (style.isBlack) 0xFF181A20.toInt() else Color.WHITE
                val borderCol = if (style.isBlack) 0xFF2D313A.toInt() else 0x80E5E8EB.toInt()
                val bmp = createRoundedSolidBitmap(
                    color = Color.argb(alpha, Color.red(baseColor), Color.green(baseColor), Color.blue(baseColor)),
                    borderColor = borderCol,
                    cornerRadius = 32f,
                )
                if (bmp != null) {
                    views.setInt(rootId, "setBackgroundColor", Color.TRANSPARENT)
                    views.setImageViewBitmap(bgPhotoImageId, bmp)
                    views.setViewVisibility(bgPhotoImageId, View.VISIBLE)
                    return
                }
            }

            views.setInt(rootId, "setBackgroundResource", resolveBackgroundDrawable(style))
        } catch (_: Throwable) {
            try {
                views.setInt(rootId, "setBackgroundResource", R.drawable.haruchip_widget_bg)
            } catch (_: Throwable) {
            }
        }
    }

    fun createLaunchPendingIntent(context: Context): PendingIntent? {
        return try {
            HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)
        } catch (_: Throwable) {
            try {
                val intent = Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
                }
                val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                } else {
                    PendingIntent.FLAG_UPDATE_CURRENT
                }
                PendingIntent.getActivity(context, 0, intent, flags)
            } catch (_: Throwable) {
                null
            }
        }
    }

    fun todayIso(now: Calendar = Calendar.getInstance()): String {
        val y = now.get(Calendar.YEAR)
        val m = now.get(Calendar.MONTH) + 1
        val d = now.get(Calendar.DAY_OF_MONTH)
        return String.format(Locale.US, "%04d-%02d-%02d", y, m, d)
    }

    fun todayWeekdayKo(now: Calendar = Calendar.getInstance()): String {
        val weekdays = arrayOf("일요일", "월요일", "화요일", "수요일", "목요일", "금요일", "토요일")
        return weekdays[(now.get(Calendar.DAY_OF_WEEK) - 1).coerceIn(0, 6)]
    }

    fun todayKoreanHeader(now: Calendar = Calendar.getInstance()): String {
        return try {
            val month = now.get(Calendar.MONTH) + 1
            val day = now.get(Calendar.DAY_OF_MONTH)
            "${month}월 ${day}일 ${todayWeekdayKo(now)}"
        } catch (_: Throwable) {
            "오늘 일정"
        }
    }

    fun ddayLabel(
        isoDate: String?,
        isCountUp: Boolean = false,
        fallbackText: String? = null,
        now: Calendar = Calendar.getInstance(),
    ): String {
        return try {
            val target = parseDate(isoDate) ?: return fallbackText.orEmpty()
            val today = (now.clone() as Calendar).apply { atMidnight() }
            if (isCountUp) {
                val diffMs = today.timeInMillis - target.timeInMillis
                val days = Math.round(diffMs.toDouble() / TimeUnit.DAYS.toMillis(1)).toInt() + 1
                return "${days.coerceAtLeast(1)}일"
            }
            val diffMs = target.timeInMillis - today.timeInMillis
            val days = Math.round(diffMs.toDouble() / TimeUnit.DAYS.toMillis(1)).toInt()
            when {
                days == 0 -> "D-day"
                days > 0 -> "D-$days"
                else -> "D+${-days}"
            }
        } catch (_: Throwable) {
            fallbackText.orEmpty()
        }
    }

    fun formatDotDate(isoDate: String?): String {
        if (isoDate.isNullOrBlank()) return ""
        return try {
            val parts = isoDate.trim().split("-")
            if (parts.size != 3) isoDate else "${parts[0]}.${parts[1]}.${parts[2]}"
        } catch (_: Throwable) {
            ""
        }
    }

    /** 목표 날짜 + 짧은 요일 표기 (예: `2026-12-23` → `2026.12.23 (수)`) */
    fun formatDotDateWithWeekday(isoDate: String?): String {
        if (isoDate.isNullOrBlank()) return ""
        return try {
            val cal = parseDate(isoDate) ?: return formatDotDate(isoDate)
            val shortWeekdays = arrayOf("일", "월", "화", "수", "목", "금", "토")
            val wd = shortWeekdays[(cal.get(Calendar.DAY_OF_WEEK) - 1).coerceIn(0, 6)]
            "${formatDotDate(isoDate)} ($wd)"
        } catch (_: Throwable) {
            formatDotDate(isoDate)
        }
    }

    /** 이모지 문자열을 위젯용 비트맵으로 안전 렌더링한다. */
    fun renderEmojiBitmap(emoji: String?, sizePx: Int = 96): Bitmap? {
        if (emoji.isNullOrBlank()) return null
        return try {
            val bmp = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = sizePx * 0.72f
                textAlign = Paint.Align.CENTER
                color = Color.BLACK
            }
            val fm = paint.fontMetrics
            val baseline = sizePx / 2f - (fm.ascent + fm.descent) / 2f
            canvas.drawText(emoji.trim(), sizePx / 2f, baseline, paint)
            bmp
        } catch (_: Throwable) {
            null
        }
    }

    /** 카테고리/위젯 설정에 맞는 실제 아이콘 비트맵을 해석한다. */
    fun resolveWidgetIconBitmap(
        widgetData: SharedPreferences,
        item: HaruchipWidgetDdayItem?,
        isPerWidgetItem: Boolean,
    ): Bitmap? {
        return try {
            if (isPerWidgetItem && item != null && !item.iconKey.isNullOrBlank()) {
                val key = item.iconKey.trim()
                val cachedPath = widgetData.getString("haruchip_icon_$key", null)
                val cachedBmp = decodeSampled(cachedPath, 128)
                if (cachedBmp != null) return cachedBmp
                if (!key.startsWith("simple_") && !key.startsWith("line_") && !key.startsWith("file:")) {
                    renderEmojiBitmap(key)?.let { return it }
                }
            }
            val primaryPath = widgetData.getString(HaruchipWidgetKeys.ICON_PATH, null)
            decodeSampled(primaryPath, 128)?.let { return it }

            val primaryEmoji = widgetData.getString(HaruchipWidgetKeys.ICON_EMOJI, null)
            if (!primaryEmoji.isNullOrBlank()) {
                renderEmojiBitmap(primaryEmoji)?.let { return it }
            }
            if (item != null && !item.iconKey.isNullOrBlank()) {
                val key = item.iconKey.trim()
                val cachedPath = widgetData.getString("haruchip_icon_$key", null)
                decodeSampled(cachedPath, 128)?.let { return it }
                if (!key.startsWith("simple_") && !key.startsWith("line_") && !key.startsWith("file:")) {
                    renderEmojiBitmap(key)?.let { return it }
                }
            }
            null
        } catch (_: Throwable) {
            null
        }
    }

    fun formatShortMonthDay(isoDate: String?): String {
        if (isoDate.isNullOrBlank()) return ""
        return try {
            val parts = isoDate.trim().split("-")
            if (parts.size != 3) isoDate else "${parts[1]}.${parts[2]}"
        } catch (_: Throwable) {
            ""
        }
    }

    fun parseTheme(obj: JSONObject?): HaruchipWidgetTheme {
        if (obj == null) return HaruchipWidgetTheme()
        return try {
            val themeId = obj.optString("themeId", "haruchip_pure_white").trim().lowercase()
            val bgType = obj.optString("backgroundType", "solid").trim().lowercase()
            val isGlass = themeId == "haruchip_glass" || bgType == "glass"
            HaruchipWidgetTheme(
                isGlass = isGlass,
                showDate = obj.optBoolean("showDate", true),
            )
        } catch (_: Throwable) {
            HaruchipWidgetTheme()
        }
    }

    fun parseItem(obj: JSONObject?): HaruchipWidgetDdayItem? {
        if (obj == null) return null
        return try {
            val title = obj.optString("title", "").trim()
            val targetDate = obj.optString("targetDate", "").trim()
            if (title.isBlank() && targetDate.isBlank()) return null
            HaruchipWidgetDdayItem(
                id = obj.optString("id", ""),
                categoryId = obj.optString("categoryId", ""),
                categoryKey = obj.optString("categoryKey", "plan"),
                categoryName = obj.optString("categoryName", "일정").ifBlank { "일정" },
                title = if (title.isBlank()) "이름 없는 일정" else title,
                targetDateIso = targetDate,
                ddayText = obj.optString("ddayText", ""),
                isCountUp = obj.optBoolean("isCountUp", false),
                accentColorHex = obj.optString("accentColorHex", "#1E293B"),
                iconKey = obj.optString("iconKey", "").trim().ifBlank { null },
                categoryBgColorHex = obj.optString("categoryBgColorHex", "").trim().ifBlank { null },
                categoryBgPhotoKey = obj.optString("categoryBgPhotoKey", "").trim().ifBlank { null },
            )
        } catch (_: Throwable) {
            null
        }
    }

    fun parseAllDdays(raw: String?): List<HaruchipWidgetDdayItem> {
        if (raw.isNullOrBlank()) return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).mapNotNull { i -> parseItem(arr.optJSONObject(i)) }
        } catch (_: Throwable) {
            emptyList()
        }
    }

    fun loadCalendarEvents(
        widgetData: SharedPreferences,
        appWidgetId: Int,
        defaultMyEventsOnly: Boolean,
    ): List<HaruchipWidgetCalendarEvent> {
        return try {
            val payloadObj = parseJsonObjectSafe(
                widgetData.getString(HaruchipWidgetKeys.CALENDAR_EVENTS_PAYLOAD, null),
            ) ?: return emptyList()

            val myOnlyPrefKey = HaruchipWidgetKeys.widgetMyEventsOnlyPrefKey(appWidgetId)
            val onlyMine = if (widgetData.contains(myOnlyPrefKey)) {
                widgetData.getBoolean(myOnlyPrefKey, defaultMyEventsOnly)
            } else {
                // defaultMyEventsOnly는 이미 인스턴스 > 크기별 > 전역 스타일 순으로 해석된 값이다.
                // calendar_events_payload JSON에 항상 "myEventsOnly"가 존재하므로 덮어쓰지 않는다.
                defaultMyEventsOnly
            }

            val arr = payloadObj.optJSONArray("events") ?: return emptyList()
            val list = ArrayList<HaruchipWidgetCalendarEvent>(arr.length())
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                val isPersonal = o.optBoolean("isPersonal", true)
                if (onlyMine && !isPersonal) continue
                val dateIso = o.optString("dateIso", "").trim()
                if (dateIso.isBlank()) continue
                list.add(
                    HaruchipWidgetCalendarEvent(
                        id = o.optString("id", "ev-$i"),
                        title = o.optString("title", "일정").ifBlank { "일정" },
                        dateIso = dateIso,
                        endDateIso = o.optString("endDateIso", "").trim().ifBlank { null },
                        timeLabel = o.optString("timeLabel", "").trim().ifBlank { null },
                        isAllDay = o.optBoolean("isAllDay", true),
                        categoryKey = o.optString("categoryKey", "plan"),
                        accentColorHex = o.optString("accentColorHex", "#1E293B"),
                        isPersonal = isPersonal,
                    ),
                )
            }
            list
        } catch (_: Throwable) {
            emptyList()
        }
    }

    /** 리스트 행 좌측 컬러 도트 비트맵 생성 */
    fun createDotBitmap(color: Int): Bitmap? {
        return try {
            val size = 20
            val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.FILL
                this.color = color
            }
            canvas.drawCircle(size / 2f, size / 2f, size / 2f - 1f, paint)
            bmp
        } catch (_: Throwable) {
            null
        }
    }

    /** 둥근 사각형 단색/글래스/딤 배경 비트맵 생성 */
    fun createRoundedSolidBitmap(
        color: Int,
        borderColor: Int,
        cornerRadius: Float,
        width: Int = 360,
        height: Int = 360,
    ): Bitmap? {
        return try {
            val bmp = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)
            val rect = RectF(1.5f, 1.5f, width - 1.5f, height - 1.5f)
            val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.FILL
                this.color = color
            }
            canvas.drawRoundRect(rect, cornerRadius, cornerRadius, fillPaint)
            val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = 2.5f
                this.color = borderColor
            }
            canvas.drawRoundRect(rect, cornerRadius, cornerRadius, strokePaint)
            bmp
        } catch (_: Throwable) {
            null
        }
    }

    /** 미니 달력(오늘 일정 + 미니 달력 4x2 우측용) Canvas 렌더링 비트맵 */
    fun renderMiniMonthBitmap(
        now: Calendar,
        events: List<HaruchipWidgetCalendarEvent>,
        style: HaruchipWidgetStyle,
    ): Bitmap? {
        return try {
            val w = 360
            val h = 300
            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)

            val textColor = style.resolvedTextColor()
            val mutedColor = style.resolvedMutedColor()
            val accentColor = style.resolvedAccentColor()
            val year = now.get(Calendar.YEAR)
            val month = now.get(Calendar.MONTH) + 1
            val todayDay = now.get(Calendar.DAY_OF_MONTH)

            val firstCal = Calendar.getInstance().apply {
                clear()
                set(year, month - 1, 1)
            }
            val leading = firstCal.get(Calendar.DAY_OF_WEEK) - 1 // 0=일..6=토
            val daysInMonth = firstCal.getActualMaximum(Calendar.DAY_OF_MONTH)

            val eventDays = HashSet<Int>()
            for (d in 1..daysInMonth) {
                val iso = String.format(Locale.US, "%04d-%02d-%02d", year, month, d)
                if (events.any { it.occursOnIso(iso) }) eventDays.add(d)
            }

            val headerPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = textColor
                textSize = 26f
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            }
            canvas.drawText("${month}월", 8f, 28f, headerPaint)

            val dow = arrayOf("일", "월", "화", "수", "목", "금", "토")
            val colW = w / 7f
            val dowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = 18f
                textAlign = Paint.Align.CENTER
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            }
            for (c in 0..6) {
                dowPaint.color = when (c) {
                    0 -> 0xFFE11D48.toInt()
                    6 -> 0xFF2563EB.toInt()
                    else -> mutedColor
                }
                canvas.drawText(dow[c], colW * c + colW / 2f, 62f, dowPaint)
            }

            val cellH = 38f
            val dayPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = 19f
                textAlign = Paint.Align.CENTER
            }
            val circlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                this.style = Paint.Style.FILL
            }

            for (row in 0..5) {
                if (row * 7 - leading >= daysInMonth) break
                val cy = 96f + row * cellH
                for (col in 0..6) {
                    val dayNum = row * 7 + col - leading + 1
                    if (dayNum < 1 || dayNum > daysInMonth) continue
                    val cx = colW * col + colW / 2f
                    val isToday = dayNum == todayDay
                    val hasEvent = eventDays.contains(dayNum)

                    if (isToday) {
                        circlePaint.color = textColor
                        canvas.drawCircle(cx, cy - 6f, 16f, circlePaint)
                        dayPaint.color = if (isDarkColorInt(textColor)) 0xFFFFFFFF.toInt() else 0xFF181A20.toInt()
                        dayPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                    } else {
                        if (hasEvent) {
                            circlePaint.color = Color.argb(46, Color.red(accentColor), Color.green(accentColor), Color.blue(accentColor))
                            canvas.drawCircle(cx, cy - 6f, 15f, circlePaint)
                        }
                        dayPaint.color = when (col) {
                            0 -> 0xFFE11D48.toInt()
                            6 -> 0xFF2563EB.toInt()
                            else -> textColor
                        }
                        dayPaint.typeface = if (hasEvent) {
                            Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                        } else {
                            Typeface.DEFAULT
                        }
                    }
                    canvas.drawText(dayNum.toString(), cx, cy, dayPaint)
                }
            }
            bmp
        } catch (_: Throwable) {
            null
        }
    }

    /** 이번 주 캘린더(4x2) Canvas 렌더링 비트맵 */
    fun renderWeekStripBitmap(
        now: Calendar,
        events: List<HaruchipWidgetCalendarEvent>,
        style: HaruchipWidgetStyle,
    ): Bitmap? {
        return try {
            val w = 720
            val h = 230
            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)

            val textColor = style.resolvedTextColor()
            val mutedColor = style.resolvedMutedColor()
            val accentColor = style.resolvedAccentColor()
            val todayIso = todayIso(now)

            val startCal = (now.clone() as Calendar).apply {
                atMidnight()
                val offset = get(Calendar.DAY_OF_WEEK) - Calendar.SUNDAY
                add(Calendar.DAY_OF_MONTH, -offset)
            }

            val dow = arrayOf("일", "월", "화", "수", "목", "금", "토")
            val colW = w / 7f

            val dowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = 20f
                textAlign = Paint.Align.CENTER
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            }
            val dayPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = 24f
                textAlign = Paint.Align.CENTER
            }
            val chipPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.FILL }
            val chipTextPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = textColor
                textSize = 18f
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            }

            for (i in 0..6) {
                val c = (startCal.clone() as Calendar).apply { add(Calendar.DAY_OF_MONTH, i) }
                val iso = todayIso(c)
                val isToday = iso == todayIso
                val cx = colW * i + colW / 2f

                dowPaint.color = when (i) {
                    0 -> 0xFFE11D48.toInt()
                    6 -> 0xFF2563EB.toInt()
                    else -> mutedColor
                }
                canvas.drawText(dow[i], cx, 26f, dowPaint)

                if (isToday) {
                    chipPaint.color = textColor
                    canvas.drawCircle(cx, 58f, 20f, chipPaint)
                    dayPaint.color = if (isDarkColorInt(textColor)) 0xFFFFFFFF.toInt() else 0xFF181A20.toInt()
                    dayPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                } else {
                    dayPaint.color = textColor
                    dayPaint.typeface = Typeface.DEFAULT
                }
                canvas.drawText(c.get(Calendar.DAY_OF_MONTH).toString(), cx, 66f, dayPaint)

                val dayEvents = events.filter { it.occursOnIso(iso) }.take(3)
                var chipTop = 90f
                for (ev in dayEvents) {
                    val evColor = parseColorSafe(ev.accentColorHex, accentColor)
                    val bgAlpha = if (style.isDarkEffectiveBackground) 95 else 42
                    chipPaint.color = Color.argb(bgAlpha, Color.red(evColor), Color.green(evColor), Color.blue(evColor))
                    val rect = RectF(colW * i + 4f, chipTop, colW * (i + 1) - 4f, chipTop + 34f)
                    canvas.drawRoundRect(rect, 8f, 8f, chipPaint)

                    val truncated = ellipsizeText(ev.title, chipTextPaint, rect.width() - 10f)
                    canvas.drawText(truncated, rect.left + 5f, chipTop + 23f, chipTextPaint)
                    chipTop += 40f
                }
            }
            bmp
        } catch (_: Throwable) {
            null
        }
    }

    /** 이번 달 캘린더(4x4) Canvas 렌더링 비트맵 */
    fun renderFullMonthBitmap(
        now: Calendar,
        events: List<HaruchipWidgetCalendarEvent>,
        style: HaruchipWidgetStyle,
    ): Bitmap? {
        return try {
            val w = 720
            val h = 560
            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)

            val textColor = style.resolvedTextColor()
            val mutedColor = style.resolvedMutedColor()
            val accentColor = style.resolvedAccentColor()
            val year = now.get(Calendar.YEAR)
            val month = now.get(Calendar.MONTH) + 1
            val todayDay = now.get(Calendar.DAY_OF_MONTH)

            val firstCal = Calendar.getInstance().apply {
                clear()
                set(year, month - 1, 1)
            }
            val leading = firstCal.get(Calendar.DAY_OF_WEEK) - 1
            val daysInMonth = firstCal.getActualMaximum(Calendar.DAY_OF_MONTH)
            val rowCount = ((leading + daysInMonth + 6) / 7).coerceIn(4, 6)

            val dow = arrayOf("일", "월", "화", "수", "목", "금", "토")
            val colW = w / 7f
            val dowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = 20f
                textAlign = Paint.Align.CENTER
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            }
            for (c in 0..6) {
                dowPaint.color = when (c) {
                    0 -> 0xFFE11D48.toInt()
                    6 -> 0xFF2563EB.toInt()
                    else -> mutedColor
                }
                canvas.drawText(dow[c], colW * c + colW / 2f, 24f, dowPaint)
            }

            val startY = 42f
            val rowH = (h - startY) / rowCount
            val dayPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = 21f
                textAlign = Paint.Align.CENTER
            }
            val chipPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.FILL }
            val chipTextPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = textColor
                textSize = 15.5f
                typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            }

            for (r in 0 until rowCount) {
                val cellTop = startY + r * rowH
                for (c in 0..6) {
                    val dayNum = r * 7 + c - leading + 1
                    if (dayNum < 1 || dayNum > daysInMonth) continue
                    val cx = colW * c + colW / 2f
                    val isToday = dayNum == todayDay

                    if (isToday) {
                        chipPaint.color = textColor
                        canvas.drawCircle(cx, cellTop + 16f, 15f, chipPaint)
                        dayPaint.color = if (isDarkColorInt(textColor)) 0xFFFFFFFF.toInt() else 0xFF181A20.toInt()
                        dayPaint.typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
                    } else {
                        dayPaint.color = when (c) {
                            0 -> 0xFFE11D48.toInt()
                            6 -> 0xFF2563EB.toInt()
                            else -> textColor
                        }
                        dayPaint.typeface = Typeface.DEFAULT
                    }
                    canvas.drawText(dayNum.toString(), cx, cellTop + 23f, dayPaint)

                    val iso = String.format(Locale.US, "%04d-%02d-%02d", year, month, dayNum)
                    val dayEvents = events.filter { it.occursOnIso(iso) }.take(2)
                    var chipY = cellTop + 34f
                    for (ev in dayEvents) {
                        if (chipY + 22f > cellTop + rowH) break
                        val evColor = parseColorSafe(ev.accentColorHex, accentColor)
                        val bgAlpha = if (style.isDarkEffectiveBackground) 95 else 42
                        chipPaint.color = Color.argb(bgAlpha, Color.red(evColor), Color.green(evColor), Color.blue(evColor))
                        val rect = RectF(colW * c + 3f, chipY, colW * (c + 1) - 3f, chipY + 23f)
                        canvas.drawRoundRect(rect, 6f, 6f, chipPaint)
                        val truncated = ellipsizeText(ev.title, chipTextPaint, rect.width() - 6f)
                        canvas.drawText(truncated, rect.left + 3f, chipY + 17f, chipTextPaint)
                        chipY += 26f
                    }
                }
            }
            bmp
        } catch (_: Throwable) {
            null
        }
    }

    private fun ellipsizeText(text: String, paint: Paint, maxWidth: Float): String {
        if (paint.measureText(text) <= maxWidth) return text
        var end = text.length
        while (end > 1 && paint.measureText(text.substring(0, end) + "…") > maxWidth) {
            end--
        }
        return text.substring(0, end) + "…"
    }

    private fun decodeRoundedPhoto(path: String?, maxPx: Int, cornerRadius: Float): Bitmap? {
        // 불투명 사진은 RGB_565로 디코딩하고 360~420px 이하로 확실히 축소해 RemoteViews 메모리 초과(OOM)를 방지한다.
        val safeMax = maxPx.coerceIn(120, 420)
        return decodeSampled(path, safeMax, Bitmap.Config.RGB_565)
    }

    private fun parseDate(iso: String?): Calendar? {
        if (iso.isNullOrBlank()) return null
        return try {
            val parts = iso.trim().split("-")
            if (parts.size != 3) return null
            val y = parts[0].toIntOrNull() ?: return null
            val m = parts[1].toIntOrNull() ?: return null
            val d = parts[2].toIntOrNull() ?: return null
            Calendar.getInstance().apply {
                clear()
                set(y, m - 1, d)
                atMidnight()
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun Calendar.atMidnight() {
        set(Calendar.HOUR_OF_DAY, 0)
        set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
    }

    /** 위젯 아이콘/사진 비트맵 안전 로딩 (파일 누락·손상·OOM 방지, maxPx 이하 확실한 다운스케일). */
    fun decodeSampled(
        path: String?,
        maxPx: Int,
        preferredConfig: Bitmap.Config = Bitmap.Config.ARGB_8888,
    ): Bitmap? {
        if (path.isNullOrBlank()) return null
        return try {
            val file = File(path)
            if (!file.isFile || !file.canRead()) return null
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.path, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
            var sample = 1
            val safeMax = maxPx.coerceAtLeast(32)
            while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= safeMax) {
                sample *= 2
            }
            val opts = BitmapFactory.Options().apply {
                inSampleSize = sample
                inPreferredConfig = preferredConfig
            }
            val decoded = BitmapFactory.decodeFile(file.path, opts) ?: return null
            val largest = maxOf(decoded.width, decoded.height)
            if (largest > safeMax) {
                val scale = safeMax.toFloat() / largest.toFloat()
                val dstW = (decoded.width * scale).toInt().coerceAtLeast(1)
                val dstH = (decoded.height * scale).toInt().coerceAtLeast(1)
                val scaled = Bitmap.createScaledBitmap(decoded, dstW, dstH, true)
                if (scaled != decoded) decoded.recycle()
                scaled
            } else {
                decoded
            }
        } catch (_: Throwable) {
            null
        }
    }

    /** ConfigureActivity 상단 카드에 현재 앱 시뮬레이터 스타일을 한 줄로 요약한다. */
    fun describeStyle(style: HaruchipWidgetStyle): String {
        val opacityPct = (style.opacity.coerceIn(0f, 1f) * 100).toInt()
        val presetName = when (style.themePreset) {
            HaruchipWidgetKeys.STYLE_GLASS -> "투명 글래스"
            HaruchipWidgetKeys.STYLE_BLACK -> "다크 블랙"
            HaruchipWidgetKeys.STYLE_CATEGORY_COLOR -> "카테고리 테마색"
            HaruchipWidgetKeys.STYLE_CATEGORY_PHOTO -> "카테고리 배경 사진"
            HaruchipWidgetKeys.STYLE_PHOTO -> "배경 사진"
            HaruchipWidgetKeys.STYLE_CUSTOM_COLOR -> "사용자 단색"
            else -> "화이트"
        }
        return "$presetName · 투명도 $opacityPct%"
    }

    /** Android 15/16 Edge-to-Edge 환경에서도 하단 버튼이 내비게이션 바에 가려지지 않도록 시스템 바 인셋 패딩을 적용한다. */
    fun applySystemBarInsetsPadding(
        view: View,
        baseLeftDp: Int = 20,
        baseTopDp: Int = 20,
        baseRightDp: Int = 20,
        baseBottomDp: Int = 20,
    ) {
        val density = view.resources.displayMetrics.density
        val baseL = (baseLeftDp * density).toInt()
        val baseT = (baseTopDp * density).toInt()
        val baseR = (baseRightDp * density).toInt()
        val baseB = (baseBottomDp * density).toInt()
        view.setOnApplyWindowInsetsListener { v, insets ->
            val leftInset: Int
            val topInset: Int
            val rightInset: Int
            val bottomInset: Int
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val sys = insets.getInsets(WindowInsets.Type.systemBars())
                leftInset = sys.left
                topInset = sys.top
                rightInset = sys.right
                bottomInset = sys.bottom
            } else {
                @Suppress("DEPRECATION")
                leftInset = insets.systemWindowInsetLeft
                @Suppress("DEPRECATION")
                topInset = insets.systemWindowInsetTop
                @Suppress("DEPRECATION")
                rightInset = insets.systemWindowInsetRight
                @Suppress("DEPRECATION")
                bottomInset = insets.systemWindowInsetBottom
            }
            v.setPadding(
                baseL + leftInset,
                baseT + topInset,
                baseR + rightInset,
                baseB + bottomInset,
            )
            insets
        }
        view.requestApplyInsets()
    }

    /** `앱에서 더 꾸미기` 버튼 탭 시 앱 내 모바일 위젯 시뮬레이터로 직접 이동하는 Intent 생성 */
    fun createWidgetStudioIntent(
        context: Context,
        appWidgetId: Int = AppWidgetManager.INVALID_APPWIDGET_ID,
        sizeKey: String? = null,
    ): Intent {
        val uriBuilder = Uri.Builder()
            .scheme("haruchip")
            .authority("widget-studio")
        if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID && appWidgetId > 0) {
            uriBuilder.appendQueryParameter("appWidgetId", appWidgetId.toString())
        }
        if (!sizeKey.isNullOrBlank()) {
            uriBuilder.appendQueryParameter("sizeKey", HaruchipWidgetKeys.normalizeSizeKey(sizeKey))
        }
        return Intent(Intent.ACTION_VIEW, uriBuilder.build(), context, MainActivity::class.java).apply {
            putExtra(HaruchipWidgetKeys.EXTRA_HARUCHIP_ROUTE, HaruchipWidgetKeys.ROUTE_WIDGET_STUDIO)
            if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID && appWidgetId > 0) {
                putExtra(HaruchipWidgetKeys.EXTRA_WIDGET_ID, appWidgetId)
            }
            if (!sizeKey.isNullOrBlank()) {
                putExtra(HaruchipWidgetKeys.EXTRA_WIDGET_SIZE_KEY, HaruchipWidgetKeys.normalizeSizeKey(sizeKey))
            }
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
    }

    /** 앱 시뮬레이터에서 `위젯에 적용` 실행 시 설치된 모든 하루칩 홈·잠금화면 위젯을 즉시 갱신한다. */
    fun refreshAllInstalledWidgets(context: Context) {
        try {
            val mgr = AppWidgetManager.getInstance(context)
            val prefs = HomeWidgetPlugin.getData(context)

            fun updateProvider(cls: Class<*>, updater: (Int) -> Unit) {
                try {
                    val ids = mgr.getAppWidgetIds(ComponentName(context, cls))
                    for (id in ids) {
                        updater(id)
                    }
                } catch (_: Throwable) {
                }
            }

            updateProvider(HaruchipDdayWidget::class.java) { id ->
                HaruchipDdayWidget.updateSingleWidget(context, mgr, id, prefs)
            }
            updateProvider(HaruchipLockSummaryWidget::class.java) { id ->
                HaruchipLockSummaryWidget.updateSingleWidget(context, mgr, id, prefs)
            }
            updateProvider(HaruchipTodayWidget::class.java) { id ->
                HaruchipTodayWidget.updateSingleWidget(context, mgr, id, prefs)
            }
            updateProvider(HaruchipTodayMiniCalWidget::class.java) { id ->
                HaruchipTodayMiniCalWidget.updateSingleWidget(context, mgr, id, prefs)
            }
            updateProvider(HaruchipWeekWidget::class.java) { id ->
                HaruchipWeekWidget.updateSingleWidget(context, mgr, id, prefs)
            }
            updateProvider(HaruchipMonthWidget::class.java) { id ->
                HaruchipMonthWidget.updateSingleWidget(context, mgr, id, prefs)
            }
            try {
                val listIds = mgr.getAppWidgetIds(ComponentName(context, HaruchipListWidget::class.java))
                if (listIds.isNotEmpty()) {
                    val broadcast = Intent(context, HaruchipListWidget::class.java).apply {
                        action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                        putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, listIds)
                    }
                    context.sendBroadcast(broadcast)
                }
            } catch (_: Throwable) {
            }
        } catch (_: Throwable) {
        }
    }
}
