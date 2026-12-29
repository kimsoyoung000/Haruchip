import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';
import 'package:haruchip/features/widgets/screens/widget_simulator_screen.dart';
import 'package:haruchip/services/storage/local_store.dart';
import 'package:haruchip/services/storage/user_session.dart';

void main() {
  group('Mobile Widget Simulator Tests (Real-Data Overhaul)', () {
    testWidgets(
      '가짜 더미 데이터를 제거하고 실제 등록된 카테고리/일정과 5가지 위젯 규격·배경 토글을 렌더링한다',
      (tester) async {
        final travelCat = Category(
          id: 'cat-japan-trip',
          categoryKey: 'travel',
          name: '일본 여행',
          icon: '✈️',
          colorHex: '#2563EB',
          createdAt: DateTime(2026, 1, 1),
        );
        final container = ProviderContainer(
          overrides: [
            baseLocalStoreProvider.overrideWithValue(InMemoryLocalStore()),
            categoryListProvider.overrideWith(
              () => _FixedCategories([travelCat]),
            ),
            travelTripsForCategoryProvider.overrideWith((ref, id) => const []),
            planListProvider.overrideWith(
              () => _FixedPlans([
                PlanItem(
                  id: 'real-plan-1',
                  title: '도쿄 벚꽃 여행',
                  date: DateTime.now().add(const Duration(days: 15)),
                  categoryKey: 'travel',
                  categoryInstanceId: travelCat.id,
                ),
              ]),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: WidgetSimulatorScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 헤더 및 실데이터 프리뷰 프레임 확인
        expect(find.text('모바일 위젯 시뮬레이터'), findsOneWidget);
        expect(find.byKey(const Key('widget-phone-preview-frame')), findsOneWidget);

        // 기존 고정 더미 문자열이 완전히 제거되었는지 확인
        expect(find.text('커플 위젯'), findsNothing);
        expect(find.text('D+79일'), findsNothing);
        expect(find.text('다음 1000일 기념일까지'), findsNothing);
        expect(find.text('오늘 등록된 일정 2건'), findsNothing);

        // 실제 등록된 일정이 프리뷰에 표시되는지 확인
        expect(
          find.descendant(
            of: find.byKey(const Key('widget-preview')),
            matching: find.text('도쿄 벚꽃 여행'),
          ),
          findsOneWidget,
        );

        // 밝은/어두운 폰 배경 전환 토글 동작 확인
        await tester.tap(find.byKey(const Key('preview-wallpaper-dark')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('preview-wallpaper-light')));
        await tester.pumpAndSettle();

        // 5가지 크기 규격 전환 검증 (1x1, 2x1, 2x2, 4x1, 4x2)
        for (final sizeKey in const ['1x1', '2x1', '2x2', '4x1', '4x2']) {
          final sizeChip = find.byKey(Key('widget-size-$sizeKey'));
          await tester.scrollUntilVisible(
            sizeChip,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(sizeChip);
          await tester.pumpAndSettle();
          await tester.tap(sizeChip);
          await tester.pumpAndSettle();

          await tester.scrollUntilVisible(
            find.byKey(Key('widget-size-preview-$sizeKey')),
            -250,
            scrollable: find.byType(Scrollable).first,
          );
          expect(
            find.byKey(Key('widget-size-preview-$sizeKey')),
            findsOneWidget,
          );
        }

        // 설치 가이드 확인
        final guide = find.text('스마트폰 홈/잠금화면에 위젯 추가하는 법');
        await tester.scrollUntilVisible(
          guide,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(guide, findsOneWidget);
      },
    );
  });
}

class _FixedPlans extends PlanListNotifier {
  _FixedPlans(this._items);
  final List<PlanItem> _items;

  @override
  List<PlanItem> build() => _items;
}

class _FixedCategories extends CategoryListNotifier {
  _FixedCategories(this._items);
  final List<Category> _items;

  @override
  List<Category> build() => _items;
}
