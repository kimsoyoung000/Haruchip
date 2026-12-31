import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/models/calendar_display_settings.dart';
import 'package:haruchip/features/calendar/models/calendar_event.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/calendar/screens/calendar_screen.dart';
import 'package:haruchip/features/calendar/screens/schedule_room_detail_screen.dart';
import 'package:haruchip/features/calendar/screens/schedule_room_list_screen.dart';
import 'package:haruchip/features/calendar/screens/settlement_screen.dart';
import 'package:haruchip/features/calendar/widgets/month_grid.dart';
import 'package:haruchip/features/calendar/widgets/room_card.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/categories/screens/category_detail_screen.dart';
import 'package:haruchip/features/categories/widgets/baby_profile_card_widget.dart';
import 'package:haruchip/features/friends/models/battle_tag_user.dart';
import 'package:haruchip/features/friends/providers/friend_system_provider.dart';
import 'package:haruchip/features/home/screens/dashboard_screen.dart';
import 'package:haruchip/features/settings/screens/profile_settings_screen.dart';

Future<List<String>> _auditWidget(
  WidgetTester tester, {
  required Size size,
  required double textScale,
  required Widget Function(ProviderContainer c) builder,
  void Function(ProviderContainer c)? setup,
}) async {
  final problems = <String>[];
  final oldOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    final msg = details.exceptionAsString().split('\n').first;
    final where =
        RegExp(r'lib/[^\s:]+\.dart:\d+').firstMatch(details.toString())?.group(0) ??
            '';
    problems.add('$msg ${where.isEmpty ? '' : '@ $where'}'.trim());
  };
  try {
    await tester.binding.setSurfaceSize(size);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    final c = ProviderContainer();
    setup?.call(c);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(textScale),
            ),
            child: builder(c),
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  } catch (e) {
    problems.add('예외: ${e.toString().split('\n').first}');
  } finally {
    FlutterError.onError = oldOnError;
  }
  return problems.toSet().toList();
}

