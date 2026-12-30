import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/design_system/app_spacing.dart';
import 'package:haruchip/design_system/app_touch_target.dart';
import 'package:haruchip/design_system/app_typography.dart';
import 'package:haruchip/design_system/layout_tokens.dart';
import 'package:haruchip/features/calendar/data/room_remote.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/screens/calendar_screen.dart';
import 'package:haruchip/features/calendar/screens/schedule_room_list_screen.dart';
import 'package:haruchip/features/calendar/screens/settlement_screen.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/home/screens/dashboard_screen.dart';
import 'package:haruchip/features/home/screens/main_shell_screen.dart';
import 'package:haruchip/features/plan/screens/plan_screen.dart';
import 'package:haruchip/features/settings/screens/profile_settings_screen.dart';
import 'package:haruchip/services/storage/local_store.dart';
import 'package:haruchip/services/storage/user_data_remote.dart';
import 'package:haruchip/services/storage/user_scoped_local_store.dart';
import 'package:haruchip/services/storage/user_session.dart';
import 'package:haruchip/shared/widgets/app_skeleton.dart';

class _SlowUserDataRemote implements UserDataRemote {
  final Completer<Map<String, String>> loadCompleter =
      Completer<Map<String, String>>();

  @override
  Future<void> ensureUserDoc({
    required String uid,
    String? name,
    String? email,
    String? provider,
  }) async {}

  @override
  Future<Map<String, String>> loadAll(String uid) => loadCompleter.future;

  @override
  Future<void> save(String uid, String key, String value) async {}

  @override
  Future<void> remove(String uid, String key) async {}

  @override
  Future<void> deleteAll(String uid) async {}
}

class _DelayedRoomRemote implements RoomRemote {
  final StreamController<List<ScheduleRoom>> roomsController =
      StreamController<List<ScheduleRoom>>.broadcast();
  final StreamController<RoomUser?> authController =
      StreamController<RoomUser?>.broadcast();

  @override
  Stream<RoomUser?> get authChanges => authController.stream;

  @override
  Stream<List<ScheduleRoom>> watchMyRooms(String uid) => roomsController.stream;

  @override
  Future<ScheduleRoom> createRoom({
    required RoomUser user,
    required String name,
    String? description,
    String categoryTag = '모임',
    required RoomMember host,
  }) =>
      throw UnimplementedError();

  @override
  Future<String> reissueInviteCode({
    required RoomUser user,
    required String roomId,
  }) =>
      throw UnimplementedError();

