import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/logic/calendar_to_category_router.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/calendar_provider.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/calendar/screens/schedule_room_detail_screen.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/categories/screens/category_detail_screen.dart';
import 'package:haruchip/features/home/widgets/category_summary_dashboard_card.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/professional/models/goal_model.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  group('단일 데이터 소스(planListProvider) 통합 동기화 테스트', () {
    testWidgets(
      '일정/약속(plan): 캘린더에서 추가한 dd·a가 대시보드·상세·캘린더에 모두 즉시 표시되고 목업이 끼어들지 않는다',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2200);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final tomorrow = now.add(const Duration(days: 1));
        final futureDay = now.add(const Duration(days: 335));

        final planCatA = CategoryModel(
          id: 'cat-plan-A',
          categoryKey: 'plan',
          name: '일정 / 약속',
          icon: '📅',
          colorHex: '#60A5FA',
          createdAt: now,
        );
        final planCatB = CategoryModel(
          id: 'cat-plan-B',
          categoryKey: 'plan',
          name: '회사 일정',
          icon: '💼',
          colorHex: '#A78BFA',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );

        final store = InMemoryLocalStore();
        final container = ProviderContainer(
          overrides: [localStoreProvider.overrideWithValue(store)],
        );
        addTearDown(container.dispose);

        container.read(categoryListProvider.notifier).state = [
          planCatA,
          planCatB,
        ];
        // 캘린더 추가 시트와 동일하게 시간/장소/메모 없이 planListProvider에 직접 등록
        container.read(planListProvider.notifier).replaceAll([
          PlanItem(
            id: 'plan-dd',
            categoryKey: 'plan',
            categoryInstanceId: 'cat-plan-A',
            title: 'dd',
            date: tomorrow,
            isAllDay: true,
          ),
          PlanItem(
            id: 'plan-a',
            categoryKey: 'plan',
            categoryInstanceId: 'cat-plan-A',
            title: 'a',
            date: futureDay,
            isAllDay: true,
          ),
        ]);

        // 1) 캘린더 통합 프로바이더에 즉시 반영
        final calItems = container.read(allUnifiedSchedulesProvider);
        expect(calItems.any((e) => e.title == 'dd' && e.categoryId == 'cat-plan-A'), isTrue);
        expect(calItems.any((e) => e.title == 'a' && e.categoryId == 'cat-plan-A'), isTrue);

        // 2) 대시보드 카드에 dd, a 표시 확인
        final planItemsA = container.read(
          planItemsForCategoryProvider((
            categoryId: 'cat-plan-A',
            categoryKey: 'plan',
          )),
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: CategorySummaryDashboardCard(
                  category: planCatA,
                  countUpItems: const [],
                  countDownItems: planItemsA,
                  isWideList: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('dd'), findsOneWidget);
        expect(find.text('a'), findsOneWidget);
        expect(find.text('대학 동창 저녁 약속'), findsNothing);

        // 3) 일정/약속 상세 화면(AppointmentCategoryView)에도 dd, a 표시 & 목업 미표시
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: CategoryDetailScreen(category: planCatA),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('dd'), findsOneWidget);
        expect(find.text('a'), findsOneWidget);
        expect(find.text('대학 동창 저녁 약속'), findsNothing);
        expect(find.text('정기 치과 스케일링 검진'), findsNothing);

        // 4) 동일 타입 두 번째 인스턴스(cat-plan-B)에는 cat-plan-A의 dd/a가 절대 섞이지 않음
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: CategoryDetailScreen(category: planCatB),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('dd'), findsNothing);
        expect(find.text('a'), findsNothing);
      },
    );

    testWidgets(
      '일정/약속(plan) 상세에서 새 일정 ddff 추가 시 planListProvider·캘린더·대시보드에 즉시 반영된다',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2200);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final planCat = CategoryModel(
          id: 'cat-plan-sync',
          categoryKey: 'plan',
          name: '일정 / 약속',
          icon: '📅',
          colorHex: '#60A5FA',
          createdAt: now,
          metadata: const {
            'isolatedInstance': true,
            'isInitialized': true,
          },
        );

        final store = InMemoryLocalStore();
        final container = ProviderContainer(
          overrides: [localStoreProvider.overrideWithValue(store)],
        );
        addTearDown(container.dispose);

        container.read(categoryListProvider.notifier).state = [planCat];
        container.read(planListProvider.notifier).replaceAll(const []);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: CategoryDetailScreen(category: planCat),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 상단 [+] 버튼 탭 -> 일정 추가 모달에서 'ddff' 입력 및 저장
        await tester.tap(find.byKey(const Key('category_add_item_button')));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'ddff');
        await tester.pumpAndSettle();

        final saveBtn = find.text('일정 등록하기');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        // 상세 화면 표시 확인
        expect(find.text('ddff'), findsOneWidget);

        // 단일 원본 planListProvider에 즉시 저장 확인
        final syncedPlans = container.read(planListProvider);
        expect(
          syncedPlans.any(
            (p) => p.title == 'ddff' && p.categoryInstanceId == 'cat-plan-sync',
          ),
          isTrue,
        );

        // 캘린더 프로바이더에 즉시 반영 확인
        final calItems = container.read(allUnifiedSchedulesProvider);
        expect(
          calItems.any(
            (e) => e.title == 'ddff' && e.categoryId == 'cat-plan-sync',
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      '목표·여행·시험·생일·결혼 상세 화면에서도 캘린더 추가 PlanItem이 category_id 독립적으로 표시된다',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2200);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final nextWeek = now.add(const Duration(days: 7));

        final goalCat = CategoryModel(
          id: 'cat-goal-1',
          categoryKey: 'goal',
          name: '올해 목표',
          icon: '🎯',
          colorHex: '#F59E0B',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );
        final travelCatA = CategoryModel(
          id: 'cat-travel-A',
          categoryKey: 'travel',
          name: '도쿄 여행',
          icon: '✈️',
          colorHex: '#38BDF8',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );
        final travelCatB = CategoryModel(
          id: 'cat-travel-B',
          categoryKey: 'travel',
          name: '제주 여행',
          icon: '🌴',
          colorHex: '#34D399',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );
        final weddingCat = CategoryModel(
          id: 'cat-wedding-1',
          categoryKey: 'wedding',
          name: '결혼 준비',
          icon: '💍',
          colorHex: '#F472B6',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );
        final examCat = CategoryModel(
          id: 'cat-exam-1',
          categoryKey: 'exam',
          name: '시험 준비',
          icon: '📝',
          colorHex: '#818CF8',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );

        final store = InMemoryLocalStore();
        final container = ProviderContainer(
          overrides: [localStoreProvider.overrideWithValue(store)],
        );
        addTearDown(container.dispose);

        container.read(categoryListProvider.notifier).state = [
          goalCat,
          travelCatA,
          travelCatB,
          weddingCat,
          examCat,
        ];
        container.read(planListProvider.notifier).replaceAll(const []);

        // CalendarToCategoryRouter를 통해 각 카테고리 고유 구조로 직접 등록
        final reader = CalendarRouterReader.fromContainer(container);
        CalendarToCategoryRouter.instance.save(
          reader,
          CalendarEventDraft(
            title: '캘린더에서 추가한 영어 공부 목표',
            category: goalCat,
            startDate: nextWeek,
            selectedGoalType: GoalType.yearly,
          ),
        );
        CalendarToCategoryRouter.instance.save(
          reader,
          CalendarEventDraft(
            title: '시부야 스카이 예약',
            category: travelCatA,
            startDate: nextWeek,
          ),
        );
        CalendarToCategoryRouter.instance.save(
          reader,
          CalendarEventDraft(
            title: '웨딩홀 시식 예약',
            category: weddingCat,
            startDate: nextWeek,
          ),
        );
        CalendarToCategoryRouter.instance.save(
          reader,
          CalendarEventDraft(
            title: '정보처리기사 필기',
            category: examCat,
            startDate: nextWeek,
          ),
        );

        final updatedGoalCat = container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == goalCat.id);
        final updatedExamCat = container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == examCat.id);

        // 목표 상세 화면 (캘린더 연동 일정 별도 박스 없이 본래 목표 리스트에 직접 표시)
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(home: CategoryDetailScreen(category: updatedGoalCat)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('캘린더에서 추가한 영어 공부 목표'), findsOneWidget);
        expect(find.text('캘린더 연동 일정'), findsNothing);

        // 여행 A 상세 화면 -> 시부야 스카이 예약 본래 여행 카드로 표시
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(home: CategoryDetailScreen(category: travelCatA)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('시부야 스카이 예약'), findsWidgets);
        expect(find.text('캘린더 연동 일정'), findsNothing);

        // 여행 B 상세 화면 -> 여행 A 일정 미노출(category_id 독립)
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(home: CategoryDetailScreen(category: travelCatB)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('시부야 스카이 예약'), findsNothing);

        // 결혼 준비 상세 화면 -> 본래 결혼 준비 리스트에 직접 표시
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(home: CategoryDetailScreen(category: weddingCat)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('웨딩홀 시식 예약'), findsOneWidget);
        expect(find.text('캘린더 연동 일정'), findsNothing);

        // 시험 상세 화면 -> 본래 시험 카드에 직접 표시
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(home: CategoryDetailScreen(category: updatedExamCat)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('정보처리기사'), findsWidgets);
        expect(find.text('캘린더 연동 일정'), findsNothing);
      },
    );

    testWidgets(
      '모임방에 연결된 카테고리(linkedRoomId)로 캘린더 일정을 추가하면 모임방 공유 캘린더에 자동 표시된다',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2200);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);

        final linkedCat = CategoryModel(
          id: 'cat-plan-room',
          categoryKey: 'plan',
          name: '스터디 약속',
          icon: '📅',
          colorHex: '#60A5FA',
          createdAt: now,
          metadata: const {'linkedRoomId': 'room-linked-1'},
        );
        const room = ScheduleRoom(
          id: 'room-linked-1',
          name: '스터디 모임방',
          inviteCode: 'STUDY1',
          members: [
            RoomMember(uid: 'me', name: '나', icon: '🐱', isHost: true),
          ],
          dates: {},
        );

        final store = InMemoryLocalStore();
        final container = ProviderContainer(
          overrides: [localStoreProvider.overrideWithValue(store)],
        );
        addTearDown(container.dispose);

        container.read(categoryListProvider.notifier).state = [linkedCat];
        container.read(scheduleRoomsProvider.notifier).state = [room];
        container.read(planListProvider.notifier).replaceAll([
          PlanItem(
            id: 'plan-linked-room-ev',
            categoryKey: 'plan',
            categoryInstanceId: 'cat-plan-room',
            title: '알고리즘 주간 리뷰',
            date: today,
            isAllDay: true,
          ),
        ]);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: ScheduleRoomDetailScreen(roomId: 'room-linked-1'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('알고리즘 주간 리뷰'), findsWidgets);
      },
    );
  });
}
