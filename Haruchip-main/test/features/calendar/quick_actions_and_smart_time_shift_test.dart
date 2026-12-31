import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/logic/calendar_event_actions.dart';
import 'package:haruchip/features/calendar/logic/smart_time_shift.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/calendar_provider.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/calendar/screens/calendar_screen.dart';
import 'package:haruchip/features/calendar/screens/schedule_room_detail_screen.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/shared/widgets/common_date_time_picker.dart';
import 'package:haruchip/features/trash/providers/trash_provider.dart';
import 'package:haruchip/features/widgets/providers/home_widget_provider.dart';

void main() {
  group('소요 시간 자동 유지 (스마트 시간 시프트)', () {
    test('09:00 ~ 13:00 (4시간) 일정의 시작을 10:00으로 바꾸면 종료도 14:00으로 자동 시프트', () {
      final result = shiftEndKeepingDuration(
        previousStart: DateTime(2026, 12, 16, 9, 0),
        newStart: DateTime(2026, 12, 16, 10, 0),
        previousEnd: DateTime(2026, 12, 16, 13, 0),
        isAllDay: false,
      );

      expect(result.shifted, isTrue);
      expect(result.start, DateTime(2026, 12, 16, 10, 0));
      expect(result.end, DateTime(2026, 12, 16, 14, 0));
      expect(result.crossedMidnight, isFalse);
    });

    test('22:00 시작 + 4시간 자정 넘김: allowNextDay=true면 다음 날 02:00, false면 23:59 클램핑', () {
      final rollover = shiftEndKeepingDuration(
        previousStart: DateTime(2026, 12, 16, 9, 0),
        newStart: DateTime(2026, 12, 16, 22, 0),
        previousEnd: DateTime(2026, 12, 16, 13, 0),
        isAllDay: false,
        allowNextDay: true,
      );
      expect(rollover.end, DateTime(2026, 12, 17, 2, 0));
      expect(rollover.crossedMidnight, isTrue);
      expect(rollover.clampedToEndOfDay, isFalse);

      final clamped = shiftEndKeepingDuration(
        previousStart: DateTime(2026, 12, 16, 9, 0),
        newStart: DateTime(2026, 12, 16, 22, 0),
        previousEnd: DateTime(2026, 12, 16, 13, 0),
        isAllDay: false,
        allowNextDay: false,
      );
      expect(clamped.end, DateTime(2026, 12, 16, 23, 59));
      expect(clamped.crossedMidnight, isTrue);
      expect(clamped.clampedToEndOfDay, isTrue);
    });

    test('종일 일정은 시간 시프트를 적용하지 않고, 역전 범위 검증은 종료 < 시작을 차단한다', () {
      final allDay = shiftEndKeepingDuration(
        previousStart: DateTime(2026, 12, 16),
        newStart: DateTime(2026, 12, 17),
        previousEnd: DateTime(2026, 12, 19),
        isAllDay: true,
      );
      expect(allDay.shifted, isFalse);
      expect(allDay.end, DateTime(2026, 12, 19));

      expect(
        isValidScheduleTimeRange(
          start: DateTime(2026, 12, 16, 14, 0),
          end: DateTime(2026, 12, 16, 13, 0),
          isAllDay: false,
        ),
        isFalse,
      );
      expect(
        isValidScheduleTimeRange(
          start: DateTime(2026, 12, 16, 14, 0),
          end: DateTime(2026, 12, 16, 15, 0),
          isAllDay: false,
        ),
        isTrue,
      );
    });

    testWidgets('CommonDateTimePicker: 시작 시간을 09:00 -> 10:00으로 바꾸면 13:00 종료가 14:00으로 따라 이동한다',
        (tester) async {
      DateTime? latestStart;
      DateTime? latestEnd;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CommonDateTimePicker(
                initialStartDate: DateTime(2026, 12, 16, 9, 0),
                initialEndDate: DateTime(2026, 12, 16, 13, 0),
                isAllDay: false,
                hasEndDate: true,
                onDateTimeChanged: (s, e, _) {
                  latestStart = s;
                  latestEnd = e;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('오전 9:00'), findsOneWidget);
      expect(find.text('오후 1:00'), findsOneWidget);

      // 시작 시간 휠 오픈 -> 9시에서 10시로 이동
      await tester.tap(find.text('오전 9:00'));
      await tester.pumpAndSettle();

      final hourPicker = find.byType(CupertinoPicker).at(1);
      await tester.drag(hourPicker, const Offset(0, -38));
      await tester.pumpAndSettle();

      expect(latestStart, DateTime(2026, 12, 16, 10, 0));
      expect(latestEnd, DateTime(2026, 12, 16, 14, 0));
      expect(find.text('오후 2:00'), findsOneWidget);
    });
  });

  group('개인 캘린더 꾹 누르기(Long Press) 퀵 액션 (이동/다중 복사/복제/연결 삭제)', () {
    testWidgets('개인 캘린더 일정 꾹 누르기 -> 복제·이동·다중 날짜 복사(중복 방지)·연결 삭제가 정상 동작한다',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final targetDate = DateTime(2026, 12, 16);
      final plan = PlanItem(
        id: 'plan-volunteer-1',
        title: '이주아 봉사',
        date: targetDate,
        categoryKey: 'plan',
        categoryInstanceId: 'cat-plan-1',
        deadlineTime: const TimeOfDay(hour: 9, minute: 0),
        endDeadlineTime: const TimeOfDay(hour: 13, minute: 0),
        isAllDay: false,
      );
      container.read(planListProvider.notifier).replaceAll([plan]);
      container.read(calendarSelectionProvider.notifier).focusDate(targetDate);
      await container.read(homeWidgetSettingsProvider.notifier).selectPlan(plan.id);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: CalendarScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // 1) 일간 리스트 항목 꾹 누르기 -> 퀵 액션 시트 오픈
      await tester.longPress(find.text('이주아 봉사').last);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('event_quick_action_summary_card')), findsOneWidget);
      expect(find.text('이동'), findsOneWidget);
      expect(find.text('복사'), findsOneWidget);
      expect(find.text('복제'), findsOneWidget);
      expect(find.text('삭제'), findsOneWidget);

      // 2) 복제: 같은 날짜에 즉시 1개 추가
      await tester.tap(find.byKey(const Key('quick_action_duplicate')));
      await tester.pumpAndSettle();
      expect(
        container.read(planListProvider).where((p) => p.title == '이주아 봉사').length,
        2,
      );

      // 3) 다중 날짜 복사: 12월 16일(이미 존재=중복 제외), 12월 22일, 12월 23일 선택 -> 2개만 생성
      await tester.longPress(find.text('이주아 봉사').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('quick_action_copy')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('multi_date_cell_2026-12-16')));
      await tester.tap(find.byKey(const Key('multi_date_cell_2026-12-22')));
      await tester.tap(find.byKey(const Key('multi_date_cell_2026-12-23')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('multi_date_picker_confirm_btn')));
      await tester.pumpAndSettle();

      final afterCopy = container
          .read(planListProvider)
          .where((p) => p.title == '이주아 봉사')
          .toList();
      expect(afterCopy.length, 4); // 기존 2 + 신규 2 (12/16 중복은 스킵)
      expect(afterCopy.any((p) => p.date == DateTime(2026, 12, 22)), isTrue);
      expect(afterCopy.any((p) => p.date == DateTime(2026, 12, 23)), isTrue);

      // 4) 이동: 12월 18일로 이동
      await tester.longPress(find.text('이주아 봉사').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('quick_action_move')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('multi_date_cell_2026-12-18')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('multi_date_picker_confirm_btn')));
      await tester.pumpAndSettle();

      expect(
        container.read(planListProvider).any((p) => p.date == DateTime(2026, 12, 18)),
        isTrue,
      );

      // 5) 삭제: 연결 카테고리 안내 문구 노출 + 휴지통 이동 + 홈 위젯 고정 해제 확인
      // 12월 18일로 이동된 항목을 고정한 뒤 삭제하면 해당 고정도 함께 해제되어야 한다.
      final movedItem = container
          .read(planListProvider)
          .firstWhere((p) => p.date == DateTime(2026, 12, 18));
      await container
          .read(homeWidgetSettingsProvider.notifier)
          .selectPlan(movedItem.id);
      container
          .read(calendarSelectionProvider.notifier)
          .focusDate(DateTime(2026, 12, 18));
      await tester.pumpAndSettle();

      await tester.longPress(find.text('이주아 봉사').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('quick_action_delete')));
      await tester.pumpAndSettle();

      expect(find.textContaining('연결된 카테고리/캘린더에서도 함께 삭제됩니다'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm_quick_delete_event_btn')));
      await tester.pumpAndSettle();

      expect(
        container.read(trashBinProvider).any((t) => t.originalTitle == '이주아 봉사'),
        isTrue,
      );
      expect(container.read(homeWidgetSettingsProvider).planId, isNull);
      // HomeWidgetSyncService 3초 타임아웃 타이머 정리
      await tester.pump(const Duration(seconds: 4));
    });
  });

  group('모임(공유방) 캘린더 꾹 누르기 퀵 액션 및 권한 제어', () {
    test('canModifyRoomEvent 권한 판별: 작성자/방장/부방장만 true, 일반 타 멤버는 false', () {
      final ev = RoomSharedEvent(
        id: 'ev-1',
        roomId: 'room-1',
        title: '팀 저녁',
        authorUid: 'host-1',
        date: DateTime(2026, 12, 16),
        time: '19:00',
      );
      const host = RoomMember(uid: 'host-1', name: '방장', icon: '👑', isHost: true);
      const coHost = RoomMember(uid: 'sub-1', name: '부방장', icon: '⭐', isCoHost: true);
      const other = RoomMember(uid: 'mem-2', name: '일반멤버', icon: '🙂');

      expect(canModifyRoomEvent(ev, host), isTrue);
      expect(canModifyRoomEvent(ev, coHost), isTrue);
      expect(canModifyRoomEvent(ev, other), isFalse);
    });

    testWidgets('권한 없는 모임방 멤버는 이동/삭제가 제한되고 복사/복제는 본인 권한으로 동작한다',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final today = DateTime.now();
      final todayOnly = DateTime(today.year, today.month, today.day);
      final roomEvent = RoomSharedEvent(
        id: 'ev-host-only',
        roomId: 'room-perm',
        title: '방장 등록 모임',
        authorUid: 'host-uid',
        date: todayOnly,
        time: '18:00',
        isAllDay: false,
      );
      final testRoom = ScheduleRoom(
        id: 'room-perm',
        name: '권한 테스트 방',
        inviteCode: 'HC-PERM1',
        members: const [
          RoomMember(uid: 'host-uid', name: '방장', icon: '👑', isHost: true),
          RoomMember(uid: '하루', name: '하루', icon: '🙂', isHost: false, isCoHost: false),
        ],
        dates: const {},
        events: [roomEvent],
      );

      final container = ProviderContainer(
        overrides: [
          scheduleRoomsProvider.overrideWith(() => _FixedRoomsNotifier([testRoom])),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: ScheduleRoomDetailScreen(roomId: 'room-perm'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 타인(방장)이 작성한 일정 꾹 누르기
      await tester.longPress(find.byKey(const Key('room_event_tile_ev-host-only')));
      await tester.pumpAndSettle();

      expect(find.text('작성자 또는 방장·부방장만 이동할 수 있어요.'), findsOneWidget);
      expect(find.text('작성자 또는 방장·부방장만 삭제할 수 있어요.'), findsOneWidget);

      // 삭제를 눌러도 권한 차단되어 일정이 삭제되지 않는다
      await tester.tap(find.byKey(const Key('quick_action_delete')));
      await tester.pumpAndSettle();
      expect(
        container.read(scheduleRoomsProvider).first.events.length,
        1,
      );

      // 복제는 본인 권한으로 즉시 생성 가능
      await tester.tap(find.byKey(const Key('quick_action_duplicate')));
      await tester.pumpAndSettle();

      final events = container.read(scheduleRoomsProvider).first.events;
      expect(events.length, 2);
      expect(events.any((e) => e.authorUid == '하루' && e.title == '방장 등록 모임'), isTrue);
    });
  });
}

class _FixedRoomsNotifier extends ScheduleRoomListNotifier {
  _FixedRoomsNotifier(this._initial);
  final List<ScheduleRoom> _initial;

  @override
  List<ScheduleRoom> build() => _initial;
}
