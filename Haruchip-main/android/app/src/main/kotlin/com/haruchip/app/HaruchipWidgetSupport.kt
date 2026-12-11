package com.haruchip.app

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.os.Build
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.Calendar
import java.util.concurrent.TimeUnit

/** Flutter `HomeWidgetKeys` 와 같은 저장 키 (lib/core/services/home_widget_sync_service.dart) */
object HaruchipWidgetKeys {
    const val PINNED_DDAY_PAYLOAD = "pinned_dday_payload"
    const val UPCOMING_LIST_PAYLOAD = "upcoming_list_payload"
    const val ALL_DDAYS_PAYLOAD = "all_ddays_payload"
    const val WIDGET_THEME_CONFIG = "widget_theme_config"

    // 하위 호환 단건 키
    const val TITLE = "haruchip_title"
    const val DATE = "haruchip_date"
    const val ICON_PATH = "haruchip_icon_path"
    const val LIST = "haruchip_list"

    // 단순 2종 카드 스타일 식별자
    const val STYLE_WHITE = "white"
    const val STYLE_GLASS = "glass"

    fun widgetPinnedItemPrefKey(appWidgetId: Int): String =
        "haruchip_widget_item_id_$appWidgetId"

    fun widgetStylePrefKey(appWidgetId: Int): String =
        "haruchip_widget_style_$appWidgetId"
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
)

/** 단순화된 위젯 테마 설정 (순백 화이트 / 투명 유리 2종만 지원) */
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

    fun todayKoreanHeader(now: Calendar = Calendar.getInstance()): String {
        return try {
            val weekdays = arrayOf("일요일", "월요일", "화요일", "수요일", "목요일", "금요일", "토요일")
            val month = now.get(Calendar.MONTH) + 1
            val day = now.get(Calendar.DAY_OF_MONTH)
            val dow = weekdays[(now.get(Calendar.DAY_OF_WEEK) - 1).coerceIn(0, 6)]
            "${month}월 ${day}일 $dow"
        } catch (_: Throwable) {
            "다가오는 일정"
        }
    }

    /**
     * "yyyy-MM-dd" → "D-12" / "D-day" / "D+3" (또는 카운트업이면 "N일").
     * 앱을 열지 않아도 자정이 지나면 위젯이 날짜를 직접 다시 계산한다.
     */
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

    /** 리스트 행 좌측 컬러 도트 비트맵 생성 (실패 시 null 반환 → XML 기본 drawable 폴백) */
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

    /**
     * 위젯 아이콘 비트맵 안전 로딩 (파일 누락·손상·OOM 등 모든 예외 시 null 폴백).
     */
    fun decodeSampled(path: String?, maxPx: Int): Bitmap? {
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
            val opts = BitmapFactory.Options().apply { inSampleSize = sample }
            BitmapFactory.decodeFile(file.path, opts)
        } catch (_: Throwable) {
            null
        }
    }
}
