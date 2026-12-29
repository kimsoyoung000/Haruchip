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
    static let widgetStyleConfig = "widget_style_config"
    static let calendarEventsPayload = "calendar_events_payload"

    // 하위 호환 단건 키
    static let legacyTitle = "haruchip_title"
    static let legacyDate = "haruchip_date"
    static let iconPath = "haruchip_icon_path"
    static let iconKey = "haruchip_icon_key"
    static let iconEmoji = "haruchip_icon_emoji"
    static let legacyPhotoPath = "haruchip_photo_path"
}

/// 위젯 통합 스타일 설정 (Flutter `WidgetStyleConfig` JSON 1:1 매핑)
struct WidgetStyleConfig: Codable, Hashable {
    var themePreset: String = "white" // white | black | glass | photo | category_color | category_photo | custom_color
    var opacity: Double = 1.0
    var textColorMode: String = "auto" // auto | white | black | accent
    var customTextColorHex: String = "#1E293B"
    var accentColorHex: String = "#1E293B"
    var backgroundImagePath: String? = nil
    var categoryBackgroundColorHex: String? = nil
    var categoryBackgroundPhotoPath: String? = nil
    var customBackgroundColorHex: String? = nil
    var photoOverlayMode: String = "dark" // dark | light
    var showDate: Bool = true
    var myEventsOnly: Bool = false
    var customTitle: String? = nil
    var fontStyleKey: String = "default"
    var cardRadius: Double = 20.0

    static let defaultConfig = WidgetStyleConfig()

    enum CodingKeys: String, CodingKey {
        case themePreset, opacity, textColorMode, customTextColorHex, accentColorHex
        case backgroundImagePath, categoryBackgroundColorHex, categoryBackgroundPhotoPath
        case customBackgroundColorHex, photoOverlayMode
        case showDate, myEventsOnly, customTitle, fontStyleKey, cardRadius
    }

    init(
        themePreset: String = "white",
        opacity: Double = 1.0,
        textColorMode: String = "auto",
        customTextColorHex: String = "#1E293B",
        accentColorHex: String = "#1E293B",
        backgroundImagePath: String? = nil,
        categoryBackgroundColorHex: String? = nil,
        categoryBackgroundPhotoPath: String? = nil,
        customBackgroundColorHex: String? = nil,
        photoOverlayMode: String = "dark",
        showDate: Bool = true,
        myEventsOnly: Bool = false,
        customTitle: String? = nil,
        fontStyleKey: String = "default",
        cardRadius: Double = 20.0
    ) {
        self.themePreset = themePreset
        self.opacity = opacity
        self.textColorMode = textColorMode
        self.customTextColorHex = customTextColorHex
        self.accentColorHex = accentColorHex
        self.backgroundImagePath = backgroundImagePath
        self.categoryBackgroundColorHex = categoryBackgroundColorHex
        self.categoryBackgroundPhotoPath = categoryBackgroundPhotoPath
        self.customBackgroundColorHex = customBackgroundColorHex
        self.photoOverlayMode = photoOverlayMode
        self.showDate = showDate
        self.myEventsOnly = myEventsOnly
        self.customTitle = customTitle
        self.fontStyleKey = fontStyleKey
        self.cardRadius = cardRadius
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.themePreset = (try? c.decodeIfPresent(String.self, forKey: .themePreset)) ?? "white"
        self.opacity = min(1.0, max(0.0, (try? c.decodeIfPresent(Double.self, forKey: .opacity)) ?? 1.0))
        self.textColorMode = (try? c.decodeIfPresent(String.self, forKey: .textColorMode)) ?? "auto"
        self.customTextColorHex = (try? c.decodeIfPresent(String.self, forKey: .customTextColorHex)) ?? "#1E293B"
        self.accentColorHex = (try? c.decodeIfPresent(String.self, forKey: .accentColorHex)) ?? "#1E293B"
        self.backgroundImagePath = try? c.decodeIfPresent(String.self, forKey: .backgroundImagePath)
        self.categoryBackgroundColorHex = try? c.decodeIfPresent(String.self, forKey: .categoryBackgroundColorHex)
        self.categoryBackgroundPhotoPath = try? c.decodeIfPresent(String.self, forKey: .categoryBackgroundPhotoPath)
        self.customBackgroundColorHex = try? c.decodeIfPresent(String.self, forKey: .customBackgroundColorHex)
        self.photoOverlayMode = (try? c.decodeIfPresent(String.self, forKey: .photoOverlayMode)) ?? "dark"
        self.showDate = (try? c.decodeIfPresent(Bool.self, forKey: .showDate)) ?? true
        self.myEventsOnly = (try? c.decodeIfPresent(Bool.self, forKey: .myEventsOnly)) ?? false
        self.customTitle = try? c.decodeIfPresent(String.self, forKey: .customTitle)
        self.fontStyleKey = (try? c.decodeIfPresent(String.self, forKey: .fontStyleKey)) ?? "default"
        self.cardRadius = (try? c.decodeIfPresent(Double.self, forKey: .cardRadius)) ?? 20.0
    }

