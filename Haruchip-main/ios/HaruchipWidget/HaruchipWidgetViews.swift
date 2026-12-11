import SwiftUI
import WidgetKit

// MARK: - 공통 테마 배경 렌더러 (순백 화이트 / 커스텀 컬러 / 사진 + 하단 딤 그라데이션)

struct HaruchipWidgetBackgroundView: View {
    let theme: WidgetThemeConfig
    let photoImage: UIImage?

    var body: some View {
        if let image = photoImage {
            ZStack {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                LinearGradient(
                    colors: [
                        Color.black.opacity(0.12),
                        Color.black.opacity(0.28),
                        Color.black.opacity(0.72),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        } else {
            theme.backgroundColor
        }
    }
}

// MARK: - ① 고정 D-Day 위젯 (systemSmall / systemMedium)

struct HaruchipDdayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let payload: WidgetPinnedPayload
    let referenceDate: Date

    private var photoImage: UIImage? {
        if let fromTheme = payload.theme.resolvedBackgroundImage() {
            return fromTheme
        }
        if let path = payload.item?.localPhotoPath,
           !path.isEmpty,
           FileManager.default.fileExists(atPath: path) {
            return UIImage(contentsOfFile: path)
        }
        return nil
    }

    private var onPhoto: Bool { photoImage != nil }

    private var titleColor: Color {
        onPhoto ? .white : payload.theme.textColor
    }

    private var mutedColor: Color {
        onPhoto ? Color.white.opacity(0.84) : payload.theme.mutedTextColor
    }

    private var accentColor: Color {
        if onPhoto { return .white }
        if payload.theme.themeId == "haruchip_pure_white", let item = payload.item {
            return item.accentColor
        }
        return payload.theme.accentColor
    }

    var body: some View {
        Group {
            if family == .systemMedium {
                mediumBody
            } else {
                smallBody
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .haruchipContainerBackground {
            HaruchipWidgetBackgroundView(theme: payload.theme, photoImage: photoImage)
        }
    }

    private var smallBody: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle()
                    .fill(accentColor)
                    .frame(width: 8, height: 8)
                Text(payload.item?.categoryName ?? "하루칩")
                    .font(.system(size: 11.5, weight: .semibold, design: payload.theme.fontDesign))
                    .foregroundColor(mutedColor)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if let item = payload.item {
                Text(item.title)
                    .font(.system(size: 13.5, weight: .bold, design: payload.theme.fontDesign))
                    .foregroundColor(titleColor)
                    .lineLimit(2)

                Text(item.computedDdayText(relativeTo: referenceDate))
                    .font(.system(size: 28, weight: .heavy, design: payload.theme.fontDesign))
                    .foregroundColor(accentColor)
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)

                if payload.theme.showDate && !item.targetDate.isEmpty {
                    Text(item.formattedDotDate)
                        .font(.system(size: 11, weight: .medium, design: payload.theme.fontDesign))
                        .foregroundColor(mutedColor)
                        .lineLimit(1)
                }
            } else {
                Text("등록된 D-Day가 없어요")
                    .font(.system(size: 13, weight: .semibold, design: payload.theme.fontDesign))
                    .foregroundColor(mutedColor)
                    .lineLimit(2)
            }
        }
    }

    private var mediumBody: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(accentColor)
                        .frame(width: 8, height: 8)
                    Text(payload.item?.categoryName ?? "하루칩")
                        .font(.system(size: 12, weight: .semibold, design: payload.theme.fontDesign))
                        .foregroundColor(mutedColor)
                        .lineLimit(1)
                }

