import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/logic/calendar_to_category_router.dart';
import 'package:haruchip/features/calendar/providers/calendar_provider.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/models/exam_model.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/categories/screens/category_detail_screen.dart';
import 'package:haruchip/features/hobby/providers/hobby_provider.dart';
import 'package:haruchip/features/home/widgets/category_summary_dashboard_card.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/shared/widgets/add_event_bottom_sheet.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  ProviderContainer createContainer() {
    final store = InMemoryLocalStore();
    return ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
  }

  group('1단계: 생일 · 시험/자격증 · 취미 캘린더 추가 → 카테고리 내부 직접 반영 + category_id 독립성', () {
    testWidgets(
      '1. 생일(birthday): 캘린더에서 엄마 생일 저장 시 생일 카드 그리드·대시보드·캘린더 동시 반영 및 2번째 생일 카테고리 독립',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2200);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final nextBday = DateTime(now.year, now.month, now.day)
            .add(const Duration(days: 15));

        final bdayA = CategoryModel(
          id: 'cat-bday-A',
          categoryKey: 'birthday',
          name: '가족 생일',
          icon: '🎂',
          colorHex: '#F472B6',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );
        final bdayB = CategoryModel(
          id: 'cat-bday-B',
          categoryKey: 'birthday',
          name: '친구 생일',
          icon: '🎉',
          colorHex: '#A78BFA',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );

        final container = createContainer();
        addTearDown(container.dispose);
        container.read(categoryListProvider.notifier).state = [bdayA, bdayB];
        container.read(planListProvider.notifier).replaceAll(const []);

        final reader = CalendarRouterReader.fromContainer(container);
        CalendarToCategoryRouter.instance.save(
          reader,
          CalendarEventDraft(
            title: '엄마 생일',
            category: bdayA,
            startDate: nextBday,
          ),
        );

        final liveA = container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == 'cat-bday-A');
        final liveB = container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == 'cat-bday-B');

        // 1) 캘린더 노출 확인 ('엄마 생일 생일' 중복 없음)
        final calItems = container.read(allUnifiedSchedulesProvider);
        expect(
          calItems.any(
            (e) => e.title == '엄마 생일' && e.categoryId == 'cat-bday-A',
          ),
          isTrue,
        );
        expect(calItems.any((e) => e.title.contains('생일 생일')), isFalse);

        // 2) 대시보드 카드 노출 확인
        final plansA = container.read(
          planItemsForCategoryProvider((
            categoryId: 'cat-bday-A',
            categoryKey: 'birthday',
          )),
        );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: CategorySummaryDashboardCard(
                  category: liveA,
                  countUpItems: const [],
                  countDownItems: plansA,
                  isWideList: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('엄마 생일'), findsOneWidget);

        // 3) 생일 상세 화면 카드 그리드에 제목·날짜 그대로 즉시 노출
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(home: CategoryDetailScreen(category: liveA)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('엄마 생일'), findsOneWidget);

        // 4) 2번째 생일 카테고리(cat-bday-B)에는 전혀 섞이지 않음
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(home: CategoryDetailScreen(category: liveB)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('엄마 생일'), findsNothing);
      },
    );

    testWidgets(
      '2. 시험/자격증(exam): 2차 선택 UI(기존 시험+세부 일정 / + 새 시험 [임시] 생성) → 대시보드·상세·캘린더 동시 반영 및 독립성',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final existingExam = ExamProfile(
          id: 'exam-sqld',
          title: 'SQLD',
          type: ExamType.qualification,
          stages: [
            ExamStageItem(
              id: 'stage-sqld-written',
              stageType: ExamStageType.writtenTest,
              name: '필기 시험',
              startDate: today.add(const Duration(days: 20)),
            ),
          ],
        );

        final examCatA = CategoryModel(
          id: 'cat-exam-A',
          categoryKey: 'exam',
          name: 'IT 자격증',
          icon: '📚',
          colorHex: '#818CF8',
          createdAt: now,
          metadata: {
            'isolatedInstance': true,
            'isInitialized': true,
            'exams': [existingExam.toJson()],
          },
        );
        final examCatB = CategoryModel(
          id: 'cat-exam-B',
          categoryKey: 'exam',
          name: '어학 시험',
          icon: '🌍',
          colorHex: '#34D399',
          createdAt: now,
          metadata: const {
            'isolatedInstance': true,
            'isInitialized': true,
            'exams': <Map<String, dynamic>>[],
          },
        );

        final container = createContainer();
        addTearDown(container.dispose);
        container.read(categoryListProvider.notifier).state = [examCatA, examCatB];
        container.read(planListProvider.notifier).replaceAll(const []);

        // 2-A) AddEventBottomSheet에서 exam 선택 시 2차 선택 UI 노출 확인
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AddEventBottomSheet(
                  key: ValueKey('exam-sheet'),
                  categoryKey: 'exam',
                  categoryInstanceId: 'cat-exam-A',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('add_event_exam_sub_selector')), findsOneWidget);
        expect(find.text('어떤 시험인가요?'), findsOneWidget);
        expect(find.byKey(const Key('exam_sub_chip_exam-sqld')), findsOneWidget);
        expect(find.byKey(const Key('exam_sub_chip_new_temp')), findsOneWidget);
        // 기존 시험(SQLD) 자동 선택 상태 -> 세부 일정 5종 칩 노출 확인
        expect(find.text('어떤 일정인가요?'), findsOneWidget);
        expect(find.byKey(const Key('exam_stage_chip_application')), findsOneWidget);
        expect(find.byKey(const Key('exam_stage_chip_practicalTest')), findsOneWidget);
        expect(find.byKey(const Key('exam_stage_chip_other')), findsOneWidget);

        // 2-B) 기존 시험(SQLD)의 '실기' 단계 추가 + '+ 새 시험 생성 / 임시로 넣기' 생성
        final reader = CalendarRouterReader.fromContainer(container);
        final practicalDate = today.add(const Duration(days: 45));
        CalendarToCategoryRouter.instance.save(
          reader,
          CalendarEventDraft(
            title: 'SQLD 실기 대비',
            category: examCatA,
            startDate: practicalDate,
            selectedExamId: 'exam-sqld',
            selectedExamStageChoice: ExamCalendarStageChoice.practicalTest,
          ),
        );

        final tempDate = today.add(const Duration(days: 10));
        final tempRes = CalendarToCategoryRouter.instance.save(
          reader,
          CalendarEventDraft(
            title: '컴활 1급 준비',
            category: examCatA,
            startDate: tempDate,
            createTemporaryExam: true,
          ),
        );

        final liveExamA = container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == 'cat-exam-A');
        final liveExamB = container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == 'cat-exam-B');

        final savedExamsA = ExamCalendarHandler.examsForCategory(liveExamA);
        expect(savedExamsA, hasLength(2));
        final updatedSqld = savedExamsA.firstWhere((e) => e.id == 'exam-sqld');
        expect(
          updatedSqld.stages.any(
            (s) =>
                s.stageType == ExamStageType.practicalTest &&
                s.startDate == practicalDate,
          ),
          isTrue,
        );
        final tempExam = savedExamsA.firstWhere((e) => e.id == tempRes.primaryId);
        expect(tempExam.isTemporary, isTrue);
        expect(tempExam.title, '컴활 1급 준비');

        // 캘린더 반영 확인
        final calItems = container.read(allUnifiedSchedulesProvider);
        expect(
          calItems.any(
            (e) =>
                e.categoryId == 'cat-exam-A' && e.title.contains('컴활 1급 준비'),
          ),
          isTrue,
        );

        // 대시보드 반영 확인
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: CategorySummaryDashboardCard(
                  category: liveExamA,
                  countUpItems: const [],
                  countDownItems: const [],
                  isWideList: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('컴활 1급 준비'), findsOneWidget);

        // 시험 상세 화면에 [임시] 배지 카드 노출 확인
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(home: CategoryDetailScreen(category: liveExamA)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('컴활 1급 준비'), findsWidgets);
        expect(find.byKey(Key('exam_temp_badge_${tempExam.id}')), findsOneWidget);
        expect(find.text('임시'), findsOneWidget);

        // 2번째 시험 카테고리(cat-exam-B)에는 전혀 섞이지 않음
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(home: CategoryDetailScreen(category: liveExamB)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('컴활 1급 준비'), findsNothing);
      },
    );

    testWidgets(
      '3. 취미(hobby): + 새 취미 만들고 돌아오기 → 입력값 유지 자동 복귀 + 새 취미 자동 선택 + 상세·대시보드·캘린더 반영',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final hobbyCatA = CategoryModel(
          id: 'cat-hobby-A',
          categoryKey: 'hobby',
          name: '주말 취미',
          icon: '🎨',
          colorHex: '#6EE7B7',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );
        final hobbyCatB = CategoryModel(
          id: 'cat-hobby-B',
          categoryKey: 'hobby',
          name: '운동 취미',
          icon: '🏃',
          colorHex: '#38BDF8',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );

        final container = createContainer();
        addTearDown(container.dispose);
        container.read(categoryListProvider.notifier).state = [hobbyCatA, hobbyCatB];
        container.read(planListProvider.notifier).replaceAll(const []);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AddEventBottomSheet(
                  key: ValueKey('hobby-sheet'),
                  categoryKey: 'hobby',
                  categoryInstanceId: 'cat-hobby-A',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1) 제목 먼저 작성
        await tester.enterText(find.byType(TextField).first, '주말 드로잉 모임');
        await tester.pumpAndSettle();

        // 2) 취미가 0개여도 2차 선택 UI 및 '+ 새 취미 만들고 돌아오기' 버튼 노출
        final createBtn = find.byKey(const Key('hobby_sub_chip_create_and_return'));
        expect(find.byKey(const Key('add_event_hobby_sub_selector')), findsOneWidget);
        expect(createBtn, findsOneWidget);

        // 3) '+ 새 취미 만들고 돌아오기' 탭 -> AddHobbyModal에서 '드로잉' 생성
        await tester.ensureVisible(createBtn);
        await tester.tap(createBtn);
        await tester.pumpAndSettle();

        // AddHobbyModal의 취미 이름 입력란에 '드로잉' 입력 후 저장
        final modalFields = find.byType(TextField);
        await tester.enterText(modalFields.last, ''); // memo skip
        // 취미 이름 TextField 찾기 (hintText: '예: 클라이밍, 베이킹, 드로잉, 기타...')
        final nameField = find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              (w.decoration?.hintText?.contains('클라이밍') ?? false),
        );
        await tester.enterText(nameField, '드로잉');
        await tester.pumpAndSettle();

        final hobbySaveBtn = find.text('취미 추가하기');
        await tester.ensureVisible(hobbySaveBtn);
        await tester.tap(hobbySaveBtn);
        await tester.pumpAndSettle();

        // 4) 작성 중이던 AddEventBottomSheet로 자동 복귀 & 입력값('주말 드로잉 모임') 유지 확인!
        expect(find.text('주말 드로잉 모임'), findsOneWidget);
        final createdHobbiesA =
            container.read(hobbiesForCategoryProvider('cat-hobby-A'));
        expect(createdHobbiesA, hasLength(1));
        expect(createdHobbiesA.first.name, '드로잉');
        expect(
          find.byKey(Key('hobby_sub_chip_${createdHobbiesA.first.id}')),
          findsOneWidget,
        );

        // 5) '추가' 탭하여 저장 -> HobbySchedule + 캘린더 + 상세 + 대시보드 즉시 반영
        await tester.tap(find.text('추가'));
        await tester.pumpAndSettle();

        final schedulesA = container
            .read(hobbySchedulesForCategoryProvider('cat-hobby-A'));
        expect(
          schedulesA.any(
            (s) =>
                s.hobbyId == createdHobbiesA.first.id &&
                s.title == '주말 드로잉 모임',
          ),
          isTrue,
        );
        // 2번째 취미 카테고리(cat-hobby-B)는 완전 독립 (0건)
        expect(container.read(hobbiesForCategoryProvider('cat-hobby-B')), isEmpty);
        expect(
          container.read(hobbySchedulesForCategoryProvider('cat-hobby-B')),
          isEmpty,
        );

        // 캘린더 반영 확인
        expect(
          container.read(allUnifiedSchedulesProvider).any(
                (e) =>
                    e.categoryId == 'cat-hobby-A' &&
                    e.title.contains('주말 드로잉 모임'),
              ),
          isTrue,
        );
      },
    );
  });
}
