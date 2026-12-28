import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/core/theme/category_theme_repository.dart';
import 'package:haruchip/core/theme/category_theme_tokens.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/friends/models/battle_tag_user.dart';
import 'package:haruchip/features/friends/providers/friend_system_provider.dart';
import 'package:haruchip/features/hobby/widgets/hobby_category_view.dart';
import 'package:haruchip/features/home/widgets/birthday_dashboard_card.dart';
import 'package:haruchip/features/military/providers/military_provider.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/professional/models/appointment_model.dart';
import 'package:haruchip/features/professional/models/goal_model.dart';
import 'package:haruchip/features/professional/widgets/appointment_category_view.dart';
import 'package:haruchip/features/professional/widgets/goal_category_view.dart';
import 'package:haruchip/features/wedding/models/wedding_budget_item.dart';
import 'package:haruchip/features/wedding/models/wedding_extras_models.dart';
import 'package:haruchip/features/wedding/providers/wedding_budget_provider.dart';
import 'package:haruchip/features/wedding/providers/wedding_extras_provider.dart';
import 'package:haruchip/features/wedding/widgets/wedding_budget_section_widget.dart';
import 'package:haruchip/features/wedding/widgets/wedding_invitation_meeting_section.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  group('작업 요청 3: 결혼·취미·목표·일정·생일·커플·군대 다중 인스턴스 category_id 완전 분리', () {
    testWidgets('1. 결혼 카테고리 2개: 예산표·목표예산·청첩장모임·하객수·사후정산·테마가 완전히 독립된다', (tester) async {
      final store = InMemoryLocalStore();
      final container = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final catNotifier = container.read(categoryListProvider.notifier);
      final wedA = catNotifier.addCategory(
        categoryKey: 'wedding',
        name: '결혼 A',
        emoji: 'simple_ring',
        colorHex: '#FF8DA1',
      );
      final wedB = catNotifier.addCategory(
        categoryKey: 'wedding',
        name: '결혼 B',
        emoji: 'simple_ring',
        colorHex: '#98F5E1',
      );

      // 예산표 / 목표 예산 독립 입력
      container
          .read(weddingTargetBudgetByCategoryProvider(wedA.id).notifier)
          .setTargetBudget(50000000);
      container
          .read(weddingTargetBudgetByCategoryProvider(wedB.id).notifier)
          .setTargetBudget(20000000);
      container
          .read(weddingBudgetListByCategoryProvider(wedA.id).notifier)
          .addItem(
            const WeddingBudgetItem(
              id: 'b-a-1',
              title: '결혼A 전용 스드메',
              category: WeddingBudgetCategory.studioShoot,
              estimatedBudget: 3500000,
              deposit: 1000000,
              balance: 2500000,
            ),
          );
      container
          .read(weddingBudgetListByCategoryProvider(wedB.id).notifier)
          .addItem(
            const WeddingBudgetItem(
              id: 'b-b-1',
              title: '결혼B 전용 예물',
              category: WeddingBudgetCategory.giftsAndFavors,
              estimatedBudget: 2000000,
              deposit: 500000,
              balance: 1500000,
            ),
          );

      // 청첩장 모임 / 하객수 / 사후정산 독립 입력
      container
          .read(weddingExtrasByCategoryProvider(wedA.id).notifier)
          .setGuestCounts(guaranteedGuests: 300, extraConfirmedGuests: 280);
      container
          .read(weddingExtrasByCategoryProvider(wedB.id).notifier)
          .setGuestCounts(guaranteedGuests: 120, extraConfirmedGuests: 100);
      container
          .read(weddingExtrasByCategoryProvider(wedB.id).notifier)
          .addMeeting(
            WeddingInvitationMeeting(
              id: 'm-b-1',
              title: '결혼B 전용 청모',
              meetingDate: DateTime(2027, 2, 10),
              attendeeCount: 5,
              mealCostPerPerson: 50000,
            ),
          );

      // Provider & LocalStore 버킷 독립 검증
      expect(
        container.read(weddingBudgetSummaryByCategoryProvider(wedA.id)).targetBudget,
        50000000,
      );
      expect(
        container.read(weddingBudgetSummaryByCategoryProvider(wedB.id)).targetBudget,
        20000000,
      );
      expect(
        container
            .read(weddingBudgetListByCategoryProvider(wedA.id))
            .any((i) => i.title == '결혼B 전용 예물'),
        isFalse,
      );
      expect(
        container.read(weddingExtrasByCategoryProvider(wedA.id)).guaranteedGuests,
        300,
      );
      expect(
        container.read(weddingExtrasByCategoryProvider(wedB.id)).guaranteedGuests,
        120,
      );
      expect(
        container
            .read(weddingExtrasByCategoryProvider(wedA.id))
            .meetings
            .any((m) => m.title == '결혼B 전용 청모'),
        isFalse,
      );
      expect(
        store.readString(LocalStoreKeys.weddingExtrasForCategory(wedA.id)),
        isNotNull,
      );
      expect(
        store.readString(LocalStoreKeys.weddingExtrasForCategory(wedB.id)),
        isNotNull,
      );

      // UI 위젯 독립 렌더링 검증
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    WeddingBudgetSectionWidget(
                      key: const Key('wed_budget_a'),
                      categoryId: wedA.id,
                    ),
                    WeddingBudgetSectionWidget(
                      key: const Key('wed_budget_b'),
                      categoryId: wedB.id,
                    ),
                    WeddingInvitationMeetingSection(
                      key: const Key('wed_meet_b'),
                      categoryId: wedB.id,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('wed_budget_a')),
          matching: find.text('결혼A 전용 스드메'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('wed_budget_a')),
          matching: find.text('결혼B 전용 예물'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('wed_meet_b')),
          matching: find.text('결혼B 전용 청모'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('2. 취미·목표·일정·생일 보조 뷰 2개 인스턴스가 각자의 category_id 테마 색상을 독립 표시한다', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final swatches = CategoryThemeRegistry.instance.config.allSwatches;
      final colorA = swatches.first.hex;
      final colorB = swatches[12].hex;

      final catNotifier = container.read(categoryListProvider.notifier);
      final goalPink = catNotifier.addCategory(
        categoryKey: 'goal',
        name: '목표 A',
        emoji: 'simple_star',
        colorHex: colorA,
      );
      final goalMint = catNotifier.addCategory(
        categoryKey: 'goal',
        name: '목표 B',
        emoji: 'simple_star',
        colorHex: colorB,
      );
      final planPink = catNotifier.addCategory(
        categoryKey: 'plan',
        name: '일정 A',
        emoji: 'simple_calendar',
        colorHex: colorA,
      );
      final planMint = catNotifier.addCategory(
        categoryKey: 'plan',
        name: '일정 B',
        emoji: 'simple_calendar',
        colorHex: colorB,
      );
      final hobbyPink = catNotifier.addCategory(
        categoryKey: 'hobby',
        name: '취미 A',
        emoji: 'simple_music',
        colorHex: colorA,
      );
      final hobbyMint = catNotifier.addCategory(
        categoryKey: 'hobby',
        name: '취미 B',
        emoji: 'simple_music',
        colorHex: colorB,
      );
      final bdayPink = catNotifier.addCategory(
        categoryKey: 'birthday',
        name: '생일 A',
        emoji: 'simple_cake',
        colorHex: colorA,
      );
      final bdayMint = catNotifier.addCategory(
        categoryKey: 'birthday',
        name: '생일 B',
        emoji: 'simple_cake',
        colorHex: colorB,
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    GoalCategoryView(
                      key: const Key('goal_pink'),
                      categoryId: goalPink.id,
                      goals: const <GoalItem>[],
                      onGoalsChanged: (_) {},
                      onOpenAddModal: () {},
                    ),
                    GoalCategoryView(
                      key: const Key('goal_mint'),
                      categoryId: goalMint.id,
                      goals: const <GoalItem>[],
                      onGoalsChanged: (_) {},
                      onOpenAddModal: () {},
                    ),
                    AppointmentCategoryView(
                      key: const Key('plan_pink'),
                      categoryId: planPink.id,
                      appointments: const <AppointmentItem>[],
                      onAppointmentsChanged: (_) {},
                      onOpenAddModal: () {},
                    ),
                    AppointmentCategoryView(
                      key: const Key('plan_mint'),
                      categoryId: planMint.id,
                      appointments: const <AppointmentItem>[],
                      onAppointmentsChanged: (_) {},
                      onOpenAddModal: () {},
                    ),
                    HobbyCategoryView(
                      key: const Key('hobby_pink'),
                      categoryId: hobbyPink.id,
                    ),
                    HobbyCategoryView(
                      key: const Key('hobby_mint'),
                      categoryId: hobbyMint.id,
                    ),
                    BirthdayDashboardCard(
                      key: const Key('bday_pink'),
                      categoryId: bdayPink.id,
                      items: const <PlanItem>[],
                      onAdd: () {},
                    ),
                    BirthdayDashboardCard(
                      key: const Key('bday_mint'),
                      categoryId: bdayMint.id,
                      items: const <PlanItem>[],
                      onAdd: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Goal 달성률 텍스트 색상 분리 검증
      final goalPinkText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('goal_pink')),
          matching: find.text('0 / 0 달성 (0%)'),
        ),
      );
      final goalMintText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('goal_mint')),
          matching: find.text('0 / 0 달성 (0%)'),
        ),
      );
      expect(
        goalPinkText.style?.color,
        CategoryThemeTokens.fromCategory(goalPink).accentTextColor,
      );
      expect(
        goalMintText.style?.color,
        CategoryThemeTokens.fromCategory(goalMint).accentTextColor,
      );
      expect(goalPinkText.style?.color, isNot(goalMintText.style?.color));

      // Appointment 아이콘 색상 분리 검증
      final planPinkIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('plan_pink')),
          matching: find.byIcon(Icons.event_note_outlined),
        ),
      );
      final planMintIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('plan_mint')),
          matching: find.byIcon(Icons.event_note_outlined),
        ),
      );
      expect(planPinkIcon.color, CategoryThemeTokens.fromCategory(planPink).accentTextColor);
      expect(planMintIcon.color, CategoryThemeTokens.fromCategory(planMint).accentTextColor);
      expect(planPinkIcon.color, isNot(planMintIcon.color));

      // Hobby '+ 새 취미' 아이콘 색상 분리 검증
      final hobbyPinkIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('hobby_pink')),
          matching: find.byIcon(Icons.add_rounded),
        ).first,
      );
      final hobbyMintIcon = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const Key('hobby_mint')),
          matching: find.byIcon(Icons.add_rounded),
        ).first,
      );
      expect(hobbyPinkIcon.color, CategoryThemeTokens.fromCategory(hobbyPink).accentTextColor);
      expect(hobbyMintIcon.color, CategoryThemeTokens.fromCategory(hobbyMint).accentTextColor);
      expect(hobbyPinkIcon.color, isNot(hobbyMintIcon.color));

      // Birthday 카드 틴트 배경색 분리 검증
      final bdayPinkContainer = tester.widget<Container>(
        find.descendant(
          of: find.byKey(const Key('bday_pink')),
          matching: find.byType(Container),
        ).first,
      );
      final bdayMintContainer = tester.widget<Container>(
        find.descendant(
          of: find.byKey(const Key('bday_mint')),
          matching: find.byType(Container),
        ).first,
      );
      final pinkDec = bdayPinkContainer.decoration! as BoxDecoration;
      final mintDec = bdayMintContainer.decoration! as BoxDecoration;
      expect(pinkDec.color, CategoryThemeTokens.fromCategory(bdayPink).cardTintColor);
      expect(mintDec.color, CategoryThemeTokens.fromCategory(bdayMint).cardTintColor);
      expect(pinkDec.color, isNot(mintDec.color));
    });

    test('3. 군대 다음 휴가일 및 커플 파트너 연결이 category_id 기준으로 완전히 독립된다', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final catNotifier = container.read(categoryListProvider.notifier);
      final milA = catNotifier.addCategory(
        categoryKey: 'military',
        name: '군대 A',
        emoji: 'simple_medal',
        colorHex: '#A3E635',
      );
      final milB = catNotifier.addCategory(
        categoryKey: 'military',
        name: '군대 B',
        emoji: 'simple_medal',
        colorHex: '#93C5FD',
      );

      final today = DateTime.now();
      final milALeaveDate = DateTime(today.year, today.month, today.day).add(const Duration(days: 40));
      final milBLeaveDate = DateTime(today.year, today.month, today.day).add(const Duration(days: 5));

      final planNotifier = container.read(planListProvider.notifier);
      planNotifier.addItem(
        PlanItem(
          id: 'plan-mil-a-leave',
          categoryKey: 'military',
          categoryInstanceId: milA.id,
          title: '군대A 정기 휴가',
          date: milALeaveDate,
        ),
      );
      planNotifier.addItem(
        PlanItem(
          id: 'plan-mil-b-leave',
          categoryKey: 'military',
          categoryInstanceId: milB.id,
          title: '군대B 포상 휴가',
          date: milBLeaveDate,
        ),
      );

      // 레거시 militaryNextLeaveDateProvider는 1번째 인스턴스(milA)의 일정만 보고,
      // 더 가까운 milB의 5일 뒤 휴가와 섞이지 않아야 한다.
      final legacyNext = container.read(militaryNextLeaveDateProvider);
      final bNext = container.read(militaryNextLeaveDateByCategoryProvider(milB.id));
      expect(bNext, milBLeaveDate);
      expect(legacyNext, isNot(milBLeaveDate));

      // 커플 파트너 연결 category_id 독립
      final coupleA = catNotifier.addCategory(
        categoryKey: 'couple',
        name: '커플 A',
        emoji: 'simple_heart',
        colorHex: '#FF8DA1',
      );
      final coupleB = catNotifier.addCategory(
        categoryKey: 'couple',
        name: '커플 B',
        emoji: 'simple_heart',
        colorHex: '#98F5E1',
      );
      const partnerA = AppUser(id: 'user_soyoung_7f2k', nickname: '소영', tag: '7F2K');
      await container.read(friendSystemProvider.notifier).connectCategoryPartner(
            categoryKey: 'couple',
            categoryId: coupleA.id,
            partner: partnerA,
          );
      final friendState = container.read(friendSystemProvider);
      expect(
        friendState
            .partnerForCategory(
              categoryId: coupleA.id,
              categoryKey: 'couple',
              allowLegacyKeyFallback: true,
            )
            ?.partner
            .id,
        partnerA.id,
      );
      expect(
        friendState.partnerForCategory(
          categoryId: coupleB.id,
          categoryKey: 'couple',
          allowLegacyKeyFallback: false,
        ),
        isNull,
      );
    });
  });
}