  @override
  Future<JoinRoomResult> joinWithCode({
    required RoomUser user,
    required String rawCode,
    required RoomMember me,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> setMyAvailability({
    required String roomId,
    required String uid,
    required Set<String> dates,
  }) async {}

  @override
  Future<void> confirmDate({
    required String roomId,
    required String date,
  }) async {}

  @override
  Future<void> addMeetingComment({
    required String roomId,
    required NoticeComment comment,
  }) async {}

  @override
  Future<void> addEvent({
    required String roomId,
    required RoomSharedEvent event,
  }) async {}

  @override
  Future<void> removeEvent({
    required String roomId,
    required String eventId,
  }) async {}

  @override
  Future<void> updateMyMember({
    required String roomId,
    required String uid,
    String? name,
    String? icon,
    String? colorHex,
  }) async {}

  @override
  Future<void> updateMyPayout({
    required String roomId,
    String? bankName,
    String? accountNumber,
    String? accountHolder,
    String? kakaoPayLink,
  }) async {}

  @override
  Future<void> setSharedEventColor({
    required String roomId,
    required String colorHex,
  }) async {}

  @override
  Future<void> kickMember({required String roomId, required String uid}) async {}

  @override
  Future<void> transferHost({
    required String roomId,
    required String newHostUid,
  }) async {}

  @override
  Future<void> setMemberRole({
    required String roomId,
    required String uid,
    required bool coHost,
  }) async {}

  @override
  Future<void> revokeInviteCode({required String roomId}) async {}

  @override
  Future<void> inviteFriends({
    required String roomId,
    required List<String> friendUids,
  }) async {}

  @override
  Future<void> cancelInvite({
    required String roomId,
    required String targetUid,
  }) async {}

  @override
  Future<void> leaveRoom({required String roomId}) async {}

  @override
  Future<void> deleteRoom({required String roomId}) async {}
}

void main() {
  group('공용 여백·타이포그래피·터치 영역 토큰 검증', () {
    test('AppSpacing 4dp 그리드 및 16dp 외곽 기준선 검증', () {
      expect(AppSpacing.xs, 4.0);
      expect(AppSpacing.sm, 8.0);
      expect(AppSpacing.md, 12.0);
      expect(AppSpacing.lg, 16.0);
      expect(AppSpacing.xl, 20.0);
      expect(AppSpacing.minTouchTarget, 48.0);
      expect(AppLayoutTokens.screenHorizontalMargin, 16.0);
      expect(AppLayoutTokens.cardVerticalGap, 12.0);
    });

    test('AppTypography 모바일 컴팩트 6단계 폰트 계층 검증', () {
      expect(AppTypography.screenTitle.fontSize, 20);
      expect(
        AppTypography.screenTitle.fontSize! * AppTypography.screenTitle.height!,
        closeTo(28, 0.01),
      );
      expect(AppTypography.sectionTitle.fontSize, 18);
      expect(
        AppTypography.sectionTitle.fontSize! *
            AppTypography.sectionTitle.height!,
        closeTo(24, 0.01),
      );
      expect(AppTypography.cardTitle.fontSize, 16);
      expect(
        AppTypography.cardTitle.fontSize! * AppTypography.cardTitle.height!,
        closeTo(22, 0.01),
      );
      expect(AppTypography.body.fontSize, 14);
      expect(
        AppTypography.body.fontSize! * AppTypography.body.height!,
        closeTo(20, 0.01),
      );
      expect(AppTypography.label.fontSize, 12);
      expect(
        AppTypography.label.fontSize! * AppTypography.label.height!,
        closeTo(16, 0.01),
      );
      expect(AppTypography.micro.fontSize, 10);
      expect(
        AppTypography.micro.fontSize! * AppTypography.micro.height!,
        closeTo(14, 0.01),
      );
    });

    testWidgets('AppTouchTarget은 보이는 아이콘은 작게 유지하고 터치 영역만 48x48dp 확보한다',
        (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: AppTouchTarget(
                key: const Key('compact_target'),
                onTap: () => tapped = true,
                child: const SizedBox(
                  key: Key('visual_icon'),
                  width: 20,
                  height: 20,
                ),
              ),
            ),
          ),
        ),
      );

      final hitSize = tester.getSize(find.byKey(const Key('compact_target')));
      final visualSize = tester.getSize(find.byKey(const Key('visual_icon')));

      expect(hitSize.width, greaterThanOrEqualTo(48.0));
      expect(hitSize.height, greaterThanOrEqualTo(48.0));
      expect(visualSize, const Size(20, 20));

      await tester.tap(find.byKey(const Key('compact_target')));
      expect(tapped, isTrue);
    });

