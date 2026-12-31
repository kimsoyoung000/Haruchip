import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/categories/data/category_types.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/widgets/unified_category_top_card.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/home/providers/dashboard_filter_provider.dart';
import 'package:haruchip/features/home/screens/dashboard_screen.dart';
import 'package:haruchip/features/home/widgets/dashboard_category_filter_sheet.dart';
import 'package:haruchip/features/home/widgets/category_summary_dashboard_card.dart';
import 'package:haruchip/features/onboarding/data/onboarding_categories.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';

void main() {
  group('Hobby & Travel Category Definitions', () {
    test('kOnboardingCategories contains hobby and travel with assigned emojis', () {
      final hobby = kOnboardingCategories.firstWhere((c) => c.key == 'hobby');
      final travel = kOnboardingCategories.firstWhere((c) => c.key == 'travel');

      expect(hobby.labelKo, '취미');
      expect(hobby.emoji, 'simple_palette');
      expect(travel.labelKo, '여행');
      expect(travel.emoji, 'simple_airplane');

      expect(ddayTitlePlaceholder['hobby'], isNotNull);
      expect(ddayTitlePlaceholder['travel'], isNotNull);
    });

    test('CategoryThemePalette provides accurate colors for hobby and travel', () {
      final hobbyPalette = CategoryThemePalette.forCategoryKey('hobby');
      expect(hobbyPalette.bg, const Color(0xFFF0F4F2));
      expect(hobbyPalette.border, const Color(0xFFD4E0DB));
      expect(hobbyPalette.text, const Color(0xFF191F28));

      final travelPalette = CategoryThemePalette.forCategoryKey('travel');
      expect(travelPalette.bg, const Color(0xFFEFF2F4));
      expect(travelPalette.border, const Color(0xFFD4DBE0));
      expect(travelPalette.text, const Color(0xFF191F28));
    });
  });

  group('UnifiedCategoryTopCard for Hobby and Travel', () {
    testWidgets('UnifiedCategoryTopCard renders hobby card with theme palette', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UnifiedCategoryTopCard(
              categoryKey: 'hobby',
              title: '기타 연습',
              symbol: '🎸',
              coreDDayText: '기타 친 지 45일째',
              startDateText: '시작일: 2026.09.15',
              reunionOrExtraBadge: '이번 달 12회 완료',
              onManageSection: () {},
            ),
          ),
        ),
      );

      expect(find.text('기타 연습'), findsOneWidget);
      expect(find.text('🎸'), findsOneWidget);
      expect(find.text('기타 친 지 45일째'), findsOneWidget);
      expect(find.text('시작일: 2026.09.15'), findsOneWidget);
      expect(find.text('이번 달 12회 완료'), findsOneWidget);
      expect(find.text('섹션 관리'), findsOneWidget);
    });

    testWidgets('UnifiedCategoryTopCard renders travel card with theme palette', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UnifiedCategoryTopCard(
              categoryKey: 'travel',
              title: '오사카 여행',
              symbol: '✈️',
              coreDDayText: '출발 D-14',
              startDateText: '여행 기간: 2026.11.20 ~ 2026.11.24',
              reunionOrExtraBadge: '여행 준비 일정 3개',
              onManageSection: () {},
            ),
          ),
        ),
      );

      expect(find.text('오사카 여행'), findsOneWidget);
      expect(find.text('✈️'), findsWidgets);
      expect(find.text('출발 D-14'), findsOneWidget);
      expect(find.text('여행 기간: 2026.11.20 ~ 2026.11.24'), findsOneWidget);
      expect(find.text('섹션 관리'), findsOneWidget);
    });
  });

  group('CategorySummaryDashboardCard for Hobby and Travel', () {
    testWidgets('CategorySummaryDashboardCard renders hobby summary', (tester) async {
      final category = Category(
        id: 'cat-hobby-1',
        categoryKey: 'hobby',
        name: '기타 연습',
        emoji: '🎸',
        colorHex: '#354235',
        createdAt: DateTime(2026, 1, 1),
        metadata: {'completedCount': 12},
      );

      final plan = PlanItem(
        id: 'plan-1',
        title: '마라톤 대회',
        // 카드는 임박순 상위 3개만 보여주므로 가장 임박한 날짜로 둔다
        date: DateTime.now().add(const Duration(days: 1)),
        categoryKey: 'hobby',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: CategorySummaryDashboardCard(
                category: category,
                countUpItems: const [],
                countDownItems: [plan],
              ),
            ),
          ),
        ),
      );

      expect(find.text('기타 연습'), findsOneWidget);
      // 카드는 '제목' 과 'D-n' 배지를 각각 다른 Text 로 그린다
      expect(find.text('마라톤 대회'), findsOneWidget);
      expect(find.text('D-1'), findsOneWidget);
    });

    testWidgets('CategorySummaryDashboardCard renders travel summary with auto transition', (tester) async {
      final category = Category(
        id: 'cat-travel-1',
        categoryKey: 'travel',
        name: '오사카 여행',
        emoji: '✈️',
        colorHex: '#2C3E50',
        createdAt: DateTime(2026, 1, 1),
        metadata: {
          'startDate': DateTime.now().add(const Duration(days: 14)).toIso8601String(),
          'endDate': DateTime.now().add(const Duration(days: 18)).toIso8601String(),
        },
      );

      final plan = PlanItem(
        id: 'plan-travel-1',
        title: '오사카 출국',
        date: DateTime.now().add(const Duration(days: 1)),
        categoryKey: 'travel',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: CategorySummaryDashboardCard(
                category: category,
                countUpItems: const [],
                countDownItems: [plan],
              ),
            ),
          ),
        ),
      );

      // 카드 제목 + 가장 임박한 여행 일정이 '제목' 과 'D-n' 배지로 나뉘어 표시된다
      expect(find.text('오사카 여행'), findsOneWidget);
      expect(find.text('오사카 출국'), findsOneWidget);
      expect(find.text('D-1'), findsOneWidget);
    });
  });

  group('DashboardScreen Category Filter Sheet', () {
    // 상단 가로 칩 바는 제거되고, 카테고리 표시 여부는 필터 시트에서 고른다.
    testWidgets('DashboardScreen 에는 가로 칩 바가 없고 필터 시트에 취미·여행이 나온다', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(categoryListProvider.notifier).seedFromKeys([
        (key: 'hobby', labelKo: '취미', emoji: 'simple_palette'),
        (key: 'travel', labelKo: '여행', emoji: 'simple_plane'),
      ]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('전체'), findsNothing);

      late BuildContext ctx;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Builder(builder: (c) {
              ctx = c;
              return const Scaffold();
            }),
          ),
        ),
      );
      showDashboardCategoryFilterSheet(ctx);
      await tester.pumpAndSettle();

      expect(find.text('카테고리 표시'), findsOneWidget);
      expect(find.text('취미'), findsOneWidget);
      expect(find.text('여행'), findsOneWidget);

      // 취미 해제 -> 여행만 표시 상태가 되고 [전체 표시] 가 나타난다
      await tester.tap(find.text('취미'));
      await tester.pumpAndSettle();
      expect(container.read(dashboardCategoryFilterProvider), {'travel'});
      expect(find.text('전체 표시'), findsOneWidget);

      await tester.tap(find.text('전체 표시'));
      await tester.pumpAndSettle();
      expect(container.read(dashboardCategoryFilterProvider), isEmpty);
    });
  });
}
