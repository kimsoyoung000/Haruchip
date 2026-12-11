import AppIntents
import Foundation

/// iOS 위젯 길게 누르기 → [위젯 편집]에서 고정할 D-Day 항목을 직접 고를 수 있는 Entity
@available(iOS 17.0, *)
struct DdayEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "하루칩 D-Day"
    static var defaultQuery = DdayEntityQuery()

    var id: String
    var title: String
    var categoryName: String
    var ddaySummary: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(categoryName) · \(ddaySummary)"
        )
    }
}

@available(iOS 17.0, *)
struct DdayEntityQuery: EntityQuery {
    func entities(for identifiers: [DdayEntity.ID]) async throws -> [DdayEntity] {
        let all = loadEntities()
        return all.filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [DdayEntity] {
        loadEntities()
    }

    func defaultResult() async -> DdayEntity? {
        nil
    }

    private func loadEntities() -> [DdayEntity] {
        let items = HaruchipWidgetStore.loadAllDdays()
        return items.map { item in
            DdayEntity(
                id: item.id,
                title: item.title,
                categoryName: item.categoryName,
                ddaySummary: item.computedDdayText()
            )
        }
    }
}

/// 홈 화면·잠금화면 고정 D-Day 위젯 편집용 `WidgetConfigurationIntent`
@available(iOS 17.0, *)
struct SelectDdayIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "고정할 D-Day 선택"
    static var description = IntentDescription("이 위젯에 표시할 하루칩 D-Day 항목을 직접 선택합니다.")

    @Parameter(title: "표시할 D-Day")
    var selectedDday: DdayEntity?
}