                if let item = payload.item {
                    Text(item.title)
                        .font(.system(size: 17, weight: .bold, design: payload.theme.fontDesign))
                        .foregroundColor(titleColor)
                        .lineLimit(2)

                    if payload.theme.showDate && !item.targetDate.isEmpty {
                        Text(item.formattedDotDate)
                            .font(.system(size: 12, weight: .medium, design: payload.theme.fontDesign))
                            .foregroundColor(mutedColor)
                    }
                } else {
                    Text("등록된 D-Day가 없어요")
                        .font(.system(size: 14, weight: .semibold, design: payload.theme.fontDesign))
                        .foregroundColor(mutedColor)
                }
            }

            Spacer(minLength: 8)

            if let item = payload.item {
                Text(item.computedDdayText(relativeTo: referenceDate))
                    .font(.system(size: 34, weight: .heavy, design: payload.theme.fontDesign))
                    .foregroundColor(accentColor)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - ② 다가오는 일정 요약 리스트 위젯 (systemMedium / systemLarge)

struct HaruchipListWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let payload: WidgetUpcomingListPayload
    let referenceDate: Date

    private var maxRows: Int {
        family == .systemLarge ? 6 : 3
    }

    var body: some View {
        let visibleItems = Array(payload.items.prefix(maxRows))

        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(HaruchipDateHelper.koreanTodayHeader(for: referenceDate))
                    .font(.system(size: 13.5, weight: .bold, design: payload.theme.fontDesign))
                    .foregroundColor(payload.theme.textColor)
                    .lineLimit(1)
                Spacer()
                Text("하루칩")
                    .font(.system(size: 11, weight: .semibold, design: payload.theme.fontDesign))
                    .foregroundColor(payload.theme.mutedTextColor)
            }

            Rectangle()
                .fill(payload.theme.dividerColor)
                .frame(height: 1)
                .padding(.vertical, 8)

            if visibleItems.isEmpty {
                Spacer()
                Text("예정된 일정이 없어요")
                    .font(.system(size: 13, weight: .medium, design: payload.theme.fontDesign))
                    .foregroundColor(payload.theme.mutedTextColor)
                    .frame(maxWidth: .infinity, alignment: .center)
                Spacer()
            } else {
                VStack(spacing: family == .systemLarge ? 12 : 8) {
                    ForEach(visibleItems) { item in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(payload.theme.isDarkSurface ? payload.theme.accentColor : item.accentColor)
                                .frame(width: 7, height: 7)

                            Text(item.title)
                                .font(.system(size: 13, weight: .medium, design: payload.theme.fontDesign))
                                .foregroundColor(payload.theme.textColor)
                                .lineLimit(1)

                            Spacer(minLength: 4)

                            if payload.theme.showDate && !item.targetDate.isEmpty {
                                Text(item.shortMonthDay)
                                    .font(.system(size: 11, weight: .regular, design: payload.theme.fontDesign))
                                    .foregroundColor(payload.theme.mutedTextColor)
                                    .lineLimit(1)
                            }

                            Text(item.computedDdayText(relativeTo: referenceDate))
                                .font(.system(size: 13, weight: .bold, design: payload.theme.fontDesign))
                                .foregroundColor(
                                    payload.theme.isDarkSurface ? payload.theme.accentColor : item.accentColor
                                )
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
            payload.theme.backgroundColor
        }
    }
}

// MARK: - ③ 잠금화면 미니 D-Day 위젯 (accessoryRectangular / accessoryCircular / accessoryInline)

struct HaruchipLockScreenWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let payload: WidgetPinnedPayload
    let referenceDate: Date

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 1) {
                        Text(payload.item?.categoryName ?? "D-Day")
                            .font(.system(size: 9, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(payload.item?.compactNumber(relativeTo: referenceDate) ?? "-")
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .padding(4)
                }

            case .accessoryInline:
                if let item = payload.item {
                    Text("\(item.title) \(item.computedDdayText(relativeTo: referenceDate))")
                } else {
                    Text("하루칩 D-Day")
                }

            default: // .accessoryRectangular
                VStack(alignment: .leading, spacing: 2) {
                    Text(payload.item?.categoryName ?? "하루칩")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    if let item = payload.item {
                        Text(item.title)
                            .font(.system(size: 12.5, weight: .bold))
                            .lineLimit(1)
                        Text(item.computedDdayText(relativeTo: referenceDate))
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                    } else {
                        Text("예정된 일정이 없어요")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .haruchipClearContainerBackground()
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