    var isGlass: Bool { themePreset == "glass" }
    var isBlack: Bool { themePreset == "black" }
    var isCategoryColor: Bool { themePreset == "category_color" }
    var isCategoryPhoto: Bool { themePreset == "category_photo" }
    var isCustomColor: Bool { themePreset == "custom_color" }
    var isLightPhotoOverlay: Bool { photoOverlayMode == "light" }
    var effectiveCategoryColorHex: String {
        let cleaned = (categoryBackgroundColorHex ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "#F7E4E6" : cleaned
    }
    var effectiveCategoryColor: Color {
        Color(hex: effectiveCategoryColorHex) ?? Color(hex: "#F7E4E6")!
    }
    var effectiveCustomColorHex: String {
        let cleaned = (customBackgroundColorHex ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "#F2F4F8" : cleaned
    }
    var effectiveCustomColor: Color {
        Color(hex: effectiveCustomColorHex) ?? Color(hex: "#F2F4F8")!
    }
    var activePhotoPath: String? {
        if isCategoryPhoto {
            let p = (categoryBackgroundPhotoPath ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return p.isEmpty ? nil : p
        }
        if themePreset == "photo" {
            let p = (backgroundImagePath ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return p.isEmpty ? nil : p
        }
        return nil
    }
    var isPhoto: Bool { activePhotoPath != nil }
    var isDarkEffectiveBackground: Bool {
        if isPhoto { return !isLightPhotoOverlay }
        if isBlack { return true }
        if isCustomColor {
            if opacity < 0.35 { return true }
            return UIColor(effectiveCustomColor).haruchipIsDark
        }
        if isCategoryColor || isCategoryPhoto {
            if opacity < 0.35 { return true }
            return UIColor(effectiveCategoryColor).haruchipIsDark
        }
        return opacity < 0.35
    }
    var isDarkSurface: Bool { isDarkEffectiveBackground }

    var fontDesign: Font.Design {
        switch fontStyleKey {
        case "rounded": return .rounded
        case "serif": return .serif
        case "mono": return .monospaced
        default: return .default
        }
    }

    var resolvedTextColor: Color {
        switch textColorMode {
        case "white": return .white
        case "black": return Color(hex: "#191F28")!
        case "accent": return Color(hex: customTextColorHex) ?? Color(hex: "#1E293B")!
        default:
            return isDarkEffectiveBackground ? .white : Color(hex: "#191F28")!
        }
    }

    var resolvedMutedColor: Color {
        switch textColorMode {
        case "white": return Color.white.opacity(0.84)
        case "black": return Color(hex: "#4B5563")!
        case "accent": return isDarkEffectiveBackground ? Color.white.opacity(0.82) : Color(hex: "#5B6472")!
        default:
            if isPhoto { return Color.white.opacity(0.88) }
            if isBlack { return Color(hex: "#B8C0CC")! }
            if isDarkEffectiveBackground { return Color.white.opacity(0.88) }
            if isGlass { return Color(hex: "#333D4B")! }
            return Color(hex: "#5B6472")!
        }
    }

    func resolvedAccentColor(itemAccentHex: String? = nil) -> Color {
        switch textColorMode {
        case "white": return .white
        case "black": return Color(hex: "#191F28")!
        case "accent": return Color(hex: customTextColorHex) ?? Color(hex: "#1E293B")!
        default:
            if isPhoto { return .white }
            if isBlack { return Color(hex: "#93C5FD")! }
            if isDarkEffectiveBackground { return .white }
            return Color(hex: itemAccentHex ?? accentColorHex) ?? Color(hex: "#1E293B")!
        }
    }

    func resolvedBackgroundImage() -> UIImage? {
        guard let path = activePhotoPath,
              FileManager.default.fileExists(atPath: path) else {
            return nil
        }
        return UIImage(contentsOfFile: path)
    }
}

/// 확장형 위젯 테마 설정 (하위 호환 유지)
struct WidgetThemeConfig: Codable, Hashable {
    var widgetType: String = "pinned_dday"
    var pinnedItemId: String? = nil
    var pinnedCategoryId: String? = nil
    var themeId: String = "haruchip_pure_white"
    var isPremiumTheme: Bool = false
    var backgroundType: String = "solid"
    var backgroundColorHex: String = "#FFFFFF"
    var backgroundImagePath: String? = nil
    var textColorHex: String = "#191F28"
    var accentColorHex: String = "#1E293B"
    var fontStyleKey: String = "default"
    var showDate: Bool = true
    var borderColorHex: String = "#E5E8EB"
    var cardRadius: Double = 20.0
    var themeAssetKey: String? = nil
    var opacity: Double = 0.72
    var textColorMode: String = "auto"
    var customTextColorHex: String = "#1E293B"
    var myEventsOnly: Bool = false
    var customTitle: String? = nil

    static let defaultConfig = WidgetThemeConfig()

    enum CodingKeys: String, CodingKey {
        case widgetType, pinnedItemId, pinnedCategoryId, themeId, isPremiumTheme
        case backgroundType, backgroundColorHex, backgroundImagePath, textColorHex
        case accentColorHex, fontStyleKey, showDate, borderColorHex, cardRadius
        case themeAssetKey, opacity, textColorMode, customTextColorHex, myEventsOnly, customTitle
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.widgetType = (try? c.decodeIfPresent(String.self, forKey: .widgetType)) ?? "pinned_dday"
        self.pinnedItemId = try? c.decodeIfPresent(String.self, forKey: .pinnedItemId)
        self.pinnedCategoryId = try? c.decodeIfPresent(String.self, forKey: .pinnedCategoryId)
        self.themeId = (try? c.decodeIfPresent(String.self, forKey: .themeId)) ?? "haruchip_pure_white"
        self.isPremiumTheme = (try? c.decodeIfPresent(Bool.self, forKey: .isPremiumTheme)) ?? false
        self.backgroundType = (try? c.decodeIfPresent(String.self, forKey: .backgroundType)) ?? "solid"
        self.backgroundColorHex = (try? c.decodeIfPresent(String.self, forKey: .backgroundColorHex)) ?? "#FFFFFF"
        self.backgroundImagePath = try? c.decodeIfPresent(String.self, forKey: .backgroundImagePath)
        self.textColorHex = (try? c.decodeIfPresent(String.self, forKey: .textColorHex)) ?? "#191F28"
        self.accentColorHex = (try? c.decodeIfPresent(String.self, forKey: .accentColorHex)) ?? "#1E293B"
        self.fontStyleKey = (try? c.decodeIfPresent(String.self, forKey: .fontStyleKey)) ?? "default"
        self.showDate = (try? c.decodeIfPresent(Bool.self, forKey: .showDate)) ?? true
        self.borderColorHex = (try? c.decodeIfPresent(String.self, forKey: .borderColorHex)) ?? "#E5E8EB"
        self.cardRadius = (try? c.decodeIfPresent(Double.self, forKey: .cardRadius)) ?? 20.0
        self.themeAssetKey = try? c.decodeIfPresent(String.self, forKey: .themeAssetKey)
        self.opacity = min(1.0, max(0.0, (try? c.decodeIfPresent(Double.self, forKey: .opacity)) ?? 1.0))
        self.textColorMode = (try? c.decodeIfPresent(String.self, forKey: .textColorMode)) ?? "auto"
        self.customTextColorHex = (try? c.decodeIfPresent(String.self, forKey: .customTextColorHex)) ?? "#1E293B"
        self.myEventsOnly = (try? c.decodeIfPresent(Bool.self, forKey: .myEventsOnly)) ?? false
        self.customTitle = try? c.decodeIfPresent(String.self, forKey: .customTitle)
    }

    var backgroundColor: Color { Color(hex: backgroundColorHex) ?? Color.white }
    var textColor: Color { Color(hex: textColorHex) ?? Color(hex: "#191F28")! }
    var accentColor: Color { Color(hex: accentColorHex) ?? Color(hex: "#1E293B")! }
    var borderColor: Color { Color(hex: borderColorHex) ?? Color(hex: "#E5E8EB")! }
    var isDarkSurface: Bool { UIColor(backgroundColor).haruchipIsDark }
    var mutedTextColor: Color { isDarkSurface ? Color(hex: "#9CA3AF")! : Color(hex: "#6B7684")! }
    var dividerColor: Color { isDarkSurface ? Color(hex: "#1F2937")! : Color(hex: "#F2F4F6")! }
    var fontDesign: Font.Design {
        switch fontStyleKey {
        case "rounded": return .rounded
        case "serif": return .serif
        case "mono": return .monospaced
        default: return .default
        }
    }

    func toStyleConfig() -> WidgetStyleConfig {
        let preset: String
        if backgroundType == "category_photo" || themeId == "haruchip_category_photo" {
            preset = "category_photo"
        } else if backgroundType == "category_color" || themeId == "haruchip_category_color" {
            preset = "category_color"
        } else if backgroundType == "photo", !(backgroundImagePath ?? "").isEmpty {
            preset = "photo"
        } else if backgroundType == "glass" || themeId == "haruchip_glass" {
            preset = "glass"
        } else if themeId == "haruchip_dark_black" || isDarkSurface {
            preset = "black"
        } else {
            preset = "white"
        }
        return WidgetStyleConfig(
            themePreset: preset,
            opacity: opacity,
            textColorMode: textColorMode,
            customTextColorHex: customTextColorHex,
            accentColorHex: accentColorHex,
            backgroundImagePath: preset == "photo" ? backgroundImagePath : nil,
            categoryBackgroundColorHex: (preset == "category_color" || preset == "category_photo") ? backgroundColorHex : nil,
            categoryBackgroundPhotoPath: preset == "category_photo" ? backgroundImagePath : nil,
            showDate: showDate,
            myEventsOnly: myEventsOnly,
            customTitle: customTitle,
            fontStyleKey: fontStyleKey,
            cardRadius: cardRadius
        )
    }
}

/// 단일 활성 D-Day 항목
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

    var formattedDotDateWithWeekday: String {
        guard let date = HaruchipDateHelper.parseIsoDate(targetDate) else {
            return formattedDotDate
        }
        let shortWeekdays = ["일", "월", "화", "수", "목", "금", "토"]
        let idx = max(0, min(6, Calendar.current.component(.weekday, from: date) - 1))
        return "\(formattedDotDate) (\(shortWeekdays[idx]))"
    }

    var shortMonthDay: String {
        let parts = targetDate.split(separator: "-")
        guard parts.count == 3 else { return targetDate }
        return "\(parts[1]).\(parts[2])"
    }

    func compactNumber(relativeTo now: Date = Date()) -> String {
        let raw = computedDdayText(relativeTo: now)
        if raw == "D-day" { return "DAY" }
        return raw
            .replacingOccurrences(of: "D-", with: "")
            .replacingOccurrences(of: "D+", with: "+")
            .replacingOccurrences(of: "일", with: "")
    }
}

/// 캘린더 계열 위젯 공용 일정 모델
struct WidgetCalendarEventItem: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let dateIso: String
    let endDateIso: String?
    let timeLabel: String?
    let isAllDay: Bool
    let categoryKey: String
    let accentColorHex: String
    let isPersonal: Bool

    var accentColor: Color {
        Color(hex: accentColorHex) ?? Color(hex: "#1E293B")!
    }

    func occursOnIso(_ dayIso: String) -> Bool {
        let end = (endDateIso != nil && !endDateIso!.isEmpty) ? endDateIso! : dateIso
        return dayIso >= dateIso && dayIso <= end
    }
}

struct WidgetCalendarPayload: Codable {
    let todayIso: String
    let todayLabel: String
    let monthLabel: String
    let weekRangeLabel: String
    let myEventsOnly: Bool
    let events: [WidgetCalendarEventItem]
    let style: WidgetStyleConfig
    let updatedAt: String?

    func filteredEvents(overrideMyEventsOnly: Bool? = nil) -> [WidgetCalendarEventItem] {
        let onlyMine = overrideMyEventsOnly ?? myEventsOnly
        if !onlyMine { return events }
        return events.filter { $0.isPersonal }
    }
}

struct WidgetPinnedPayload: Codable {
    let item: WidgetDdayItem?
    let theme: WidgetThemeConfig
    let customTitle: String?
    let updatedAt: String?

    func effectiveTitle(intentCustomTitle: String? = nil, style: WidgetStyleConfig? = nil) -> String {
        for candidate in [intentCustomTitle, customTitle, style?.customTitle, theme.customTitle] {
            if let t = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
                return t
            }
        }
        return item?.title ?? "등록된 D-Day가 없어요"
    }
}

struct WidgetUpcomingListPayload: Codable {
    let todayLabel: String?
    let items: [WidgetDdayItem]
    let theme: WidgetThemeConfig
    let updatedAt: String?
}

/// App Group UserDefaults 스토어
enum HaruchipWidgetStore {
    private static var defaults: UserDefaults? {
        UserDefaults(suiteName: HaruchipWidgetKeys.appGroupId)
    }

