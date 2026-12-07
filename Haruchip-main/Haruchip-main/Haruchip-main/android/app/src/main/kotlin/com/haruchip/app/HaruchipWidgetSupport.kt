package com.haruchip.app

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.File
import java.util.Calendar
import java.util.concurrent.TimeUnit

/** Flutter `HomeWidgetKeys` 와 같은 저장 키 (lib/features/widgets/services/home_widget_sync_service.dart) */
object HaruchipWidgetKeys {
    const val TITLE = "haruchip_title"
    const val DATE = "haruchip_date"
    const val ICON_PATH = "haruchip_icon_path"
    const val PHOTO_PATH = "haruchip_photo_path"
    const val LIST = "haruchip_list"
}

object HaruchipWidgetSupport {

    /**
     * "yyyy-MM-dd" → "D-12" / "D-day" / "D+3".
     * 앱을 열지 않아도 날짜가 바뀌면 위젯이 직접 다시 계산한다 (updatePeriodMillis 1시간).
     * 앱의 dDayLabel() 과 같은 규칙.
     */
    fun ddayLabel(isoDate: String?, now: Calendar = Calendar.getInstance()): String {
        val target = parseDate(isoDate) ?: return ""
        val today = (now.clone() as Calendar).apply { atMidnight() }
        val diffMs = target.timeInMillis - today.timeInMillis
        val days = Math.round(diffMs.toDouble() / TimeUnit.DAYS.toMillis(1)).toInt()
        return when {
            days == 0 -> "D-day"
            days > 0 -> "D-$days"
            else -> "D+${-days}"
        }
    }

    private fun parseDate(iso: String?): Calendar? {
        if (iso.isNullOrBlank()) return null
        val parts = iso.split("-")
        if (parts.size != 3) return null
        val y = parts[0].toIntOrNull() ?: return null
        val m = parts[1].toIntOrNull() ?: return null
        val d = parts[2].toIntOrNull() ?: return null
        return Calendar.getInstance().apply {
            clear()
            set(y, m - 1, d)
            atMidnight()
        }
    }

    private fun Calendar.atMidnight() {
        set(Calendar.HOUR_OF_DAY, 0)
        set(Calendar.MINUTE, 0)
        set(Calendar.SECOND, 0)
        set(Calendar.MILLISECOND, 0)
    }

    /**
     * 위젯 비트맵은 프로세스 간 전달 한도가 있어 큰 사진을 그대로 넣으면 위젯이 안 그려진다 →
     * 긴 변이 [maxPx] 근처가 되게 줄여서 읽는다. 파일이 없거나 깨졌으면 null.
     */
    fun decodeSampled(path: String?, maxPx: Int): Bitmap? {
        if (path.isNullOrBlank()) return null
        val file = File(path)
        if (!file.isFile) return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxPx) sample *= 2
        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        return try {
            BitmapFactory.decodeFile(file.path, opts)
        } catch (e: OutOfMemoryError) {
            null
        }
    }
}
