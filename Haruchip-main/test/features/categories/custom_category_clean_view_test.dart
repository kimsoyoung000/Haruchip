import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:haruchip/features/categories/models/category_model.dart';
import 'package:haruchip/features/categories/screens/category_detail_screen.dart';
import 'package:haruchip/features/categories/widgets/unified_category_top_card.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';

void main() {
  group('Custom Category Header Removal & Clean List View', () {
    testWidgets('hides legacy top header card and shows clean empty state when no items exist',
        (tester) async {
      final customCategory = CategoryModel(
        id: 'cat-custom-1',
        categoryKey: 'custom',
        name: '직접 설정하기',
        icon: 'simple_book',
        createdAt: DateTime(2026, 1, 1),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            planItemsByCategoryProvider('custom').overrideWithValue(const []),
          ],
          child: MaterialApp(
            home: CategoryDetailScreen(category: customCategory),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Legacy profile header box must be completely removed
      expect(find.byType(UnifiedCategoryTopCard), findsNothing);
      expect(find.text('목표 설정 중'), findsNothing);
      expect(find.text('나만의 시간 기록'), findsNothing);
      expect(find.text('진행 중인 일정 0개'), findsNothing);
      expect(find.text('설정 관리'), findsNothing);

      // Clean centered empty state and AppBar + action must be present
      expect(find.text('등록된 일정이 없어요'), findsOneWidget);
      expect(find.byKey(const Key('category_add_item_button')), findsOneWidget);
    });

    testWidgets('renders D-Day and N일째 lists directly from top with 14dp top padding',
        (tester) async {
      final customCategory = CategoryModel(
        id: 'cat-custom-2',
        categoryKey: 'custom',
        name: '버킷리스트',
        icon: 'simple_sparkle',
        createdAt: DateTime(2026, 1, 1),
        // 초기 설정을 마친 카테고리만 곧바로 목록이 보인다 (미설정이면 설정 시트가 먼저 열림)
        metadata: const {'isInitialized': true},
      );

      final items = [
        PlanItem(
          id: 'p-dday',
          title: '마라톤 완주',
          date: DateTime.now().add(const Duration(days: 30)),
          categoryKey: 'custom',
          displayMode: DdayDisplayMode.dday,
        ),
        PlanItem(
          id: 'p-countup',
          title: '매일 글쓰기',
          date: DateTime.now().subtract(const Duration(days: 15)),
          categoryKey: 'custom',
          displayMode: DdayDisplayMode.daysCount,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            // 화면은 카테고리 인스턴스(id) 기준으로 항목을 가져온다
            planItemsForCategoryProvider((
              categoryId: 'cat-custom-2',
              categoryKey: 'custom',
            )).overrideWithValue(items),
          ],
          child: MaterialApp(
            home: CategoryDetailScreen(category: customCategory),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(UnifiedCategoryTopCard), findsNothing);
      expect(find.text('목표 설정 중'), findsNothing);
      expect(find.text('세부 D-Day 리스트'), findsOneWidget);
      expect(find.text('N일째 리스트'), findsOneWidget);
      expect(find.text('마라톤 완주'), findsOneWidget);
      expect(find.text('매일 글쓰기'), findsOneWidget);

      final scrollView = tester.widget<SingleChildScrollView>(
        find.byType(SingleChildScrollView).first,
      );
      expect(
        scrollView.padding,
        const EdgeInsets.fromLTRB(16, 14, 16, 32),
      );
    });
  });
}
