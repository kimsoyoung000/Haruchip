import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/categories/screens/category_detail_screen.dart';
import 'package:haruchip/features/home/widgets/dashboard_category_filter_sheet.dart';
import 'package:haruchip/features/professional/models/appointment_model.dart';
import 'package:haruchip/features/professional/models/goal_model.dart';
import 'package:haruchip/features/professional/models/routine_model.dart';
import 'package:haruchip/features/professional/widgets/goal_category_view.dart';
import 'package:haruchip/features/professional/widgets/professional_archive_modal.dart';
import 'package:haruchip/features/trash/logic/trash_service.dart';
import 'package:haruchip/features/trash/providers/trash_provider.dart';

void main() {
  group('Category Filter Sheet, Goal Style & Archive/Trash Separation Tests', () {
    testWidgets('카테고리 표시 시트 체크 아이콘은 단일 슬레이트 네이비(#1E293B)로 통일된다',
        (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.read(categoryListProvider.notifier).replaceAll([
        Category(
          id: 'c1',
          categoryKey: 'couple',
          name: '커플',
          emoji: '❤️',
          colorHex: '#FF8DA1',
          createdAt: DateTime(2026, 1, 1),
        ),
        Category(
          id: 'c2',
          categoryKey: 'hobby',
          name: '취미',
          emoji: '🎨',
          colorHex: '#5E8B7E',
          createdAt: DateTime(2026, 1, 1),
        ),
      ]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Builder(
              builder: (ctx) => Scaffold(
                body: ElevatedButton(
                  onPressed: () => showDashboardCategoryFilterSheet(ctx),
                  child: const Text('열기'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();

      final circles = tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .toList();
      expect(circles.length, 2);
      for (final c in circles) {
        final deco = c.decoration as BoxDecoration;
        expect(deco.color, const Color(0xFF1E293B));
      }
    });

    testWidgets('목표 완료 항목은 형광펜과 중복 달성 완료 배지 없이 취소선과 날짜 1개만 표시된다',
        (tester) async {
      final completedGoal = GoalItem(
        id: 'g-done',
        title: '경제 서적 완독',
        isCompleted: true,
        status: GoalStatus.completed,
        completedAt: DateTime(2026, 12, 10),
        highlighter: HighlighterColor.yellow,
      );
      final activeGoal = GoalItem(
        id: 'g-active',
        title: '토익 900점',
        isCompleted: false,
        status: GoalStatus.inProgress,
        highlighter: HighlighterColor.pink,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: GoalCategoryView(
                  goals: [activeGoal, completedGoal],
                  onGoalsChanged: (_) {},
                  onOpenAddModal: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 완료 항목에 '달성 완료' 중복 배지가 노출되지 않고 날짜 1개만 표시
      expect(find.text('달성 완료'), findsNothing);
      expect(find.text('2026.12.10'), findsOneWidget);

      // 형광펜 배경색이 어떤 Container에도 칠해지지 않음
      final containers =
          tester.widgetList<Container>(find.byType(Container)).toList();
      for (final c in containers) {
        final deco = c.decoration;
        if (deco is BoxDecoration) {
          expect(deco.color, isNot(HighlighterColor.yellow.color));
          expect(deco.color, isNot(HighlighterColor.pink.color));
          expect(deco.color, isNot(HighlighterColor.mint.color));
        }
      }
    });

    testWidgets('루틴 일괄 숨김 → 루틴 보관함 노출, 삭제 → 휴지통 이동 및 복원 E2E 검증',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final routine1 = RoutineItem(
        id: 'rt-1',
        title: '아침 필라테스',
        daysOfWeek: const {1, 3, 5},
        startTime: const TimeOfDay(hour: 9, minute: 0),
        endTime: const TimeOfDay(hour: 10, minute: 0),
      );
      final routine2 = RoutineItem(
        id: 'rt-2',
        title: '저녁 영어 회화',
        daysOfWeek: const {2, 4},
        startTime: const TimeOfDay(hour: 19, minute: 0),
        endTime: const TimeOfDay(hour: 20, minute: 0),
      );

      final routineCat = Category(
        id: 'cat-routine-1',
        categoryKey: 'routine',
        name: '루틴 / 주간 계획',
        emoji: '🔁',
        colorHex: '#7C3AED',
        createdAt: DateTime(2026, 1, 1),
        metadata: {
          'routines': [routine1.toJson(), routine2.toJson()],
          'isInitialized': true,
        },
      );
      container.read(categoryListProvider.notifier).replaceAll([routineCat]);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: CategoryDetailScreen(category: routineCat),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final initialTrashCount = container.read(trashBinProvider).length;

      // 1. 선택 모드 진입 → '아침 필라테스' 체크 → 일괄 숨김(보관)
      await tester.tap(find.byKey(const Key('routine_selection_mode_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('아침 필라테스'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('routine_bulk_archive_btn')));
      await tester.pumpAndSettle();

      // 숨김은 휴지통으로 가지 않음
      expect(container.read(trashBinProvider).length, initialTrashCount);

      // 2. 상단 보관함 아이콘 탭 → '루틴 보관함' 및 전용 탭/안내 문구 확인
      await tester.tap(find.byIcon(Icons.inventory_2_outlined).first);
      await tester.pumpAndSettle();

      expect(find.text('루틴 보관함'), findsOneWidget);
      expect(find.text('숨긴 루틴 (1)'), findsOneWidget);
      expect(find.text('종료된 루틴 (0)'), findsOneWidget);
      expect(find.text('지난 일정'), findsNothing);
      expect(find.text('복원'), findsNothing);
      expect(
        find.text('삭제된 항목은 설정 > 휴지통에서 15일 이내 복원할 수 있습니다'),
        findsOneWidget,
      );
      expect(find.text('아침 필라테스'), findsOneWidget);

      // 3. 보관함에서 '아침 필라테스' 삭제 → 휴지통으로 이동
      await tester.tap(find.byKey(const Key('archive_delete_rt-1')));
      await tester.pumpAndSettle();

      final trashItems = container.read(trashBinProvider);
      expect(trashItems.length, initialTrashCount + 1);
      final trashedRoutine = trashItems.firstWhere(
        (t) => t.originalTitle == '아침 필라테스',
      );

      // 4. 설정 > 휴지통 서비스에서 15일 이내 복원 가능 확인
      final restored = container.read(trashServiceProvider).restore(trashedRoutine);
      expect(restored, isTrue);
      expect(container.read(trashBinProvider).length, initialTrashCount);
    });

    testWidgets('카테고리별 맞춤형 보관함 타이틀 및 탭 분기 (목표 보관함 / 일정·약속 보관함)',
        (tester) async {
      final hiddenAppt = AppointmentItem(
        id: 'appt-h1',
        title: '숨긴 치과 예약',
        date: DateTime.now().add(const Duration(days: 5)),
        isArchived: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Column(
                children: [
                  ElevatedButton(
                    onPressed: () => showProfessionalArchiveModal(
                      ctx,
                      categoryKey: 'plan',
                      appointments: [hiddenAppt],
                      onAppointmentsChanged: (_) {},
                    ),
                    child: const Text('일정보관함'),
                  ),
                  ElevatedButton(
                    onPressed: () => showProfessionalArchiveModal(
                      ctx,
                      categoryKey: 'goal',
                      goals: const [],
                      onGoalsChanged: (_) {},
                    ),
                    child: const Text('목표보관함'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('일정보관함'));
      await tester.pumpAndSettle();
      expect(find.text('일정 / 약속 보관함'), findsOneWidget);
      expect(find.text('숨긴 일정 (1)'), findsOneWidget);
      expect(find.text('지난 일정 (0)'), findsOneWidget);
      expect(find.text('숨긴 치과 예약'), findsOneWidget);
      expect(find.text('복원'), findsNothing);

      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      await tester.tap(find.text('목표보관함'));
      await tester.pumpAndSettle();
      expect(find.text('목표 보관함'), findsOneWidget);
      expect(find.text('숨긴 목표 (0)'), findsOneWidget);
      expect(find.text('달성 목표 (0)'), findsOneWidget);
    });
  });
}
