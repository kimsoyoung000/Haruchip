import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/core/theme/category_theme_repository.dart';
import 'package:haruchip/features/categories/logic/fandom_schedule_builder.dart';
import 'package:haruchip/features/categories/models/fandom_profile.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/couple/providers/couple_provider.dart';
import 'package:haruchip/features/friends/models/battle_tag_user.dart';
import 'package:haruchip/features/friends/providers/friend_system_provider.dart';
import 'package:haruchip/features/group/models/group_category_item.dart';
import 'package:haruchip/features/group/providers/group_category_provider.dart';
import 'package:haruchip/features/hobby/models/hobby_item.dart';
import 'package:haruchip/features/hobby/providers/hobby_provider.dart';
import 'package:haruchip/features/home/widgets/category_summary_dashboard_card.dart';
import 'package:haruchip/features/military/models/military_rank.dart';
import 'package:haruchip/features/military/providers/military_provider.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/trash/logic/trash_service.dart';
import 'package:haruchip/features/travel/models/trip_item.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';
import 'package:haruchip/features/wedding/models/wedding_item.dart';
import 'package:haruchip/features/wedding/providers/wedding_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';
import 'package:haruchip/services/storage/user_session.dart';

void main() {
  ProviderContainer createIsolatedContainer() {
    return ProviderContainer(
      overrides: [
        baseLocalStoreProvider.overrideWithValue(InMemoryLocalStore()),
      ],
    );
  }

  group('Multi-instance Category Isolation (category_id separation)', () {
    test(
      'Fandom A (TXT) vs Fandom B (tripleS): schedules, members, colors, and delete are strictly isolated',
      () {
        final container = createIsolatedContainer();
        addTearDown(container.dispose);

        final catNotifier = container.read(categoryListProvider.notifier);
        final planNotifier = container.read(planListProvider.notifier);

        // 1) 첫 번째 덕질 카테고리 (TXT) 생성
        final txtDraft = catNotifier.newDraft(
          categoryKey: 'fandom',
          name: '덕질',
          emoji: '💜',
          colorHex: '#A78BFA',
        );
        final txtMembers = [
          FandomMember(
            id: 'soobin',
            name: '수빈',
            birthDate: DateTime(2000, 12, 5),
            biasRank: BiasRank.first,
          ),
          FandomMember(
            id: 'taehyun',
            name: '태현',
            birthDate: DateTime(2002, 2, 5),
            biasRank: BiasRank.second,
          ),
        ];
        final txtCategory = txtDraft.copyWith(
          name: '투모로우바이투게더 (TXT)',
          metadata: {
            ...?txtDraft.metadata,
            'isInitialized': true,
            'groupId': 'txt',
            'starName': '투모로우바이투게더 (TXT)',
            'fandomName': 'MOA',
            'fandomStartDate': DateTime(2025, 1, 1).toIso8601String(),
            'debutDate': DateTime(2019, 3, 4).toIso8601String(),
            'members': txtMembers.map((m) => m.toJson()).toList(),
          },
        );
        catNotifier.upsertCategory(txtCategory);

        // 레거시 categoryInstanceId=null 일정 + TXT 전용 일정 추가
        planNotifier.addItem(
          PlanItem(
            id: 'legacy-fandom-item',
            title: 'TXT 레거시 콘서트',
            date: DateTime(2026, 7, 10),
            categoryKey: 'fandom',
            categoryInstanceId: null,
          ),
        );
        planNotifier.addItem(
          PlanItem(
            id: 'plan-${txtCategory.id}-concert',
            title: 'TXT 서울 앙코르',
            date: DateTime(2026, 8, 1),
            categoryKey: 'fandom',
            categoryInstanceId: txtCategory.id,
          ),
        );

        // 2) 두 번째 덕질 카테고리 (tripleS) 새로 추가 -> isolatedInstance 마킹 + 깨끗한 빈 인스턴스
        final triplesDraft = catNotifier.newDraft(
          categoryKey: 'fandom',
          name: '트리플에스',
          emoji: '💚',
          colorHex: '#34D399',
        );
        expect(triplesDraft.id, isNot(txtCategory.id));
        expect(triplesDraft.metadata?['isolatedInstance'], isTrue);
        expect(triplesDraft.metadata?['starName'], isNull);
        expect(triplesDraft.metadata?['members'], isNull);

        final triplesMembers = [
          FandomMember(
            id: 'seoyeon',
            name: '윤서연',
            birthDate: DateTime(2003, 8, 6),
            biasRank: BiasRank.first,
          ),
        ];
        final triplesCategory = triplesDraft.copyWith(
          metadata: {
            ...?triplesDraft.metadata,
            'isInitialized': true,
            'groupId': 'triples',
            'starName': '트리플에스 (tripleS)',
            'fandomName': 'WAV',
            'fandomStartDate': DateTime(2026, 3, 1).toIso8601String(),
            'debutDate': DateTime(2023, 2, 13).toIso8601String(),
            'members': triplesMembers.map((m) => m.toJson()).toList(),
          },
        );
        catNotifier.upsertCategory(triplesCategory);

        planNotifier.addItem(
          PlanItem(
            id: 'plan-${triplesCategory.id}-fancon',
            title: 'tripleS 팬콘서트',
            date: DateTime(2026, 9, 15),
            categoryKey: 'fandom',
            categoryInstanceId: triplesCategory.id,
          ),
        );

        // 3) planItemsForCategoryProvider 완전 독립 검증
        final txtPlans = container.read(
          planItemsForCategoryProvider((
            categoryId: txtCategory.id,
            categoryKey: 'fandom',
          )),
        );
        final triplesPlans = container.read(
          planItemsForCategoryProvider((
            categoryId: triplesCategory.id,
            categoryKey: 'fandom',
          )),
        );

        expect(txtPlans.map((e) => e.title), containsAll(['TXT 레거시 콘서트', 'TXT 서울 앙코르']));
        expect(txtPlans.map((e) => e.title), isNot(contains('tripleS 팬콘서트')));
        expect(triplesPlans.map((e) => e.title), ['tripleS 팬콘서트']);

        // 4) buildFandomUpcomingSchedules ID 충돌 방지 및 독립 검증
        final now = DateTime(2026, 6, 1);
        final txtUpcoming = buildFandomUpcomingSchedules(
          categoryId: txtCategory.id,
          members: txtMembers,
          debutDate: DateTime(2019, 3, 4),
          rawItems: txtPlans,
          now: now,
        );
        final triplesUpcoming = buildFandomUpcomingSchedules(
          categoryId: triplesCategory.id,
          members: triplesMembers,
          debutDate: DateTime(2023, 2, 13),
          rawItems: triplesPlans,
          now: now,
        );

        expect(txtUpcoming.any((s) => s.id == 'fandom-${txtCategory.id}-bday-soobin'), isTrue);
        expect(txtUpcoming.any((s) => s.id == 'fandom-${txtCategory.id}-debut'), isTrue);
        expect(txtUpcoming.any((s) => s.title.contains('윤서연')), isFalse);

        expect(
          triplesUpcoming.any((s) => s.id == 'fandom-${triplesCategory.id}-bday-seoyeon'),
          isTrue,
        );
        expect(
          triplesUpcoming.any((s) => s.id == 'fandom-${triplesCategory.id}-debut'),
          isTrue,
        );
        expect(triplesUpcoming.any((s) => s.title.contains('수빈')), isFalse);
        expect(triplesUpcoming.any((s) => s.title.contains('태현')), isFalse);

        // 5) 색상 변경 시 같은 categoryKey(fandom)의 다른 인스턴스에 영향 없음
        catNotifier.updateCategoryColor(
          categoryKey: 'fandom',
          id: triplesCategory.id,
          name: triplesCategory.name,
          emoji: triplesCategory.icon,
          colorHex: '#10B981',
        );
        final latestAll = container.read(categoryListProvider);
        final latestTxt = latestAll.firstWhere((c) => c.id == txtCategory.id);
        final latestTriples = latestAll.firstWhere((c) => c.id == triplesCategory.id);
        expect(latestTxt.colorHex, txtCategory.colorHex);
        expect(latestTriples.colorHex, '#10B981');

        final txtTokens = container.read(
          categoryThemeTokensByIdProvider((
            categoryId: txtCategory.id,
            categoryKey: 'fandom',
          )),
        );
        final triplesTokens = container.read(
          categoryThemeTokensByIdProvider((
            categoryId: triplesCategory.id,
            categoryKey: 'fandom',
          )),
        );
        expect(txtTokens.accentColor, isNot(triplesTokens.accentColor));

        // 6) TXT 카테고리를 휴지통으로 삭제해도 tripleS는 무영향 + 레거시 일정이 tripleS로 스며들지 않음
        container.read(trashServiceProvider).trashCategory(latestTxt);
        final activeCats = container
            .read(categoryListProvider)
            .where((c) => !c.isDeleted)
            .toList();
        expect(activeCats.any((c) => c.id == txtCategory.id), isFalse);
        expect(activeCats.any((c) => c.id == triplesCategory.id), isTrue);

        final triplesPlansAfterDelete = container.read(
          planItemsForCategoryProvider((
            categoryId: triplesCategory.id,
            categoryKey: 'fandom',
          )),
        );
        expect(triplesPlansAfterDelete.map((e) => e.title), ['tripleS 팬콘서트']);
        expect(
          triplesPlansAfterDelete.map((e) => e.title),
          isNot(contains('TXT 레거시 콘서트')),
        );
      },
    );

    test(
      'Travel A vs Travel B: trips are isolated by category_id and editing/deleting A does not affect B',
      () {
        final container = createIsolatedContainer();
        addTearDown(container.dispose);

        final catNotifier = container.read(categoryListProvider.notifier);
        final travelA = catNotifier.addCategory(
          categoryKey: 'travel',
          name: '일본 여행',
          emoji: '✈️',
          colorHex: '#38BDF8',
        );
        final travelB = catNotifier.addCategory(
          categoryKey: 'travel',
          name: '유럽 여행',
          emoji: '🧳',
          colorHex: '#0EA5E9',
        );

        final tripNotifier = container.read(travelTripListProvider.notifier);
        final now = DateTime.now();
        final tripTokyo = TripItem(
          id: 'trip-tokyo',
          destination: '도쿄',
          startDate: now.add(const Duration(days: 5)),
          endDate: now.add(const Duration(days: 8)),
          themeColorHex: '#38BDF8',
          categoryId: travelA.id,
        );
        final tripParis = TripItem(
          id: 'trip-paris',
          destination: '파리',
          startDate: now.add(const Duration(days: 20)),
          endDate: now.add(const Duration(days: 27)),
          themeColorHex: '#0EA5E9',
          categoryId: travelB.id,
        );
        tripNotifier.addTrip(tripTokyo);
        tripNotifier.addTrip(tripParis);

        final tripsA = container.read(travelTripsForCategoryProvider(travelA.id));
        final tripsB = container.read(travelTripsForCategoryProvider(travelB.id));
        expect(tripsA.any((t) => t.id == 'trip-tokyo'), isTrue);
        expect(tripsA.any((t) => t.id == 'trip-paris'), isFalse);
        expect(tripsB.map((t) => t.id), ['trip-paris']);

        // A의 여행 삭제 및 A 카테고리 삭제 시 B는 무영향
        tripNotifier.deleteTrip('trip-tokyo');
        container.read(trashServiceProvider).trashCategory(travelA);

        final tripsBAfter = container.read(travelTripsForCategoryProvider(travelB.id));
        expect(tripsBAfter.map((t) => t.destination), ['파리']);
      },
    );

    test(
      'Couple A vs Couple B: startDate and partner connections are isolated per category_id',
      () async {
        final container = createIsolatedContainer();
        addTearDown(container.dispose);

        final catNotifier = container.read(categoryListProvider.notifier);
        final coupleA = catNotifier.addCategory(
          categoryKey: 'couple',
          name: '커플 A',
          emoji: '❤️',
          colorHex: '#FB7185',
        );
        final coupleB = catNotifier.addCategory(
          categoryKey: 'couple',
          name: '커플 B',
          emoji: '💕',
          colorHex: '#F472B6',
        );

        final now = DateTime.now();
        final dateA = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 99));
        final dateB = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 9));

        container.read(coupleByCategoryProvider(coupleA.id).notifier).updateStartDate(dateA);
        container.read(coupleByCategoryProvider(coupleB.id).notifier).updateStartDate(dateB);

        expect(container.read(totalDaysTogetherByCategoryProvider(coupleA.id)), 99);
        expect(container.read(totalDaysTogetherByCategoryProvider(coupleB.id)), 9);

        // 파트너 연결을 Couple A에만 수행 -> Couple B에는 미연결 상태 유지
        const partnerUser = BattleTagUser(
          uid: 'u_partner_a',
          nickname: '연인A',
          tag: '1234',
        );
        final friendNotifier = container.read(friendSystemProvider.notifier);
        await friendNotifier.connectCategoryPartner(
          categoryKey: 'couple',
          categoryId: coupleA.id,
          partner: partnerUser,
        );

        final friendState = container.read(friendSystemProvider);
        expect(
          friendState
              .partnerForCategory(
                categoryId: coupleA.id,
                categoryKey: 'couple',
                allowLegacyKeyFallback: false,
              )
              ?.partner
              .uid,
          'u_partner_a',
        );
        expect(
          friendState.partnerForCategory(
            categoryId: coupleB.id,
            categoryKey: 'couple',
            allowLegacyKeyFallback: false,
          ),
          isNull,
        );

        // Couple A 연결 해제 시에도 B의 상태/메타데이터 무영향
        friendNotifier.disconnectCategoryPartner(
          'couple',
          categoryId: coupleA.id,
        );
        expect(
          container.read(friendSystemProvider).partnerForCategory(
                categoryId: coupleA.id,
                categoryKey: 'couple',
                allowLegacyKeyFallback: false,
              ),
          isNull,
        );
        expect(container.read(totalDaysTogetherByCategoryProvider(coupleB.id)), 9);
      },
    );

    test(
      'Hobby, Group, Military, Wedding duplicate instances maintain isolated state',
      () {
        final container = createIsolatedContainer();
        addTearDown(container.dispose);

        final catNotifier = container.read(categoryListProvider.notifier);

        // Hobby A vs B
        final hobbyA = catNotifier.addCategory(
          categoryKey: 'hobby',
          name: '취미 A',
          emoji: '🎸',
          colorHex: '#6EE7B7',
        );
        final hobbyB = catNotifier.addCategory(
          categoryKey: 'hobby',
          name: '취미 B',
          emoji: '📷',
          colorHex: '#34D399',
        );
        container.read(hobbyListProvider.notifier).addHobby(
              HobbyItem(
                id: 'hb-a',
                name: '기타',
                icon: '🎸',
                startDate: DateTime(2025, 1, 1),
                colorHex: '#5E8B7E',
                createdAt: DateTime(2025, 1, 1),
                categoryId: hobbyA.id,
              ),
            );
        container.read(hobbyListProvider.notifier).addHobby(
              HobbyItem(
                id: 'hb-b',
                name: '필름사진',
                icon: '📷',
                startDate: DateTime(2025, 6, 1),
                colorHex: '#5E8B7E',
                createdAt: DateTime(2025, 6, 1),
                categoryId: hobbyB.id,
              ),
            );
        expect(
          container.read(hobbiesForCategoryProvider(hobbyA.id)).any((h) => h.id == 'hb-b'),
          isFalse,
        );
        expect(
          container.read(hobbiesForCategoryProvider(hobbyB.id)).map((h) => h.id),
          ['hb-b'],
        );

        // Group A vs B
        final groupA = catNotifier.addCategory(
          categoryKey: 'group',
          name: '모임 A',
          emoji: '🍻',
          colorHex: '#FDA4AF',
        );
        final groupB = catNotifier.addCategory(
          categoryKey: 'group',
          name: '모임 B',
          emoji: '⚽',
          colorHex: '#F97316',
        );
        container.read(groupListProvider.notifier).addGroup(
              GroupCategoryItem(
                id: 'grp-b',
                name: '풋살 동호회',
                icon: '⚽',
                foundationDate: DateTime(2025, 3, 1),
                regularScheduleInfo: '매주 토요일',
                themeColorHex: '#FFF5F2',
                createdAt: DateTime(2025, 3, 1),
                categoryId: groupB.id,
              ),
            );
        expect(
          container.read(groupListForCategoryProvider(groupA.id)).any((g) => g.id == 'grp-b'),
          isFalse,
        );
        expect(
          container.read(groupListForCategoryProvider(groupB.id)).map((g) => g.id),
          ['grp-b'],
        );

        // Military A vs B
        final milA = catNotifier.addCategory(
          categoryKey: 'military',
          name: '군대 A',
          emoji: '🎖️',
          colorHex: '#84CC16',
        );
        final milB = catNotifier.addCategory(
          categoryKey: 'military',
          name: '군대 B',
          emoji: '⚓',
          colorHex: '#38BDF8',
        );
        container.read(militaryServiceByCategoryProvider(milA.id).notifier).setService(
              enlistDate: DateTime(2025, 1, 1),
              dischargeDate: DateTime(2026, 7, 1),
              branch: MilitaryBranch.army,
              soldierName: '철수',
            );
        container.read(militaryServiceByCategoryProvider(milB.id).notifier).setService(
              enlistDate: DateTime(2025, 6, 1),
              dischargeDate: DateTime(2027, 3, 1),
              branch: MilitaryBranch.airForce,
              soldierName: '영수',
            );
        expect(container.read(militaryServiceByCategoryProvider(milA.id)).soldierName, '철수');
        expect(container.read(militaryServiceByCategoryProvider(milB.id)).soldierName, '영수');
        expect(
          container.read(militaryServiceByCategoryProvider(milB.id)).branch,
          MilitaryBranch.airForce,
        );

        // Wedding A vs B
        final wedA = catNotifier.addCategory(
          categoryKey: 'wedding',
          name: '결혼 A',
          emoji: '💍',
          colorHex: '#FDE047',
        );
        final wedB = catNotifier.addCategory(
          categoryKey: 'wedding',
          name: '결혼 B',
          emoji: '💐',
          colorHex: '#F9A8D4',
        );
        expect(container.read(weddingListByCategoryProvider(wedB.id)), isEmpty);
        container.read(weddingListByCategoryProvider(wedB.id).notifier).addItem(
              WeddingItem(
                id: 'wed-b-1',
                title: 'B 전용 스튜디오 촬영',
                stage: WeddingStage.studioShoot,
                standardOffsetDays: 90,
                orderIndex: 0,
                targetDate: DateTime(2026, 11, 20),
              ),
            );
        expect(
          container
              .read(weddingListByCategoryProvider(wedA.id))
              .any((w) => w.id == 'wed-b-1'),
          isFalse,
        );
        expect(
          container.read(weddingListByCategoryProvider(wedB.id)).map((w) => w.title),
          ['B 전용 스튜디오 촬영'],
        );
      },
    );

    testWidgets(
      'Dashboard cards for two Fandom instances render independent artist info without mixing',
      (tester) async {
        final container = createIsolatedContainer();
        addTearDown(container.dispose);

        final catNotifier = container.read(categoryListProvider.notifier);
        final txtDraft = catNotifier.newDraft(
          categoryKey: 'fandom',
          name: 'TXT 덕질',
          emoji: '💜',
          colorHex: '#A78BFA',
        );
        final txtCategory = txtDraft.copyWith(
          metadata: {
            ...?txtDraft.metadata,
            'isInitialized': true,
            'starName': '투모로우바이투게더 (TXT)',
            'fandomName': 'MOA',
            'fandomStartDate': DateTime.now().subtract(const Duration(days: 100)).toIso8601String(),
            'debutDate': DateTime(2019, 3, 4).toIso8601String(),
            'members': [
              FandomMember(
                id: 'taehyun',
                name: '태현',
                birthDate: DateTime(2002, 2, 5),
                biasRank: BiasRank.first,
              ).toJson(),
            ],
          },
        );
        catNotifier.upsertCategory(txtCategory);

        final triplesDraft = catNotifier.newDraft(
          categoryKey: 'fandom',
          name: '트리플에스',
          emoji: '💚',
          colorHex: '#34D399',
        );
        final triplesCategory = triplesDraft.copyWith(
          metadata: {
            ...?triplesDraft.metadata,
            'isInitialized': true,
            'starName': '트리플에스',
            'fandomName': 'WAV',
            'fandomStartDate': DateTime.now().subtract(const Duration(days: 4)).toIso8601String(),
            'debutDate': DateTime(2023, 2, 13).toIso8601String(),
            'members': const <Map<String, dynamic>>[],
          },
        );
        catNotifier.upsertCategory(triplesCategory);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Scaffold(
                body: Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 240,
                        child: CategorySummaryDashboardCard(
                          key: const Key('card_txt'),
                          category: txtCategory,
                          countUpItems: const [],
                          countDownItems: const [],
                          onTap: () {},
                        ),
                      ),
                    ),
                    Expanded(
                      child: SizedBox(
                        height: 240,
                        child: CategorySummaryDashboardCard(
                          key: const Key('card_triples'),
                          category: triplesCategory,
                          countUpItems: const [],
                          countDownItems: const [],
                          onTap: () {},
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final txtCard = find.byKey(const Key('card_txt'));
        final triplesCard = find.byKey(const Key('card_triples'));

        expect(
          find.descendant(of: txtCard, matching: find.textContaining('TXT 덕질')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: txtCard, matching: find.textContaining('입덕 101일째')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: txtCard, matching: find.textContaining('태현')),
          findsOneWidget,
        );

        expect(
          find.descendant(of: triplesCard, matching: find.textContaining('트리플에스')),
          findsWidgets,
        );
        expect(
          find.descendant(of: triplesCard, matching: find.textContaining('입덕 5일째')),
          findsOneWidget,
        );
        // tripleS 카드에는 TXT 데이터(입덕 101일째 / TXT 덕질 / 태현)가 절대 섞이지 않음
        expect(
          find.descendant(of: triplesCard, matching: find.textContaining('TXT 덕질')),
          findsNothing,
        );
        expect(
          find.descendant(of: triplesCard, matching: find.textContaining('입덕 101일째')),
          findsNothing,
        );
        expect(
          find.descendant(of: triplesCard, matching: find.textContaining('태현')),
          findsNothing,
        );
      },
    );
  });
}
