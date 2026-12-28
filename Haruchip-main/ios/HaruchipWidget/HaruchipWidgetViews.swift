import SwiftUI
import WidgetKit

// MARK: - 공통 스타일 배경 렌더러 (화이트 / 카테고리 색상 / 카테고리 사진 / 투명·반투명 / 블랙 / 사진 + 투명도)

struct HaruchipWidgetBackgroundView: View {
    let style: WidgetStyleConfig
    let photoImage: UIImage?

    var body: some View {
        let alpha = min(1.0, max(0.0, style.opacity))
        if let image = photoImage {
            let overlayBase: Color = style.isLightPhotoOverlay ? .white : .black
            ZStack {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                LinearGradient(
                    colors: [
                        overlayBase.opacity(alpha * 0.4),
                        overlayBase.opacity(alpha * 0.72),
                        overlayBase.opacity(min(0.92, alpha + 0.18)),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        } else if style.isCustomColor {
            if alpha <= 0.02 {
                Color.clear
            } else {
                style.effectiveCustomColor.opacity(alpha)
            }
        } else if style.isCategoryColor || style.isCategoryPhoto {
            // 카테고리 색상 (카테고리 사진 로드 실패 시에도 안전하게 색상 폴백)
            if alpha <= 0.02 {
                Color.clear
            } else {
                style.effectiveCategoryColor.opacity(alpha)
            }
        } else if style.isGlass {
            if alpha <= 0.02 {
                Color.clear
            } else {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial).opacity(min(1.0, alpha * 1.15))
                    Color.white.opacity(alpha * 0.45)
                    RoundedRectangle(cornerRadius: style.cardRadius, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.85),
                                    Color.white.opacity(0.25),
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                }
            }
        } else if style.isBlack {
            Color(hex: "#181A20")!.opacity(alpha)
        } else {
            Color.white.opacity(alpha)
        }
    }
}

// MARK: - 위젯 실제 카테고리 아이콘 뷰 (PNG → 이모지 → 카테고리별 SF Symbol 폴백)

private struct HaruchipCategoryIconView: View {
    let item: WidgetDdayItem?
    let tintColor: Color
    let size: CGFloat

    private var sfFallbackName: String {
        switch item?.categoryKey ?? "" {
        case "couple": return "heart.fill"
        case "wedding": return "sparkles"
        case "travel": return "airplane"
        case "birthday": return "gift.fill"
        case "pet": return "pawprint.fill"
        case "baby": return "figure.and.child.holdinghands"
        case "exam", "study": return "book.fill"
        case "hobby": return "paintpalette.fill"
        case "goal": return "target"
        case "military": return "star.circle.fill"
        default: return "calendar"
        }
    }

    var body: some View {
        if let img = HaruchipWidgetStore.loadIconImage(for: item?.iconKey) {
            Image(uiImage: img)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
        } else if let emoji = HaruchipWidgetStore.loadIconEmoji(fallbackItemIconKey: item?.iconKey) {
            Text(emoji)
                .font(.system(size: size * 0.85))
                .frame(width: size, height: size)
        } else {
            Image(systemName: sfFallbackName)
                .font(.system(size: size * 0.72, weight: .semibold))
                .foregroundColor(tintColor)
                .frame(width: size, height: size)
        }
    }
}

// MARK: - ① 고정 D-Day 위젯 (컴팩트 2x2 systemSmall / 4x2 systemMedium)

struct HaruchipDdayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let payload: WidgetPinnedPayload
    let style: WidgetStyleConfig
    let intentCustomTitle: String?
    let referenceDate: Date

    private var photoImage: UIImage? {
        if let fromStyle = style.resolvedBackgroundImage() { return fromStyle }
        if style.isPhoto,
           let path = payload.item?.localPhotoPath,
           !path.isEmpty,
           FileManager.default.fileExists(atPath: path) {
            return UIImage(contentsOfFile: path)
        }
        return nil
    }