    static func loadIconImage(for iconKey: String? = nil) -> UIImage? {
        if let key = iconKey?.trimmingCharacters(in: .whitespacesAndNewlines),
           !key.isEmpty,
           let cachedPath = defaults?.string(forKey: "haruchip_icon_\(key)"),
           !cachedPath.isEmpty,
           FileManager.default.fileExists(atPath: cachedPath),
           let img = UIImage(contentsOfFile: cachedPath) {
            return img
        }
        if let path = defaults?.string(forKey: HaruchipWidgetKeys.iconPath),
           !path.isEmpty,
           FileManager.default.fileExists(atPath: path) {
            return UIImage(contentsOfFile: path)
        }
        return nil
    }

    static func loadIconEmoji(fallbackItemIconKey: String? = nil) -> String? {
        if let emoji = defaults?.string(forKey: HaruchipWidgetKeys.iconEmoji)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !emoji.isEmpty {
            return emoji
        }
        if let key = fallbackItemIconKey?.trimmingCharacters(in: .whitespacesAndNewlines),
           !key.isEmpty,
           !key.hasPrefix("simple_"),
           !key.hasPrefix("line_"),
           !key.hasPrefix("file:") {
            return key
        }
        return nil
    }

    static func loadStyleConfig() -> WidgetStyleConfig {
        if let raw = defaults?.string(forKey: HaruchipWidgetKeys.widgetStyleConfig),
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(WidgetStyleConfig.self, from: data) {
            return decoded
        }
        return loadThemeConfig().toStyleConfig()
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
                return WidgetPinnedPayload(
                    item: matched,
                    theme: theme,
                    customTitle: basePayload?.customTitle,
                    updatedAt: basePayload?.updatedAt
                )
            }
        }

