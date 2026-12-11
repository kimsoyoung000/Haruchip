import Foundation
import SwiftUI
import UIKit

/// Flutter `HomeWidgetKeys` 와 일치하는 공유 스토리지 키 (App Group: group.com.haruchip.app)
enum HaruchipWidgetKeys {
    static let appGroupId = "group.com.haruchip.app"

    static let pinnedDdayPayload = "pinned_dday_payload"
    static let upcomingListPayload = "upcoming_list_payload"
    static let allDdaysPayload = "all_ddays_payload"
    static let widgetThemeConfig = "widget_theme_config"

    // 하위 호환 단건 키
    static let legacyTitle = "haruchip_title"
    static let legacyDate = "haruchip_date"
    static let legacyPhotoPath = "haruchip_photo_path"
}

/// 확장형 위젯 테마 설정 (Flutter `WidgetThemeConfig` JSON 규격과 1:1 매핑)
struct WidgetThemeConfig: Codable, Hashable {
    var widgetType: String = "pinned_dday"
    var pinnedItemId: String? = nil
    var pinnedCategoryId: String? = nil
    var themeId: String = "haruchip_pure_white"
    var isPremiumTheme: Bool = false
    var backgroundType: String = "solid" // solid | photo | theme_asset
    var backgroundColorHex: String = "#FFFFFF"
    var backgroundImagePath: String? = nil
    var textColorHex: String = "#191F28"
    var accentColorHex: String = "#1E293B"
    var fontStyleKey: String = "default"
    var showDate: Bool = true
    var borderColorHex: String = "#E5E8EB"
    var cardRadius: Double = 20.0
    var themeAssetKey: String? = nil

    static let defaultConfig = WidgetThemeConfig()

    var backgroundColor: Color { Color(hex: backgroundColorHex) ?? Color.white }
    var textColor: Color { Color(hex: textColorHex) ?? Color(hex: "#191F28")! }
    var accentColor: Color { Color(hex: accentColorHex) ?? Color(hex: "#1E293B")! }
    var borderColor: Color { Color(hex: borderColorHex) ?? Color(hex: "#E5E8EB")! }

    var isDarkSurface: Bool {
        UIColor(backgroundColor).haruchipIsDark
    }

    var mutedTextColor: Color {
        isDarkSurface ? Color(hex: "#9CA3AF")! : Color(hex: "#6B7684")!
    }

    var dividerColor: Color {
        isDarkSurface ? Color(hex: "#1F2937")! : Color(hex: "#F2F4F6")!
    }

    var fontDesign: Font.Design {
        switch fontStyleKey {
        case "rounded": return .rounded
        case "serif": return .serif
        case "mono": return .monospaced
        default: return .default
        }
    }

    func resolvedBackgroundImage() -> UIImage? {
        guard backgroundType == "photo",
              let path = backgroundImagePath,
              !path.isEmpty,
              FileManager.default.fileExists(atPath: path) else {
            return nil
        }
        return UIImage(contentsOfFile: path)
    }
}

/// 단일 활성 D-Day 항목 (Flutter `WidgetDdayItem` JSON 규격과 1:1 매핑)
struct WidgetDdayItem: Codable, Identifiable, Hashable {
    let id: String
    let categoryId: String
    let categoryKey: String
    let categoryName: String
    let title: String
    let targetDate: String
    let ddayText: String
    let isCountUp: Bool
    let accentColorHex: String
    let iconKey: String?
    let localPhotoPath: String?

    var accentColor: Color {
        Color(hex: accentColorHex) ?? Color(hex: "#1E293B")!
    }

    /// 자정이 지나도 앱을 열지 않고 날짜 기준으로 실시간 D-Day 계산
    func computedDdayText(relativeTo now: Date = Date()) -> String {
        guard let target = HaruchipDateHelper.parseIsoDate(targetDate) else {
            return ddayText
        }
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: now)
        let targetStart = cal.startOfDay(for: target)
        if isCountUp {
            let diff = cal.dateComponents([.day], from: targetStart, to: todayStart).day ?? 0
            return "\(max(1, diff + 1))일"
        }
        let diff = cal.dateComponents([.day], from: todayStart, to: targetStart).day ?? 0
        if diff == 0 { return "D-day" }
        return diff > 0 ? "D-\(diff)" : "D+\(abs(diff))"
    }

    var formattedDotDate: String {
        targetDate.replacingOccurrences(of: "-", with: ".")
    }

    var shortMonthDay: String {
        let parts = targetDate.split(separator: "-")
        guard parts.count == 3 else { return targetDate }
        return "\(parts[1]).\(parts[2])"
    }

    /// 잠금화면 원형 위젯용 짧은 숫자 표기
    func compactNumber(relativeTo now: Date = Date()) -> String {
        let raw = computedDdayText(relativeTo: now)
        if raw == "D-day" { return "DAY" }
        return raw
            .replacingOccurrences(of: "D-", with: "")
            .replacingOccurrences(of: "D+", with: "+")
            .replacingOccurrences(of: "일", with: "")
    }
}

struct WidgetPinnedPayload: Codable {
    let item: WidgetDdayItem?
    let theme: WidgetThemeConfig
    let updatedAt: String?
}