void main() {
  testWidgets('풍부한 한글 데이터 + 360dp + 큰 글씨 UI 오버플로우 점검', (tester) async {
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.binding.setSurfaceSize(null);
    });

    final allProblems = <String>[];
    final devices = <(String, Size, double)>[
      ('360+1.3x', const Size(360, 780), 1.3),
      ('360+1.5x', const Size(360, 780), 1.5),
      ('320+1.0x', const Size(320, 640), 1.0),
    ];

    Future<void> runCase(
      String name,
      Widget Function(ProviderContainer c) builder, {
      void Function(ProviderContainer c)? setup,
    }) async {
      for (final (label, size, scale) in devices) {
        final errs = await _auditWidget(
          tester,
          size: size,
          textScale: scale,
          builder: builder,
          setup: setup,
        );
        for (final e in errs) {
          allProblems.add('[$name][$label] $e');
        }
      }
    }

    // 1. ProfileSettingsScreen (긴 닉네임 + 친구 요청 + 카테고리 요청)
    await runCase(
      'ProfileSettingsScreen',
      (_) => const ProfileSettingsScreen(),
      setup: (c) {
        final fs = c.read(friendSystemProvider.notifier);
        const longFriend = BattleTagUser(
          uid: 'u-long-1',
          nickname: '엄청긴닉네임을가진친구님',
          tag: '9876',
          avatarIcon: 'simple_bear',
        );
        fs.state = fs.state.copyWith(
          myProfile: fs.state.myProfile.copyWith(
            nickname: '아주긴한글닉네임테스트사용자',
          ),
          relationships: [
            FriendRelationship(
              id: 'fr-1',
              targetUser: longFriend,
              status: FriendStatus.incoming,
              createdAt: DateTime(2026, 12, 30),
            ),
            FriendRelationship(
              id: 'fr-2',
              targetUser: const BattleTagUser(
                uid: 'u-long-2',
                nickname: '보낸요청대기중인아주긴친구닉네임',
                tag: '4321',
                avatarIcon: 'simple_cat',
              ),
              status: FriendStatus.pending,
              createdAt: DateTime(2026, 12, 30),
            ),
          ],
          categoryShareRequests: [
            CategoryShareRequest(
              id: 'csr-1',
              categoryKey: 'travel',
              scope: CategoryShareScope.trip,
              targetTripId: 'trip-1',
              targetTripTitle: '제주도 3박 4일 가족 힐링 여행 일정표',
              roomId: 'travel_trip_1',
              fromUser: longFriend,
              toUser: fs.state.myProfile,
              direction: 'incoming',
              createdAt: DateTime(2026, 12, 30),
            ),
          ],
        );
      },
    );

    // 2. MonthGrid with longest Korean holidays (2028-04 국회의원선거일, 2026-05 부처님오신날)
    for (final month in [DateTime(2028, 4, 1), DateTime(2026, 5, 1)]) {
      await runCase(
        'MonthGrid-${month.year}-${month.month}',
        (_) => Scaffold(
          body: SizedBox(
            height: 420,
            child: MonthGrid(
              focusedMonth: month,
              selectedDate: DateTime(month.year, month.month, 12),
              hasEventOnDate: (_) => true,
              allEvents: [
                CalendarEvent(
                  id: 'ev-1',
                  title: '엄청나게 긴 다일 일정 제목 테스트입니다',
                  date: DateTime(month.year, month.month, 10),
                  endDate: DateTime(month.year, month.month, 14),
                  source: 'personal',
                  categoryKey: 'travel',
                  colorHex: '#3B82F6',
                ),
                CalendarEvent(
                  id: 'ev-2',
                  title: '오후 회의 및 저녁 식사 약속',
                  date: DateTime(month.year, month.month, 12),
                  time: '14:30',
                  source: 'personal',
                  categoryKey: 'plan',
                  colorHex: '#10B981',
                ),
              ],
              onDateSelected: (_) {},
              onPreviousMonth: () {},
              onNextMonth: () {},
              displaySettings: const CalendarDisplaySettings(
                showLunar: true,
                showTime: true,
                fontSize: CalendarFontSize.lg,
              ),
            ),
          ),
        ),
      );
    }

    // 3. BabyProfileCardWidget with long name & milestone
    await runCase(
      'BabyProfileCardWidget',
      (_) => Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: BabyProfileCardWidget(
            babyName: '우리사랑스러운첫째아기천사',
            birthDate: DateTime.now().subtract(const Duration(days: 80)),
          ),
        ),
      ),
    );

    // 4. RoomCard with long title, long tag, many members, pending invites
    final longRoom = ScheduleRoom(
      id: 'room-long',
      name: '대학교 동아리 동기들 연말 제주도 3박4일 여행 모임방',
      categoryTag: '친목 · 여행 · 정산',
      inviteCode: 'TEST1234',
      dates: const {},
      members: const [
        RoomMember(uid: 'm1', name: '김소영대표님', icon: 'simple_bear', colorHex: '#F9A8D4', isHost: true),
        RoomMember(uid: 'm2', name: '이소은언니님', icon: 'simple_cat', colorHex: '#93C5FD'),
        RoomMember(uid: 'm3', name: '박철수친구님', icon: 'simple_dog', colorHex: '#86EFAC'),
      ],
      pendingInvites: [
        SentRoomInvite(
          uid: 'm4',
          nickname: '매우긴닉네임을가진대기중인친구',
          tag: '1234',
          invitedAt: DateTime(2026, 12, 30),
        ),
      ],
      notices: [
        RoomNotice(
          id: 'n1',
          authorUid: 'm1',
          authorName: '김소영대표님',
          authorIcon: 'simple_bear',
          content: '이번 주 토요일 오전 10시까지 김포공항 국내선 2층 출발장에서 모여요!',
          createdAt: DateTime(2026, 12, 30),
          isPinned: true,
        ),
      ],
    );

    await runCase(
      'RoomCard',
      (_) => Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: RoomCard(room: longRoom, onTap: () {}, onCancelPendingInvite: (_) {}),
        ),
      ),
    );

    // 5. ScheduleRoomListScreen & Detail & Settlement with rich room data
    await runCase(
      'ScheduleRoomListScreen-Rich',
      (_) => const ScheduleRoomListScreen(),
      setup: (c) {
        c.read(scheduleRoomsProvider.notifier).state = [longRoom];
        c.read(pendingRoomInvitationsProvider.notifier).state = [
          RoomInvitation(
            id: 'inv-1',
            roomId: 'room-x',
            roomName: '주말 등산 및 맛집 탐방 동호회 정모',
            categoryTag: '운동/동호회',
            inviterName: '엄청긴닉네임초대자님',
            createdAt: DateTime(2026, 12, 30),
          ),
        ];
      },
    );

    await runCase(
      'ScheduleRoomDetailScreen-Rich',
      (_) => const ScheduleRoomDetailScreen(roomId: 'room-long'),
      setup: (c) {
        c.read(scheduleRoomsProvider.notifier).state = [longRoom];
      },
    );

    await runCase(
      'SettlementScreen-Rich',
      (_) => const SettlementScreen(roomId: 'room-long'),
      setup: (c) {
        c.read(scheduleRoomsProvider.notifier).state = [longRoom];
      },
    );

    // 6. CategoryDetailScreen with very long category name
    await runCase(
      'CategoryDetailScreen-LongName',
      (c) {
        final cat = c.read(categoryListProvider).first;
        return CategoryDetailScreen(category: cat);
      },
      setup: (c) {
        final n = c.read(categoryListProvider.notifier);
        final cat = n.addCategory(
          categoryKey: 'custom',
          name: '아주길고긴한글카테고리이름테스트용입니다',
          emoji: 'simple_star',
          colorHex: '#4F46E5',
        );
        n.updateCategory(cat.copyWith(metadata: const {'isInitialized': true}));
      },
    );

    // 7. Dashboard & Calendar with long names
    await runCase(
      'DashboardScreen-LongName',
      (_) => const DashboardScreen(),
      setup: (c) {
        final n = c.read(categoryListProvider.notifier);
        for (final pair in [
          ('couple', '우리들의아주긴커플기념일카테고리'),
          ('exam', '2027년국가공인자격증합격대비시험'),
          ('travel', '유럽배낭여행및제주도힐링가족여행'),
          ('military', '육군병장만기전역카운트다운일정'),
          ('wedding', '우리들의완벽한결혼준비체크리스트'),
        ]) {
          final cat = n.addCategory(
            categoryKey: pair.$1,
            name: pair.$2,
            emoji: 'simple_heart',
            colorHex: '#4F46E5',
          );
          n.updateCategory(cat.copyWith(metadata: const {'isInitialized': true}));
        }
      },
    );

    await runCase(
      'CalendarScreen-Rich',
      (_) => const CalendarScreen(),
    );

    for (final p in allProblems) {
      // ignore: avoid_print
      print('AUDIT_OVERFLOW| $p');
    }
    expect(allProblems, isEmpty, reason: '오버플로우/에러 ${allProblems.length}건 발견');
  });
}
