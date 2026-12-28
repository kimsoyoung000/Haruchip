import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/core/models/widget_config_model.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/home/screens/dashboard_screen.dart';
import 'package:haruchip/features/home/widgets/category_summary_dashboard_card.dart';
import 'package:haruchip/features/onboarding/providers/dashboard_view_mode_provider.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/widgets/logic/home_widget_data.dart';
import 'package:haruchip/features/widgets/widgets/widget_preview_cards.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  group('소형 화면(320px) + 큰 글씨(1.3x) 오버플로 방어 테스트', () {
    testWidgets('DashboardScreen 2열 그리드: 320px + 1.3x에서 카드 높이 보정 및 오버플로 0건',
        (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime.now();
      final upcoming1 = now.add(const Duration(days: 5));
      final upcoming2 = now.add(const Duration(days: 12));
      final upcoming3 = now.add(const Duration(days: 25));

      final categories = [
        CategoryModel(
          id: 'cat-couple-1',
          categoryKey: 'couple',
          name: '아주긴커플카테고리이름테스트',
          icon: '💕',
          colorHex: '#FF8A9E',
          createdAt: now,
        ),
        CategoryModel(
          id: 'cat-fandom-1',
          categoryKey: 'fandom',
          name: '투모로우바이투게더 덕질',
          icon: '💜',
          colorHex: '#A78BFA',
          createdAt: now,
          metadata: {
            'fandomStartDate':
                now.subtract(const Duration(days: 120)).toIso8601String(),
            'debutDate':
                now.subtract(const Duration(days: 1500)).toIso8601String(),
          },
        ),
        CategoryModel(
          id: 'cat-exam-1',
          categoryKey: 'exam',
          name: '정보처리기사 및 자격증 시험',
          icon: '📝',
          colorHex: '#60A5FA',
          createdAt: now,
        ),
        CategoryModel(
          id: 'cat-military-1',
          categoryKey: 'military',
          name: '우리 곰신 군대 전역 카운트',
          icon: '🪖',
          colorHex: '#4ADE80',
          createdAt: now,
        ),
      ];

      final plans = [
        PlanItem(
          id: 'p1',
          categoryKey: 'couple',
          categoryInstanceId: 'cat-couple-1',
          title: '1000일 기념 제주도 여행 출발하는 날',
          date: upcoming1,
        ),
        PlanItem(
          id: 'p2',
          categoryKey: 'couple',
          categoryInstanceId: 'cat-couple-1',
          title: '크리스마스 디너 예약 확인',
          date: upcoming2,
        ),
        PlanItem(
          id: 'p3',
          categoryKey: 'exam',
          categoryInstanceId: 'cat-exam-1',
          title: '필기시험 최종 모의고사 및 오답노트 정리',
          date: upcoming1,
        ),
        PlanItem(
          id: 'p4',
          categoryKey: 'exam',
          categoryInstanceId: 'cat-exam-1',
          title: '실기시험 원서접수 마감',
          date: upcoming2,
        ),
        PlanItem(
          id: 'p5',
          categoryKey: 'exam',
          categoryInstanceId: 'cat-exam-1',
          title: '최종 합격자 발표',
          date: upcoming3,
        ),
      ];

      final store = InMemoryLocalStore();
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      container.read(dashboardViewModeProvider.notifier).state = 'grid';
      container.read(categoryListProvider.notifier).state = categories;
      container.read(planListProvider.notifier).state = plans;

      double? measuredHeight;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 800),
                textScaler: TextScaler.linear(1.3),
              ),
              child: Builder(
                builder: (context) {
                  measuredHeight =
                      CategorySummaryDashboardCard.scaledGridCardHeight(context);
                  return const DashboardScreen();
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1.3x에서 카드 높이가 기본 kFixedCardHeight(154.0)보다 자동 확장됨
      expect(measuredHeight, isNotNull);
      expect(
        measuredHeight!,
        greaterThan(CategorySummaryDashboardCard.kFixedCardHeight),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('WidgetPhonePreviewFrame 5종 크기: 320px + 1.3x에서 오버플로 0건',
        (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime(2026, 6, 15, 10, 30);
      const pinned = WidgetDdayItem(
        id: 'dday-1',
        categoryId: 'cat-1',
        categoryKey: 'couple',
        categoryName: '긴카테고리배지이름',
        title: '아주 긴 디데이 제목 테스트 오버플로 검증용',
        ddayText: 'D-1234',
        targetDateIso: '2026-10-01',
        accentColorHex: '#FF8A9E',
        subtitle: '다음 1000일 기념일까지 아주 긴 서브타이틀',
        progressRatio: 0.68,
      );
      final upcoming = [
        pinned,
        const WidgetDdayItem(
          id: 'dday-2',
          categoryId: 'cat-2',
          categoryKey: 'travel',
          categoryName: '여행',
          title: '오사카 여름 휴가 출발',
          ddayText: 'D-21',
          targetDateIso: '2026-07-06',
          accentColorHex: '#38BDF8',
        ),
        const WidgetDdayItem(
          id: 'dday-3',
          categoryId: 'cat-3',
          categoryKey: 'exam',
          categoryName: '시험',
          title: '자격증 최종 실기시험',
          ddayText: 'D-45',
          targetDateIso: '2026-07-30',
          accentColorHex: '#818CF8',
        ),
      ];
      const style = WidgetStyleConfig(
        themePreset: WidgetThemePresetKeys.categoryColor,
        categoryBackgroundColorHex: '#FFF1F2',
        showDate: true,
      );
      final calendarPayload = WidgetCalendarPayload(
        todayIso: '2026-06-15',
        todayLabel: '6월 15일 (월)',
        monthLabel: '2026년 6월',
        weekRangeLabel: '6.14 ~ 6.20',
        myEventsOnly: false,
        style: style,
        updatedAtIso: now.toIso8601String(),
        events: const [
          WidgetCalendarEventItem(
            id: 'ev-1',
            title: '팀 프로젝트 최종 발표 및 회식',
            dateIso: '2026-06-15',
            endDateIso: '2026-06-15',
            categoryId: 'cat-1',
            categoryKey: 'couple',
            accentColorHex: '#FF8A9E',
          ),
          WidgetCalendarEventItem(
            id: 'ev-2',
            title: '저녁 약속 강남역',
            dateIso: '2026-06-15',
            endDateIso: '2026-06-15',
            categoryId: 'cat-2',
            categoryKey: 'travel',
            accentColorHex: '#38BDF8',
          ),
        ],
      );
      final snapshot = HomeWidgetSnapshot(
        main: HomeWidgetEntry(
          title: pinned.title,
          date: DateTime(2026, 10, 1),
        ),
        iconKey: '💕',
        photoKey: null,
        upcoming: const [],
      );

      for (final sizeKey in WidgetSizeKeys.ordered) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 900),
                textScaler: TextScaler.linear(1.3),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: WidgetPhonePreviewFrame(
                    sizeKey: sizeKey,
                    displayMode: WidgetDisplayModes.category,
                    pinnedItem: pinned,
                    upcomingItems: upcoming,
                    calendarPayload: calendarPayload,
                    snapshot: snapshot,
                    style: style,
                    now: now,
                    isDarkWallpaper: false,
                    onWallpaperChanged: (_) {},
                    selectedCategoryName: '아주긴카테고리명',
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '$sizeKey 프리뷰가 320px/1.3x에서 오버플로 없이 렌더링되어야 함',
        );
      }
    });

    testWidgets('WidgetLivePreviewStage 6종 위젯: 320px + 1.3x에서 오버플로 0건',
        (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final now = DateTime(2026, 6, 15, 10, 30);
      const pinned = WidgetDdayItem(
        id: 'dday-1',
        categoryId: 'cat-1',
        categoryKey: 'couple',
        categoryName: '커플기념일',
        title: '아주 긴 디데이 제목 테스트',
        ddayText: 'D-999',
        targetDateIso: '2026-10-01',
        accentColorHex: '#FF8A9E',
      );
      const style = WidgetStyleConfig(
        themePreset: WidgetThemePresetKeys.white,
        showDate: true,
      );
      final calendarPayload = WidgetCalendarPayload(
        todayIso: '2026-06-15',
        todayLabel: '6월 15일 (월)',
        monthLabel: '2026년 6월',
        weekRangeLabel: '6.14 ~ 6.20',
        myEventsOnly: false,
        style: style,
        updatedAtIso: now.toIso8601String(),
        events: const [
          WidgetCalendarEventItem(
            id: 'ev-1',
            title: '오늘의 아주 긴 일정 제목 확인용',
            dateIso: '2026-06-15',
            endDateIso: '2026-06-15',
            categoryId: 'cat-1',
            categoryKey: 'couple',
            accentColorHex: '#FF8A9E',
          ),
          WidgetCalendarEventItem(
            id: 'ev-2',
            title: '두 번째 일정 테스트',
            dateIso: '2026-06-15',
            endDateIso: '2026-06-15',
            categoryId: 'cat-1',
            categoryKey: 'couple',
            accentColorHex: '#38BDF8',
          ),
        ],
      );
      final snapshot = HomeWidgetSnapshot(
        main: HomeWidgetEntry(
          title: pinned.title,
          date: DateTime(2026, 10, 1),
        ),
        iconKey: '💕',
        photoKey: null,
        upcoming: const [],
      );

      for (final widgetType in WidgetTypes.all) {
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 900),
                textScaler: TextScaler.linear(1.3),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Center(
                    child: WidgetLivePreviewStage(
                      widgetType: widgetType,
                      pinnedItem: pinned,
                      calendarPayload: calendarPayload,
                      snapshot: snapshot,
                      style: style,
                      now: now,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '$widgetType 라이브 프리뷰가 320px/1.3x에서 오버플로 없이 렌더링되어야 함',
        );
      }
    });
  });
}