    private var titleColor: Color { style.resolvedTextColor }
    private var mutedColor: Color { style.resolvedMutedColor }
    private var accentColor: Color { style.resolvedAccentColor(itemAccentHex: payload.item?.accentColorHex) }

    var body: some View {
        Group {
            if family == .systemMedium {
                mediumBody
            } else {
                smallBody
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .haruchipContainerBackground {
            HaruchipWidgetBackgroundView(style: style, photoImage: photoImage)
        }
    }

    private var smallBody: some View {
        let displayTitle = payload.effectiveTitle(intentCustomTitle: intentCustomTitle, style: style)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                HaruchipCategoryIconView(item: payload.item, tintColor: accentColor, size: 20)
                Text(displayTitle)
                    .font(.system(size: 12.5, weight: .bold, design: style.fontDesign))
                    .foregroundColor(titleColor)
                    .lineLimit(1)
            }

            if let item = payload.item {
                Text(item.computedDdayText(relativeTo: referenceDate))
                    .font(.system(size: 26, weight: .heavy, design: style.fontDesign))
                    .foregroundColor(accentColor)
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)

                if style.showDate && !item.targetDate.isEmpty {
                    Text(item.formattedDotDateWithWeekday)
                        .font(.system(size: 10.5, weight: .medium, design: style.fontDesign))
                        .foregroundColor(mutedColor)
                        .lineLimit(1)
                }
            } else {
                Text("등록된 D-Day가 없어요")
                    .font(.system(size: 11.5, weight: .medium, design: style.fontDesign))
                    .foregroundColor(mutedColor)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var mediumBody: some View {
        let displayTitle = payload.effectiveTitle(intentCustomTitle: intentCustomTitle, style: style)
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    HaruchipCategoryIconView(item: payload.item, tintColor: accentColor, size: 20)
                    Text(displayTitle)
                        .font(.system(size: 15.5, weight: .bold, design: style.fontDesign))
                        .foregroundColor(titleColor)
                        .lineLimit(1)
                }

                if let item = payload.item, style.showDate && !item.targetDate.isEmpty {
                    Text(item.formattedDotDateWithWeekday)
                        .font(.system(size: 11.5, weight: .medium, design: style.fontDesign))
                        .foregroundColor(mutedColor)
                }
            }

            Spacer(minLength: 8)

            if let item = payload.item {
                Text(item.computedDdayText(relativeTo: referenceDate))
                    .font(.system(size: 32, weight: .heavy, design: style.fontDesign))
                    .foregroundColor(accentColor)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - ② 오늘 일정 위젯 (2x2 systemSmall)

struct HaruchipTodayWidgetView: View {
    let payload: WidgetCalendarPayload
    let referenceDate: Date

    private var todayEvents: [WidgetCalendarEventItem] {
        let iso = HaruchipDateHelper.isoDate(for: referenceDate)
        return Array(payload.events.filter { $0.occursOnIso(iso) }.prefix(3))
    }

    var body: some View {
        let style = payload.style
        let dayNum = Calendar.current.component(.day, from: referenceDate)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(HaruchipDateHelper.koreanWeekday(for: referenceDate))
                    .font(.system(size: 11, weight: .semibold, design: style.fontDesign))
                    .foregroundColor(style.resolvedMutedColor)
                Spacer()
                if payload.myEventsOnly {
                    Text("내 일정")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(style.resolvedAccentColor())
                }
            }
            Text("\(dayNum)")
                .font(.system(size: 26, weight: .heavy, design: style.fontDesign))
                .foregroundColor(style.resolvedTextColor)
                .padding(.bottom, 4)

            if todayEvents.isEmpty {
                Spacer()
                Text("오늘 일정이 없어요")
                    .font(.system(size: 11.5, weight: .medium, design: style.fontDesign))
                    .foregroundColor(style.resolvedMutedColor)
                Spacer()
            } else {
                VStack(spacing: 5) {
                    ForEach(todayEvents) { ev in
                        HaruchipEventPillView(event: ev, style: style)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .haruchipContainerBackground {
            HaruchipWidgetBackgroundView(style: style, photoImage: style.resolvedBackgroundImage())
        }
    }
}

// MARK: - ③ 오늘 일정 + 미니 달력 위젯 (4x2 systemMedium)

struct HaruchipTodayMiniCalWidgetView: View {
    let payload: WidgetCalendarPayload
    let referenceDate: Date

    private var todayEvents: [WidgetCalendarEventItem] {
        let iso = HaruchipDateHelper.isoDate(for: referenceDate)
        return Array(payload.events.filter { $0.occursOnIso(iso) }.prefix(3))
    }

    var body: some View {
        let style = payload.style
        let cal = Calendar.current
        let dayNum = cal.component(.day, from: referenceDate)
        let grid = HaruchipDateHelper.monthGridInfo(for: referenceDate)
        let dow = ["일", "월", "화", "수", "목", "금", "토"]

        HStack(alignment: .top, spacing: 10) {
            // 좌측: 오늘 일정
            VStack(alignment: .leading, spacing: 3) {
                Text(HaruchipDateHelper.koreanWeekday(for: referenceDate))
                    .font(.system(size: 10.5, weight: .semibold, design: style.fontDesign))
                    .foregroundColor(style.resolvedMutedColor)
                Text("\(dayNum)")
                    .font(.system(size: 24, weight: .heavy, design: style.fontDesign))
                    .foregroundColor(style.resolvedTextColor)
                    .padding(.bottom, 4)

                if todayEvents.isEmpty {
                    Spacer()
                    Text("오늘 일정이 없어요")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(style.resolvedMutedColor)
                    Spacer()
                } else {
                    VStack(spacing: 4) {
                        ForEach(todayEvents) { ev in
                            HaruchipEventPillView(event: ev, style: style)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)

            // 우측: 이번 달 미니 달력
            VStack(alignment: .leading, spacing: 3) {
                Text("\(grid.month)월")
                    .font(.system(size: 11, weight: .bold, design: style.fontDesign))
                    .foregroundColor(style.resolvedTextColor)

                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        Text(dow[i])
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(i == 0 ? Color(hex: "#E11D48")! : (i == 6 ? Color(hex: "#2563EB")! : style.resolvedMutedColor))
                            .frame(maxWidth: .infinity)
                    }
                }

                let rowCount = min(6, max(4, (grid.leadingBlanks + grid.daysInMonth + 6) / 7))
                ForEach(0..<rowCount, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { col in
                            let d = row * 7 + col - grid.leadingBlanks + 1
                            if d >= 1 && d <= grid.daysInMonth {
                                let iso = String(format: "%04d-%02d-%02d", grid.year, grid.month, d)
                                let isToday = d == dayNum
                                let hasEvent = payload.events.contains { $0.occursOnIso(iso) }
                                Text("\(d)")
                                    .font(.system(size: 8.5, weight: (isToday || hasEvent) ? .bold : .regular))
                                    .foregroundColor(
                                        isToday
                                            ? (style.isDarkSurface ? Color(hex: "#181A20")! : .white)
                                            : (col == 0 ? Color(hex: "#E11D48")! : (col == 6 ? Color(hex: "#2563EB")! : style.resolvedTextColor))
                                    )
                                    .frame(width: 15, height: 15)
                                    .background(
                                        Circle().fill(
                                            isToday
                                                ? style.resolvedTextColor
                                                : (hasEvent ? style.resolvedAccentColor().opacity(0.18) : Color.clear)
                                        )
                                    )
                                    .frame(maxWidth: .infinity)
                            } else {
                                Spacer().frame(maxWidth: .infinity, minHeight: 15)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .haruchipContainerBackground {
            HaruchipWidgetBackgroundView(style: style, photoImage: style.resolvedBackgroundImage())
        }
    }
}

// MARK: - ④ 이번 주 캘린더 위젯 (4x2 systemMedium)

struct HaruchipWeekWidgetView: View {
    let payload: WidgetCalendarPayload
    let referenceDate: Date

    var body: some View {
        let style = payload.style
        let weekDates = HaruchipDateHelper.currentWeekDates(for: referenceDate)
        let todayIso = HaruchipDateHelper.isoDate(for: referenceDate)
        let dow = ["일", "월", "화", "수", "목", "금", "토"]

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(HaruchipDateHelper.koreanWeekRangeHeader(for: referenceDate))
                    .font(.system(size: 12.5, weight: .bold, design: style.fontDesign))
                    .foregroundColor(style.resolvedTextColor)
                Spacer()
                if payload.myEventsOnly {
                    Text("내 일정만")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(style.resolvedAccentColor())
                }
            }

            HStack(alignment: .top, spacing: 3) {
                ForEach(0..<weekDates.count, id: \.self) { i in
                    let d = weekDates[i]
                    let iso = HaruchipDateHelper.isoDate(for: d)
                    let isToday = iso == todayIso
                    let dayEvents = Array(payload.events.filter { $0.occursOnIso(iso) }.prefix(3))
                    VStack(spacing: 3) {
                        Text(dow[i])
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(i == 0 ? Color(hex: "#E11D48")! : (i == 6 ? Color(hex: "#2563EB")! : style.resolvedMutedColor))
                        Text("\(Calendar.current.component(.day, from: d))")
                            .font(.system(size: 11, weight: isToday ? .heavy : .semibold))
                            .foregroundColor(isToday ? (style.isDarkSurface ? Color(hex: "#181A20")! : .white) : style.resolvedTextColor)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(isToday ? style.resolvedTextColor : Color.clear))

                        ForEach(dayEvents) { ev in
                            Text(ev.title)
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundColor(style.resolvedTextColor)
                                .lineLimit(1)
                                .padding(.horizontal, 3)
                                .padding(.vertical, 2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(ev.accentColor.opacity(style.isDarkSurface ? 0.36 : 0.16))
                                )
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .haruchipContainerBackground {
            HaruchipWidgetBackgroundView(style: style, photoImage: style.resolvedBackgroundImage())
        }
    }
}

// MARK: - ⑤ 이번 달 캘린더 위젯 (4x4 systemLarge)

struct HaruchipMonthWidgetView: View {
    let payload: WidgetCalendarPayload
    let referenceDate: Date

    var body: some View {
        let style = payload.style
        let cal = Calendar.current
        let todayDay = cal.component(.day, from: referenceDate)
        let grid = HaruchipDateHelper.monthGridInfo(for: referenceDate)
        let rowCount = min(6, max(4, (grid.leadingBlanks + grid.daysInMonth + 6) / 7))
        let dow = ["일", "월", "화", "수", "목", "금", "토"]

        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("\(grid.year)년 \(grid.month)월")
                    .font(.system(size: 14, weight: .heavy, design: style.fontDesign))
                    .foregroundColor(style.resolvedTextColor)
                Spacer()
                if payload.myEventsOnly {
                    Text("내 일정만")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(style.resolvedAccentColor())
                }
            }

            HStack(spacing: 2) {
                ForEach(0..<7, id: \.self) { i in
                    Text(dow[i])
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(i == 0 ? Color(hex: "#E11D48")! : (i == 6 ? Color(hex: "#2563EB")! : style.resolvedMutedColor))
                        .frame(maxWidth: .infinity)
                }
            }

            ForEach(0..<rowCount, id: \.self) { row in
                HStack(alignment: .top, spacing: 2) {
                    ForEach(0..<7, id: \.self) { col in
                        let d = row * 7 + col - grid.leadingBlanks + 1
                        if d >= 1 && d <= grid.daysInMonth {
                            let iso = String(format: "%04d-%02d-%02d", grid.year, grid.month, d)
                            let isToday = d == todayDay
                            let dayEvents = Array(payload.events.filter { $0.occursOnIso(iso) }.prefix(2))
                            VStack(spacing: 2) {
                                Text("\(d)")
                                    .font(.system(size: 9.5, weight: isToday ? .heavy : .semibold))
                                    .foregroundColor(
                                        isToday
                                            ? (style.isDarkSurface ? Color(hex: "#181A20")! : .white)
                                            : (col == 0 ? Color(hex: "#E11D48")! : (col == 6 ? Color(hex: "#2563EB")! : style.resolvedTextColor))
                                    )
                                    .frame(width: 17, height: 17)
                                    .background(Circle().fill(isToday ? style.resolvedTextColor : Color.clear))

                                ForEach(dayEvents) { ev in
                                    Text(ev.title)
                                        .font(.system(size: 7.5, weight: .semibold))
                                        .foregroundColor(style.resolvedTextColor)
                                        .lineLimit(1)
                                        .padding(.horizontal, 2)
                                        .padding(.vertical, 1)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(
                                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                                .fill(ev.accentColor.opacity(style.isDarkSurface ? 0.36 : 0.16))
                                        )
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        } else {
                            Spacer().frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .haruchipContainerBackground {
            HaruchipWidgetBackgroundView(style: style, photoImage: style.resolvedBackgroundImage())
        }
    }
}

// MARK: - ⑥ 더데이비포 스타일 잠금화면 미니 D-Day 위젯 (accessoryRectangular / accessoryCircular / accessoryInline)

struct HaruchipLockScreenWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let payload: WidgetPinnedPayload
    let style: WidgetStyleConfig
    let intentCustomTitle: String?
    let referenceDate: Date

    private var lockScreenIconName: String {
        switch payload.item?.categoryKey ?? "" {
        case "couple": return "heart.fill"
        case "wedding": return "sparkles"
        case "travel": return "airplane"
        case "birthday": return "gift.fill"
        case "pet": return "pawprint.fill"
        case "baby": return "figure.and.child.holdinghands"
        case "exam", "study": return "book.fill"
        case "hobby": return "paintpalette.fill"
        case "goal": return "target"
        case "military": return "star.circle.fill"
        case "fandom": return "music.note"
        default: return "calendar"
        }
    }

    var body: some View {
        let displayTitle = payload.effectiveTitle(intentCustomTitle: intentCustomTitle, style: style)
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 2) {
                        Image(systemName: lockScreenIconName)
                            .font(.system(size: 11, weight: .semibold))
                        Text(payload.item?.compactNumber(relativeTo: referenceDate) ?? "D-Day")
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                    }
                    .padding(4)
                }

            case .accessoryInline:
                if let item = payload.item {
                    Label("\(displayTitle) \(item.computedDdayText(relativeTo: referenceDate))", systemImage: lockScreenIconName)
                } else {
                    Label(displayTitle, systemImage: lockScreenIconName)
                }

            default: // .accessoryRectangular — 더데이비포 3줄 미니멀 구조 ([아이콘] 제목 / 큰 숫자 / YYYY.MM.DD(요일))
                VStack(alignment: .leading, spacing: 1.5) {
                    // 1줄: [아이콘] 제목
                    HStack(spacing: 4) {
                        Image(systemName: lockScreenIconName)
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(displayTitle)
                            .font(.system(size: 12, weight: .bold, design: style.fontDesign))
                            .lineLimit(1)
                    }
                    // 2줄: 큰 숫자 강조 (D-144 / 1370일 / D+81)
                    if let item = payload.item {
                        Text(item.computedDdayText(relativeTo: referenceDate))
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .minimumScaleFactor(0.65)
                            .lineLimit(1)
                        // 3줄: 작은 보조 날짜 (2027.05.22(토))
                        if style.showDate && !item.targetDate.isEmpty {
                            Text(item.formattedDotDateWithWeekday)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    } else {
                        Text("D-Day")
                            .font(.system(size: 18, weight: .heavy, design: .rounded))
                        Text("위젯을 탭해 디데이를 선택하세요")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .haruchipClearContainerBackground()
    }
}

// MARK: - 하위 호환 다가오는 일정 리스트 위젯

struct HaruchipListWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let payload: WidgetUpcomingListPayload
    let style: WidgetStyleConfig
    let referenceDate: Date

    private var maxRows: Int { family == .systemLarge ? 6 : 3 }

    var body: some View {
        let visibleItems = Array(payload.items.prefix(maxRows))

        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(HaruchipDateHelper.koreanTodayHeader(for: referenceDate))
                    .font(.system(size: 13.5, weight: .bold, design: style.fontDesign))
                    .foregroundColor(style.resolvedTextColor)
                    .lineLimit(1)
                Spacer()
                Text("하루칩")
                    .font(.system(size: 11, weight: .semibold, design: style.fontDesign))
                    .foregroundColor(style.resolvedMutedColor)
            }

            Rectangle()
                .fill(style.isDarkSurface ? Color.white.opacity(0.14) : Color(hex: "#F2F4F6")!)
                .frame(height: 1)
                .padding(.vertical, 8)

            if visibleItems.isEmpty {
                Spacer()
                Text("예정된 일정이 없어요")
                    .font(.system(size: 13, weight: .medium, design: style.fontDesign))
                    .foregroundColor(style.resolvedMutedColor)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            } else {
                VStack(spacing: family == .systemLarge ? 12 : 8) {
                    ForEach(visibleItems) { item in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(style.resolvedAccentColor(itemAccentHex: item.accentColorHex))
                                .frame(width: 7, height: 7)

                            Text(item.title)
                                .font(.system(size: 13, weight: .medium, design: style.fontDesign))
                                .foregroundColor(style.resolvedTextColor)
                                .lineLimit(1)

                            Spacer(minLength: 4)

                            if style.showDate && !item.targetDate.isEmpty {
                                Text(item.formattedDotDateWithWeekday)
                                    .font(.system(size: 10.5, weight: .regular, design: style.fontDesign))
                                    .foregroundColor(style.resolvedMutedColor)
                                    .lineLimit(1)
                            }

                            Text(item.computedDdayText(relativeTo: referenceDate))
                                .font(.system(size: 13, weight: .bold, design: style.fontDesign))
                                .foregroundColor(style.resolvedAccentColor(itemAccentHex: item.accentColorHex))
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .haruchipContainerBackground {
            HaruchipWidgetBackgroundView(style: style, photoImage: style.resolvedBackgroundImage())
        }
    }
}

private struct HaruchipEventPillView: View {
    let event: WidgetCalendarEventItem
    let style: WidgetStyleConfig

    var body: some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2)
                .fill(event.accentColor)
                .frame(width: 3, height: event.timeLabel == nil ? 16 : 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.system(size: 10.5, weight: .bold, design: style.fontDesign))
                    .foregroundColor(style.resolvedTextColor)
                    .lineLimit(1)
                if let time = event.timeLabel, !time.isEmpty {
                    Text(time)
                        .font(.system(size: 8.5, weight: .medium, design: style.fontDesign))
                        .foregroundColor(style.resolvedMutedColor)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(event.accentColor.opacity(style.isDarkSurface ? 0.28 : 0.13))
        )
    }
}

// MARK: - iOS 17+ containerBackground 호환 래퍼

private extension View {
    @ViewBuilder
    func haruchipContainerBackground<Bg: View>(@ViewBuilder _ background: () -> Bg) -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) {
                background()
            }
        } else {
            self.background(background())
        }
    }

    @ViewBuilder
    func haruchipClearContainerBackground() -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(.clear, for: .widget)
        } else {
            self
        }
    }
}
