import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/group/models/group_category_item.dart';
import 'package:haruchip/features/group/providers/group_category_provider.dart';
import 'package:haruchip/features/home/screens/dashboard_screen.dart';
import 'package:haruchip/features/home/screens/main_shell_screen.dart';
import 'package:haruchip/features/home/widgets/category_summary_dashboard_card.dart';
import 'package:haruchip/features/onboarding/providers/dashboard_view_mode_provider.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/professional/models/goal_model.dart';
import 'package:haruchip/features/professional/models/routine_model.dart';
import 'package:haruchip/features/settings/screens/profile_settings_screen.dart';

void main() {
  testWidgets('메인 대시보드 상단 헤더 정리 (뷰모드 토글/순서편집 제거, 필터+알림 아이콘 1번째 탭 우측 배치)',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: MainShellScreen())),
    );
    await tester.pumpAndSettle();

    // 제거 대상
    expect(find.text('순서 편집'), findsNothing);
    expect(find.text('✨ 나의 주요 디데이'), findsNothing);

    // 1번째 탭 우측: 카테고리 필터 아이콘 + 알림 종 아이콘
    expect(find.byKey(const Key('dashboard_category_filter_button')),
        findsOneWidget);
    expect(find.byIcon(Icons.notifications_rounded), findsOneWidget);

    // 필터 아이콘 탭 -> 카테고리 표시 모달 오픈
    await tester.tap(find.byKey(const Key('dashboard_category_filter_button')));
    await tester.pumpAndSettle();
    expect(find.text('카테고리 표시'), findsOneWidget);
  });

  testWidgets(
      '카테고리 톤 카드 규격(팔레트 배경 + 1px 보더), 빈 카드 콤팩트 높이 및 지난 일정 제외/임박순 정렬',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final catNotifier = container.read(categoryListProvider.notifier);
    catNotifier.replaceAll([
      Category(
        id: 'c-couple',
        categoryKey: 'couple',
        name: '커플',
        emoji: '❤️',
        colorHex: '#FF8DA1',
        createdAt: today,
      ),
      Category(
        id: 'c-plan',
        categoryKey: 'plan',
        name: '일정/약속',
        emoji: '📝',
        colorHex: '#60A5FA',
        createdAt: today,
      ),
      Category(
        id: 'c-military',
        categoryKey: 'military',
        name: '군대',
        emoji: '🎖️',
        colorHex: '#16A34A',
        createdAt: today,
      ),
      Category(
        id: 'c-empty',
        categoryKey: 'birthday',
        name: '생일',
        emoji: '🎂',
        colorHex: '#F472B6',
        createdAt: today,
      ),
    ]);

    final planNotifier = container.read(planListProvider.notifier);
    planNotifier.replaceAll([
      // 지난 일정 (메인 카드에 절대 노출되면 안 됨)
      PlanItem(
        id: 'past-1',
        title: '이미 지난 회의',
        date: today.subtract(const Duration(days: 3)),
        categoryKey: 'plan',
      ),
      // 임박순 정렬 검증용 (D-10, D-2, D-5, D-15 -> D-2, D-5, D-10 상위 3개만)
      PlanItem(
        id: 'up-10',
        title: '먼 일정 D10',
        date: today.add(const Duration(days: 10)),
        categoryKey: 'plan',
      ),
      PlanItem(
        id: 'up-2',
        title: '가장 임박 D2',
        date: today.add(const Duration(days: 2)),
        categoryKey: 'plan',
      ),
      PlanItem(
        id: 'up-5',
        title: '중간 일정 D5',
        date: today.add(const Duration(days: 5)),
        categoryKey: 'plan',
      ),
      PlanItem(
        id: 'up-15',
        title: '제외될 4번째 일정',
        date: today.add(const Duration(days: 15)),
        categoryKey: 'plan',
      ),
    ]);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // 1. 지난 일정 자동 제외
    expect(find.text('이미 지난 회의'), findsNothing);

    // 2. 그룹 2 (일정/약속): 최대 3개 & 임박순 오름차순 (D-2 -> D-5 -> D-10, 4번째 제외)
    expect(find.text('가장 임박 D2'), findsOneWidget);
    expect(find.text('중간 일정 D5'), findsOneWidget);
    expect(find.text('먼 일정 D10'), findsOneWidget);
    expect(find.text('제외될 4번째 일정'), findsNothing);

    final y2 = tester.getTopLeft(find.text('가장 임박 D2')).dy;
    final y5 = tester.getTopLeft(find.text('중간 일정 D5')).dy;
    final y10 = tester.getTopLeft(find.text('먼 일정 D10')).dy;
    expect(y2, lessThan(y5));
    expect(y5, lessThan(y10));

    // 3. 빈 상태 플레이스홀더 확인
    expect(find.text('등록된 일정이 없어요'), findsWidgets);

    // 4. 대시보드 배경(#F7F8FA) 및 순백 카드(#FFFFFF + 1px #E5E8EB 보더 + 라운드 18) 검증
    final dashScaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(dashScaffold.backgroundColor, const Color(0xFFF7F8FA));

    final cards = find.byType(CategorySummaryDashboardCard);
    expect(cards, findsNWidgets(4));

    // 빈 카드(생일, index 3)는 3개 일정이 있는 카드(일정/약속, index 1)보다 확연히 콤팩트해야 함
    final planCardHeight = tester.getSize(cards.at(1)).height;
    final emptyCardHeight = tester.getSize(cards.at(3)).height;
    expect(emptyCardHeight, lessThan(planCardHeight));
    expect(emptyCardHeight, lessThan(110.0));

    // 기본 카드의 최상단 Container가 순백색(#FFFFFF) + 1px #E5E8EB 보더를 사용하는지 확인
    final firstCardContainer = tester.widget<Container>(
      find.descendant(
        of: cards.first,
        matching: find.byType(Container),
      ).first,
    );
    final firstDeco = firstCardContainer.decoration as BoxDecoration;
    // 카드 배경·보더는 카테고리 팔레트(차분한 톤)를 따르고, 라운드는 18, 보더는 1px
    final firstCategory =
        tester.widget<CategorySummaryDashboardCard>(cards.first).category;
    final firstPalette =
        CategoryThemePalette.forCategoryKey(firstCategory.categoryKey);
    expect(firstDeco.color, firstPalette.bg);
    expect(firstDeco.borderRadius, BorderRadius.circular(18));
    expect(
      firstDeco.border,
      Border.all(color: firstPalette.border, width: 1),
    );
  });

  testWidgets('프로필 & 설정 > 앱 환경설정 내 [카테고리 순서 편집] 메뉴 존재 및 시트 호출',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: ProfileSettingsScreen())),
    );
    await tester.pumpAndSettle();

    final orderTile = find.text('카테고리 순서 편집');
    await tester.scrollUntilVisible(orderTile, 300);
    expect(orderTile, findsOneWidget);

    await tester.tap(orderTile);
    await tester.pumpAndSettle();
    expect(find.text('완료'), findsOneWidget);
  });

  testWidgets('소형 기기(320px) · 큰 텍스트 스케일(1.3x) · 2열 그리드 모드에서 오버플로우 없이 렌더링',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final container = ProviderContainer(
      overrides: [
        resolvedDashboardViewModeProvider.overrideWithValue('box'),
      ],
    );
    addTearDown(container.dispose);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    container.read(categoryListProvider.notifier).replaceAll([
      Category(
        id: 'g-couple',
        categoryKey: 'couple',
        name: '커플',
        emoji: '❤️',
        colorHex: '#FF8DA1',
        createdAt: today,
      ),
      Category(
        id: 'g-plan',
        categoryKey: 'plan',
        name: '일정/약속',
        emoji: '📝',
        colorHex: '#60A5FA',
        createdAt: today,
      ),
      Category(
        id: 'g-military',
        categoryKey: 'military',
        name: '군대',
        emoji: '🎖️',
        colorHex: '#16A34A',
        createdAt: today,
      ),
      Category(
        id: 'g-empty',
        categoryKey: 'fandom',
        name: '덕질',
        emoji: '⭐',
        colorHex: '#F59E0B',
        createdAt: today,
      ),
    ]);
    container.read(planListProvider.notifier).replaceAll([
      PlanItem(
        id: 'g-1',
        title: '아주 긴 제목의 중요 일정 테스트 항목 1',
        date: today.add(const Duration(days: 3)),
        categoryKey: 'plan',
      ),
      PlanItem(
        id: 'g-2',
        title: '아주 긴 제목의 중요 일정 테스트 항목 2',
        date: today.add(const Duration(days: 12)),
        categoryKey: 'plan',
      ),
      PlanItem(
        id: 'g-3',
        title: '아주 긴 제목의 중요 일정 테스트 항목 3',
        date: today.add(const Duration(days: 30)),
        categoryKey: 'plan',
      ),
    ]);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(320, 568),
              textScaler: TextScaler.linear(1.3),
            ),
            child: DashboardScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(CategorySummaryDashboardCard), findsNWidgets(4));
  });

  testWidgets('대시보드 카테고리 동기화 검증 (루틴·목표 완료 제외·여행·모임)', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final container = ProviderContainer();
    addTearDown(container.dispose);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final routine = RoutineItem(
      id: 'rt-sync-1',
      title: '아침 스트레칭 루틴',
      daysOfWeek: const {1, 2, 3, 4, 5, 6, 7},
      startTime: const TimeOfDay(hour: 23, minute: 50),
      endTime: const TimeOfDay(hour: 23, minute: 59),
    );
    final activeGoal = GoalItem(
      id: 'goal-active',
      title: '자격증 최종 합격',
      deadline: today.add(const Duration(days: 7)),
      isCompleted: false,
      showInCalendar: false,
    );
    final completedGoal = GoalItem(
      id: 'goal-done',
      title: '이미 끝낸 목표',
      deadline: today.add(const Duration(days: 3)),
      isCompleted: true,
      showInCalendar: true,
    );

    container.read(categoryListProvider.notifier).replaceAll([
      Category(
        id: 'cat-routine',
        categoryKey: 'routine',
        name: '루틴 / 주간 계획',
        emoji: '🔁',
        colorHex: '#7C3AED',
        createdAt: today,
        metadata: {
          'routines': [routine.toJson()],
        },
      ),
      Category(
        id: 'cat-goal',
        categoryKey: 'goal',
        name: '목표 / 버킷리스트',
        emoji: '🎯',
        colorHex: '#7C3AED',
        createdAt: today,
        metadata: {
          'goals': [activeGoal.toJson(), completedGoal.toJson()],
        },
      ),
      Category(
        id: 'cat-travel',
        categoryKey: 'travel',
        name: '여행',
        emoji: '✈️',
        colorHex: '#0D9488',
        createdAt: today,
      ),
    ]);

    container.read(planListProvider.notifier).replaceAll([
      // 완료된 목표가 planList에 남아있어도 대시보드에는 제외되어야 함
      PlanItem(
        id: 'goal-done',
        title: '이미 끝낸 목표',
        date: today.add(const Duration(days: 3)),
        categoryKey: 'goal',
      ),
    ]);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: DashboardScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('아침 스트레칭 루틴'), findsOneWidget);
    expect(find.text('자격증 최종 합격'), findsOneWidget);
    expect(find.text('D-7'), findsOneWidget);
    expect(find.text('이미 끝낸 목표'), findsNothing);
    expect(find.text('제주도 힐링 여행'), findsOneWidget);

    // 모임 카드 직접 렌더링 시 groupScheduleListProvider 일정 동기화 확인
    // 모임 일정은 이 카테고리(cat-group)에 속한 모임(grp-1)의 것만 카드에 모인다
    container.read(groupListProvider.notifier).addGroup(
          GroupCategoryItem(
            id: 'grp-1',
            categoryId: 'cat-group',
            name: '등산 모임',
            foundationDate: today,
            createdAt: now,
          ),
        );
    container.read(groupScheduleListProvider.notifier).addSchedule(
          GroupMeetingScheduleItem(
            id: 'grp-sync-1',
            groupId: 'grp-1',
            title: '주말 등산 정모',
            dateTime: now.add(const Duration(hours: 3)),
            createdAt: now,
          ),
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: CategorySummaryDashboardCard(
              category: Category(
                id: 'cat-group',
                categoryKey: 'group',
                name: '모임',
                emoji: '👥',
                colorHex: '#2563EB',
                createdAt: today,
              ),
              countUpItems: const [],
              countDownItems: const [],
              isWideList: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('주말 등산 정모'), findsOneWidget);
  });

  testWidgets('모든 기본 및 커스텀 카테고리 색상(연보라·핑크·노랑·민트·파랑 등)에서 D-Day/배지 WCAG AA 대비율 확보 및 빈 상태 정돈',
      (tester) async {
    // 1. 모든 기본 카테고리 팔레트의 WCAG AA(>= 4.5:1) 대비율 검증
    const defaultKeys = [
      'couple',
      'baby',
      'military',
      'fandom',
      'hobby',
      'exam',
      'birthday',
      'travel',
      'wedding',
      'goal',
      'routine',
      'pet',
      'plan',
      'solo',
      'group',
    ];
    for (final key in defaultKeys) {
      final p = CategoryThemePalette.forCategoryKey(key);
      expect(
        CategoryThemePalette.contrastRatio(p.primary, Colors.white),
        greaterThanOrEqualTo(4.5),
        reason: '$key primary contrast on white',
      );
      expect(
        CategoryThemePalette.contrastRatio(p.primary, p.chipBg),
        greaterThanOrEqualTo(4.5),
        reason: '$key primary contrast on chipBg',
      );
    }

    // 2. 커스텀 색상(연보라·핑크·노랑·민트·파랑·화이트·블랙) 시드 팔레트 대비 검증
    const customHexes = [
      '#EDE9FE', // 연보라 (기존 D-Day 사라짐 버그 재현 색상)
      '#FFF0F3', // 파스텔 핑크
      '#FEF9C3', // 연노랑
      '#D1FAE5', // 민트
      '#DBEAFE', // 파스텔 블루
      '#FFFFFF', // 순백
      '#111827', // 다크
    ];
    for (final hex in customHexes) {
      final p = CategoryThemePalette.fromSeedColor(colorFromHex(hex));
      // 시드 색에서 파생된 배경은 항상 아주 밝은 톤이어야 해서 어두운 글자와 대비가 확보된다
      expect(p.bg.computeLuminance(), greaterThan(0.8), reason: 'custom $hex bg is light');
      expect(
        CategoryThemePalette.contrastRatio(p.primary, Colors.white),
        greaterThanOrEqualTo(4.5),
        reason: 'custom $hex primary contrast on white',
      );
      expect(
        CategoryThemePalette.contrastRatio(p.primary, p.chipBg),
        greaterThanOrEqualTo(4.5),
        reason: 'custom $hex primary contrast on chipBg',
      );
    }

    // 3. 실제 위젯 렌더링: 커플 카드에 연보라 스킨(backgroundColor == borderColor == '#EDE9FE') 적용
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final lavenderSkin = const CategorySkinTheme(
      id: 'skin-lavender',
      name: '연보라 커플',
      backgroundColor: '#EDE9FE',
      borderColor: '#EDE9FE',
      patternColor: '#FFFFFF',
      textColor: '#2C2C2E',
      accentEmoji: '❤️',
    );
    final coupleLavender = Category(
      id: 'c-couple-lav',
      categoryKey: 'couple',
      name: '커플',
      emoji: '❤️',
      colorHex: '#EDE9FE',
      createdAt: today,
      metadata: {'skinTheme': lavenderSkin.toJson()},
    );
    final emptyFandom = Category(
      id: 'c-fandom-empty',
      categoryKey: 'fandom',
      name: '덕질',
      emoji: '⭐',
      colorHex: '#FEF3C7',
      createdAt: today,
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                CategorySummaryDashboardCard(
                  category: coupleLavender,
                  countUpItems: const [],
                  countDownItems: [
                    PlanItem(
                      id: 'p-100',
                      title: '커플 100일',
                      date: today.add(const Duration(days: 38)),
                      categoryKey: 'couple',
                    ),
                  ],
                  isWideList: true,
                ),
                CategorySummaryDashboardCard(
                  category: emptyFandom,
                  countUpItems: const [],
                  countDownItems: const [],
                  isWideList: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 커플 D-38 텍스트가 순백(#FFFFFF) 위에서 >= 4.5:1 대비를 가지는지 실제 Text 위젯으로 검증
    final d38Text = tester.widget<Text>(find.text('D-38'));
    final d38Color = d38Text.style!.color!;
    expect(
      CategoryThemePalette.contrastRatio(d38Color, Colors.white),
      greaterThanOrEqualTo(4.5),
    );
    expect(d38Color, isNot(const Color(0xFFEDE9FE)));

    // 커플 '함께한 지 N일째' 배지 텍스트도 또렷한 대비 확인
    final togetherText =
        tester.widget<Text>(find.textContaining('함께한 지').first);
    expect(
      CategoryThemePalette.contrastRatio(
        togetherText.style!.color!,
        Colors.white,
      ),
      greaterThanOrEqualTo(4.5),
    );

    // 덕질 빈 카드: 중앙 정렬된 '#7B8592' 문구 + 구분선 표시 확인
    final emptyText = tester.widget<Text>(find.text('등록된 일정이 없어요'));
    expect(emptyText.textAlign, TextAlign.center);
    expect(emptyText.style!.color, const Color(0xFF7B8592));
  });
}
