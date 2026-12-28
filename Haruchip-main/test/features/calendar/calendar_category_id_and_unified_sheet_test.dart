import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/providers/calendar_provider.dart';
import 'package:haruchip/features/calendar/widgets/calendar_category_filter_sheet.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/categories/widgets/unified_category_create_sheet.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  group('TOP 2 & TOP 5: 캘린더 category_id 분리 · 삭제 카테고리 차단 · 공용 새 카테고리 시트', () {
    test('동일 타입 카테고리 2개(보라 덕질 A vs 초록 덕질 B)의 캘린더 색상·배경·필터가 완전히 독립된다', () {
      final store = InMemoryLocalStore();
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          planListProvider.overrideWith(() => _FixedPlans(const [])),
        ],
      );
      addTearDown(container.dispose);

      final catNotifier = container.read(categoryListProvider.notifier);
      final fandomA = catNotifier.addCategory(
        categoryKey: 'fandom',
        name: '투바투',
        emoji: '💜',
        colorHex: '#A78BFA',
        fillCalendarLabelBg: true,
      );
      final fandomB = catNotifier.addCategory(
        categoryKey: 'fandom',
        name: '트리플에스',
        emoji: '💚',
        colorHex: '#34D399',
        fillCalendarLabelBg: false,
      );

      final planNotifier = container.read(planListProvider.notifier);
      planNotifier.addItem(
        PlanItem(
          id: 'plan-fandom-a',
          categoryKey: 'fandom',
          categoryInstanceId: fandomA.id,
          title: '투바투 콘서트',
          date: DateTime(2026, 12, 20),
        ),
      );
      planNotifier.addItem(
        PlanItem(
          id: 'plan-fandom-b',
          categoryKey: 'fandom',
          categoryInstanceId: fandomB.id,
          title: '트리플에스 팬미팅',
          date: DateTime(2026, 12, 21),
        ),
      );

      final all = container.read(allUnifiedSchedulesProvider);
      final itemA = all.firstWhere((e) => e.id == 'plan-fandom-a');
      final itemB = all.firstWhere((e) => e.id == 'plan-fandom-b');

      // 1) 색상·배경 채우기 독립 확인 (보라 덕질 A != 초록 덕질 B)
      expect(itemA.categoryId, fandomA.id);
      expect(itemB.categoryId, fandomB.id);
      expect(itemA.labelColorHex, fandomA.colorHex);
      expect(itemB.labelColorHex, fandomB.colorHex);
      expect(itemA.labelColorHex, isNot(itemB.labelColorHex));
      expect(itemA.fillLabelBackground, isTrue);
      expect(itemB.fillLabelBackground, isFalse);

      // 2) calendarSelectedCategoriesProvider category_id 단독 필터 독립 확인
      container.read(calendarSelectedCategoriesProvider.notifier).state = {
        fandomA.id,
      };
      final onlyA = container.read(filteredUnifiedSchedulesProvider);
      expect(onlyA.any((e) => e.id == 'plan-fandom-a'), isTrue);
      expect(onlyA.any((e) => e.id == 'plan-fandom-b'), isFalse);

      container.read(calendarSelectedCategoriesProvider.notifier).state = {
        fandomB.id,
      };
      final onlyB = container.read(filteredUnifiedSchedulesProvider);
      expect(onlyB.any((e) => e.id == 'plan-fandom-b'), isTrue);
      expect(onlyB.any((e) => e.id == 'plan-fandom-a'), isFalse);

      // 3) 덕질 A를 휴지통(soft delete)으로 이동 시 덕질 A 일정만 차단되고 덕질 B는 유지
      catNotifier.softDeleteCategory(fandomA.id);
      container.read(calendarSelectedCategoriesProvider.notifier).state =
          const <String>{};
      final afterDelete = container.read(allUnifiedSchedulesProvider);
      expect(afterDelete.any((e) => e.id == 'plan-fandom-a'), isFalse);
      expect(afterDelete.any((e) => e.id == 'plan-fandom-b'), isTrue);
    });

    test('custom_* 카테고리 색상이 앱 재실행 후에도 변형되지 않고 그대로 보존된다', () {
      final store = InMemoryLocalStore();

      final c1 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      final customCat = c1.read(categoryListProvider.notifier).addCategory(
            categoryKey: 'custom_1735400000',
            name: '나만의 커스텀',
            emoji: 'simple_star',
            colorHex: '#12AB34',
            fillCalendarLabelBg: true,
            isDashboardHidden: true,
          );
      expect(customCat.colorHex, '#12AB34');
      expect(customCat.isDashboardHidden, isTrue);
      c1.dispose();

      // 앱 재시작 시뮬레이션
      final c2 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c2.dispose);
      final restored =
          c2.read(categoryListProvider).firstWhere((c) => c.id == customCat.id);
      expect(restored.colorHex, '#12AB34');
      expect(restored.isDashboardHidden, isTrue);
      expect(restored.fillCalendarLabelBg, isTrue);
    });

    testWidgets(
      'CalendarCategoryFilterSheet는 휴지통 카테고리(!isDeleted)를 숨기고 동일 타입 2개를 category_id로 개별 토글한다',
      (tester) async {
        final store = InMemoryLocalStore();
        final container = ProviderContainer(
          overrides: [localStoreProvider.overrideWithValue(store)],
        );
        addTearDown(container.dispose);

        final notifier = container.read(categoryListProvider.notifier);
        final catA = notifier.addCategory(
          categoryKey: 'fandom',
          name: '보라 덕질 A',
          emoji: '💜',
          colorHex: '#A78BFA',
        );
        final catB = notifier.addCategory(
          categoryKey: 'fandom',
          name: '초록 덕질 B',
          emoji: '💚',
          colorHex: '#34D399',
        );
        final deletedCat = notifier.addCategory(
          categoryKey: 'travel',
          name: '삭제된 여행',
          emoji: '✈️',
          colorHex: '#38BDF8',
        );
        notifier.softDeleteCategory(deletedCat.id);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => ElevatedButton(
                    onPressed: () => showCalendarCategoryFilterSheet(ctx),
                    child: const Text('열기'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('열기'));
        await tester.pumpAndSettle();

        // 휴지통 카테고리는 노출되지 않음
        expect(find.text('삭제된 여행'), findsNothing);
        expect(find.text('보라 덕질 A'), findsOneWidget);
        expect(find.text('초록 덕질 B'), findsOneWidget);

        // 보라 덕질 A 탭 → 초록 덕질 B의 category_id만 남음
        await tester.tap(find.byKey(Key('filter_category_row_${catA.id}')));
        await tester.pumpAndSettle();

        final selected = container.read(calendarSelectedCategoriesProvider);
        expect(selected, {catB.id});
      },
    );

    testWidgets(
      'UnifiedCategoryCreateSheet: 2탭 구조, 빈 이름 인라인 안내, 템플릿 생성, 디데이 표시 기본값(캘린더 OFF / 대시보드 ON) 동작',
      (tester) async {
        final store = InMemoryLocalStore();
        final container = ProviderContainer(
          overrides: [localStoreProvider.overrideWithValue(store)],
        );
        addTearDown(container.dispose);

        final existing = container.read(categoryListProvider.notifier).addCategory(
              categoryKey: 'couple',
              name: '우리 커플',
              emoji: '❤️',
              colorHex: '#F472B6',
            );

        UnifiedCategorySheetResult? result;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (ctx) => Column(
                    children: [
                      ElevatedButton(
                        key: const Key('open-calendar-sheet'),
                        onPressed: () async {
                          result = await showUnifiedCategoryCreateSheet(
                            ctx,
                            creationContext: CategoryCreationContext.calendar,
                          );
                        },
                        child: const Text('캘린더에서 열기'),
                      ),
                      ElevatedButton(
                        key: const Key('open-dday-sheet'),
                        onPressed: () async {
                          result = await showUnifiedCategoryCreateSheet(
                            ctx,
                            creationContext:
                                CategoryCreationContext.ddayDashboard,
                          );
                        },
                        child: const Text('대시보드에서 열기'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        // 1) 캘린더 맥락: 2탭 노출 확인 + 새 카테고리 탭 전환 + 빈 이름 검증 + 템플릿 생성 (isDashboardHidden == true 기본값)
        await tester.tap(find.byKey(const Key('open-calendar-sheet')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('unified-cat-tab-link')), findsOneWidget);
        expect(find.byKey(const Key('unified-cat-tab-create')), findsOneWidget);
        expect(find.byKey(Key('unified-cat-link-item-${existing.id}')), findsOneWidget);

        await tester.tap(find.byKey(const Key('unified-cat-tab-create')));
        await tester.pumpAndSettle();

        // 빈 이름 제출 시 조용히 무시하지 않고 인라인 오류 표시
        final submitBtn = find.byKey(const Key('unified-cat-submit-btn'));
        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();
        expect(find.text('카테고리 이름을 입력해 주세요.'), findsOneWidget);

        // 템플릿 모드 선택 → 여행 템플릿 선택 후 추가
        final tplMode = find.byKey(const Key('unified-cat-mode-template'));
        await tester.ensureVisible(tplMode);
        await tester.tap(tplMode);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('unified-cat-tpl-travel')));
        await tester.pumpAndSettle();

        await tester.ensureVisible(submitBtn);
        await tester.tap(submitBtn);
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.isNewlyCreated, isTrue);
        expect(result!.category.categoryKey, 'travel');
        expect(result!.category.isDashboardHidden, isTrue);

        // 2) 디데이 대시보드 맥락: 디데이 표시 토글 기본 ON (isDashboardHidden == false)
        result = null;
        await tester.tap(find.byKey(const Key('open-dday-sheet')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('unified-cat-tab-link')), findsNothing);

        await tester.enterText(
          find.byKey(const Key('unified-cat-name-field')),
          '대시보드 커스텀',
        );
        await tester.pumpAndSettle();

        final submitBtn2 = find.byKey(const Key('unified-cat-submit-btn'));
        await tester.ensureVisible(submitBtn2);
        await tester.tap(submitBtn2);
        await tester.pumpAndSettle();

        expect(result, isNotNull);
        expect(result!.isNewlyCreated, isTrue);
        expect(result!.category.name, '대시보드 커스텀');
        expect(result!.category.isDashboardHidden, isFalse);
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
