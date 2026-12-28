import SwiftUI
import WidgetKit

// MARK: - Timeline Entries

struct HaruchipPinnedEntry: TimelineEntry {
    let date: Date
    let payload: WidgetPinnedPayload
    let style: WidgetStyleConfig
    let intentCustomTitle: String?
}

struct HaruchipCalendarEntry: TimelineEntry {
    let date: Date
    let payload: WidgetCalendarPayload
}

struct HaruchipListEntry: TimelineEntry {
    let date: Date
    let payload: WidgetUpcomingListPayload
    let style: WidgetStyleConfig
}

// MARK: - Providers

@available(iOS 17.0, *)
struct HaruchipPinnedIntentProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> HaruchipPinnedEntry {
        HaruchipPinnedEntry(
            date: Date(),
            payload: WidgetPinnedPayload(
                item: WidgetDdayItem(
                    id: "placeholder",
                    categoryId: "couple",
                    categoryKey: "couple",
                    categoryName: "커플",
                    title: "함께한 날",
                    targetDate: "2026-12-31",
                    ddayText: "548일",
                    isCountUp: true,
                    accentColorHex: "#B52B50",
                    iconKey: nil,
                    localPhotoPath: nil
                ),
                theme: .defaultConfig,
                customTitle: nil,
                updatedAt: nil
            ),
            style: .defaultConfig,
            intentCustomTitle: nil
        )
    }

    private func resolvedEntry(for configuration: SelectDdayIntent, at date: Date) -> HaruchipPinnedEntry {
        let payload = HaruchipWidgetStore.loadPinnedPayload(preferredItemId: configuration.selectedDday?.id)
        var style = HaruchipWidgetStore.loadStyleConfig()
        // 위젯별로 선택한 D-Day의 고유 category_id 배경색이 있으면 카테고리 테마 자동 동기화
        if let selected = configuration.selectedDday,
           let item = payload.item,
           item.id == selected.id,
           let catBg = item.categoryBgColorHex,
           !catBg.isEmpty {
            style.categoryBackgroundColorHex = catBg
        }
        return HaruchipPinnedEntry(
            date: date,
            payload: payload,
            style: style,
            intentCustomTitle: configuration.customTitle
        )
    }

    func snapshot(for configuration: SelectDdayIntent, in context: Context) async -> HaruchipPinnedEntry {
        resolvedEntry(for: configuration, at: Date())
    }

    func timeline(for configuration: SelectDdayIntent, in context: Context) async -> Timeline<HaruchipPinnedEntry> {
        let now = Date()
        let entry = resolvedEntry(for: configuration, at: now)
        return Timeline(entries: [entry], policy: .after(HaruchipDateHelper.nextMidnight(after: now)))
    }
}

@available(iOS 17.0, *)
struct HaruchipCalendarIntentProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> HaruchipCalendarEntry {
        let now = Date()
        return HaruchipCalendarEntry(
            date: now,
            payload: WidgetCalendarPayload(
                todayIso: HaruchipDateHelper.isoDate(for: now),
                todayLabel: HaruchipDateHelper.koreanTodayHeader(for: now),
                monthLabel: HaruchipDateHelper.koreanMonthHeader(for: now),
                weekRangeLabel: HaruchipDateHelper.koreanWeekRangeHeader(for: now),
                myEventsOnly: false,
                events: [
                    WidgetCalendarEventItem(
                        id: "sample-1",
                        title: "필라테스",
                        dateIso: HaruchipDateHelper.isoDate(for: now),
                        endDateIso: nil,
                        timeLabel: "오후 6:00~7:00",
                        isAllDay: false,
                        categoryKey: "hobby",
                        accentColorHex: "#E11D48",
                        isPersonal: true
                    ),
                ],
                style: .defaultConfig,
                updatedAt: nil
            )
        )
    }

    func snapshot(for configuration: CalendarWidgetFilterIntent, in context: Context) async -> HaruchipCalendarEntry {
        HaruchipCalendarEntry(
            date: Date(),
            payload: HaruchipWidgetStore.loadCalendarPayload(
                myEventsOnlyOverride: configuration.myEventsOnly ? true : nil
            )
        )
    }

    func timeline(for configuration: CalendarWidgetFilterIntent, in context: Context) async -> Timeline<HaruchipCalendarEntry> {
        let now = Date()
        let entry = HaruchipCalendarEntry(
            date: now,
            payload: HaruchipWidgetStore.loadCalendarPayload(
                myEventsOnlyOverride: configuration.myEventsOnly ? true : nil
            )
        )
        return Timeline(entries: [entry], policy: .after(HaruchipDateHelper.nextMidnight(after: now)))
    }
}

