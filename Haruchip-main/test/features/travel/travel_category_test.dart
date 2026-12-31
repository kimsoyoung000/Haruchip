import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/providers/calendar_provider.dart';
import 'package:haruchip/features/categories/models/category_model.dart';
import 'package:haruchip/features/categories/screens/category_detail_screen.dart';
import 'package:haruchip/features/friends/models/battle_tag_user.dart';
import 'package:haruchip/features/friends/providers/friend_system_provider.dart';
import 'package:haruchip/features/home/widgets/category_summary_dashboard_card.dart';
import 'package:haruchip/features/shared/widgets/inline_friend_invite_sheet.dart';
import 'package:haruchip/features/travel/models/inter_trip_plan.dart';
import 'package:haruchip/features/travel/models/trip_item.dart';
import 'package:haruchip/features/travel/providers/travel_provider.dart';
import 'package:haruchip/features/travel/widgets/add_trip_modal.dart';
import 'package:haruchip/features/travel/widgets/travel_category_view.dart';
import 'package:haruchip/features/travel/widgets/trip_detail_sheet.dart';

void main() {
  group('TripItem & InterTripPlan Model Unit Tests', () {
    test('TripItem calculates duration, ongoing status, and D-Day badge accurately', () {
      final now = DateTime(2026, 11, 10);

      // 미래 여행 (D-5)
      final futureTrip = TripItem(
        id: 'trip-f1',
        destination: '오사카',
        startDate: DateTime(2026, 11, 15),
        endDate: DateTime(2026, 11, 18),
      );
      expect(futureTrip.durationInDays, equals(4));
      expect(futureTrip.isOngoing(now), isFalse);
      expect(futureTrip.dDayBadge(now), equals('D-5'));

      // 당일 시작 여행 (D-Day)
      final todayTrip = TripItem(
        id: 'trip-t1',
        destination: '제주도',
        startDate: DateTime(2026, 11, 10),
        endDate: DateTime(2026, 11, 12),
      );
      expect(todayTrip.isOngoing(now), isTrue);
      expect(todayTrip.currentDayNumber(now), equals(1));
      expect(todayTrip.dDayBadge(now), equals('1일차'));

      // 여행 2일차 진행 중
      final ongoingTrip = TripItem(
        id: 'trip-o1',
        destination: '삿포로',
        startDate: DateTime(2026, 11, 9),
        endDate: DateTime(2026, 11, 13),
      );
      expect(ongoingTrip.isOngoing(now), isTrue);
      expect(ongoingTrip.currentDayNumber(now), equals(2));
      expect(ongoingTrip.dDayBadge(now), equals('2일차'));

      // 이미 종료된 여행 (D+3)
      final pastTrip = TripItem(
        id: 'trip-p1',
        destination: '후쿠오카',
        startDate: DateTime(2026, 11, 1),
        endDate: DateTime(2026, 11, 7),
      );
      expect(pastTrip.isOngoing(now), isFalse);
      expect(pastTrip.dDayBadge(now), equals('D+3'));
    });

    test('TripItem computes packing progress correctly', () {
      final trip = TripItem(
        id: 'trip-pack',
        destination: '도쿄',
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 4),
        packingList: const [
          PackingCheckItem(id: '1', title: '여권', isChecked: true),
          PackingCheckItem(id: '2', title: '충전기', isChecked: true),
          PackingCheckItem(id: '3', title: '보조배터리', isChecked: false),
          PackingCheckItem(id: '4', title: '상비약', isChecked: false),
        ],
      );

      expect(trip.totalPackingCount, equals(4));
      expect(trip.completedPackingCount, equals(2));
      expect(trip.packingProgress, equals(0.5));
      expect(trip.packingProgressText, equals('2/4 완료'));
    });

    test('DayScheduleItem computes countdown label when scheduled today', () {
      final now = DateTime(2026, 11, 10, 10, 0); // 10:00 AM

      final flightSchedule = DayScheduleItem(
        id: 's-1',
        dayNumber: 1,
        date: DateTime(2026, 11, 10),
        time: '12:40', // 2 hours 40 mins later
        title: '인천공항 피치항공 탑승',
      );

      expect(flightSchedule.countdownLabel(now), equals('탑승까지 02:40 남음'));

      final checkinSchedule = DayScheduleItem(
        id: 's-2',
        dayNumber: 1,
        date: DateTime(2026, 11, 10),
        time: '15:15',
        title: '호텔 체크인',
      );
      expect(checkinSchedule.countdownLabel(now), equals('체크인까지 05:15 남음'));

      // 과거 시간
      final pastSchedule = DayScheduleItem(
        id: 's-3',
        dayNumber: 1,
        date: DateTime(2026, 11, 10),
        time: '08:00',
        title: '공항 리무진 탑승',
      );
      expect(pastSchedule.countdownLabel(now), equals('일정 진행 완료'));
    });

    test('InterTripPlan calculates D-Day and formats date correctly', () {
      final now = DateTime(2026, 11, 10);

      final plan = InterTripPlan(
        id: 'inter-1',
        title: '호텔 잔금 결제',
        date: DateTime(2026, 11, 25),
        time: '14:00',
      );

      expect(plan.dDayLabel(now), equals('D-15'));
      expect(plan.formattedDate, contains('11.25'));
    });
  });

  group('Travel Provider StateNotifier Tests', () {
    test('TravelTripListNotifier adds, updates, deletes, and manages packing & schedules', () {
      final notifier = TravelTripListNotifier([]);
      expect(notifier.state, isEmpty);

      final trip1 = TripItem(
        id: 't-1',
        destination: '제주도',
        startDate: DateTime(2026, 11, 10),
        endDate: DateTime(2026, 11, 12),
        packingList: const [
          PackingCheckItem(id: 'p-1', title: '신분증', isChecked: false),
        ],
      );

      notifier.addTrip(trip1);
      expect(notifier.state.length, equals(1));
      expect(notifier.state.first.destination, equals('제주도'));

      // 짐 토글
      notifier.togglePackingItem('t-1', 'p-1');
      expect(notifier.state.first.packingList.first.isChecked, isTrue);

      // 직접 짐 추가
      notifier.addPackingItem('t-1', '선크림', '위생');
      expect(notifier.state.first.packingList.length, equals(2));

      // 기본 필수 템플릿 로드
      notifier.loadDefaultPackingList('t-1');
      expect(notifier.state.first.packingList.length, greaterThan(5));

      // Day 일정 추가
      notifier.addDaySchedule(
        't-1',
        DayScheduleItem(id: 'ds-1', dayNumber: 1, title: '렌터카 인수', time: '11:00'),
      );
      expect(notifier.state.first.daySchedules.length, equals(1));

      // 여행 삭제
      notifier.deleteTrip('t-1');
      expect(notifier.state, isEmpty);
    });

    test('InterTripPlanNotifier adds, toggles, and deletes plans', () {
      final notifier = InterTripPlanNotifier([]);
      final plan = InterTripPlan(
        id: 'plan-1',
        title: '엔화 환전 신청',
        date: DateTime(2026, 12, 1),
      );

      notifier.addPlan(plan);
      expect(notifier.state.length, equals(1));
      expect(notifier.state.first.isCompleted, isFalse);

      notifier.togglePlan('plan-1');
      expect(notifier.state.first.isCompleted, isTrue);

      notifier.deletePlan('plan-1');
      expect(notifier.state, isEmpty);
    });
  });

  group('TravelCategoryView Widget Tests', () {
    testWidgets('renders clean white minimal travel view without route box or inline insert bars', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: TravelCategoryView(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 선택된 활성 여행 헤더 & 탭 확인
      expect(find.text('제주도 힐링 여행'), findsWidgets);
      expect(find.text('일자별 일정'), findsOneWidget);
      expect(find.text('여행 가계부'), findsOneWidget);

      // 동행 친구 추가 & 심플 짐 싸기 확인
      expect(find.text('동행 친구 추가'), findsOneWidget);
      expect(find.textContaining('짐 싸기'), findsOneWidget);

      // 중복 동선 요약 박스(→) 및 + 중간 추가 바 제거 확인
      expect(find.byIcon(Icons.arrow_forward_rounded), findsNothing);
      expect(find.text('중간 추가'), findsNothing);

      // 복잡한 '사이 계획' 제거 확인
      expect(find.textContaining('사이 준비'), findsNothing);
      expect(find.text('사이 계획 추가'), findsNothing);
    });

    testWidgets('tapping edit menu opens AddTripModal', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: TravelCategoryView(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('trip_popup_menu_trip-jeju')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('여행 정보 수정'));
      await tester.pumpAndSettle();

      expect(find.byType(AddTripModal), findsOneWidget);
      expect(find.text('여행 명칭'), findsOneWidget);
      expect(find.text('여행 기간'), findsOneWidget);
      expect(find.text('친구 검색 · 추가'), findsOneWidget);
    });

    testWidgets('tapping 동행 친구 추가 opens 내 친구 전용 시트, 친구를 골라 여행 연동 요청을 보내고, 기존 동행 칩은 × 로 해제한다', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // 여행 동행은 내 친구 목록에서만 고를 수 있다 -> 먼저 친구로 수락된 유저를 만든다
      final friend = kDiscoverableSampleUsers.firstWhere(
        (u) => u.uid == 'user_yong_9a4m',
      );
      final friendNotifier = container.read(friendSystemProvider.notifier);
      friendNotifier.receiveFriendRequest(
        FriendRequestItem(
          id: 'req-yong',
          fromUser: friend,
          createdAt: DateTime.now(),
        ),
      );
      await friendNotifier.acceptFriendRequest('req-yong');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: TravelCategoryView(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('trip_add_companion_chip_trip-jeju')));
      await tester.pumpAndSettle();

      // 공통 인라인 친구 시트(내 친구 전용)가 열리는지 확인
      expect(find.byType(InlineFriendInviteSheet), findsOneWidget);
      expect(find.text('제주도 힐링 여행 여행 연동 요청'), findsOneWidget);
      final searchInput = find.byKey(const Key('inline_friend_invite_search_input'));
      expect(searchInput, findsOneWidget);

      await tester.enterText(searchInput, friend.nickname);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(Key('inline_friend_row_${friend.uid}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('inline_friend_invite_confirm_btn')));
      await tester.pumpAndSettle();

      // 서버/오프라인 여부와 관계없이 보낸 여행 연동 요청이 대기 목록에 쌓인다
      final pending = container
          .read(friendSystemProvider)
          .pendingOutgoingTripRequests('trip-jeju')
          .map((r) => r.toUser.id);
      expect(pending, contains(friend.uid));

      // 이미 동행으로 등록된 친구 칩의 × 버튼으로 해제 확인
      await tester.tap(
        find.byKey(const Key('trip_remove_companion_trip-jeju_소영')),
      );
      await tester.pumpAndSettle();
      expect(
        container
            .read(travelTripListProvider)
            .firstWhere((t) => t.id == 'trip-jeju')
            .companionNames,
        isNot(contains('소영')),
      );
    });

    testWidgets('TripDetailSheet renders itinerary, packing & budget tabs cleanly', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: TripDetailSheet(tripId: 'trip-jeju'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(TripDetailSheet), findsOneWidget);
      expect(find.text('일자별 일정'), findsOneWidget);
      expect(find.text('짐 싸기'), findsOneWidget);
      expect(find.text('가계부'), findsOneWidget);
      expect(find.text('Day 1'), findsWidgets);
    });
  });

  group('Calendar & Dashboard Integration Tests for Travel', () {
    testWidgets('allCalendarEventsProvider contains continuous date span for registered trips', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final events = container.read(allCalendarEventsProvider);
      final travelEvents = events.where((e) => e.categoryKey == 'travel').toList();

      expect(travelEvents, isNotEmpty);
      final jejuEvents = travelEvents.where((e) => e.title.contains('제주도')).toList();
      expect(jejuEvents.length, equals(1));
      expect(jejuEvents.first.endDate, isNotNull);
      expect(
        jejuEvents.first.endDate!.difference(jejuEvents.first.date).inDays,
        greaterThanOrEqualTo(2),
      );
    });

    testWidgets('CategorySummaryDashboardCard syncs active trips and newly added trips', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final travelCategory = CategoryModel(
        id: 'cat-travel',
        categoryKey: 'travel',
        name: '여행',
        icon: '✈️',
        createdAt: DateTime(2026, 1, 1),
        colorHex: '#2C3E50',
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: CategorySummaryDashboardCard(
                category: travelCategory,
                countUpItems: const [],
                countDownItems: const [],
                isWideList: true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('여행'), findsOneWidget);
      expect(find.text('제주도 힐링 여행'), findsOneWidget);
      expect(find.text('D-5'), findsOneWidget);
      // 지난 여행(경주 여행)은 대시보드에 노출되지 않음
      expect(find.text('경주 여행'), findsNothing);

      // 새 여행 등록 시 즉시 대시보드 카드에 최상단 임박순으로 반영
      final now = DateTime.now();
      container.read(travelTripListProvider.notifier).addTrip(
            TripItem(
              id: 'trip-busan-urgent',
              destination: '부산 당일치기',
              startDate: now.add(const Duration(days: 2)),
              endDate: now.add(const Duration(days: 2)),
            ),
          );
      await tester.pumpAndSettle();

      expect(find.text('부산 당일치기'), findsOneWidget);
      expect(find.text('D-2'), findsOneWidget);
    });

    testWidgets('CategoryDetailScreen renders TravelCategoryView when categoryKey is travel', (tester) async {
      final travelCategory = CategoryModel(
        id: 'cat-travel-2',
        categoryKey: 'travel',
        name: '여행',
        icon: '✈️',
        createdAt: DateTime(2026, 1, 1),
        colorHex: '#2C3E50',
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: CategoryDetailScreen(category: travelCategory),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CategoryDetailScreen), findsOneWidget);
      expect(find.byType(TravelCategoryView), findsOneWidget);
      expect(find.text('일자별 일정'), findsOneWidget);
      expect(find.text('짐 싸기'), findsOneWidget);
      expect(find.text('여행 가계부'), findsOneWidget);

      // 하단 '지난 여행 보관함' 아코디언 제거 & 짐 싸기 카드가 기본 탭(일자별 일정)에 펼쳐져 있지 않음
      expect(find.byKey(const Key('travel_archive_toggle_header')), findsNothing);
      expect(find.byKey(const Key('travel_packing_tab_section')), findsNothing);

      // 2번째 '짐 싸기' 탭 전환 시에만 짐 싸기 체크리스트·직접 추가 UI 표시
      await tester.tap(find.byKey(const Key('travel_tab_packing')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('travel_packing_tab_section')), findsOneWidget);
      expect(find.byKey(const Key('travel_packing_direct_input')), findsOneWidget);

      // 상단 AppBar 보관함 아이콘(+ 개수 뱃지) 탭 시 지난 여행 보관함 바텀시트 오픈
      expect(find.byKey(const Key('travel_archive_appbar_button')), findsOneWidget);
      expect(find.byKey(const Key('travel_archive_appbar_badge')), findsOneWidget);
      await tester.tap(find.byKey(const Key('travel_archive_appbar_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('travel_archive_modal_sheet')), findsOneWidget);
      expect(find.text('지난 여행 보관함'), findsOneWidget);
      expect(find.text('경주 여행'), findsOneWidget);
    });
  });
}
