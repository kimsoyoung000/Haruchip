import 'dart:async';
import '../../../core/sample_data.dart';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/input_sanitizer.dart';
import '../../../services/api/haruchip_api.dart';
import '../../../services/storage/local_store.dart';
import '../../categories/providers/category_provider.dart';
import '../../friends/models/battle_tag_user.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../widgets/providers/home_widget_provider.dart';
import '../data/calendar_mock_data.dart';
import '../data/room_remote.dart';
import '../models/schedule_room.dart';

/// 받은 모임 초대 목록 (100% 친구 초대 수락 방식)
final pendingRoomInvitationsProvider =
    StateProvider<List<RoomInvitation>>((ref) => const []);

/// 내 고유 사용자 ID 코드 (로그인 시 자동 발급되는 영문+숫자 프로필 코드)
final myUserCodeProvider = Provider<String>((ref) => 'HC-7X9B2K');

/// 현재 사용자 기본 프로필 정보
class CurrentUserProfile {
  const CurrentUserProfile({
    required this.uid,
    required this.name,
    required this.icon,
    required this.colorHex,
  });

  final String uid;
  final String name;
  final String icon;
  final String colorHex;
}

/// 로그인돼 있으면 하루칩 계정 uid + friendSystemProvider 최신 닉네임/아바타를 실시간 반영
final currentUserProfileProvider = Provider<CurrentUserProfile>((ref) {
  final user = ref.watch(roomAuthUserProvider).valueOrNull;
  final myBattleProfile = ref.watch(
    friendSystemProvider.select((s) => s.myProfile),
  );
  if (user != null) {
    return CurrentUserProfile(
      uid: user.uid,
      name: myBattleProfile.nickname.isNotEmpty
          ? myBattleProfile.nickname
          : user.displayName,
      icon: myBattleProfile.avatarIcon,
      colorHex: '#DFE7FD',
    );
  }
  return CurrentUserProfile(
    uid: '하루',
    name: myBattleProfile.nickname.isNotEmpty
        ? myBattleProfile.nickname
        : '하루',
    icon: myBattleProfile.avatarIcon,
    colorHex: '#DFE7FD',
  );
});

/// 원격 모임방 첫 스냅샷을 수신한 사용자 uid (스켈레톤 깜빡임 방지용)
final _roomsLoadedUidProvider = StateProvider<String?>((ref) => null);

/// 모임방 초기 원격 로딩 여부.
///
/// - 로컬/목업 모드([roomRemoteProvider] == null)에서는 즉시 false
/// - 이미 캐시된 모임 목록이 1개 이상 있으면 스켈레톤을 띄우지 않고 false
final scheduleRoomsLoadingProvider = Provider<bool>((ref) {
  final remote = ref.watch(roomRemoteProvider);
  if (remote == null) return false;
  final authAsync = ref.watch(roomAuthUserProvider);
  if (authAsync.isLoading) return true;
  final user = authAsync.valueOrNull;
  if (user == null) return false;
  final rooms = ref.watch(scheduleRoomsProvider);
  if (rooms.isNotEmpty) return false;
  return ref.watch(_roomsLoadedUidProvider) != user.uid;
});

/// 모임(Room) 그룹 목록 및 실시간 상태 관리 Notifier
///
/// 서버 미저장 영역인 공지(`notices`)·투표(`votes`)·정산(`rounds`, `settlementHistory`,
/// `payments`, `settlementConfirmedAt`)을 고유 `roomId` 단위 키
/// (`haruchip.room.extras.v1.<roomId>`)로 `localStoreProvider`에 영속 저장·복원한다.
class ScheduleRoomListNotifier extends Notifier<List<ScheduleRoom>> {
  /// 서버 동기화가 켜져 있고(앱) 로그인돼 있으면 내 방들을 주기적으로 불러온다.
  /// 그 외(테스트·로그인 전)에는 기존처럼 목업 데이터에 로컬 저장 공지·투표·정산을 복원해 동작한다.
  @override
  List<ScheduleRoom> build() {
    final store = ref.watch(localStoreProvider);
    final remote = ref.watch(roomRemoteProvider);

    if (remote == null) {
      final persistedRooms = readJsonList<ScheduleRoom>(
        store,
        LocalStoreKeys.localScheduleRooms,
        ScheduleRoom.fromJson,
      );
      final baseRooms = persistedRooms ?? (showSampleData ? mockScheduleRooms : const <ScheduleRoom>[]);
      return [
        for (final room in baseRooms) _mergePersistedExtras(store, room),
      ];
    }
    final user = ref.watch(roomAuthUserProvider).valueOrNull;
    if (user == null) {
      var disposed = false;
      ref.onDispose(() => disposed = true);
      Future.microtask(() {
        if (!disposed && ref.read(pendingRoomInvitationsProvider).isNotEmpty) {
          ref.read(pendingRoomInvitationsProvider.notifier).state = const [];
        }
      });
      return const [];
    }

    var disposed = false;
    ref.onDispose(() => disposed = true);

    final sub = remote.watchMyRooms(user.uid).listen(
      (remoteRooms) {
        if (!disposed) {
          ref.read(_roomsLoadedUidProvider.notifier).state = user.uid;
        }
        state = [for (final r in remoteRooms) _keepLocalOnly(r, store)];
        // 이미 합류한 모임방의 초대가 '받은 모임 초대' 목록에 남아있으면 자동 정리
        if (!disposed) {
          final joinedIds = {for (final r in remoteRooms) r.id};
          final currentInvites = ref.read(pendingRoomInvitationsProvider);
          final filtered =
              currentInvites.where((i) => !joinedIds.contains(i.roomId)).toList();
          if (filtered.length != currentInvites.length) {
            ref.read(pendingRoomInvitationsProvider.notifier).state = filtered;
          }
        }
      },
      onError: (Object e) {
        if (!disposed) {
          ref.read(_roomsLoadedUidProvider.notifier).state = user.uid;
        }
        // 앱 시작·위젯 진입·백그라운드 복귀 직후 자동 폴링 실패는 일시적 네트워크 지연일 수 있으므로
        // 사용자에게 반복 스낵바를 띄우지 않고 조용히 기록한 뒤 다음 주기에 자동 재시도한다.
        developer.log(
          'background room poll skipped: $e',
          name: 'Haruchip.RoomStore',
        );
      },
    );
    ref.onDispose(sub.cancel);

    // 친구로부터 받은 모임 초대 주기 폴링 (12초 주기 + 초기 1회 즉시 조회)
    Timer? invitePollTimer;
    if (remote is ApiRoomRemote) {
      Future.microtask(() {
        if (!disposed) unawaited(refreshReceivedRoomInvitations());
      });
      invitePollTimer = Timer.periodic(const Duration(seconds: 12), (_) {
        if (!disposed) unawaited(refreshReceivedRoomInvitations());
      });
      ref.onDispose(() => invitePollTimer?.cancel());
    }
    return const [];
  }

  /// 공지·투표·정산 및 수락 대기 중 보낸 모임 요청은 메모리 상태 또는 `localStoreProvider`의
  /// `roomId`별 저장 값을 우선 복원한다 (이미 멤버로 합류된 uid는 대기 목록에서 자동 제거).
  ScheduleRoom _keepLocalOnly(ScheduleRoom remoteRoom, LocalStore store) {
    final memberUids = remoteRoom.members.map((m) => m.uid).toSet();
    final local = state.where((r) => r.id == remoteRoom.id);
    if (local.isNotEmpty) {
      final l = local.first;
      final mergedPending = <String, SentRoomInvite>{
        for (final p in l.pendingInvites)
          if (!memberUids.contains(p.uid)) p.uid: p,
        for (final p in remoteRoom.pendingInvites)
          if (!memberUids.contains(p.uid)) p.uid: p,
      }.values.toList();
      return remoteRoom.copyWith(
        notices: l.notices,
        votes: l.votes,
        rounds: l.rounds,
        settlementHistory: l.settlementHistory,
        payments: l.payments,
        settlementConfirmedAt: l.settlementConfirmedAt,
        pendingInvites: mergedPending,
      );
    }
    return _mergePersistedExtras(store, remoteRoom);
  }