        if let payload = basePayload {
            return payload
        }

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
            return WidgetPinnedPayload(item: legacyItem, theme: theme, customTitle: nil, updatedAt: nil)
        }

        return WidgetPinnedPayload(item: nil, theme: theme, customTitle: nil, updatedAt: nil)
    }

    static func loadCalendarPayload(myEventsOnlyOverride: Bool? = nil) -> WidgetCalendarPayload {
        let style = loadStyleConfig()
        let now = Date()
        if let raw = defaults?.string(forKey: HaruchipWidgetKeys.calendarEventsPayload),
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(WidgetCalendarPayload.self, from: data) {
            let effectiveMyOnly = myEventsOnlyOverride ?? decoded.myEventsOnly
            return WidgetCalendarPayload(
                todayIso: HaruchipDateHelper.isoDate(for: now),
                todayLabel: HaruchipDateHelper.koreanTodayHeader(for: now),
                monthLabel: HaruchipDateHelper.koreanMonthHeader(for: now),
                weekRangeLabel: HaruchipDateHelper.koreanWeekRangeHeader(for: now),
                myEventsOnly: effectiveMyOnly,
                events: decoded.filteredEvents(overrideMyEventsOnly: effectiveMyOnly),
                style: style,
                updatedAt: decoded.updatedAt
            )
        }
        return WidgetCalendarPayload(
            todayIso: HaruchipDateHelper.isoDate(for: now),
            todayLabel: HaruchipDateHelper.koreanTodayHeader(for: now),
            monthLabel: HaruchipDateHelper.koreanMonthHeader(for: now),
            weekRangeLabel: HaruchipDateHelper.koreanWeekRangeHeader(for: now),
            myEventsOnly: myEventsOnlyOverride ?? style.myEventsOnly,
            events: [],
            style: style,
            updatedAt: nil
        )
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

    static func isoDate(for date: Date = Date()) -> String {
        isoFormatter.string(from: date)
    }

    static func koreanWeekday(for date: Date = Date()) -> String {
        let cal = Calendar.current
        let weekdays = ["일요일", "월요일", "화요일", "수요일", "목요일", "금요일", "토요일"]
        let idx = max(0, min(6, cal.component(.weekday, from: date) - 1))
        return weekdays[idx]
    }

    static func koreanTodayHeader(for date: Date = Date()) -> String {
        let cal = Calendar.current
        let month = cal.component(.month, from: date)
        let day = cal.component(.day, from: date)
        return "\(month)월 \(day)일 \(koreanWeekday(for: date))"
    }

    static func koreanMonthHeader(for date: Date = Date()) -> String {
        let cal = Calendar.current
        return "\(cal.component(.year, from: date))년 \(cal.component(.month, from: date))월"
    }

    static func koreanWeekRangeHeader(for date: Date = Date()) -> String {
        let days = currentWeekDates(for: date)
        guard let first = days.first, let last = days.last else { return koreanMonthHeader(for: date) }
        let cal = Calendar.current
        let m1 = cal.component(.month, from: first)
        let m2 = cal.component(.month, from: last)
        return m1 == m2 ? "\(cal.component(.year, from: first))년 \(m1)월" : "\(m1)월 - \(m2)월"
    }

    static func currentWeekDates(for date: Date = Date()) -> [Date] {
        let cal = Calendar.current
        let startOfDay = cal.startOfDay(for: date)
        let weekday = cal.component(.weekday, from: startOfDay) // 1=Sun..7=Sat
        let sunday = cal.date(byAdding: .day, value: -(weekday - 1), to: startOfDay) ?? startOfDay
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: sunday) }
    }

    static func monthGridInfo(for date: Date = Date()) -> (year: Int, month: Int, leadingBlanks: Int, daysInMonth: Int) {
        let cal = Calendar.current
        let year = cal.component(.year, from: date)
        let month = cal.component(.month, from: date)
        let first = cal.date(from: DateComponents(year: year, month: month, day: 1)) ?? date
        let leading = max(0, cal.component(.weekday, from: first) - 1)
        let days = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        return (year, month, leading, days)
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
        let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let contrastWithWhite = (1.0 + 0.05) / (lum + 0.05)
        let contrastWithDark = (lum + 0.05) / (0.0176 + 0.05)
        return contrastWithWhite >= contrastWithDark
    }
}
