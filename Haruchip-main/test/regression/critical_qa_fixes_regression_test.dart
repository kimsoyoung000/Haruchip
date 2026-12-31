import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/categories/models/baby_profile.dart';
import 'package:haruchip/features/categories/models/birthday_profile.dart';
import 'package:haruchip/features/categories/models/pet_profile.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/categories/screens/couple_category_detail_screen.dart';
import 'package:haruchip/features/categories/widgets/baby_care_history_modal.dart';
import 'package:haruchip/features/categories/widgets/baby_growth_record_modal.dart';
import 'package:haruchip/features/categories/widgets/birthday_grid_card_widget.dart';
import 'package:haruchip/features/categories/widgets/pet_family_card_carousel_widget.dart';
import 'package:haruchip/features/couple/providers/couple_provider.dart';
import 'package:haruchip/features/friends/models/battle_tag_user.dart';
import 'package:haruchip/features/friends/providers/friend_system_provider.dart';
import 'package:haruchip/features/onboarding/providers/legal_consent_provider.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/professional/models/routine_model.dart';
import 'package:haruchip/features/professional/widgets/routine_category_view.dart';
import 'package:haruchip/features/travel/models/trip_item.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';
import 'package:haruchip/features/wedding/models/wedding_budget_item.dart';
import 'package:haruchip/features/wedding/models/wedding_item.dart';
import 'package:haruchip/features/wedding/providers/wedding_budget_provider.dart';
import 'package:haruchip/features/wedding/providers/wedding_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  group('Critical QA Fixes Regression Tests (#1-#8)', () {
    test('#1 FriendSystemNotifier 재빌드(계정 전환) 후 _disposed 가 false 로 초기화된다', () {
      final store = InMemoryLocalStore();
      final container = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      // 1차 빌드 후 invalidate 로 onDispose -> build 재실행 시뮬레이션
      container.read(friendSystemProvider);
      container.invalidate(friendSystemProvider);

      final notifier = container.read(friendSystemProvider.notifier);
      notifier.updateMyProfile(nickname: '새계정소영');
      expect(container.read(friendSystemProvider).myProfile.nickname, '새계정소영');
    });

    test('#2 LegalConsentNotifier.resetOnSignOut 이 메모리와 로컬 저장소를 모두 초기화한다', () async {
      final store = InMemoryLocalStore();
      final container = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(legalConsentProvider.notifier);
      notifier.toggleAll();
      expect(container.read(legalConsentProvider).canProceed, isTrue);
      expect(store.readString(LegalConsentNotifier.storageKey), isNotNull);

      await notifier.resetOnSignOut();
      expect(container.read(legalConsentProvider).canProceed, isFalse);
      expect(container.read(legalConsentProvider).marketingAgreed, isFalse);
      expect(store.readString(LegalConsentNotifier.storageKey), isNull);
    });

    testWidgets('#3 야간 15분 루틴·역전 시간 루틴도 타임테이블에서 ArgumentError 없이 렌더링된다',
        (tester) async {
      final routines = [
        const RoutineItem(
          id: 'r-late-15',
          title: '야간 15분 스트레칭',
          daysOfWeek: {1, 3, 5},
          startTime: TimeOfDay(hour: 21, minute: 40),
          endTime: TimeOfDay(hour: 21, minute: 55),
          colorHex: '#4F46E5',
        ),
        const RoutineItem(
          id: 'r-midnight-15',
          title: '자정 직전 정리',
          daysOfWeek: {2},
          startTime: TimeOfDay(hour: 23, minute: 45),
          endTime: TimeOfDay(hour: 23, minute: 55),
          colorHex: '#10B981',
        ),
        const RoutineItem(
          id: 'r-reversed',
          title: '레거시 역전 시간 루틴',
          daysOfWeek: {4},
          startTime: TimeOfDay(hour: 22, minute: 0),
          endTime: TimeOfDay(hour: 18, minute: 0),
          colorHex: '#EF4444',
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: RoutineCategoryView(
                  routines: routines,
                  onRoutinesChanged: (_) {},
                  onOpenAddModal: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('야간 15분 스트레칭'), findsNWidgets(3));
    });

    testWidgets('#4 반려동물 clearPhotoUrl 사진 삭제 및 깨진 로컬 경로 폴백(크래시 없음)',
        (tester) async {
      final pet = PetProfile(
        id: 'pet-1',
        name: '초코',
        species: '푸들',
        icon: '🐶',
        photoUrl: '/non/existent/deleted_local_photo.jpg',
        adoptionDate: DateTime(2024, 5, 1),
      );

      final cleared = pet.copyWith(clearPhotoUrl: true);
      expect(cleared.photoUrl, isNull);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PetFamilyCardCarouselWidget(
              pets: [pet],
              onEditPet: (_) {},
              onAddNewPet: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('초코'), findsOneWidget);
    });

    testWidgets('#5 육아 writeJsonList 비유한 수 방어 및 히스토리·성장 모달 안전 처리',
        (tester) async {
      final store = InMemoryLocalStore();
      await writeJsonList<Map<String, dynamic>>(
        store,
        'test_non_finite',
        [
          {'height': double.infinity, 'weight': double.nan, 'ok': 68.5},
        ],
        (m) => m,
      );
      final raw = store.readString('test_non_finite');
      expect(raw, isNotNull);
      expect(raw, contains('"height":null'));
      expect(raw, contains('"weight":null'));
      expect(raw, contains('"ok":68.5'));

      // 히스토리 모달에 비유한 수 레거시 항목이 있어도 크래시 없음
      final badLog = BabyCareLogItem(
        id: 'log-bad',
        type: BabyCareLogType.feeding,
        timestamp: DateTime(2026, 12, 31, 10, 0),
        amount: double.infinity,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showBabyCareHistoryModal(
                  ctx,
                  careLogs: [badLog],
                ),
                child: const Text('OPEN_HIST'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OPEN_HIST'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();

      // 성장 기록 모달에 310자리 숫자 입력 시 저장 차단(크래시 없음)
      GrowthRecord? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () async {
                    saved = await showBabyGrowthRecordModal(ctx);
                  },
                  child: const Text('OPEN_GROWTH'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('OPEN_GROWTH'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '9' * 310);
      await tester.tap(find.text('기록 저장하기'));
      await tester.pumpAndSettle();
      expect(saved, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('#6 커플 화면 파트너 메타 보존 및 결혼준비 PlanItem categoryInstanceId 채움',
        (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // 결혼준비 카테고리 생성 + 일정/잔금 추가 시 categoryInstanceId 채움 확인
      final catNotifier = container.read(categoryListProvider.notifier);
      final weddingCat = catNotifier.addCategory(
        categoryKey: 'wedding',
        name: '결혼준비',
        emoji: 'simple_ring',
        colorHex: '#F472B6',
      );
      container.read(weddingListProvider.notifier).addItem(
            WeddingItem(
              id: 'w-item-1',
              orderIndex: 0,
              title: '웨딩홀 계약',
              standardOffsetDays: -300,
              stage: WeddingStage.values.first,
              targetDate: DateTime(2027, 3, 1),
            ),
          );
      container
          .read(weddingBudgetListByCategoryProvider(weddingCat.id).notifier)
          .addItem(
            WeddingBudgetItem(
              id: 'wb-1',
              title: '스튜디오',
              category: WeddingBudgetCategory.studioShoot,
              estimatedBudget: 1000000,
              balance: 500000,
              balanceDueDate: DateTime(2027, 4, 1),
            ),
          );

      final plans = container.read(planListProvider);
      final weddingPlan =
          plans.where((p) => p.id == 'plan-wedding-w-item-1').firstOrNull;
      final balancePlan =
          plans.where((p) => p.id == 'plan-wedding-balance-wb-1').firstOrNull;
      expect(weddingPlan?.categoryInstanceId, weddingCat.id);
      expect(balancePlan?.categoryInstanceId, weddingCat.id);

      // 커플 상세 화면 진입 후 백그라운드 파트너 메타 추가 -> 제목 저장 시 보존 확인
      final coupleCat = catNotifier.addCategory(
        categoryKey: 'couple',
        name: '우리 커플',
        emoji: 'simple_heart',
        colorHex: '#FB7185',
      );
      catNotifier.updateCategory(
        coupleCat.copyWith(metadata: const {'isInitialized': true}),
      );
      container
          .read(coupleByCategoryProvider(coupleCat.id).notifier)
          .updateRelationship(
            startDate: DateTime(2025, 3, 14),
            reunions: const [],
          );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: CoupleCategoryDetailScreen(category: coupleCat),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 백그라운드 파트너 연동 메타가 categoryListProvider에 기록됨
      catNotifier.updateCategory(
        coupleCat.copyWith(
          metadata: const {
            'isInitialized': true,
            'partnerUid': 'u_partner_99',
            'partnerRoomId': 'cat_partner_room_1',
          },
        ),
      );
      await tester.pump();

      // 제목 편집 아이콘 탭 -> 제목 변경 후 저장
      await tester.tap(find.text('우리 커플').first);
      await tester.pump();
      if (find.byType(TextField).evaluate().isNotEmpty) {
        await tester.enterText(find.byType(TextField).first, '소영커플');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
      }

      final afterCat = container
          .read(categoryListProvider)
          .firstWhere((c) => c.id == coupleCat.id);
      expect(afterCat.metadata?['partnerUid'], 'u_partner_99');
      expect(afterCat.metadata?['partnerRoomId'], 'cat_partner_room_1');
    });

    test('#7 여행 공유 다중 동행인(B, C) 2명 모두 링크 등록 및 detach 시 전체 정리', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final trip = TripItem(
        id: 'trip_jeju_multi',
        destination: '제주도 3박 4일',
        startDate: DateTime(2027, 5, 1),
        endDate: DateTime(2027, 5, 4),
      );
      container.read(travelTripListProvider.notifier).addTrip(trip);

      final fs = container.read(friendSystemProvider.notifier);
      final friendB = BattleTagUser(
        uid: 'u_friend_b',
        nickname: '친구B',
        tag: '1111',
        avatarIcon: 'simple_bear',
      );
      final friendC = BattleTagUser(
        uid: 'u_friend_c',
        nickname: '친구C',
        tag: '2222',
        avatarIcon: 'simple_cat',
      );

      // 수락 수신 시뮬레이션 (acceptCategoryShareRequest 2회: B, C)
      final reqB = CategoryShareRequest(
        id: 'req-b',
        categoryKey: 'travel',
        scope: CategoryShareScope.trip,
        targetTripId: trip.id,
        targetTripTitle: trip.destination,
        tripSnapshot: trip.toJson(),
        roomId: 'travel_trip_${trip.id}_b',
        fromUser: friendB,
        toUser: container.read(friendSystemProvider).myProfile,
        direction: 'incoming',
        createdAt: DateTime(2026, 12, 31),
      );
      final reqC = CategoryShareRequest(
        id: 'req-c',
        categoryKey: 'travel',
        scope: CategoryShareScope.trip,
        targetTripId: trip.id,
        targetTripTitle: trip.destination,
        tripSnapshot: trip.toJson(),
        roomId: 'travel_trip_${trip.id}_c',
        fromUser: friendC,
        toUser: container.read(friendSystemProvider).myProfile,
        direction: 'incoming',
        createdAt: DateTime(2026, 12, 31),
      );
      fs.state = fs.state.copyWith(categoryShareRequests: [reqB, reqC]);

      await fs.acceptCategoryShareRequest('req-b');
      await fs.acceptCategoryShareRequest('req-c');

      final links = container.read(friendSystemProvider).partnerLinks;
      expect(links.containsKey('travel_trip:${trip.id}'), isTrue);
      expect(links.containsKey('travel_trip:${trip.id}:${friendC.id}'), isTrue);

      fs.detachSharedTripLocally(trip.id);
      final linksAfter = container.read(friendSystemProvider).partnerLinks;
      expect(
        linksAfter.keys.where((k) => k.startsWith('travel_trip:${trip.id}')),
        isEmpty,
      );
    });

    testWidgets('#8 음력 생일 정밀 변환(설·추석·음력12월) 및 2열 그리드 360dp+1.3x 오버플로우 0건',
        (tester) async {
      // 2026 음력 1/1 (설날) -> 양력 2026-02-17
      final seollalFriend = BirthdayProfile(
        id: 'b-seollal',
        name: '설날친구',
        birthDate: DateTime(1995, 1, 1),
        isLunar: true,
      );
      expect(
        seollalFriend.nextBirthdayDate(DateTime(2026, 1, 1)),
        DateTime(2026, 2, 17),
      );

      // 2026 음력 8/15 (추석) -> 양력 2026-09-25
      final chuseokFriend = BirthdayProfile(
        id: 'b-chuseok',
        name: '추석친구',
        birthDate: DateTime(1995, 8, 15),
        isLunar: true,
      );
      expect(
        chuseokFriend.nextBirthdayDate(DateTime(2026, 3, 1)),
        DateTime(2026, 9, 25),
      );

      // 음력 12/15 생일 (2026-01-10 기준 -> 음력 2025년 12/15 = 양력 2026-02-02, 연도 역전 없음!)
      final decLunarFriend = BirthdayProfile(
        id: 'b-dec-lunar',
        name: '섣달친구',
        birthDate: DateTime(1995, 12, 15),
        isLunar: true,
      );
      final nextDec = decLunarFriend.nextBirthdayDate(DateTime(2026, 1, 10));
      expect(nextDec, DateTime(2026, 2, 2));
      expect(nextDec.isAfter(DateTime(2026, 1, 10)), isTrue);

      // 360dp + textScale 1.3x + 연도 포함 음력 생일 + 오늘 D-Day! 2열 그리드 오버플로우 0건
      final today = DateTime.now();
      final todayLunar = BirthdayProfile(
        id: 'b-today',
        name: '아주긴한글닉네임생일친구',
        birthDate: DateTime(1995, today.month, today.day),
        hasYear: true,
        isLunar: false,
      );
      final longLunar = BirthdayProfile(
        id: 'b-lunar-grid',
        name: '음력생일아주긴친구',
        birthDate: DateTime(1995, 12, 28),
        hasYear: true,
        isLunar: true,
      );

      final errors = <String>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(d.exceptionAsString());
      try {
        await tester.binding.setSurfaceSize(const Size(360, 780));
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 780),
                textScaler: TextScaler.linear(1.3),
              ),
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Builder(
                    builder: (ctx) => GridView.builder(
                      shrinkWrap: true,
                      itemCount: 2,
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        mainAxisExtent:
                            144 + MediaQuery.textScalerOf(ctx).scale(84),
                      ),
                      itemBuilder: (_, i) => BirthdayGridCardWidget(
                        friend: i == 0 ? todayLunar : longLunar,
                        onTap: () {},
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      } finally {
        FlutterError.onError = oldOnError;
        await tester.binding.setSurfaceSize(null);
      }

      expect(errors, isEmpty, reason: '생일 2열 그리드 오버플로우 발생: $errors');
    });
  });
}