struct HaruchipListTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> HaruchipListEntry {
        HaruchipListEntry(
            date: Date(),
            payload: WidgetUpcomingListPayload(
                todayLabel: HaruchipDateHelper.koreanTodayHeader(),
                items: [
                    WidgetDdayItem(
                        id: "sample-1",
                        categoryId: "travel",
                        categoryKey: "travel",
                        categoryName: "여행",
                        title: "제주도 여행",
                        targetDate: "2026-12-24",
                        ddayText: "D-13",
                        isCountUp: false,
                        accentColorHex: "#0F766E",
                        iconKey: nil,
                        localPhotoPath: nil
                    ),
                ],
                theme: .defaultConfig,
                updatedAt: nil
            ),
            style: .defaultConfig
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (HaruchipListEntry) -> Void) {
        completion(
            HaruchipListEntry(
                date: Date(),
                payload: HaruchipWidgetStore.loadUpcomingListPayload(),
                style: HaruchipWidgetStore.loadStyleConfig()
            )
        )
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HaruchipListEntry>) -> Void) {
        let now = Date()
        let entry = HaruchipListEntry(
            date: now,
            payload: HaruchipWidgetStore.loadUpcomingListPayload(),
            style: HaruchipWidgetStore.loadStyleConfig()
        )
        completion(Timeline(entries: [entry], policy: .after(HaruchipDateHelper.nextMidnight(after: now))))
    }
}

// MARK: - 6종 공통 라인업 위젯 + 하위 호환 리스트 위젯

@available(iOS 17.0, *)
struct HaruchipDdayWidget: Widget {
    let kind: String = "HaruchipDdayWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectDdayIntent.self,
            provider: HaruchipPinnedIntentProvider()
        ) { entry in
            HaruchipDdayWidgetView(
                payload: entry.payload,
                style: entry.style,
                intentCustomTitle: entry.intentCustomTitle,
                referenceDate: entry.date
            )
        }
        .configurationDisplayName("하루칩 고정 D-Day")
        .description("선택한 D-Day 1개와 커스텀 제목(이모지)을 홈 화면에 고정합니다.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

@available(iOS 17.0, *)
struct HaruchipTodayWidget: Widget {
    let kind: String = "HaruchipTodayWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: CalendarWidgetFilterIntent.self,
            provider: HaruchipCalendarIntentProvider()
        ) { entry in
            HaruchipTodayWidgetView(payload: entry.payload, referenceDate: entry.date)
        }
        .configurationDisplayName("하루칩 오늘 일정")
        .description("오늘 날짜와 오늘 해야 할 일정을 2x2 크기로 깔끔하게 보여줍니다.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

@available(iOS 17.0, *)
struct HaruchipTodayMiniCalWidget: Widget {
    let kind: String = "HaruchipTodayMiniCalWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: CalendarWidgetFilterIntent.self,
            provider: HaruchipCalendarIntentProvider()
        ) { entry in
            HaruchipTodayMiniCalWidgetView(payload: entry.payload, referenceDate: entry.date)
        }
        .configurationDisplayName("하루칩 오늘 일정 + 미니 달력")
        .description("좌측 오늘 일정과 우측 이번 달 미니 달력을 함께 확인합니다.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

@available(iOS 17.0, *)
struct HaruchipWeekWidget: Widget {
    let kind: String = "HaruchipWeekWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: CalendarWidgetFilterIntent.self,
            provider: HaruchipCalendarIntentProvider()
        ) { entry in
            HaruchipWeekWidgetView(payload: entry.payload, referenceDate: entry.date)
        }
        .configurationDisplayName("하루칩 이번 주 캘린더")
        .description("이번 주 일정을 요일별 칩으로 한눈에 확인합니다.")
        .supportedFamilies([.systemMedium])
        .contentMarginsDisabled()
    }
}

@available(iOS 17.0, *)
struct HaruchipMonthWidget: Widget {
    let kind: String = "HaruchipMonthWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: CalendarWidgetFilterIntent.self,
            provider: HaruchipCalendarIntentProvider()
        ) { entry in
            HaruchipMonthWidgetView(payload: entry.payload, referenceDate: entry.date)
        }
        .configurationDisplayName("하루칩 이번 달 캘린더")
        .description("한 달 전체 일정 흐름을 대형 달력 위젯으로 확인합니다.")
        .supportedFamilies([.systemLarge])
        .contentMarginsDisabled()
    }
}

@available(iOS 17.0, *)
struct HaruchipLockScreenWidget: Widget {
    let kind: String = "HaruchipLockScreenWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectDdayIntent.self,
            provider: HaruchipPinnedIntentProvider()
        ) { entry in
            HaruchipLockScreenWidgetView(
                payload: entry.payload,
                style: entry.style,
                intentCustomTitle: entry.intentCustomTitle,
                referenceDate: entry.date
            )
        }
        .configurationDisplayName("디데이 잠금화면 위젯")
        .description("하나의 디데이를 잠금화면에서 간결하게 확인할 수 있습니다.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct HaruchipListWidget: Widget {
    let kind: String = "HaruchipListWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HaruchipListTimelineProvider()) { entry in
            HaruchipListWidgetView(
                payload: entry.payload,
                style: entry.style,
                referenceDate: entry.date
            )
        }
        .configurationDisplayName("하루칩 다가오는 일정")
        .description("오늘 날짜와 가장 가까운 D-Day 일정 3~6개를 한눈에 확인합니다.")
        .supportedFamilies([.systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

// MARK: - WidgetBundle Entrypoint

@main
struct HaruchipWidgetBundle: WidgetBundle {
    var body: some Widget {
        if #available(iOS 17.0, *) {
            HaruchipDdayWidget()
            HaruchipTodayWidget()
            HaruchipTodayMiniCalWidget()
            HaruchipWeekWidget()
            HaruchipMonthWidget()
            HaruchipLockScreenWidget()
            HaruchipListWidget()
        } else {
            HaruchipListWidget()
        }
    }
}