struct WidgetUpcomingListPayload: Codable {
    let todayLabel: String?
    let items: [WidgetDdayItem]
    let theme: WidgetThemeConfig
    let updatedAt: String?
}

/// App Group UserDefaults 에서 Flutter가 동기화한 JSON 페이로드를 안전하게 읽는 스토어
enum HaruchipWidgetStore {
    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: HaruchipWidgetKeys.appGroupId)
    }

    static func loadThemeConfig() -> WidgetThemeConfig {
        guard let raw = defaults?.string(forKey: HaruchipWidgetKeys.widgetThemeConfig),
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(WidgetThemeConfig.self, from: data) else {
            return .defaultConfig
        }
        return decoded
    }

    static func loadAllDdays() -> [WidgetDdayItem] {
        guard let raw = defaults?.string(forKey: HaruchipWidgetKeys.allDdaysPayload),
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([WidgetDdayItem].self, from: data) else {
            return []
        }
        return decoded
    }

    static func loadPinnedPayload(preferredItemId: String? = nil) -> WidgetPinnedPayload {
        let fallbackTheme = loadThemeConfig()
        let basePayload: WidgetPinnedPayload? = {
            guard let raw = defaults?.string(forKey: HaruchipWidgetKeys.pinnedDdayPayload),
                  let data = raw.data(using: .utf8) else {
                return nil
            }
            return try? JSONDecoder().decode(WidgetPinnedPayload.self, from: data)
        }()

        let theme = basePayload?.theme ?? fallbackTheme

        if let preferredId = preferredItemId, !preferredId.isEmpty {
            let all = loadAllDdays()
            if let matched = all.first(where: { $0.id == preferredId }) {
                return WidgetPinnedPayload(item: matched, theme: theme, updatedAt: basePayload?.updatedAt)
            }
        }

        if let payload = basePayload {
            return payload
        }

        // 하위 호환 키 폴백
        if let title = defaults?.string(forKey: HaruchipWidgetKeys.legacyTitle),
           let date = defaults?.string(forKey: HaruchipWidgetKeys.legacyDate),
           !title.isEmpty {
            let legacyItem = WidgetDdayItem(
                id: "legacy",
                categoryId: "plan",
                categoryKey: "plan",
                categoryName: "하루칩",
                title: title,
                targetDate: date,
                ddayText: "",
                isCountUp: false,
                accentColorHex: "#1E293B",
                iconKey: nil,
                localPhotoPath: defaults?.string(forKey: HaruchipWidgetKeys.legacyPhotoPath)
            )
            return WidgetPinnedPayload(item: legacyItem, theme: theme, updatedAt: nil)
        }

        return WidgetPinnedPayload(item: nil, theme: theme, updatedAt: nil)
    }

    static func loadUpcomingListPayload() -> WidgetUpcomingListPayload {
        let fallbackTheme = loadThemeConfig()
        guard let raw = defaults?.string(forKey: HaruchipWidgetKeys.upcomingListPayload),
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(WidgetUpcomingListPayload.self, from: data) else {
            return WidgetUpcomingListPayload(
                todayLabel: HaruchipDateHelper.koreanTodayHeader(),
                items: [],
                theme: fallbackTheme,
                updatedAt: nil
            )
        }
        return decoded
    }
}

enum HaruchipDateHelper {
    private static let isoFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func parseIsoDate(_ raw: String) -> Date? {
        isoFormatter.date(from: raw)
    }

    static func koreanTodayHeader(for date: Date = Date()) -> String {
        let cal = Calendar.current
        let month = cal.component(.month, from: date)
        let day = cal.component(.day, from: date)
        let weekdays = ["일요일", "월요일", "화요일", "수요일", "목요일", "금요일", "토요일"]
        let idx = max(0, min(6, cal.component(.weekday, from: date) - 1))
        return "\(month)월 \(day)일 \(weekdays[idx])"
    }

    static func nextMidnight(after date: Date = Date()) -> Date {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: date) ?? date.addingTimeInterval(3600 * 6)
        return cal.startOfDay(for: tomorrow)
    }
}

extension Color {
    init?(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6 || cleaned.count == 8,
              let value = UInt64(cleaned, radix: 16) else {
            return nil
        }
        if cleaned.count == 6 {
            let r = Double((value & 0xFF0000) >> 16) / 255.0
            let g = Double((value & 0x00FF00) >> 8) / 255.0
            let b = Double(value & 0x0000FF) / 255.0
            self.init(.sRGB, red: r, green: g, blue: b, opacity: 1.0)
        } else {
            let a = Double((value & 0xFF000000) >> 24) / 255.0
            let r = Double((value & 0x00FF0000) >> 16) / 255.0
            let g = Double((value & 0x0000FF00) >> 8) / 255.0
            let b = Double(value & 0x000000FF) / 255.0
            self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
        }
    }
}

private extension UIColor {
    var haruchipIsDark: Bool {
        var r: CGFloat = 1
        var g: CGFloat = 1
        var b: CGFloat = 1
        var a: CGFloat = 1
        getRed(&r, green: &g, blue: &b, alpha: &a)
        let luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b
        return luminance < 0.45
    }
}
