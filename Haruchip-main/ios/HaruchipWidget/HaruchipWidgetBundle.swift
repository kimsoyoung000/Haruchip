import SwiftUI
import WidgetKit

// MARK: - Timeline Entries

struct HaruchipPinnedEntry: TimelineEntry {
    let date: Date
    let payload: WidgetPinnedPayload
}

struct HaruchipListEntry: TimelineEntry {
    let date: Date
    let payload: WidgetUpcomingListPayload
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
                    title: "우리 함께한 지",
                    targetDate: "2026-12-31",
                    ddayText: "100일",
                    isCountUp: true,
                    accentColorHex: "#B52B50",
                    iconKey: nil,
                    localPhotoPath: nil
                ),
                theme: .defaultConfig,
                updatedAt: nil
            )
        )
    }

    func snapshot(for configuration: SelectDdayIntent, in context: Context) async -> HaruchipPinnedEntry {
        HaruchipPinnedEntry(
            date: Date(),
            payload: HaruchipWidgetStore.loadPinnedPayload(preferredItemId: configuration.selectedDday?.id)
        )
    }

    func timeline(for configuration: SelectDdayIntent, in context: Context) async -> Timeline<HaruchipPinnedEntry> {
        let now = Date()
        let entry = HaruchipPinnedEntry(
            date: now,
            payload: HaruchipWidgetStore.loadPinnedPayload(preferredItemId: configuration.selectedDday?.id)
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
            )
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (HaruchipListEntry) -> Void) {
        completion(HaruchipListEntry(date: Date(), payload: HaruchipWidgetStore.loadUpcomingListPayload()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HaruchipListEntry>) -> Void) {
        let now = Date()
        let entry = HaruchipListEntry(date: now, payload: HaruchipWidgetStore.loadUpcomingListPayload())
        completion(Timeline(entries: [entry], policy: .after(HaruchipDateHelper.nextMidnight(after: now))))
    }
}

// MARK: - Widgets

@available(iOS 17.0, *)
struct HaruchipDdayWidget: Widget {
    let kind: String = "HaruchipDdayWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: kind,
            intent: SelectDdayIntent.self,
            provider: HaruchipPinnedIntentProvider()
        ) { entry in
            HaruchipDdayWidgetView(payload: entry.payload, referenceDate: entry.date)
        }
        .configurationDisplayName("하루칩 고정 D-Day")
        .description("원하는 카테고리 D-Day 1개를 홈 화면에 깔끔하게 고정합니다.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

struct HaruchipListWidget: Widget {
    let kind: String = "HaruchipListWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: HaruchipListTimelineProvider()) { entry in
            HaruchipListWidgetView(payload: entry.payload, referenceDate: entry.date)
        }
        .configurationDisplayName("하루칩 다가오는 일정")
        .description("오늘 날짜와 가장 가까운 일정 3~6개를 한눈에 확인합니다.")
        .supportedFamilies([.systemMedium, .systemLarge])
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
            HaruchipLockScreenWidgetView(payload: entry.payload, referenceDate: entry.date)
        }
        .configurationDisplayName("하루칩 잠금화면 D-Day")
        .description("잠금화면에서 소중한 D-Day를 바로 확인합니다.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

// MARK: - WidgetBundle Entrypoint

@main
struct HaruchipWidgetBundle: WidgetBundle {
    var body: some Widget {
        if #available(iOS 17.0, *) {
            HaruchipDdayWidget()
            HaruchipListWidget()
            HaruchipLockScreenWidget()
        } else {
            HaruchipListWidget()
        }
    }
}
