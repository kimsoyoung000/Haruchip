import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/categories/models/category.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/hobby/models/hobby_item.dart';
import 'package:haruchip/features/hobby/providers/hobby_provider.dart';
import 'package:haruchip/features/travel/models/trip_item.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';
import 'package:haruchip/features/wedding/models/wedding_budget_item.dart';
import 'package:haruchip/features/wedding/models/wedding_item.dart';
import 'package:haruchip/features/wedding/providers/wedding_budget_provider.dart';
import 'package:haruchip/features/wedding/providers/wedding_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  group('TOP 1: 여행·취미·웨딩·모임 로컬 영속성 저장·복원 및 손상 폴백', () {
    test('여행: category_id별로 여행 목록·짐 싸기·가계부가 독립 영속화되고 앱 재실행 후 복원된다', () {
      final store = InMemoryLocalStore();

      // 1차 실행: 서로 다른 category_id에 여행, 짐 싸기, 가계부 입력
      final c1 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      final notifier1 = c1.read(travelTripListProvider.notifier);

      final tripA = TripItem(
        id: 'trip-a-1',
        categoryId: 'cat-travel-a',
        destination: '오사카 먹방 여행',
        startDate: DateTime(2026, 12, 20),
        endDate: DateTime(2026, 12, 23),
      );
      final tripB = TripItem(
        id: 'trip-b-1',
        categoryId: 'cat-travel-b',
        destination: '스위스 알프스',
        startDate: DateTime(2027, 1, 10),
        endDate: DateTime(2027, 1, 16),
      );
      notifier1.addTrip(tripA);
      notifier1.addTrip(tripB);
      notifier1.addPackingItem('trip-a-1', '여권 및 eSIM', '필수');
      notifier1.addExpense(
        'trip-a-1',
        TripExpenseItem(
          id: 'exp-1',
          payerName: '나',
          amount: 42000,
          description: '도톤보리 라멘',
          createdAt: DateTime(2026, 12, 20, 12, 0),
        ),
      );
      c1.dispose();

      // 저장 키 분리 확인
      expect(
        store.readString(LocalStoreKeys.travelTripsForCategory('cat-travel-a')),
        isNotNull,
      );
      expect(
        store.readString(LocalStoreKeys.travelTripsForCategory('cat-travel-b')),
        isNotNull,
      );

      // 2차 실행 (앱 재시작 시뮬레이션)
      final c2 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c2.dispose);
      final restored = c2.read(travelTripListProvider);
      final restoredA = restored.firstWhere((t) => t.id == 'trip-a-1');
      final restoredB = restored.firstWhere((t) => t.id == 'trip-b-1');

      expect(restoredA.categoryId, 'cat-travel-a');
      expect(restoredA.packingList.any((p) => p.title == '여권 및 eSIM'), isTrue);
      expect(restoredA.expenses.length, 1);
      expect(restoredA.expenses.first.amount, 42000);
      expect(restoredB.categoryId, 'cat-travel-b');
      expect(restoredB.expenses, isEmpty);
    });

    test('여행: 손상된 로컬 JSON이 있어도 크래시 없이 안전하게 폴백한다', () {
      final store = InMemoryLocalStore({
        LocalStoreKeys.travelTripsIndex: '{broken-json',
      });
      final c = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      expect(c.read(travelTripListProvider), isEmpty);
    });

    test('취미: category_id별 취미 목록과 hobbyId별 일정이 영속 저장·복원된다', () {
      final store = InMemoryLocalStore();

      final c1 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      final hobby = HobbyItem(
        id: 'hobby-cat-2-1',
        categoryId: 'cat-hobby-2',
        name: '필름 사진',
        icon: '📷',
        startDate: DateTime(2026, 5, 1),
        createdAt: DateTime(2026, 5, 1),
      );
      c1.read(hobbyListProvider.notifier).addHobby(hobby);
      c1.read(hobbyScheduleListProvider.notifier).addSchedule(
            HobbyScheduleItem(
              id: 'hsched-1',
              hobbyId: hobby.id,
              title: '성수동 출사',
              date: DateTime(2026, 12, 30, 14, 0),
              createdAt: DateTime(2026, 12, 1),
            ),
          );
      c1.dispose();

      expect(
        store.readString(LocalStoreKeys.hobbyItemsForCategory('cat-hobby-2')),
        isNotNull,
      );
      expect(
        store.readString(LocalStoreKeys.hobbySchedulesForHobby('hobby-cat-2-1')),
        isNotNull,
      );

      final c2 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c2.dispose);
      final restoredHobbies = c2.read(hobbyListProvider);
      final restoredSchedules = c2.read(hobbyScheduleListProvider);

      expect(
        restoredHobbies.any(
          (h) => h.id == 'hobby-cat-2-1' && h.categoryId == 'cat-hobby-2',
        ),
        isTrue,
      );
      expect(
        restoredSchedules.any(
          (s) => s.id == 'hsched-1' && s.title == '성수동 출사',
        ),
        isTrue,
      );
    });

    test('취미: 손상된 인덱스/항목 JSON에서도 크래시 없이 빈 리스트로 폴백한다', () {
      final store = InMemoryLocalStore({
        LocalStoreKeys.hobbyItemsIndex: 'not-a-json-array',
        LocalStoreKeys.hobbySchedulesIndex: '[]',
      });
      final c = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      expect(c.read(hobbyListProvider), isEmpty);
      expect(c.read(hobbyScheduleListProvider), isEmpty);
    });

    test('웨딩: category_id별 결혼 준비 항목·본식일·예산표가 영속 저장·복원된다', () {
      final store = InMemoryLocalStore();
      final weddingCat1 = Category(
        id: 'cat-wed-1',
        categoryKey: 'wedding',
        name: '우리 결혼',
        icon: '💍',
        colorHex: '#E11D48',
        createdAt: DateTime(2026, 1, 1),
      );
      final weddingCat2 = Category(
        id: 'cat-wed-2',
        categoryKey: 'wedding',
        name: '동생 결혼',
        icon: '💐',
        colorHex: '#7C3AED',
        createdAt: DateTime(2026, 1, 2),
      );

      final c1 = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          categoryListProvider.overrideWith(
            () => _FixedCategories([weddingCat1, weddingCat2]),
          ),
        ],
      );

      // 1번(레거시 기본) + 2번(독립 category_id) 각각 수정
      c1.read(weddingListProvider.notifier).setWeddingDate(DateTime(2027, 5, 15));
      c1.read(weddingListProvider.notifier).addItem(
            WeddingItem(
              id: 'wed-custom-1',
              orderIndex: 99,
              title: '부케 최종 셀렉',
              standardOffsetDays: 14,
              stage: WeddingStage.finalCheckAndCeremony,
              budget: 350000,
            ),
          );
      c1
          .read(weddingListByCategoryProvider('cat-wed-2').notifier)
          .setWeddingDate(DateTime(2027, 10, 10));
      c1.read(weddingListByCategoryProvider('cat-wed-2').notifier).addItem(
            WeddingItem(
              id: 'wed-cat2-item',
              orderIndex: 1,
              title: '동생 웨딩홀 투어',
              standardOffsetDays: 180,
              stage: WeddingStage.hallAndPlanner,
              budget: 15000000,
            ),
          );
      c1.read(weddingBudgetListProvider.notifier).addItem(
            const WeddingBudgetItem(
              id: 'budget-custom-1',
              title: '폐백 음식',
              category: WeddingBudgetCategory.giftsAndFavors,
              estimatedBudget: 450000,
              deposit: 100000,
              balance: 350000,
            ),
          );
      c1.dispose();

      expect(store.readString(LocalStoreKeys.weddingItems), isNotNull);
      expect(
        store.readString(LocalStoreKeys.weddingItemsForCategory('cat-wed-2')),
        isNotNull,
      );
      expect(store.readString(LocalStoreKeys.weddingBudgetItems), isNotNull);

      // 앱 재시작 후 복원 검증
      final c2 = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
          categoryListProvider.overrideWith(
            () => _FixedCategories([weddingCat1, weddingCat2]),
          ),
        ],
      );
      addTearDown(c2.dispose);

      final primaryItems = c2.read(weddingListProvider);
      expect(primaryItems.any((i) => i.id == 'wed-custom-1'), isTrue);
      expect(c2.read(weddingDateProvider), DateTime(2027, 5, 15));

      final scopedItems = c2.read(weddingListByCategoryProvider('cat-wed-2'));
      expect(scopedItems.length, 1);
      expect(scopedItems.first.title, '동생 웨딩홀 투어');
      expect(
        c2.read(weddingDateByCategoryProvider('cat-wed-2')),
        DateTime(2027, 10, 10),
      );

      final restoredBudgets = c2.read(weddingBudgetListProvider);
      expect(
        restoredBudgets.any(
          (b) => b.id == 'budget-custom-1' && b.estimatedBudget == 450000,
        ),
        isTrue,
      );
    });

    test('웨딩: 손상된 JSON에서도 크래시 없이 빈 리스트로 안전 폴백한다', () {
      final store = InMemoryLocalStore({
        LocalStoreKeys.weddingItems: '{corrupt',
        LocalStoreKeys.weddingBudgetItems: '{corrupt',
      });
      final c = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      expect(c.read(weddingListProvider), isEmpty);
      expect(c.read(weddingBudgetListProvider), isEmpty);
    });

    test('모임: roomId별 공지·투표·정산(notices/votes/rounds/payments)이 영속 저장·복원되고 방 간 독립된다', () {
      final store = InMemoryLocalStore();

      final c1 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      final notifier1 = c1.read(scheduleRoomsProvider.notifier);

      notifier1.addRoomNotice(
        'room-1',
        RoomNotice(
          id: 'notice-persist-1',
          authorName: '하루',
          authorIcon: '🐻',
          content: '강남역 10번 출구 7시 집합!',
          createdAt: DateTime(2026, 12, 28, 18, 0),
          isPinned: true,
        ),
      );
      notifier1.createRoomVote(
        'room-1',
        RoomVote(
          id: 'vote-persist-1',
          title: '저녁 메뉴 투표',
          options: const [
            VoteOption(id: 'o1', text: '삼겹살', voterUids: ['하루']),
            VoteOption(id: 'o2', text: '파스타'),
          ],
          createdAt: DateTime(2026, 12, 28, 18, 5),
        ),
      );
      notifier1.saveMultiRoundSettlement('room-1', const [
        SettlementRound(
          id: 'round-1',
          roundNumber: 1,
          title: '1차 고깃집',
          totalAmount: 90000,
          payerUid: '하루',
          attendeeUids: ['하루', '서연'],
        ),
      ]);
      notifier1.updatePayments('room-1', const {'하루': 90000, '서연': 0});
      c1.dispose();

      expect(
        store.readString(LocalStoreKeys.roomExtrasForRoom('room-1')),
        isNotNull,
      );
      expect(
        store.readString(LocalStoreKeys.roomExtrasForRoom('room-2')),
        isNull,
      );

      // 앱 재시작 후 복원 검증
      final c2 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c2.dispose);

      final rooms = c2.read(scheduleRoomsProvider);
      final room1 = rooms.firstWhere((r) => r.id == 'room-1');
      final room2 = rooms.firstWhere((r) => r.id == 'room-2');

      expect(
        room1.notices.any((n) => n.id == 'notice-persist-1' && n.isPinned),
        isTrue,
      );
      expect(
        room1.votes.any(
          (v) => v.id == 'vote-persist-1' && v.options.first.voterUids.contains('하루'),
        ),
        isTrue,
      );
      expect(room1.rounds.length, 1);
      expect(room1.rounds.first.totalAmount, 90000);
      expect(room1.payments, const {'하루': 90000, '서연': 0});
      // 다른 방(room-2)에는 전혀 영향 없음
      expect(room2.notices.any((n) => n.id == 'notice-persist-1'), isFalse);
      expect(room2.payments, const {'팀장님': 45000});

      // 방 삭제 시 로컬 extras 키도 깨끗하게 제거
      c2.read(scheduleRoomsProvider.notifier).deleteRoom('room-1');
      expect(
        store.readString(LocalStoreKeys.roomExtrasForRoom('room-1')),
        isNull,
      );
    });

    test('모임: 손상된 room extras JSON이 있어도 크래시 없이 기본값으로 안전 폴백한다', () {
      final store = InMemoryLocalStore({
        LocalStoreKeys.roomExtrasForRoom('room-1'): '{invalid-json!!!',
      });
      final c = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      final room1 =
          c.read(scheduleRoomsProvider).firstWhere((r) => r.id == 'room-1');
      expect(room1.id, 'room-1');
    });
  });
}

class _FixedCategories extends CategoryListNotifier {
  _FixedCategories(this._items);
  final List<Category> _items;

  @override
  List<Category> build() => _items;
}
