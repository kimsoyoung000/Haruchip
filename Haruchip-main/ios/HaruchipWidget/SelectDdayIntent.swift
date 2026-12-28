import AppIntents
import Foundation

/// iOS 위젯 길게 누르기 / 잠금화면 탭 → [디데이 선택] 리스트 엔티티 (더데이비포 스타일)
@available(iOS 17.0, *)
struct DdayEntity: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "디데이"
    static var defaultQuery = DdayEntityQuery()

    var id: String
    var categoryId: String
    var title: String
    var categoryName: String
    var ddaySummary: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(ddaySummary)"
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
                categoryId: item.categoryId,
                title: item.title,
                categoryName: item.categoryName,
                ddaySummary: item.computedDdayText()
            )
        }
    }
}

/// 홈 화면·잠금화면 디데이 위젯 편집용 `WidgetConfigurationIntent`
/// — 하나의 디데이를 선택하면 앱에서 꾸민 `WidgetStyleConfig`(App Group 공유)가 자동 연동된다.
@available(iOS 17.0, *)
struct SelectDdayIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "디데이 위젯"
    static var description = IntentDescription("하나의 디데이를 하나의 위젯에서 확인할 수 있습니다.")

    @Parameter(title: "디데이 선택")
    var selectedDday: DdayEntity?

    @Parameter(title: "표시 제목 직접 입력 (선택)")
    var customTitle: String?
}

/// 캘린더 계열 위젯(오늘 일정 / 오늘+미니 달력 / 이번 주 / 이번 달) 편집용 Intent
/// — 위젯 길게 누르기 → [위젯 편집]에서 '내 일정만 보기' 토글을 위젯별로 제어한다.
@available(iOS 17.0, *)
struct CalendarWidgetFilterIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "캘린더 위젯 표시 설정"
    static var description = IntentDescription("공유 모임·커플 일정을 제외하고 내 개인 일정만 표시할지 선택합니다.")

    @Parameter(title: "내 일정만 보기", default: false)
    var myEventsOnly: Bool
}