  /// 특정 `roomId`의 공지·투표·정산 로컬 JSON을 안전하게 읽어 방 객체에 병합한다.
  /// 저장된 JSON이 비어 있거나 손상되었을 경우 크래시 없이 기존/기본값을 유지한다.
  ScheduleRoom _mergePersistedExtras(LocalStore store, ScheduleRoom room) {
    final key = LocalStoreKeys.roomExtrasForRoom(room.id);
    final raw = store.readString(key);
    if (raw == null || raw.trim().isEmpty) return room;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return room;
      final map = Map<String, dynamic>.from(decoded);

      List<T> parseList<T>(
        Object? rawList,
        T Function(Map<String, dynamic>) fromJson,
      ) {
        if (rawList is! List) return <T>[];
        final out = <T>[];
        for (final entry in rawList) {
          if (entry is! Map) continue;
          try {
            out.add(fromJson(Map<String, dynamic>.from(entry)));
          } catch (e) {
            developer.log(
              'skip corrupt room extra item in $key: $e',
              name: 'Haruchip.RoomStore',
            );
          }
        }
        return out;
      }

      final notices = map.containsKey('notices')
          ? parseList<RoomNotice>(map['notices'], RoomNotice.fromJson)
          : room.notices;
      final votes = map.containsKey('votes')
          ? parseList<RoomVote>(map['votes'], RoomVote.fromJson)
          : room.votes;
      final rounds = map.containsKey('rounds')
          ? parseList<SettlementRound>(map['rounds'], SettlementRound.fromJson)
          : room.rounds;
      final history = map.containsKey('settlementHistory')
          ? parseList<SettlementRecord>(
              map['settlementHistory'],
              SettlementRecord.fromJson,
            )
          : room.settlementHistory;

      Map<String, int> payments = room.payments;
      if (map.containsKey('payments')) {
        final parsedPayments = <String, int>{};
        final rawPayments = map['payments'];
        if (rawPayments is Map) {
          for (final entry in rawPayments.entries) {
            final v = entry.value;
            if (v is num) {
              parsedPayments[entry.key.toString()] = v.toInt();
            }
          }
        }
        payments = parsedPayments;
      }

      DateTime? confirmedAt = room.settlementConfirmedAt;
      if (map.containsKey('settlementConfirmedAt')) {
        final rawTs = map['settlementConfirmedAt'];
        confirmedAt =
            rawTs is String && rawTs.isNotEmpty ? DateTime.tryParse(rawTs) : null;
      }

      final memberUids = room.members.map((m) => m.uid).toSet();
      final pendingInvites = map.containsKey('pendingInvites')
          ? parseList<SentRoomInvite>(
              map['pendingInvites'],
              SentRoomInvite.fromJson,
            ).where((p) => !memberUids.contains(p.uid)).toList()
          : room.pendingInvites;

      return room.copyWith(
        notices: notices,
        votes: votes,
        rounds: rounds,
        settlementHistory: history,
        payments: payments,
        settlementConfirmedAt: confirmedAt,
        pendingInvites: pendingInvites,
      );
    } catch (e) {
      developer.log(
        'corrupt room extras in $key: $e',
        name: 'Haruchip.RoomStore',
      );
      return room;
    }
  }

  /// 변경된 특정 `roomId`의 공지·투표·정산 데이터를 `localStoreProvider`에 즉시 영속화한다.
  void _persistRoomExtras(String roomId) {
    final target = state.where((r) => r.id == roomId).firstOrNull;
    if (target == null) return;
    try {
      final store = ref.read(localStoreProvider);
      final encoded = jsonEncode({
        'roomId': target.id,
        'notices': target.notices.map((n) => n.toJson()).toList(),
        'votes': target.votes.map((v) => v.toJson()).toList(),
        'rounds': target.rounds.map((r) => r.toJson()).toList(),
        'settlementHistory':
            target.settlementHistory.map((r) => r.toJson()).toList(),
        'payments': target.payments,
        'settlementConfirmedAt':
            target.settlementConfirmedAt?.toIso8601String(),
        'pendingInvites': target.pendingInvites.map((p) => p.toJson()).toList(),
      });
      store.writeString(LocalStoreKeys.roomExtrasForRoom(roomId), encoded);
    } catch (e) {
      developer.log(
        'failed to persist room extras for $roomId: $e',
        name: 'Haruchip.RoomStore',
      );
    }
    _persistLocalRoomsIfOffline();
  }

  /// 오프라인/로컬 모드(`roomRemoteProvider == null`)에서 모임방 본체·멤버·일정·조율 상태를
  /// `localStoreProvider`에 영속 저장해 앱 재실행 후에도 생성/수정/복구한 모임 데이터가 유실되지 않게 한다.
  void _persistLocalRoomsIfOffline() {
    try {
      if (ref.read(roomRemoteProvider) != null) return;
      writeJsonList<ScheduleRoom>(
        ref.read(localStoreProvider),
        LocalStoreKeys.localScheduleRooms,
        state,
        (r) => r.toJson(),
      );
    } catch (e) {
      developer.log(
        'failed to persist local schedule rooms: $e',
        name: 'Haruchip.RoomStore',
      );
    }
  }

  void _removePersistedRoomExtras(String roomId) {
    try {
      ref.read(localStoreProvider).remove(
            LocalStoreKeys.roomExtrasForRoom(roomId),
          );
    } catch (_) {}
  }

  /// 원격 동기화 대상이면 (remote, 로그인 사용자) — 아니면 null.
  ({RoomRemote remote, RoomUser user})? get _sync {
    final remote = ref.read(roomRemoteProvider);
    final user = remote == null ? null : ref.read(roomAuthUserProvider).valueOrNull;
    return (remote == null || user == null) ? null : (remote: remote, user: user);
  }

  DateTime? _lastReportedErrorAt;
  String? _lastReportedErrorMsg;

  void _reportError(Object e) {
    if (e is! ApiException) {
      developer.log('room sync failed: $e', name: 'Haruchip.RoomStore');
    }
    final msg = e is ApiException
        ? (e.status == 403 || e.status == 404 ? '권한이 없어 저장하지 못했어요: ${e.message}' : e.message)
        : '서버와 동기화하지 못했어요. 잠시 후 다시 시도해 주세요.';
    final now = DateTime.now();
    if (_lastReportedErrorMsg == msg &&
        _lastReportedErrorAt != null &&
        now.difference(_lastReportedErrorAt!) < const Duration(seconds: 8)) {
      return;
    }
    _lastReportedErrorMsg = msg;
    _lastReportedErrorAt = now;
    ref.read(roomSyncErrorProvider.notifier).state = msg;
  }

  /// 원격 쓰기 — 화면은 즉시(낙관적) 반영하고, 실패하면 오류를 알린다.
  void _push(Future<void> Function() write) {
    write().catchError((Object e) => _reportError(e));
  }

  /// 방 만들기 (화면용). 원격이면 서버에 만들고, 아니면 기존 [createRoom].
  Future<ScheduleRoom> createRoomSynced({
    required String name,
    String? description,
    String categoryTag = '모임',
    required RoomMember hostMember,
  }) async {
    final s = _sync;
    if (s == null) {
      return createRoom(name: name, description: description, categoryTag: categoryTag, hostMember: hostMember);
    }
    final room = await s.remote.createRoom(
      user: s.user,
      name: name,
      description: description,
      categoryTag: categoryTag,
      host: hostMember,
    );
    if (!state.any((r) => r.id == room.id)) state = [room, ...state];
    return room;
  }

  /// 초대코드로 참가 (화면용).
  Future<JoinRoomResult> joinRoomSynced(String inviteCode, RoomMember member) async {
    final s = _sync;
    if (s == null) {
      return joinRoomWithCode(inviteCode, member) ? JoinRoomResult.joined : JoinRoomResult.notFound;
    }
    return s.remote.joinWithCode(user: s.user, rawCode: inviteCode, me: member);
  }

  /// 암호학적 난수(CSPRNG) 기반 보안 모임 초대 코드 생성
  String _generateSecurityCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();
    final buffer = StringBuffer('HC-');
    for (var i = 0; i < 6; i++) {
      buffer.write(chars[random.nextInt(chars.length)]);
    }
    return buffer.toString();
  }

  /// 1. 새 모임 방 생성 (CSPRNG + SHA-256 내부 groupId 및 입력 살균 적용)
  ScheduleRoom createRoom({
    required String name,
    String? description,
    String categoryTag = '모임',
    required RoomMember hostMember,
  }) {
    final roomId = HaruInputSanitizer.generateSecureGroupId();
    final inviteCode = _generateSecurityCode();
    final safeName = HaruInputSanitizer.sanitizeText(name);
    final safeDesc = description != null
        ? HaruInputSanitizer.sanitizeText(description)
        : null;
    final safeTag = HaruInputSanitizer.sanitizeText(categoryTag);

    final newRoom = ScheduleRoom(
      id: roomId,
      name: safeName.isNotEmpty ? safeName : '새 모임',
      inviteCode: inviteCode,
      description: safeDesc,
      categoryTag: safeTag.isNotEmpty ? safeTag : '모임',
      members: [hostMember.copyWith(isHost: true)],
      dates: {},
      events: const [],
      notices: const [],
      votes: const [],
      rounds: const [],
      settlementHistory: const [],
    );

    state = [newRoom, ...state];
    _persistLocalRoomsIfOffline();
    return newRoom;
  }

  /// 부방장 지정 / 해제 (방장 전용)
  void toggleCoHost(String roomId, String targetUid) {
    final before = state.where((r) => r.id == roomId).expand((r) => r.members).where((m) => m.uid == targetUid);
    final willBeCoHost = before.isNotEmpty && !before.first.isCoHost;
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            members: [
              for (final m in room.members)
                if (m.uid == targetUid && !m.isHost)
                  m.copyWith(isCoHost: !m.isCoHost)
                else
                  m,
            ],
          )
        else
          room,
    ];
    _persistLocalRoomsIfOffline();
    // 서버에도 반영 (방장만 가능 — 예전엔 화면에서만 바뀌었다, 보안 리뷰 M-8)
    final s = _sync;
    if (s != null) {
      _push(() => s.remote.setMemberRole(roomId: roomId, uid: targetUid, coHost: willBeCoHost));
    }
  }

  /// 방장 권한 위임
  void delegateHost(String roomId, String newHostUid) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            members: [
              for (final m in room.members)
                if (m.uid == newHostUid)
                  m.copyWith(isHost: true, isCoHost: false)
                else if (m.isHost)
                  m.copyWith(isHost: false)
                else
                  m,
            ],
          )
        else
          room,
    ];
    _persistLocalRoomsIfOffline();
    final s = _sync;
    if (s != null) _push(() => s.remote.transferHost(roomId: roomId, newHostUid: newHostUid));
  }

  /// 멤버 내보내기 (강퇴)
  void kickMember(String roomId, String targetUid) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            members: room.members
                .where((m) => m.uid != targetUid || m.isHost)
                .toList(),
          )
        else
          room,
    ];
    _persistLocalRoomsIfOffline();
    // 서버에서도 내보내야 실제로 방 데이터를 못 본다 (보안 리뷰 M-8)
    final s = _sync;
    if (s != null) _push(() => s.remote.kickMember(roomId: roomId, uid: targetUid));
  }

  /// 친구에게 모임 참여 요청 전송 (수락 전에는 회색 `OOO 요청중...` 대기 상태 유지 + [취소] 지원)
  void sendRoomInvitations(String roomId, List<BattleTagUser> friends) {
    final addedUids = <String>[];
    final now = DateTime.now();
    state = [
      for (final room in state)
        if (room.id == roomId)
          () {
            final existingMemberUids = room.members.map((m) => m.uid).toSet();
            final existingPendingUids =
                room.pendingInvites.map((p) => p.uid).toSet();
            final nextPending = List<SentRoomInvite>.from(room.pendingInvites);
            for (final f in friends) {
              if (existingMemberUids.contains(f.uid) ||
                  existingPendingUids.contains(f.uid)) {
                continue;
              }
              existingPendingUids.add(f.uid);
              addedUids.add(f.uid);
              nextPending.add(
                SentRoomInvite(
                  uid: f.uid,
                  nickname: f.nickname,
                  tag: f.tag,
                  avatarIcon: f.avatarIcon,
                  invitedAt: now,
                ),
              );
            }
            return room.copyWith(pendingInvites: nextPending);
          }()
        else
          room,
    ];
    if (addedUids.isNotEmpty) {
      _persistRoomExtras(roomId);
      final s = _sync;
      if (s != null) {
        final targetRoom = state.where((r) => r.id == roomId).firstOrNull;
        final myProfile = ref.read(currentUserProfileProvider);
        _push(() {
          final remote = s.remote;
          if (remote is ApiRoomRemote) {
            return remote.inviteFriendsWithContext(
              roomId: roomId,
              friendUids: addedUids,
              myUid: s.user.uid,
              inviterName: myProfile.name,
              roomName: targetRoom?.name,
              categoryTag: targetRoom?.categoryTag,
              inviteCode: targetRoom?.inviteCode,
            );
          }
          return remote.inviteFriends(roomId: roomId, friendUids: addedUids);
        });
      }
    }
  }

  /// 보낸 모임 요청 취소 (수락 전 대기 목록에서 즉시 제거)
  void cancelRoomInvitation(String roomId, String targetUid) {
    final hasPending = state.any(
      (r) =>
          r.id == roomId && r.pendingInvites.any((p) => p.uid == targetUid),
    );
    if (!hasPending) return;
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            pendingInvites: room.pendingInvites
                .where((p) => p.uid != targetUid)
                .toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
    final s = _sync;
    if (s != null) {
      _push(() {
        final remote = s.remote;
        if (remote is ApiRoomRemote) {
          return remote.cancelInviteWithContext(
            roomId: roomId,
            targetUid: targetUid,
            myUid: s.user.uid,
          );
        }
        return remote.cancelInvite(roomId: roomId, targetUid: targetUid);
      });
    }
  }

  /// 서버에서 내가 받은 모임 초대 목록을 새로고침한다.
  Future<void> refreshReceivedRoomInvitations() async {
    final s = _sync;
    if (s == null) return;
    final remote = s.remote;
    if (remote is! ApiRoomRemote) return;
    try {
      final friendUids = ref
          .read(friendSystemProvider)
          .friends
          .map((f) => f.id)
          .where((id) => id.isNotEmpty)
          .toList();
      final fetched = await remote.fetchReceivedInvites(
        myUid: s.user.uid,
        friendUids: friendUids,
      );
      // 오프라인·5xx 등 네트워크 오류(null) 시 기존 초대 목록을 유지한다.
      if (fetched == null) return;
      final joinedRoomIds = {for (final r in state) r.id};
      final activeFetched =
          fetched.where((inv) => !joinedRoomIds.contains(inv.roomId)).toList();
      // 로컬/테스트 전용 초대(inviteCode/mailboxRoomCode가 모두 없는 항목)는 보존
      final existingLocal = ref
          .read(pendingRoomInvitationsProvider)
          .where(
            (i) =>
                i.mailboxRoomCode == null &&
                i.inviteCode == null &&
                !joinedRoomIds.contains(i.roomId) &&
                !activeFetched.any((f) => f.id == i.id || f.roomId == i.roomId),
          )
          .toList();
      ref.read(pendingRoomInvitationsProvider.notifier).state = [
        ...activeFetched,
        ...existingLocal,
      ];
    } catch (_) {}
  }

  /// 받은 모임 초대 거절
  void rejectRoomInvitation(String invitationId) {
    final target = ref
        .read(pendingRoomInvitationsProvider)
        .where((i) => i.id == invitationId)
        .firstOrNull;
    ref.read(pendingRoomInvitationsProvider.notifier).state = ref
        .read(pendingRoomInvitationsProvider)
        .where((i) => i.id != invitationId)
        .toList();
    final s = _sync;
    if (target != null && s != null && s.remote is ApiRoomRemote) {
      final apiRemote = s.remote as ApiRoomRemote;
      unawaited(
        apiRemote.markMailboxInviteStatus(invite: target, status: 'rejected'),
      );
      unawaited(apiRemote.rejectServerInvite(target.id));
    }
  }

  /// 친구 목록에서 다중 선택하여 모임에 초대 (즉시 멤버 합류 + 원격 동기화)
  void inviteFriendsToRoom(String roomId, List<BattleTagUser> friends) {
    final addedUids = <String>[];
    state = [
      for (final room in state)
        if (room.id == roomId)
          () {
            final existingUids = room.members.map((m) => m.uid).toSet();
            final takenColors =
                room.members.map((m) => m.colorHex.toUpperCase()).toSet();
            final added = <RoomMember>[];
            for (final f in friends) {
              if (existingUids.contains(f.uid)) continue;
              final assignedColor = kPreset50PastelColors.firstWhere(
                (c) => !takenColors.contains(c.toUpperCase()),
                orElse: () => kPreset50PastelColors.first,
              );
              takenColors.add(assignedColor.toUpperCase());
              addedUids.add(f.uid);
              added.add(
                RoomMember(
                  uid: f.uid,
                  name: f.nickname,
                  icon: f.avatarIcon,
                  colorHex: assignedColor,
                ),
              );
            }
            return room.copyWith(members: [...room.members, ...added]);
          }()
        else
          room,
    ];
    if (addedUids.isNotEmpty) {
      _persistLocalRoomsIfOffline();
      final s = _sync;
      if (s != null) {
        _push(
          () => s.remote.inviteFriends(roomId: roomId, friendUids: addedUids),
        );
      }
    }
  }

  /// 모임 나가기 (방장이면서 다른 멤버가 남아 있으면 위임이 필요하므로 false 반환)
  ///
  /// 나간 `roomId`에 남아 있는 개인 일정 `roomLinks`와 카테고리 `metadata['linkedRoomId']`
  /// 고아 참조를 함께 정리하고 홈/캘린더 위젯을 동기화한다.
  bool leaveRoom(String roomId, String myUid) {
    final idx = state.indexWhere((r) => r.id == roomId);
    if (idx < 0) return false;
    final room = state[idx];
    final me = room.members.where((m) => m.uid == myUid).firstOrNull;
    if (me != null && me.isHost && room.members.length > 1) {
      return false; // 방장 위임 선행 필요
    }
    state = state.where((r) => r.id != roomId).toList();
    _removePersistedRoomExtras(roomId);
    _persistLocalRoomsIfOffline();
    _removeOrphanRoomLinksFromPlans(roomId);
    _clearCategoryLinkedRoomId(roomId);
    unawaited(syncHomeWidgetsFromRef(ref));
    final s = _sync;
    if (s != null) {
      _push(() => s.remote.leaveRoom(roomId: roomId));
    }
    return true;
  }

  /// 삭제/탈퇴한 `roomId`를 참조하고 있는 개인 일정(`PlanItem.roomLinks`)의 고아 참조를 제거한다.
  void _removeOrphanRoomLinksFromPlans(String roomId) {
    try {
      final plans = ref.read(planListProvider);
      final planNotifier = ref.read(planListProvider.notifier);
      for (final plan in plans) {
        if (plan.roomLinks.contains(roomId)) {
          final cleaned = plan.roomLinks.where((id) => id != roomId).toList();
          planNotifier.updateItem(plan.copyWith(roomLinks: cleaned));
        }
      }
    } catch (e) {
      developer.log(
        'failed to clean orphan roomLinks for $roomId: $e',
        name: 'Haruchip.RoomStore',
      );
    }
  }

  /// 삭제/탈퇴한 `roomId`를 가리키는 카테고리 `metadata['linkedRoomId']` 및
  /// 항목별(`goals`/`appointments`/`friends`/`exams`/`routines`) `roomLinks` 잔여 참조를 안전 정리한다.
  void _clearCategoryLinkedRoomId(String roomId) {
    try {
      final categories = ref.read(categoryListProvider);
      final catNotifier = ref.read(categoryListProvider.notifier);
      const entryListKeys = [
        'goals',
        'appointments',
        'friends',
        'exams',
        'routines',
      ];
      for (final cat in categories) {
        final meta = cat.metadata;
        if (meta == null) continue;
        var changed = false;
        final nextMeta = Map<String, dynamic>.from(meta);
        if (nextMeta['linkedRoomId']?.toString() == roomId) {
          nextMeta.remove('linkedRoomId');
          changed = true;
        }
        for (final key in entryListKeys) {
          final rawList = nextMeta[key];
          if (rawList is! List) continue;
          var listChanged = false;
          final nextList = <dynamic>[];
          for (final entry in rawList) {
            if (entry is Map && entry['roomLinks'] is List) {
              final links = (entry['roomLinks'] as List)
                  .map((e) => e.toString())
                  .toList();
              if (links.contains(roomId)) {
                final cleaned = links.where((id) => id != roomId).toList();
                final nextEntry = Map<String, dynamic>.from(entry)
                  ..['roomLinks'] = cleaned;
                nextList.add(nextEntry);
                listChanged = true;
                continue;
              }
            }
            nextList.add(entry);
          }
          if (listChanged) {
            nextMeta[key] = nextList;
            changed = true;
          }
        }
        if (changed) {
          catNotifier.updateCategory(cat.copyWith(metadata: nextMeta));
        }
      }
    } catch (e) {
      developer.log(
        'failed to clear category linkedRoomId for $roomId: $e',
        name: 'Haruchip.RoomStore',
      );
    }
  }

  /// 모임 영구 삭제 (방장/부방장 전용 + 개인 일정 고아 `roomLinks`·카테고리 참조 정리 + 원격/위젯 동기화)
  void deleteRoom(String roomId) {
    state = state.where((r) => r.id != roomId).toList();
    _removePersistedRoomExtras(roomId);
    _persistLocalRoomsIfOffline();
    _removeOrphanRoomLinksFromPlans(roomId);
    _clearCategoryLinkedRoomId(roomId);
    unawaited(syncHomeWidgetsFromRef(ref));
    final s = _sync;
    if (s != null) {
      _push(() => s.remote.deleteRoom(roomId: roomId));
    }
  }

  /// 받은 모임 초대 수락 -> 모임 방 합류 (온라인 모드에서는 실제 서버 초대 코드 결과를 확인한다)
  Future<({bool ok, String? error})> acceptRoomInvitation(
    RoomInvitation invite,
    RoomMember me,
  ) async {
    final s = _sync;
    final code = invite.inviteCode?.trim() ?? '';
    if (s != null && code.isNotEmpty) {
      try {
        final result = await s.remote.joinWithCode(
          user: s.user,
          rawCode: code,
          me: me.copyWith(isHost: false),
        );
        if (result == JoinRoomResult.joined ||
            result == JoinRoomResult.alreadyMember) {
          ref.read(pendingRoomInvitationsProvider.notifier).state = ref
              .read(pendingRoomInvitationsProvider)
              .where((i) => i.id != invite.id)
              .toList();
          if (s.remote is ApiRoomRemote) {
            await (s.remote as ApiRoomRemote).markMailboxInviteStatus(
              invite: invite,
              status: 'accepted',
            );
          }
          return (ok: true, error: null);
        }
        if (result == JoinRoomResult.expired ||
            result == JoinRoomResult.notFound) {
          return (
            ok: false,
            error: result == JoinRoomResult.expired
                ? '만료된 모임 초대예요. 방장에게 다시 초대를 요청해주세요.'
                : '찾을 수 없거나 취소된 모임 초대예요.',
          );
        }
        return (
          ok: false,
          error: '모임 참여에 실패했어요. 네트워크를 확인한 뒤 다시 시도해주세요.',
        );
      } catch (_) {
        return (
          ok: false,
          error: '모임 참여 중 오류가 발생했어요. 잠시 후 다시 시도해주세요.',
        );
      }
    }

    final exists = state.any((r) => r.id == invite.roomId);
    if (!exists) {
      final joined = ScheduleRoom(
        id: invite.roomId,
        name: invite.roomName,
        inviteCode: code.isNotEmpty ? code : _generateSecurityCode(),
        categoryTag: invite.categoryTag,
        members: [
          RoomMember(
            uid: invite.inviterUid ?? 'host_${invite.roomId}',
            name: invite.inviterName,
            icon: 'simple_bear',
            isHost: true,
          ),
          me.copyWith(isHost: false),
        ],
        dates: const {},
        events: const [],
        notices: const [],
        votes: const [],
        rounds: const [],
        settlementHistory: const [],
      );
      state = [joined, ...state];
      _persistLocalRoomsIfOffline();
    } else {
      state = [
        for (final room in state)
          if (room.id == invite.roomId)
            room.copyWith(
              pendingInvites: room.pendingInvites
                  .where((p) => p.uid != me.uid)
                  .toList(),
              members: room.members.any((m) => m.uid == me.uid)
                  ? room.members
                  : [...room.members, me.copyWith(isHost: false)],
            )
          else
            room,
      ];
      _persistRoomExtras(invite.roomId);
    }
    ref.read(pendingRoomInvitationsProvider.notifier).state = ref
        .read(pendingRoomInvitationsProvider)
        .where((i) => i.id != invite.id)
        .toList();
    return (ok: true, error: null);
  }

  /// 2. 초대 코드로 모임 방 참가
  bool joinRoomWithCode(String inviteCode, RoomMember member) {
    final trimmed = inviteCode.trim().toUpperCase();
    final index = state.indexWhere((r) => r.inviteCode.toUpperCase() == trimmed);
    if (index == -1) return false;

    final room = state[index];
    if (room.members.any((m) => m.uid == member.uid)) {
      return true; // Already joined
    }

    // 이미 선점된 색상인지 체크 후 자동 대체
    final takenColors = room.members.map((m) => m.colorHex.toUpperCase()).toSet();
    String assignedColor = member.colorHex;
    if (takenColors.contains(assignedColor.toUpperCase())) {
      final available = kPreset50PastelColors.where((c) => !takenColors.contains(c.toUpperCase())).toList();
      if (available.isNotEmpty) {
        assignedColor = available.first;
      }
    }

    final updatedRoom = room.copyWith(
      members: [...room.members, member.copyWith(colorHex: assignedColor, isHost: false)],
    );

    state = [
      for (var i = 0; i < state.length; i++)
        if (i == index) updatedRoom else state[i],
    ];
    _persistLocalRoomsIfOffline();
    return true;
  }

  /// 3. 멤버 식별 컬러 & 모임 전용 프로필/사진 변경 (1인 1색 중복 선택 방어 포함)
  /// 다른 멤버가 이미 선점한 컬러를 지정하면 false를 반환하고 변경을 차단한다.
  bool updateMemberCustomization({
    required String roomId,
    required String uid,
    String? name,
    String? icon,
    String? colorHex,
    bool? usesCustomProfile,
    String? customPhotoUrl,
    bool clearCustomPhotoUrl = false,
  }) {
    final targetRoom = state.where((r) => r.id == roomId).firstOrNull;
    if (targetRoom == null) return false;

    // 1인 1색 중복 선점 방어
    if (colorHex != null) {
      final upperColor = colorHex.toUpperCase();
      final takenByOther = targetRoom.members.any(
        (m) => m.uid != uid && m.colorHex.toUpperCase() == upperColor,
      );
      if (takenByOther) return false;
    }

    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            members: room.members.map((m) {
              if (m.uid == uid) {
                return m.copyWith(
                  name: name ?? m.name,
                  icon: icon ?? m.icon,
                  colorHex: colorHex ?? m.colorHex,
                  usesCustomProfile: usesCustomProfile ?? m.usesCustomProfile,
                  customPhotoUrl: customPhotoUrl,
                  clearCustomPhotoUrl: clearCustomPhotoUrl,
                );
              }
              return m;
            }).toList(),
          )
        else
          room,
    ];
    _persistLocalRoomsIfOffline();
    final s = _sync;
    // 서버 규칙상 본인 멤버 정보만 바꿀 수 있다.
    if (s != null && s.user.uid == uid) {
      _push(
        () => s.remote.updateMyMember(
          roomId: roomId,
          uid: uid,
          name: name,
          icon: icon,
          colorHex: colorHex,
        ),
      );
    }
    return true;
  }

  /// 내가 송금 받을 정보 등록/수정 (계좌 3칸은 모두 채우거나 모두 비운다, 전부 비우면 삭제).
  /// 서버 규칙상 본인 것만 바꿀 수 있다. 화면은 즉시 반영하고 서버 실패 시 오류를 알린다.
  void updateMyPayout({
    required String roomId,
    required String uid,
    String? bankName,
    String? accountNumber,
    String? accountHolder,
    String? kakaoPayLink,
  }) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            members: [
              for (final m in room.members)
                if (m.uid == uid)
                  m.copyWith(
                    clearPayout: true,
                    payoutBankName: bankName,
                    payoutAccountNumber: accountNumber,
                    payoutAccountHolder: accountHolder,
                    payoutKakaoPayLink: kakaoPayLink,
                  )
                else
                  m,
            ],
          )
        else
          room,
    ];
    _persistLocalRoomsIfOffline();
    final s = _sync;
    if (s != null && s.user.uid == uid) {
      _push(
        () => s.remote.updateMyPayout(
          roomId: roomId,
          bankName: bankName,
          accountNumber: accountNumber,
          accountHolder: accountHolder,
          kakaoPayLink: kakaoPayLink,
        ),
      );
    }
  }

  /// 전역 기본 프로필(닉네임·아바타·사진) 변경 시 `usesCustomProfile == false`인 모든 모임 멤버 즉시 동기화
  void syncGlobalProfileToRooms({
    required String uid,
    required String name,
    required String icon,
    String? photoUrl,
  }) {
    state = [
      for (final room in state)
        room.copyWith(
          members: [
            for (final m in room.members)
              if (m.uid == uid && !m.usesCustomProfile)
                m.copyWith(
                  name: name,
                  icon: icon,
                  customPhotoUrl: photoUrl,
                  clearCustomPhotoUrl: photoUrl == null || photoUrl.isEmpty,
                )
              else
                m,
          ],
        ),
    ];
    _persistLocalRoomsIfOffline();
  }

  /// 4. 모임 공유 캘린더 일정 추가 / 다중 모임방 동시 Batch 연동 / 삭제
  static int _eventIdSeq = 0;

  /// 백엔드 `EventRequest.id` 제한(@Size(max = 64)) 및 전역 PK 유일성을 보장하는 ID 생성기.
  /// 오프라인/테스트 모드에서는 기존 `baseId`가 64자 이하이면 호환을 위해 그대로 유지한다.
  String _resolveRoomEventId({
    required String roomId,
    required String baseId,
    required bool forRemote,
    bool forceUnique = false,
  }) {
    if (!forRemote && !forceUnique && baseId.isNotEmpty && baseId.length <= 64) {
      return baseId;
    }
    _eventIdSeq = (_eventIdSeq + 1) % 100000;
    final roomHash = roomId.hashCode.toUnsigned(32).toRadixString(36);
    final baseHash = baseId.hashCode.toUnsigned(32).toRadixString(36);
    final ts = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final candidate = 'rp_${roomHash}_${baseHash}_${ts}_$_eventIdSeq';
    return candidate.length <= 64 ? candidate : candidate.substring(0, 64);
  }

  /// 로컬 `planId -> {roomId: actualRoomEventId}` 매핑 읽기
  Map<String, Map<String, String>> _readMirrorIdMap() {
    try {
      final raw = ref.read(localStoreProvider).readString(LocalStoreKeys.planRoomMirrorIds);
      if (raw == null || raw.trim().isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final result = <String, Map<String, String>>{};
      for (final entry in decoded.entries) {
        if (entry.value is Map) {
          final inner = <String, String>{};
          for (final sub in (entry.value as Map).entries) {
            if (sub.value != null && sub.value.toString().isNotEmpty) {
              inner[sub.key.toString()] = sub.value.toString();
            }
          }
          if (inner.isNotEmpty) result[entry.key.toString()] = inner;
        }
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  void _writeMirrorIdMap(Map<String, Map<String, String>> map) {
    try {
      ref.read(localStoreProvider).writeString(
            LocalStoreKeys.planRoomMirrorIds,
            jsonEncode(map),
          );
    } catch (e) {
      developer.log(
        'failed to persist plan room mirror ids: $e',
        name: 'Haruchip.RoomStore',
      );
    }
  }

  void _recordMirrorEventId(String planId, String roomId, String eventId) {
    if (planId.isEmpty || roomId.isEmpty || eventId.isEmpty) return;
    final map = _readMirrorIdMap();
    final inner = map.putIfAbsent(planId, () => <String, String>{});
    inner[roomId] = eventId;
    _writeMirrorIdMap(map);
  }

  void _forgetMirrorByEventId(String roomId, String eventId) {
    if (roomId.isEmpty || eventId.isEmpty) return;
    final map = _readMirrorIdMap();
    bool touched = false;
    final emptyKeys = <String>[];
    for (final entry in map.entries) {
      if (entry.value[roomId] == eventId) {
        entry.value.remove(roomId);
        touched = true;
        if (entry.value.isEmpty) emptyKeys.add(entry.key);
      }
    }
    for (final k in emptyKeys) {
      map.remove(k);
    }
    if (touched) _writeMirrorIdMap(map);
  }

  /// 특정 `planId`가 주어진 `roomId`에 미러링된 실제 `RoomSharedEvent.id`를 조회한다.
  String? mirrorEventIdFor(String planId, String roomId) {
    return _readMirrorIdMap()[planId]?[roomId];
  }

  /// 특정 `roomId`의 미러 `RoomSharedEvent.id`(`rp_...` 포함)로부터 원본 `planId`를 역조회한다.
  String? planIdForMirrorEvent(String roomId, String eventId) {
    final map = _readMirrorIdMap();
    for (final entry in map.entries) {
      if (entry.value[roomId] == eventId) {
        return entry.key;
      }
    }
    return null;
  }

  bool _sameDateOnly(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _matchesPlanMirrorEvent(
    RoomSharedEvent ev, {
    required String planId,
    String? mappedEventId,
    String? authorUid,
    String? fallbackTitle,
    DateTime? fallbackDate,
  }) {
    if (mappedEventId != null && ev.id == mappedEventId) return true;
    if (ev.id == 'room-plan-$planId') return true;
    if (ev.linkedEntityId != null && ev.linkedEntityId == planId) return true;
    if (fallbackTitle != null &&
        fallbackDate != null &&
        ev.title == fallbackTitle &&
        _sameDateOnly(ev.date, fallbackDate) &&
        (authorUid == null || authorUid.isEmpty || ev.authorUid == authorUid)) {
      return true;
    }
    return false;
  }

  bool _sameEventContent(
    RoomSharedEvent existing, {
    required String title,
    required DateTime date,
    required DateTime? endDate,
    required String? time,
    required bool isAllDay,
  }) {
    if (existing.title != title) return false;
    if (!_sameDateOnly(existing.date, date)) return false;
    if ((existing.endDate == null) != (endDate == null)) return false;
    if (existing.endDate != null &&
        endDate != null &&
        !_sameDateOnly(existing.endDate!, endDate)) {
      return false;
    }
    if (existing.isAllDay != isAllDay) return false;
    if (!isAllDay && (existing.time ?? '') != (time ?? '')) return false;
    return true;
  }

  void addRoomEvent(String roomId, RoomSharedEvent event) {
    final s = _sync;
    final safeEvent = s != null && event.id.length > 64
        ? event.copyWith(
            id: _resolveRoomEventId(
              roomId: roomId,
              baseId: event.id,
              forRemote: true,
              forceUnique: true,
            ),
          )
        : event;
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            events: [safeEvent, ...room.events.where((e) => e.id != safeEvent.id)],
          )
        else
          room,
    ];
    if (safeEvent.linkedEntityId != null && safeEvent.linkedEntityId!.isNotEmpty) {
      _recordMirrorEventId(safeEvent.linkedEntityId!, roomId, safeEvent.id);
    }
    _persistLocalRoomsIfOffline();
    if (s != null) _push(() => s.remote.addEvent(roomId: roomId, event: safeEvent));
  }

  /// 캘린더/디데이 수정 모드에서 `PlanItem`의 제목·날짜·시간·`roomLinks`가 바뀌었을 때
  /// 연결된 모든 모임방의 미러를 추가/갱신/즉시 제거한다.
  ///
  /// - 해제된 모임방(`previousRoomIds - nextRoomIds`)에서는 로컬과 서버 모두 즉시 제거.
  /// - 유지된 모임방에서 내용이 바뀐 경우, 원격 모드에서는 기존 ID를 삭제 후
  ///   64자 이하 새 고유 ID로 재등록하여 서버 PK 충돌·중복 복제를 방지한다.
  void syncPlanMirrorsForEdit({
    required PlanItem item,
    required String authorUid,
    required Set<String> previousRoomIds,
    String? previousTitle,
    DateTime? previousDate,
  }) {
    final s = _sync;
    final nextRoomIds = item.roomLinks.where((id) => id.isNotEmpty).toSet();
    final removedRoomIds = previousRoomIds.difference(nextRoomIds);
    final effectiveAllDay = item.isAllDay || item.deadlineTime == null;
    final timeStr = effectiveAllDay
        ? null
        : '${item.deadlineTime!.hour.toString().padLeft(2, '0')}:${item.deadlineTime!.minute.toString().padLeft(2, '0')}';

    final mirrorMap = _readMirrorIdMap();
    final itemMirrors = Map<String, String>.from(mirrorMap[item.id] ?? const {});

    final remoteDeletes = <(String roomId, String eventId)>[];
    final remoteAdds = <(String roomId, RoomSharedEvent event)>[];
    bool changed = false;

    state = [
      for (final room in state)
        if (removedRoomIds.contains(room.id))
          () {
            final mappedId = itemMirrors[room.id];
            final toRemove = room.events
                .where(
                  (e) => _matchesPlanMirrorEvent(
                    e,
                    planId: item.id,
                    mappedEventId: mappedId,
                    authorUid: authorUid,
                    fallbackTitle: previousTitle ?? item.title,
                    fallbackDate: previousDate ?? item.date,
                  ),
                )
                .toList();
            final removeIds = toRemove.map((e) => e.id).toSet();
            if (mappedId != null && removeIds.isEmpty) {
              remoteDeletes.add((room.id, mappedId));
            }
            for (final ev in toRemove) {
              remoteDeletes.add((room.id, ev.id));
            }
            itemMirrors.remove(room.id);
            if (removeIds.isNotEmpty) {
              changed = true;
              return room.copyWith(
                events: room.events.where((e) => !removeIds.contains(e.id)).toList(),
              );
            }
            return room;
          }()
        else if (nextRoomIds.contains(room.id))
          () {
            final mappedId = itemMirrors[room.id];
            final matchedList = room.events
                .where(
                  (e) => _matchesPlanMirrorEvent(
                    e,
                    planId: item.id,
                    mappedEventId: mappedId,
                    authorUid: authorUid,
                    fallbackTitle: previousTitle ?? item.title,
                    fallbackDate: previousDate ?? item.date,
                  ),
                )
                .toList();
            final existing = matchedList.isNotEmpty ? matchedList.first : null;

            if (existing != null &&
                _sameEventContent(
                  existing,
                  title: item.title,
                  date: item.date,
                  endDate: item.endDate,
                  time: timeStr,
                  isAllDay: effectiveAllDay,
                )) {
              itemMirrors[room.id] = existing.id;
              return room;
            }

            changed = true;
            // 기존 미러가 있고 원격 모드라면 구 ID를 먼저 삭제 후 새 ID로 재등록
            if (existing != null && s != null) {
              for (final dup in matchedList) {
                remoteDeletes.add((room.id, dup.id));
              }
            }
            final matchedIds = matchedList.map((e) => e.id).toSet();
            final newEventId = _resolveRoomEventId(
              roomId: room.id,
              baseId: 'room-plan-${item.id}',
              forRemote: s != null,
              forceUnique: s != null,
            );
            final updatedMirror = RoomSharedEvent(
              id: newEventId,
              roomId: room.id,
              title: item.title,
              authorUid: existing?.authorUid.isNotEmpty == true
                  ? existing!.authorUid
                  : authorUid,
              date: item.date,
              endDate: item.endDate,
              time: timeStr,
              isAllDay: effectiveAllDay,
              location: existing?.location,
              memo: existing?.memo,
              participantUids: existing != null && existing.participantUids.isNotEmpty
                  ? existing.participantUids
                  : [authorUid],
              isSharedGroupEvent: existing?.isSharedGroupEvent ?? false,
              linkedCategoryId: item.categoryInstanceId,
              linkedCategoryKey: item.categoryKey,
              linkedEntityId: item.id,
            );
            itemMirrors[room.id] = newEventId;
            remoteAdds.add((room.id, updatedMirror));
            return room.copyWith(
              events: [
                updatedMirror,
                ...room.events.where(
                  (e) => !matchedIds.contains(e.id) && e.id != newEventId,
                ),
              ],
            );
          }()
        else
          room,
    ];

    if (itemMirrors.isEmpty) {
      mirrorMap.remove(item.id);
    } else {
      mirrorMap[item.id] = itemMirrors;
    }
    _writeMirrorIdMap(mirrorMap);

    if (changed || remoteDeletes.isNotEmpty || remoteAdds.isNotEmpty) {
      _persistLocalRoomsIfOffline();
      if (s != null) {
        for (final (rid, eid) in remoteDeletes) {
          _push(() => s.remote.removeEvent(roomId: rid, eventId: eid));
        }
        for (final (rid, ev) in remoteAdds) {
          _push(() => s.remote.addEvent(roomId: rid, event: ev));
        }
      }
    }
  }

  /// 디데이/캘린더에서 항목이 삭제되거나 보관될 때 연결된 모든 모임방에서 해당 미러를 즉시 제거한다.
  void removePlanMirrorsFromRooms({
    required String planId,
    Set<String> roomIds = const {},
    String? authorUid,
    String? title,
    DateTime? date,
  }) {
    final mirrorMap = _readMirrorIdMap();
    final itemMirrors = Map<String, String>.from(mirrorMap[planId] ?? const {});
    final targetRooms = <String>{...roomIds, ...itemMirrors.keys};
    if (targetRooms.isEmpty) return;

    final s = _sync;
    final remoteDeletes = <(String, String)>[];
    bool changed = false;

    state = [
      for (final room in state)
        if (targetRooms.contains(room.id))
          () {
            final mappedId = itemMirrors[room.id];
            final toRemove = room.events
                .where(
                  (e) => _matchesPlanMirrorEvent(
                    e,
                    planId: planId,
                    mappedEventId: mappedId,
                    authorUid: authorUid,
                    fallbackTitle: title,
                    fallbackDate: date,
                  ),
                )
                .toList();
            final removeIds = toRemove.map((e) => e.id).toSet();
            for (final ev in toRemove) {
              remoteDeletes.add((room.id, ev.id));
            }
            if (removeIds.isEmpty && mappedId != null) {
              remoteDeletes.add((room.id, mappedId));
            }
            if (removeIds.isNotEmpty) {
              changed = true;
              return room.copyWith(
                events: room.events.where((e) => !removeIds.contains(e.id)).toList(),
              );
            }
            return room;
          }()
        else
          room,
    ];

    mirrorMap.remove(planId);
    _writeMirrorIdMap(mirrorMap);

    if (changed || remoteDeletes.isNotEmpty) {
      _persistLocalRoomsIfOffline();
      if (s != null) {
        for (final (rid, eid) in remoteDeletes) {
          _push(() => s.remote.removeEvent(roomId: rid, eventId: eid));
        }
      }
    }
  }

  /// 카테고리 영구 삭제 시 모든 모임방에 남아 있는 해당 카테고리·소속 일정 미러를 정리한다.
  void removeCategoryRoomMirrors({
    required String categoryId,
    Set<String> purgedPlanIds = const {},
  }) {
    final mirrorMap = _readMirrorIdMap();
    final mappedEventIds = <String>{};
    for (final pid in purgedPlanIds) {
      final inner = mirrorMap.remove(pid);
      if (inner != null) mappedEventIds.addAll(inner.values);
    }
    _writeMirrorIdMap(mirrorMap);

    final mirrorIds = {
      for (final pid in purgedPlanIds) 'room-plan-$pid',
      for (final pid in purgedPlanIds) 'mycal-$pid',
      ...mappedEventIds,
    };
    bool changed = false;
    final removedPairs = <(String, String)>[];
    state = [
      for (final room in state)
        () {
          final nextEvents = <RoomSharedEvent>[];
          for (final ev in room.events) {
            final matchesCat = ev.linkedCategoryId == categoryId;
            final matchesPlan = mirrorIds.contains(ev.id) ||
                (ev.linkedEntityId != null &&
                    purgedPlanIds.contains(ev.linkedEntityId));
            if (matchesCat || matchesPlan) {
              changed = true;
              removedPairs.add((room.id, ev.id));
            } else {
              nextEvents.add(ev);
            }
          }
          return room.copyWith(events: nextEvents);
        }(),
    ];
    if (changed) {
      _persistLocalRoomsIfOffline();
      final s = _sync;
      if (s != null) {
        for (final (rid, eid) in removedPairs) {
          _push(() => s.remote.removeEvent(roomId: rid, eventId: eid));
        }
      }
    }
  }

  /// 다중 모임방 동시 일정 연동 (로컬 상태 즉시 반영 + 방마다 64자 이하 고유 ID로 서버 등록)
  Future<void> addRoomEventToMultipleRooms({
    required List<String> roomIds,
    required RoomSharedEvent baseEvent,
  }) async {
    final uniqueRoomIds = roomIds.where((id) => id.isNotEmpty).toSet();
    if (uniqueRoomIds.isEmpty) return;

    final s = _sync;
    final isRemote = s != null;
    final perRoomEvents = <String, RoomSharedEvent>{};
    for (final rid in uniqueRoomIds) {
      final resolvedId = _resolveRoomEventId(
        roomId: rid,
        baseId: baseEvent.id,
        forRemote: isRemote,
        forceUnique: isRemote,
      );
      perRoomEvents[rid] = baseEvent.copyWith(
        id: resolvedId,
        roomId: rid,
      );
    }

    final mirrorKey = (baseEvent.linkedEntityId != null &&
            baseEvent.linkedEntityId!.isNotEmpty)
        ? baseEvent.linkedEntityId!
        : (baseEvent.id.startsWith('room-plan-')
            ? baseEvent.id.substring('room-plan-'.length)
            : '');

    // 1) 로컬 상태 즉시 반영 (중복 id 방지)
    state = [
      for (final room in state)
        if (perRoomEvents.containsKey(room.id))
          () {
            final ev = perRoomEvents[room.id]!;
            return room.copyWith(
              events: [
                ev,
                ...room.events.where((e) => e.id != ev.id && e.id != baseEvent.id),
              ],
            );
          }()
        else
          room,
    ];
    if (mirrorKey.isNotEmpty) {
      for (final entry in perRoomEvents.entries) {
        _recordMirrorEventId(mirrorKey, entry.key, entry.value.id);
      }
    }
    _persistLocalRoomsIfOffline();

    // 2) 온라인 환경: 방마다 고유 64자 이하 ID로 서버 등록 (PK 충돌·400 차단)
    if (s == null) return;
    for (final entry in perRoomEvents.entries) {
      try {
        await s.remote.addEvent(roomId: entry.key, event: entry.value);
      } catch (e) {
        _reportError(e);
      }
    }
  }

  void removeRoomEvent(String roomId, String eventId) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            events: room.events.where((e) => e.id != eventId).toList(),
          )
        else
          room,
    ];
    _forgetMirrorByEventId(roomId, eventId);
    _persistLocalRoomsIfOffline();
    final s = _sync;
    if (s != null) _push(() => s.remote.removeEvent(roomId: roomId, eventId: eventId));
  }

  /// 동일 `eventId`를 삭제 후 재등록할 때 원격 DELETE/POST 레이스 컨디션을 방지하기 위해
  /// 서버 요청을 `await removeEvent` → `addEvent` 순차 실행으로 보장한다.
  Future<void> replaceRoomEventSequentially(
    String roomId,
    RoomSharedEvent event,
  ) async {
    final normalized = event.copyWith(roomId: roomId);
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            events: [
              normalized,
              ...room.events.where((e) => e.id != normalized.id),
            ],
          )
        else
          room,
    ];
    _persistLocalRoomsIfOffline();
    final s = _sync;
    if (s == null) return;
    try {
      try {
        await s.remote.removeEvent(roomId: roomId, eventId: normalized.id);
      } catch (_) {
        // 기존 확정 일정이 서버에 없던 최초 등록 시 404 등은 무시하고 생성 진행
      }
      await s.remote.addEvent(roomId: roomId, event: normalized);
    } catch (e) {
      _reportError(e);
    }
  }

  /// 모임 공유 캘린더 일정 일괄 추가 (다중 날짜 복사 등 — 중복 ID 방지)
  void addRoomEvents(String roomId, List<RoomSharedEvent> events) {
    if (events.isEmpty) return;
    final newIds = events.map((e) => e.id).toSet();
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            events: [
              ...events.map((e) => e.copyWith(roomId: roomId)),
              ...room.events.where((e) => !newIds.contains(e.id)),
            ],
          )
        else
          room,
    ];
    _persistLocalRoomsIfOffline();
    final s = _sync;
    if (s != null) {
      for (final ev in events) {
        _push(() => s.remote.addEvent(roomId: roomId, event: ev.copyWith(roomId: roomId)));
      }
    }
  }

  /// 모임 공유 캘린더 일정 날짜 이동 (소요 일수·시간·장소·메모·참여자 유지).
  ///
  /// 서버 API에 단건 수정(PATCH) 엔드포인트가 아직 없으므로 기존 스키마·API를 깨뜨리지 않고
  /// 원격 동기화 시 새 ID로 등록 후 기존 일정을 soft delete 하여 정합성을 유지한다.
  RoomSharedEvent moveRoomEvent({
    required String roomId,
    required RoomSharedEvent original,
    required DateTime targetDate,
  }) {
    final oldStart = DateTime(original.date.year, original.date.month, original.date.day);
    final newStart = DateTime(targetDate.year, targetDate.month, targetDate.day);
    final dayDelta = newStart.difference(oldStart);
    final movedDate = DateTime(
      newStart.year,
      newStart.month,
      newStart.day,
      original.date.hour,
      original.date.minute,
    );
    final movedEndDate = original.endDate?.add(dayDelta);

    final s = _sync;
    final movedId = s != null
        ? 'room-ev-${DateTime.now().microsecondsSinceEpoch}'
        : original.id;
    final moved = original.copyWith(
      id: movedId,
      roomId: roomId,
      date: movedDate,
      endDate: movedEndDate,
    );

    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            events: [
              moved,
              ...room.events.where((e) => e.id != original.id && e.id != moved.id),
            ],
          )
        else
          room,
    ];

    _persistLocalRoomsIfOffline();
    if (s != null) {
      _push(() async {
        await s.remote.addEvent(roomId: roomId, event: moved);
        await s.remote.removeEvent(roomId: roomId, eventId: original.id);
      });
    }
    return moved;
  }

  /// 5. 공지사항 추가 / 핀 고정 / 수정 / 확인 체크 / 댓글 / 삭제
  void addRoomNotice(String roomId, RoomNotice notice) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            notices: [notice, ...room.notices],
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void updateRoomNotice(String roomId, RoomNotice updatedNotice) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            notices: room.notices.map((n) => n.id == updatedNotice.id ? updatedNotice : n).toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void togglePinNotice(String roomId, String noticeId) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            notices: room.notices.map((n) {
              if (n.id == noticeId) {
                return n.copyWith(isPinned: !n.isPinned);
              }
              return n;
            }).toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void toggleNoticeRead(String roomId, String noticeId, String memberUid) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            notices: room.notices.map((n) {
              if (n.id == noticeId) {
                final list = List<String>.from(n.confirmedMemberUids);
                if (list.contains(memberUid)) {
                  list.remove(memberUid);
                } else {
                  list.add(memberUid);
                }
                return n.copyWith(confirmedMemberUids: list);
              }
              return n;
            }).toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void addNoticeComment(String roomId, String noticeId, NoticeComment comment) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            notices: room.notices.map((n) {
              if (n.id == noticeId) {
                return n.copyWith(comments: [...n.comments, comment]);
              }
              return n;
            }).toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void deleteRoomNotice(String roomId, String noticeId) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            notices: room.notices.where((n) => n.id != noticeId).toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  /// 6. 모임 투표 생성, 수정, 참여, 재투표, 마감, 삭제
  void createRoomVote(String roomId, RoomVote vote) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            votes: [vote, ...room.votes],
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void updateRoomVote(String roomId, RoomVote updatedVote) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            votes: room.votes.map((v) => v.id == updatedVote.id ? updatedVote : v).toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void closeRoomVote(String roomId, String voteId) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            votes: room.votes.map((v) {
              if (v.id == voteId) {
                return v.copyWith(isClosed: true);
              }
              return v;
            }).toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void reVote(String roomId, String voteId, String voterUid) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            votes: room.votes.map((v) {
              if (v.id == voteId && !v.isExpiredOrClosed) {
                final cleanedOptions = v.options.map((opt) {
                  final list = List<String>.from(opt.voterUids)..remove(voterUid);
                  return opt.copyWith(voterUids: list);
                }).toList();
                return v.copyWith(options: cleanedOptions);
              }
              return v;
            }).toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void deleteRoomVote(String roomId, String voteId) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            votes: room.votes.where((v) => v.id != voteId).toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void castVote({
    required String roomId,
    required String voteId,
    required String optionId,
    required String voterUid,
  }) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            votes: room.votes.map((v) {
              if (v.id == voteId && !v.isExpiredOrClosed) {
                final updatedOptions = <VoteOption>[];
                for (final opt in v.options) {
                  final voters = List<String>.from(opt.voterUids);
                  if (opt.id == optionId) {
                    if (voters.contains(voterUid)) {
                      voters.remove(voterUid);
                    } else {
                      voters.add(voterUid);
                    }
                  } else if (!v.allowMultiple) {
                    voters.remove(voterUid);
                  }
                  updatedOptions.add(opt.copyWith(voterUids: voters));
                }
                return v.copyWith(options: updatedOptions);
              }
              return v;
            }).toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  /// 7. 정산 아카이브(누적 장부) 및 송금 상태 추적
  void addSettlementRecord(String roomId, SettlementRecord record) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            settlementHistory: [record, ...room.settlementHistory],
            rounds: record.rounds,
            settlementConfirmedAt: DateTime.now(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void updateSettlementRecord(String roomId, SettlementRecord updatedRecord) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            settlementHistory: room.settlementHistory
                .map((r) => r.id == updatedRecord.id ? updatedRecord : r)
                .toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void toggleTransferStatus(String roomId, String recordId, String memberUid) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            settlementHistory: room.settlementHistory.map((r) {
              if (r.id == recordId) {
                final map = Map<String, bool>.from(r.transferStatus);
                final current = map[memberUid] ?? false;
                map[memberUid] = !current;
                return r.copyWith(transferStatus: map);
              }
              return r;
            }).toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void deleteSettlementRecord(String roomId, String recordId) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            settlementHistory: room.settlementHistory.where((r) => r.id != recordId).toList(),
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  void restoreSettlementRecord(String roomId, SettlementRecord record) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            settlementHistory: [record, ...room.settlementHistory.where((r) => r.id != record.id)],
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  /// 과거 다차수 정산 호환용
  void saveMultiRoundSettlement(String roomId, List<SettlementRound> rounds) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(
            rounds: rounds,
          )
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  /// 8. 일정 조율 토글
  void toggleAvailability(String roomId, String date, String myUid) {
    state = [
      for (final room in state)
        if (room.id == roomId) _toggle(room, date, myUid) else room,
    ];
    _persistLocalRoomsIfOffline();
  }

  ScheduleRoom _toggle(ScheduleRoom room, String date, String myUid) {
    final updatedDates = <String, List<String>>{
      for (final entry in room.dates.entries)
        entry.key: List<String>.from(entry.value),
    };
    final members = updatedDates.putIfAbsent(date, () => []);
    if (members.contains(myUid)) {
      members.remove(myUid);
    } else {
      members.add(myUid);
    }
    return room.copyWith(dates: updatedDates);
  }

  /// 8-1. 내 가능 날짜를 한 번에 저장 ("저장하기" 버튼). [myDates]에 없는
  /// 날짜에서는 내 uid가 빠지고, 있는 날짜에는 들어간다.
  void setMyAvailability(String roomId, String myUid, Set<String> myDates) {
    state = [
      for (final room in state)
        if (room.id == roomId) _withMyDates(room, myUid, myDates) else room,
    ];
    _persistLocalRoomsIfOffline();
    final s = _sync;
    if (s != null) _push(() => s.remote.setMyAvailability(roomId: roomId, uid: myUid, dates: myDates));
  }

  ScheduleRoom _withMyDates(ScheduleRoom room, String myUid, Set<String> myDates) {
    final updated = <String, List<String>>{};
    for (final entry in room.dates.entries) {
      final uids = entry.value.where((u) => u != myUid).toList();
      if (uids.isNotEmpty) updated[entry.key] = uids;
    }
    for (final d in myDates) {
      updated.putIfAbsent(d, () => []).add(myUid);
    }
    return room.copyWith(dates: updated);
  }

  /// 9. 날짜 확정 (방장)
  void confirmDate(String roomId, String date) {
    state = [
      for (final room in state)
        if (room.id == roomId) room.copyWith(confirmedDate: date) else room,
    ];
    _persistLocalRoomsIfOffline();
    final s = _sync;
    if (s != null) _push(() => s.remote.confirmDate(roomId: roomId, date: date));
  }

  /// 9-1. 확정된 모임 일정에 댓글 달기
  void addMeetingComment(String roomId, NoticeComment comment) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(meetingComments: [...room.meetingComments, comment])
        else
          room,
    ];
    _persistLocalRoomsIfOffline();
    final s = _sync;
    if (s != null) _push(() => s.remote.addMeetingComment(roomId: roomId, comment: comment));
  }

  /// 기존 payments 갱신 및 확정
  void updatePayments(String roomId, Map<String, int> payments) {
    state = [
      for (final room in state)
        if (room.id == roomId) room.copyWith(payments: payments) else room,
    ];
    _persistRoomExtras(roomId);
  }

  void recordSettlementConfirmation(String roomId) {
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(settlementConfirmedAt: DateTime.now())
        else
          room,
    ];
    _persistRoomExtras(roomId);
  }

  /// 모임의 '공통 모임 대표 컬러' 갱신 (2인 이상 공통 참여 일정 및 확정 모임 일정 라벨에 적용)
  void updateRoomSharedEventColor({
    required String roomId,
    required String colorHex,
  }) {
    final normalized = colorHex.startsWith('#') ? colorHex : '#$colorHex';
    state = [
      for (final room in state)
        if (room.id == roomId)
          room.copyWith(sharedEventColorHex: normalized)
        else
          room,
    ];
    _persistLocalRoomsIfOffline();
    final s = _sync;
    if (s != null) {
      _push(() => s.remote.setSharedEventColor(roomId: roomId, colorHex: normalized));
    }
  }
}

final scheduleRoomsProvider =
    NotifierProvider<ScheduleRoomListNotifier, List<ScheduleRoom>>(
  ScheduleRoomListNotifier.new,
);

/// 최다 인원 가능일 계산 헬퍼
({String? date, int count}) bestDateFor(ScheduleRoom room) {
  String? bestDate;
  var bestCount = 0;
  final sortedDates = room.dates.keys.toList()..sort();
  for (final date in sortedDates) {
    final count = room.dates[date]!.length;
    if (count > bestCount) {
      bestCount = count;
      bestDate = date;
    }
  }
  return (date: bestDate, count: bestCount);
}