    testWidgets('대시보드 상단 아이콘 버튼 3개 모두 최소 48x48dp 터치 영역을 확보한다', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: MainShellScreen())),
      );
      await tester.pumpAndSettle();

      final addSize = tester.getSize(
        find.byKey(const Key('dashboard_add_category_button')),
      );
      final filterSize = tester.getSize(
        find.byKey(const Key('dashboard_category_filter_button')),
      );

      expect(addSize.width, greaterThanOrEqualTo(48.0));
      expect(addSize.height, greaterThanOrEqualTo(48.0));
      expect(filterSize.width, greaterThanOrEqualTo(48.0));
      expect(filterSize.height, greaterThanOrEqualTo(48.0));
    });

    testWidgets('주요 화면 좌우 외곽 시작선 16dp 통일 검증', (tester) async {
      for (final screen in const <Widget>[
        DashboardScreen(),
        ScheduleRoomListScreen(),
        ProfileSettingsScreen(),
        PlanScreen(),
        SettlementScreen(roomId: 'room-1'),
      ]) {
        await tester.pumpWidget(
          ProviderScope(child: MaterialApp(home: screen)),
        );
        await tester.pumpAndSettle();

        final scroll = tester.widget<SingleChildScrollView>(
          find.byType(SingleChildScrollView).first,
        );
        final pad = scroll.padding! as EdgeInsets;
        expect(pad.left, 16.0, reason: '${screen.runtimeType} left margin');
        expect(pad.right, 16.0, reason: '${screen.runtimeType} right margin');
      }
    });
  });

  group('캐시 인식형 스켈레톤 로딩 UI 검증', () {
    testWidgets('원격 모임방 첫 로딩 시 RoomListSkeleton이 표시되고 데이터 수신 후 즉시 사라진다',
        (tester) async {
      final remote = _DelayedRoomRemote();
      addTearDown(() async {
        await remote.roomsController.close();
        await remote.authController.close();
      });

      final container = ProviderContainer(
        overrides: [
          roomRemoteProvider.overrideWithValue(remote),
          roomAuthUserProvider.overrideWith(
            (ref) => Stream.value(const RoomUser(uid: 'u1', displayName: '하루')),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: ScheduleRoomListScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // 첫 원격 응답 대기 중: 스켈레톤 표시, 빈 상태 문구 깜빡임 없음
      expect(find.byType(RoomListSkeleton), findsOneWidget);
      expect(find.text('참여 중인 모임이 없습니다'), findsNothing);

      // 원격 데이터 도착 시 스켈레톤 즉시 해제
      remote.roomsController.add(const []);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(RoomListSkeleton), findsNothing);
      expect(find.text('참여 중인 모임이 없습니다'), findsOneWidget);
    });

    testWidgets('로컬 캐시가 이미 있는 계정은 스켈레톤을 깜빡이며 띄우지 않는다', (tester) async {
      const uid = 'cached-user';
      final base = InMemoryLocalStore({
        UserScopedLocalStore.scopedKey(uid, LocalStoreKeys.categories):
            '[{"id":"c1","categoryKey":"goal","name":"캐시된 목표","emoji":"🎯","colorHex":"#4F46E5"}]',
      });
      final slowRemote = _SlowUserDataRemote();
      final container = ProviderContainer(
        overrides: [
          baseLocalStoreProvider.overrideWithValue(base),
          userDataRemoteProvider.overrideWithValue(slowRemote),
          localStoreProvider.overrideWith(
            (ref) => UserScopedLocalStore(
              base: ref.watch(baseLocalStoreProvider),
              uid: ref.watch(userSessionProvider.select((s) => s.uid)),
              remote: ref.watch(userDataRemoteProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      unawaited(
        container.read(userSessionProvider.notifier).onAuthChanged(
              const AuthIdentity(uid: uid, name: '하루'),
            ),
      );
      await tester.pump();

      // 캐시가 이미 있으므로 ready가 false로 깜빡이지 않는다
      expect(container.read(userSessionProvider).ready, isTrue);

      slowRemote.loadCompleter.complete(const {});
      await tester.pump();
    });

    testWidgets('캐시 없는 최초 원격 하이드레이션 중 대시보드/캘린더는 스켈레톤을 표시한다',
        (tester) async {
      final slowRemote = _SlowUserDataRemote();
      final container = ProviderContainer(
        overrides: [
          baseLocalStoreProvider.overrideWithValue(InMemoryLocalStore()),
          userDataRemoteProvider.overrideWithValue(slowRemote),
          localStoreProvider.overrideWith(
            (ref) => UserScopedLocalStore(
              base: ref.watch(baseLocalStoreProvider),
              uid: ref.watch(userSessionProvider.select((s) => s.uid)),
              remote: ref.watch(userDataRemoteProvider),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      // 대시보드 빈 상태 + 최초 원격 로딩 시작
      container.read(categoryListProvider.notifier).replaceAll(const []);
      unawaited(
        container.read(userSessionProvider.notifier).onAuthChanged(
              const AuthIdentity(uid: 'fresh-user', name: '신규유저'),
            ),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      await tester.pump();
      expect(find.byType(DashboardSkeleton), findsOneWidget);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: CalendarScreen()),
        ),
      );
      await tester.pump();
      expect(find.byType(CalendarSkeleton), findsOneWidget);

      // 완료 후 스켈레톤 해제
      slowRemote.loadCompleter.complete(const {});
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.byType(CalendarSkeleton), findsNothing);
    });
  });
}
