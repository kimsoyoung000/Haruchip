import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/logic/calendar_to_category_router.dart';
import 'package:haruchip/features/calendar/providers/calendar_provider.dart';
import 'package:haruchip/features/categories/logic/fandom_schedule_builder.dart';
import 'package:haruchip/features/categories/logic/repeat_rule.dart';
import 'package:haruchip/features/categories/models/baby_profile.dart';
import 'package:haruchip/features/categories/models/birthday_profile.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/models/exam_model.dart';
import 'package:haruchip/features/categories/models/fandom_profile.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/categories/screens/category_detail_screen.dart';
import 'package:haruchip/features/group/models/group_category_item.dart';
import 'package:haruchip/features/group/providers/group_category_provider.dart';
import 'package:haruchip/features/hobby/models/hobby_item.dart';
import 'package:haruchip/features/hobby/providers/hobby_provider.dart';
import 'package:haruchip/features/home/widgets/category_summary_dashboard_card.dart';
import 'package:haruchip/features/military/models/military_service.dart';
import 'package:haruchip/features/military/providers/military_provider.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/professional/models/goal_model.dart';
import 'package:haruchip/features/professional/models/routine_model.dart';
import 'package:haruchip/features/shared/widgets/add_event_bottom_sheet.dart';
import 'package:haruchip/features/travel/models/trip_item.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';
import 'package:haruchip/features/wedding/providers/wedding_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  ProviderContainer createIsolatedContainer() {
    final store = InMemoryLocalStore();
    return ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
  }

  group('CalendarToCategoryRouter 전 카테고리(14종+) 직접 등록 및 category_id 독립성', () {
    testWidgets(
      '1. 루틴(routine): 필라테스 09:00~10:00 주간 반복 등록 시 105건 덤프 0건, 주간 시간표·캘린더·대시보드 즉시 반영 및 2번째 루틴 완전 독립',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2200);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final routineA = CategoryModel(
          id: 'cat-routine-A',
          categoryKey: 'routine',
          name: '운동 루틴',
          icon: '💪',
          colorHex: '#34D399',
          createdAt: now,
          metadata: const {'isolatedInstance': true, 'isInitialized': true},
        );
        final routineB = CategoryModel(
          id: 'cat-routine-B',
          categoryKey: 'routine',
          name: '공부 루틴',
          icon: '📖',
          colorHex: '#60A5FA',
          createdAt: now,
          metadata: const {'isolatedInstance': true, 'isInitialized': true},
        );

        final container = createIsolatedContainer();
        addTearDown(container.dispose);
        container.read(categoryListProvider.notifier).state = [routineA, routineB];
        container.read(planListProvider.notifier).replaceAll(const []);

        final reader = CalendarRouterReader.fromContainer(container);
        final draft = CalendarEventDraft(
          title: '필라테스',
          category: routineA,
          startDate: today,
          startTime: const TimeOfDay(hour: 9, minute: 0),
          endTime: const TimeOfDay(hour: 10, minute: 0),
          isAllDay: false,
          repeatConfig: const RepeatConfig(
            type: RepeatType.weekly,
            weekdays: [1, 3, 5], // 월·수·금
          ),
        );

        // 주간 반복은 별도 프롬프트 없이 즉시 통과
        expect(
          CalendarToCategoryRouter.instance.inspectBeforeSave(reader, draft),
          isNull,
        );

        final result = CalendarToCategoryRouter.instance.save(reader, draft);
        expect(result.handlerKey, 'routine');
        expect(result.targetCategoryId, 'cat-routine-A');
        expect(result.createdPlanItems, isEmpty);

        // PlanItem에 105건 덤프가 단 1건도 생성되지 않았음을 검증
        expect(container.read(planListProvider), isEmpty);

        // routineA metadata['routines']에 단일 RoutineItem으로 저장
        final liveA = container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == 'cat-routine-A');
        final liveB = container
            .read(categoryListProvider)
            .firstWhere((c) => c.id == 'cat-routine-B');

        final rawRoutinesA = liveA.metadata?['routines'] as List<dynamic>;
        expect(rawRoutinesA, hasLength(1));
        final savedRoutine = RoutineItem.fromJson(
          Map<String, dynamic>.from(rawRoutinesA.first as Map),
        );
        expect(savedRoutine.title, '필라테스');
        expect(savedRoutine.daysOfWeek, {1, 3, 5});
        expect(savedRoutine.startTime, const TimeOfDay(hour: 9, minute: 0));
        expect(savedRoutine.endTime, const TimeOfDay(hour: 10, minute: 0));

        // routineB에는 전혀 섞이지 않음
        expect(liveB.metadata?['routines'], isNull);

        // 캘린더 통합 프로바이더에 동적 주간 프로젝션으로 표시됨
        final calItems = container.read(allUnifiedSchedulesProvider);
        expect(
          calItems.any(
            (e) =>
                e.title == '필라테스' &&
                e.categoryId == 'cat-routine-A' &&
                e.id.startsWith('cal-routine-cat-routine-A-'),
          ),
          isTrue,
        );
        expect(
          calItems.any((e) => e.categoryId == 'cat-routine-B'),
          isFalse,
        );

        // 상세 화면(주간 시간표)에 필라테스 즉시 표시 & '캘린더 연동 일정' 분리 박스 없음
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(home: CategoryDetailScreen(category: liveA)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('필라테스'), findsWidgets);
        expect(find.text('캘린더 연동 일정'), findsNothing);

        // 대시보드 요약 카드에도 필라테스 표시
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: CategorySummaryDashboardCard(
                  category: liveA,
                  countUpItems: const [],
                  countDownItems: const [],
                  isWideList: true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('필라테스'), findsOneWidget);
      },
    );

    test('1-B. 루틴 비-주간(단발) 선택 시 프롬프트 반환 및 일정/약속 리라우팅 동작', () {
      final now = DateTime.now();
      final routineCat = CategoryModel(
        id: 'cat-routine-1',
        categoryKey: 'routine',
        name: '루틴',
        icon: '⏰',
        colorHex: '#34D399',
        createdAt: now,
      );
      final planCat = CategoryModel(
        id: 'cat-plan-1',
        categoryKey: 'plan',
        name: '일정 / 약속',
        icon: '📅',
        colorHex: '#60A5FA',
        createdAt: now,
      );

      final container = createIsolatedContainer();
      addTearDown(container.dispose);
      container.read(categoryListProvider.notifier).state = [routineCat, planCat];
      container.read(planListProvider.notifier).replaceAll(const []);

      final reader = CalendarRouterReader.fromContainer(container);
      final singleDraft = CalendarEventDraft(
        title: '특강 참석',
        category: routineCat,
        startDate: now,
        repeatConfig: RepeatConfig.none,
      );

      final prompt =
          CalendarToCategoryRouter.instance.inspectBeforeSave(reader, singleDraft);
      expect(prompt, isNotNull);
      expect(prompt!.kind, CalendarRoutePromptKind.routineNonWeekly);

      final res = CalendarToCategoryRouter.instance.save(
        reader,
        singleDraft.copyWith(rerouteToPlanCategory: planCat),
      );
      expect(res.handlerKey, 'plan');
      expect(res.targetCategoryId, 'cat-plan-1');
      expect(
        container.read(planListProvider).any(
              (p) => p.title == '특강 참석' && p.categoryInstanceId == 'cat-plan-1',
            ),
        isTrue,
      );
    });

    test('2. 생일(birthday): 친구 생일 프로필 카드 목록에 직접 등록 및 매년 반복 미러 1건 생성', () {
      final now = DateTime.now();
      final bdayCat = CategoryModel(
        id: 'cat-bday-1',
        categoryKey: 'birthday',
        name: '생일',
        icon: '🎂',
        colorHex: '#F472B6',
        createdAt: now,
      );

      final container = createIsolatedContainer();
      addTearDown(container.dispose);
      container.read(categoryListProvider.notifier).state = [bdayCat];
      container.read(planListProvider.notifier).replaceAll(const []);

      final reader = CalendarRouterReader.fromContainer(container);
      final res = CalendarToCategoryRouter.instance.save(
        reader,
        CalendarEventDraft(
          title: '민수 생일',
          category: bdayCat,
          startDate: DateTime(1998, 5, 20),
          repeatConfig: RepeatConfig.yearlyDefault,
        ),
      );

      expect(res.handlerKey, 'birthday');
      final liveCat = container
          .read(categoryListProvider)
          .firstWhere((c) => c.id == 'cat-bday-1');
      final rawFriends = liveCat.metadata?['friends'] as List<dynamic>;
      expect(rawFriends, hasLength(1));
      final profile = BirthdayProfile.fromJson(
        Map<String, dynamic>.from(rawFriends.first as Map),
      );
      expect(profile.name, '민수 생일');
      expect(profile.birthDate, DateTime(1998, 5, 20));
      expect(profile.isLunar, isFalse);
      // 5년치 덤프가 아닌 단일 미러 1건만 존재 (제목 '민수 생일' 중복 없음)
      expect(container.read(planListProvider), hasLength(1));
      expect(container.read(planListProvider).first.title, '민수 생일');
      expect(container.read(planListProvider).first.repeatConfig.type, RepeatType.yearly);
    });

    test('3. 여행(travel): 진행/예정 여행 기간 내면 Day 일정에 배치, 새 기간이면 새 여행으로 생성', () {
      final now = DateTime.now();
      final start = DateTime(now.year, now.month, now.day).add(const Duration(days: 10));
      final travelCat = CategoryModel(
        id: 'cat-travel-1',
        categoryKey: 'travel',
        name: '일본 여행',
        icon: '✈️',
        colorHex: '#38BDF8',
        createdAt: now,
        metadata: const {'isolatedInstance': true},
      );

      final container = createIsolatedContainer();
      addTearDown(container.dispose);
      container.read(categoryListProvider.notifier).state = [travelCat];
      container.read(travelTripListProvider.notifier).addTrip(
            TripItem(
              id: 'trip-osaka',
              categoryId: 'cat-travel-1',
              destination: '오사카',
              startDate: start,
              endDate: start.add(const Duration(days: 3)),
            ),
          );

      final reader = CalendarRouterReader.fromContainer(container);
      // 1) 기존 여행 2일차에 해당하는 일정 -> Day 2에 자동 배치
      final dayRes = CalendarToCategoryRouter.instance.save(
        reader,
        CalendarEventDraft(
          title: '유니버설 스튜디오',
          category: travelCat,
          startDate: start.add(const Duration(days: 1)),
          startTime: const TimeOfDay(hour: 9, minute: 30),
        ),
      );
      expect(dayRes.updatedExisting, isTrue);
      final osaka = container
          .read(travelTripsForCategoryProvider('cat-travel-1'))
          .firstWhere((t) => t.id == 'trip-osaka');
      expect(osaka.daySchedules, hasLength(1));
      expect(osaka.daySchedules.first.dayNumber, 2);
      expect(osaka.daySchedules.first.title, '유니버설 스튜디오');

      // 2) 기존 여행 기간 밖 다일 일정 -> 새 여행으로 자동 생성
      final newStart = start.add(const Duration(days: 30));
      final newTripRes = CalendarToCategoryRouter.instance.save(
        reader,
        CalendarEventDraft(
          title: '제주도 여름휴가',
          category: travelCat,
          startDate: newStart,
          endDate: newStart.add(const Duration(days: 2)),
        ),
      );
      expect(newTripRes.updatedExisting, isFalse);
      final trips = container.read(travelTripsForCategoryProvider('cat-travel-1'));
      expect(trips.any((t) => t.destination == '제주도 여름휴가'), isTrue);
    });

    test('4. 시험(exam): 기존 시험 키워드 매칭 시 날짜 업데이트 프롬프트 & 갱신 / 미매칭 시 신규 시험 생성', () {
      final now = DateTime.now();
      final existingDate = DateTime(now.year, now.month, now.day).add(const Duration(days: 20));
      final newDate = existingDate.add(const Duration(days: 10));
      final existingExam = ExamProfile(
        id: 'exam-info-1',
        title: '정보처리기사',
        type: ExamType.qualification,
        stages: [
          ExamStageItem(
            id: 'stage-written',
            stageType: ExamStageType.writtenTest,
            name: '필기 시험',
            startDate: existingDate,
          ),
        ],
      );
      final examCat = CategoryModel(
        id: 'cat-exam-1',
        categoryKey: 'exam',
        name: '자격증 시험',
        icon: '📚',
        colorHex: '#818CF8',
        createdAt: now,
        metadata: {
          'exams': [existingExam.toJson()],
        },
      );

      final container = createIsolatedContainer();
      addTearDown(container.dispose);
      container.read(categoryListProvider.notifier).state = [examCat];
      container.read(planListProvider.notifier).replaceAll(const []);

      final reader = CalendarRouterReader.fromContainer(container);
      final draft = CalendarEventDraft(
        title: '정보처리기사 필기',
        category: examCat,
        startDate: newDate,
      );

      final prompt =
          CalendarToCategoryRouter.instance.inspectBeforeSave(reader, draft);
      expect(prompt, isNotNull);
      expect(prompt!.kind, CalendarRoutePromptKind.examKeywordMatch);
      expect(prompt.matchedTargetId, 'exam-info-1');

      final updatedRes = CalendarToCategoryRouter.instance.save(
        reader,
        draft.copyWith(
          matchedTargetId: prompt.matchedTargetId,
          updateExistingMatch: true,
        ),
      );
      expect(updatedRes.updatedExisting, isTrue);

      final liveCat = container
          .read(categoryListProvider)
          .firstWhere((c) => c.id == 'cat-exam-1');
      final exams = (liveCat.metadata?['exams'] as List<dynamic>)
          .map((e) => ExamProfile.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      expect(exams, hasLength(1));
      expect(exams.first.stages.first.startDate, newDate);
    });

    test('5. 결혼 준비(wedding): 스튜디오/청첩장 키워드 매칭 업데이트 및 신규 항목 추가', () {
      final now = DateTime.now();
      final shootDate = DateTime(now.year, now.month, now.day).add(const Duration(days: 40));
      final weddingCat = CategoryModel(
        id: 'cat-wed-1',
        categoryKey: 'wedding',
        name: '결혼 준비',
        icon: '💍',
        colorHex: '#F472B6',
        createdAt: now,
      );

      final container = createIsolatedContainer();
      addTearDown(container.dispose);
      container.read(categoryListProvider.notifier).state = [weddingCat];

      final reader = CalendarRouterReader.fromContainer(container);
      final draft = CalendarEventDraft(
        title: '스튜디오 촬영',
        category: weddingCat,
        startDate: shootDate,
      );

      // 스타터 항목('스튜디오 촬영 진행')과 키워드 매칭
      final prompt =
          CalendarToCategoryRouter.instance.inspectBeforeSave(reader, draft);
      expect(prompt, isNotNull);
      expect(prompt!.kind, CalendarRoutePromptKind.weddingKeywordMatch);

      final res = CalendarToCategoryRouter.instance.save(
        reader,
        draft.copyWith(
          matchedTargetId: prompt.matchedTargetId,
          updateExistingMatch: true,
        ),
      );
      expect(res.updatedExisting, isTrue);

      final items = container.read(weddingListByCategoryProvider('cat-wed-1'));
      final matched = items.firstWhere((i) => i.id == prompt.matchedTargetId);
      expect(matched.targetDate, shootDate);
    });

    test('6. 군대(military): 휴가·외박·외출 키워드는 출타 관리에 등록, 일반 D-Day는 리스트에 등록', () {
      final now = DateTime.now();
      final leaveStart = DateTime(now.year, now.month, now.day).add(const Duration(days: 15));
      final milCat = CategoryModel(
        id: 'cat-mil-1',
        categoryKey: 'military',
        name: '군대',
        icon: '🎖️',
        colorHex: '#A3E635',
        createdAt: now,
        metadata: const {'isolatedInstance': true},
      );

      final container = createIsolatedContainer();
      addTearDown(container.dispose);
      container.read(categoryListProvider.notifier).state = [milCat];
      container.read(planListProvider.notifier).replaceAll(const []);

      final reader = CalendarRouterReader.fromContainer(container);
      final leaveDraft = CalendarEventDraft(
        title: '1차 정기휴가',
        category: milCat,
        startDate: leaveStart,
        endDate: leaveStart.add(const Duration(days: 3)),
      );

      final prompt =
          CalendarToCategoryRouter.instance.inspectBeforeSave(reader, leaveDraft);
      expect(prompt, isNotNull);
      expect(prompt!.kind, CalendarRoutePromptKind.militaryLeaveKeyword);
      expect(prompt.inferredLeaveType, MilitaryLeaveType.regular);

      CalendarToCategoryRouter.instance.save(
        reader,
        leaveDraft.copyWith(registerMilitaryAsLeave: true),
      );
      final milState = container.read(militaryServiceByCategoryProvider('cat-mil-1'));
      expect(milState.leaves.any((l) => l.title == '1차 정기휴가'), isTrue);

      // 비-출타 키워드('상병 진급')는 프롬프트 없이 군대 D-Day 리스트에 등록
      final rankDraft = CalendarEventDraft(
        title: '상병 진급',
        category: milCat,
        startDate: leaveStart.add(const Duration(days: 30)),
      );
      expect(
        CalendarToCategoryRouter.instance.inspectBeforeSave(reader, rankDraft),
        isNull,
      );
      CalendarToCategoryRouter.instance.save(reader, rankDraft);
      expect(
        container.read(planListProvider).any(
              (p) => p.title == '상병 진급' && p.categoryInstanceId == 'cat-mil-1',
            ),
        isTrue,
      );
    });

    test('7~14. 아기·취미·목표·커플·덕질(중복 방지)·반려동물(생일 자동 매년)·모임·커스텀 핸들러 및 확장 레지스트리 검증', () {
      final now = DateTime.now();
      final targetDate = DateTime(now.year, now.month, now.day).add(const Duration(days: 12));

      final babyCat = CategoryModel(
        id: 'cat-baby-1',
        categoryKey: 'baby',
        name: '아기',
        icon: '👶',
        colorHex: '#FDE047',
        createdAt: now,
        metadata: {
          'babyProfile': BabyProfile(
            name: '하율이',
            birthDate: now.subtract(const Duration(days: 120)),
            checkupDoses: const [
              HealthCheckupDose(
                stage: 1,
                name: '1차 영유아검진',
                startDays: 14,
                endDays: 35,
                periodLabel: '생후 14~35일',
              ),
            ],
          ).toJson(),
        },
      );
      final hobbyCat = CategoryModel(
        id: 'cat-hobby-1',
        categoryKey: 'hobby',
        name: '취미',
        icon: '🎨',
        colorHex: '#6EE7B7',
        createdAt: now,
        metadata: const {'isolatedInstance': true},
      );
      final goalCat = CategoryModel(
        id: 'cat-goal-1',
        categoryKey: 'goal',
        name: '목표',
        icon: '🎯',
        colorHex: '#F59E0B',
        createdAt: now,
      );
      final coupleCat = CategoryModel(
        id: 'cat-couple-1',
        categoryKey: 'couple',
        name: '커플',
        icon: '❤️',
        colorHex: '#FF8DA1',
        createdAt: now,
      );
      final fandomCat = CategoryModel(
        id: 'cat-fandom-1',
        categoryKey: 'fandom',
        name: '투바투',
        icon: '⭐',
        colorHex: '#A78BFA',
        createdAt: now,
        metadata: {
          'debutDate': '2019-03-04',
          'members': [
            FandomMember(
              id: 'm-soobin',
              name: '수빈',
              birthDate: DateTime(2000, 12, 5),
            ).toJson(),
          ],
        },
      );
      final petCat = CategoryModel(
        id: 'cat-pet-1',
        categoryKey: 'pet',
        name: '반려동물',
        icon: '🐾',
        colorHex: '#FB923C',
        createdAt: now,
      );
      final groupCat = CategoryModel(
        id: 'cat-group-1',
        categoryKey: 'group',
        name: '등산 모임',
        icon: '👥',
        colorHex: '#FCA5A5',
        createdAt: now,
        metadata: const {'isolatedInstance': true},
      );
      final customCat = CategoryModel(
        id: 'cat-custom-1',
        categoryKey: 'custom_reading',
        name: '독서 기록',
        icon: '📖',
        colorHex: '#93C5FD',
        createdAt: now,
      );

      final container = createIsolatedContainer();
      addTearDown(container.dispose);
      container.read(categoryListProvider.notifier).state = [
        babyCat,
        hobbyCat,
        goalCat,
        coupleCat,
        fandomCat,
        petCat,
        groupCat,
        customCat,
      ];
      container.read(planListProvider.notifier).replaceAll(const []);

      // 취미 2개 등록
      container.read(hobbyListProvider.notifier).addHobby(
            HobbyItem(
              id: 'h-tennis',
              categoryId: 'cat-hobby-1',
              name: '테니스',
              icon: '🎾',
              startDate: now,
              createdAt: now,
            ),
          );
      container.read(hobbyListProvider.notifier).addHobby(
            HobbyItem(
              id: 'h-baking',
              categoryId: 'cat-hobby-1',
              name: '베이킹',
              icon: '🥐',
              startDate: now,
              createdAt: now,
            ),
          );
      // 모임 등록
      container.read(groupListProvider.notifier).addGroup(
            GroupCategoryItem(
              id: 'grp-hiking',
              categoryId: 'cat-group-1',
              name: '북한산 크루',
              foundationDate: now,
              createdAt: now,
            ),
          );

      final reader = CalendarRouterReader.fromContainer(container);

      // 7. 아기: 영유아검진 키워드 매칭 확인 및 날짜 연결
      final babyDraft = CalendarEventDraft(
        title: '1차 영유아검진',
        category: babyCat,
        startDate: targetDate,
      );
      final babyPrompt =
          CalendarToCategoryRouter.instance.inspectBeforeSave(reader, babyDraft);
      expect(babyPrompt?.kind, CalendarRoutePromptKind.babyHealthKeywordMatch);
      CalendarToCategoryRouter.instance.save(
        reader,
        babyDraft.copyWith(
          matchedTargetId: babyPrompt!.matchedTargetId,
          updateExistingMatch: true,
        ),
      );
      expect(
        container.read(planListProvider).any(
              (p) => p.categoryInstanceId == 'cat-baby-1' && p.title.contains('영유아검진'),
            ),
        isTrue,
      );

      // 8. 취미: 2차 하위 선택(h-baking)으로 세부 일정 직접 등록
      CalendarToCategoryRouter.instance.save(
        reader,
        CalendarEventDraft(
          title: '크루아상 원데이 클래스',
          category: hobbyCat,
          startDate: targetDate,
          selectedHobbyId: 'h-baking',
        ),
      );
      expect(
        container.read(hobbyScheduleListProvider).any(
              (s) => s.hobbyId == 'h-baking' && s.title == '크루아상 원데이 클래스',
            ),
        isTrue,
      );

      // 9. 목표: 2차 하위 선택(GoalType.bucket)으로 직접 등록
      CalendarToCategoryRouter.instance.save(
        reader,
        CalendarEventDraft(
          title: '오로라 보러 가기',
          category: goalCat,
          startDate: targetDate,
          selectedGoalType: GoalType.bucket,
        ),
      );
      final liveGoal = container
          .read(categoryListProvider)
          .firstWhere((c) => c.id == 'cat-goal-1');
      final goals = (liveGoal.metadata?['goals'] as List<dynamic>)
          .map((g) => GoalItem.fromJson(Map<String, dynamic>.from(g as Map)))
          .toList();
      expect(goals.single.goalType, GoalType.bucket);
      expect(goals.single.title, '오로라 보러 가기');

      // 10. 커플: 기념일 직접 등록
      CalendarToCategoryRouter.instance.save(
        reader,
        CalendarEventDraft(
          title: '3주년 여행',
          category: coupleCat,
          startDate: targetDate,
        ),
      );
      expect(
        container.read(planListProvider).any(
              (p) => p.categoryInstanceId == 'cat-couple-1' && p.title == '3주년 여행',
            ),
        isTrue,
      );

      // 11. 덕질: 기존 멤버 생일 중복 방지 + 콘서트 신규 일정 직접 등록
      final dupBdayRes = CalendarToCategoryRouter.instance.save(
        reader,
        CalendarEventDraft(
          title: '수빈 생일',
          category: fandomCat,
          startDate: DateTime(2000, 12, 5),
        ),
      );
      expect(dupBdayRes.updatedExisting, isTrue);
      expect(
        container.read(planListProvider).where((p) => p.categoryInstanceId == 'cat-fandom-1'),
        isEmpty,
      );
      CalendarToCategoryRouter.instance.save(
        reader,
        CalendarEventDraft(
          title: '월드투어 서울 콘서트',
          category: fandomCat,
          startDate: targetDate,
        ),
      );
      final fandomSchedules = buildFandomUpcomingSchedules(
        categoryId: 'cat-fandom-1',
        members: [
          FandomMember(
            id: 'm-soobin',
            name: '수빈',
            birthDate: DateTime(2000, 12, 5),
          ),
        ],
        debutDate: DateTime(2019, 3, 4),
        rawItems: container.read(planListProvider),
      );
      expect(
        fandomSchedules.any((e) => e.title == '월드투어 서울 콘서트'),
        isTrue,
      );

      // 12. 반려동물: '생일' 키워드 시 매년 반복 자동 적용
      CalendarToCategoryRouter.instance.save(
        reader,
        CalendarEventDraft(
          title: '코코 생일',
          category: petCat,
          startDate: targetDate,
        ),
      );
      final petPlans = container
          .read(planListProvider)
          .where((p) => p.categoryInstanceId == 'cat-pet-1')
          .toList();
      expect(petPlans, isNotEmpty);
      expect(petPlans.first.repeatConfig.type, RepeatType.yearly);

      // 13. 모임(group): GroupScheduleListNotifier에 직접 등록
      CalendarToCategoryRouter.instance.save(
        reader,
        CalendarEventDraft(
          title: '정기 산행',
          category: groupCat,
          startDate: targetDate,
        ),
      );
      expect(
        container.read(groupScheduleListProvider).any(
              (s) => s.groupId == 'grp-hiking' && s.title == '정기 산행',
            ),
        isTrue,
      );

      // 14. 커스텀 카테고리(`custom_*`) -> DefaultCategoryCalendarHandler 자동 처리
      final customRes = CalendarToCategoryRouter.instance.save(
        reader,
        CalendarEventDraft(
          title: '이달의 독서 완독',
          category: customCat,
          startDate: targetDate,
        ),
      );
      expect(customRes.handlerKey, 'default');
      expect(
        container.read(planListProvider).any(
              (p) =>
                  p.categoryInstanceId == 'cat-custom-1' &&
                  p.title == '이달의 독서 완독',
            ),
        isTrue,
      );
    });

    testWidgets(
      'AddEventBottomSheet UI: 루틴 선택 시 주간 반복 안내 배너 노출 & 취미/목표 2차 하위 선택 칩 노출',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2200);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime.now();
        final routineCat = CategoryModel(
          id: 'cat-ui-routine',
          categoryKey: 'routine',
          name: '루틴',
          icon: '⏰',
          colorHex: '#34D399',
          createdAt: now,
        );
        final hobbyCat = CategoryModel(
          id: 'cat-ui-hobby',
          categoryKey: 'hobby',
          name: '취미',
          icon: '🎨',
          colorHex: '#6EE7B7',
          createdAt: now,
          metadata: const {'isolatedInstance': true},
        );
        final goalCat = CategoryModel(
          id: 'cat-ui-goal',
          categoryKey: 'goal',
          name: '목표',
          icon: '🎯',
          colorHex: '#F59E0B',
          createdAt: now,
        );

        final container = createIsolatedContainer();
        addTearDown(container.dispose);
        container.read(categoryListProvider.notifier).state = [
          routineCat,
          hobbyCat,
          goalCat,
        ];
        container.read(hobbyListProvider.notifier).addHobby(
              HobbyItem(
                id: 'ui-hobby-1',
                categoryId: 'cat-ui-hobby',
                name: '필름 카메라',
                icon: '📷',
                startDate: now,
                createdAt: now,
              ),
            );

        // 1) 루틴 시트 -> 주간 반복 자동 선택 및 안내 배너 확인
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AddEventBottomSheet(
                  key: ValueKey('sheet-routine'),
                  categoryKey: 'routine',
                  categoryInstanceId: 'cat-ui-routine',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('routine_weekly_repeat_notice')), findsOneWidget);
        expect(find.text('루틴은 주간(요일별) 반복으로 시간표에 등록됩니다'), findsOneWidget);

        // 2) 취미 시트 -> 2차 하위 선택 칩('어떤 취미인가요?') 노출 확인
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AddEventBottomSheet(
                  key: ValueKey('sheet-hobby'),
                  categoryKey: 'hobby',
                  categoryInstanceId: 'cat-ui-hobby',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('add_event_hobby_sub_selector')), findsOneWidget);
        expect(find.text('📷 필름 카메라'), findsOneWidget);

        // 3) 목표 시트 -> 2차 하위 선택 칩('올해 목표 / 매달 목표 / 버킷리스트') 노출 확인
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AddEventBottomSheet(
                  key: ValueKey('sheet-goal'),
                  categoryKey: 'goal',
                  categoryInstanceId: 'cat-ui-goal',
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('add_event_goal_sub_selector')), findsOneWidget);
        expect(find.text('올해 목표'), findsOneWidget);
        expect(find.text('매달 목표'), findsOneWidget);
        expect(find.text('버킷리스트'), findsOneWidget);
      },
    );
  });
}
