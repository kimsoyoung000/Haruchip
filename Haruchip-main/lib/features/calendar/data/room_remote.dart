import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_registry.dart';
import '../../../core/utils/compact_id.dart';
import '../../../services/api/haruchip_api.dart';
import '../../../services/auth/auth_service.dart';
import '../models/schedule_room.dart';

/// 모임방 서버 동기화 — 하루칩 백엔드 `/api/rooms` (2026-12-01 Firestore 에서 이전).
///
/// ```
/// GET    /api/rooms                              내가 멤버인 방 전체 (멤버·가능일·댓글·일정 포함)
/// POST   /api/rooms                              방 만들기 (초대코드 자동 발급, 7일)
/// POST   /api/rooms/join                         초대코드로 참가
/// POST   /api/rooms/{id}/invite-code             초대코드 재발급 (방장/부방장)
/// PUT    /api/rooms/{id}/availability/me         내 가능 날짜
/// PUT    /api/rooms/{id}/confirmed-date          날짜 확정 (방장/부방장)
/// PATCH  /api/rooms/{id}/members/me              방 안 내 프로필
/// PUT    /api/rooms/{id}/members/me/payout       내가 송금 받을 정보 (계좌 / 카카오페이 링크)
/// PATCH  /api/rooms/{id}                         공통 색상 (방장/부방장)
/// POST   /api/rooms/{id}/comments                확정 댓글
/// POST   /api/rooms/{id}/events  / DELETE …/{eid} 공유 캘린더 일정
/// DELETE /api/rooms/{id}/members/{uid}          멤버 내보내기 (방장·부방장)
/// POST   /api/rooms/{id}/host                   방장 위임 (방장)
/// PUT    /api/rooms/{id}/members/{uid}/role     부방장 지정·해제 (방장)
/// DELETE /api/rooms/{id}/invite-code            초대코드 즉시 폐기 (방장·부방장)
/// ```
/// 접근 제어는 서버가 한다(멤버만 조회·쓰기, 방 설정은 방장/부방장만) — 예전 firestore.rules 역할.
/// 실시간 리스너 대신 [kRoomPollInterval] 마다 다시 불러오고, 쓰기 직후에는 즉시 새로고침한다.
/// 공지/투표/정산은 아직 기기 로컬 상태(다음 단계).

/// 로그인한 사용자 (필요한 값만).
class RoomUser {
  const RoomUser({required this.uid, required this.displayName});

  final String uid;
  final String displayName;
}

enum JoinRoomResult { joined, alreadyMember, notFound, expired, failed }

/// 초대코드 유효 기간 (CLAUDE.md 2026-10 결정, 서버에서 강제).
const Duration kInviteCodeLifetime = Duration(days: 7);

/// 방 목록 새로고침 주기 (Firestore 실시간 리스너 대체)
const Duration kRoomPollInterval = Duration(seconds: 5);

/// 모임방 원격 저장소 인터페이스 — 앱은 [ApiRoomRemote], 테스트는 가짜 구현을 주입한다.
abstract class RoomRemote {
  /// 로그인 상태 스트림.
  Stream<RoomUser?> get authChanges;

  Future<ScheduleRoom> createRoom({
    required RoomUser user,
    required String name,
    String? description,
    String categoryTag = '모임',
    required RoomMember host,
  });

  Future<String> reissueInviteCode({required RoomUser user, required String roomId});

  Future<JoinRoomResult> joinWithCode({
    required RoomUser user,
    required String rawCode,
    required RoomMember me,
  });

  Future<void> setMyAvailability({required String roomId, required String uid, required Set<String> dates});

  Future<void> confirmDate({required String roomId, required String date});

  Future<void> addMeetingComment({required String roomId, required NoticeComment comment});

  Future<void> addEvent({required String roomId, required RoomSharedEvent event});

  Future<void> removeEvent({required String roomId, required String eventId});

  Future<void> updateMyMember({
    required String roomId,
    required String uid,
    String? name,
    String? icon,
    String? colorHex,
  });

  /// 내가 송금 받을 정보. 전부 null 이면 서버에서 지운다.
  Future<void> updateMyPayout({
    required String roomId,
    String? bankName,
    String? accountNumber,
    String? accountHolder,
    String? kakaoPayLink,
  });

  Future<void> setSharedEventColor({required String roomId, required String colorHex});

  /// 멤버 내보내기 (방장·부방장) / 방장 위임 (방장) / 부방장 지정·해제 (방장) / 초대코드 즉시 폐기
  Future<void> kickMember({required String roomId, required String uid});

  Future<void> transferHost({required String roomId, required String newHostUid});

  Future<void> setMemberRole({required String roomId, required String uid, required bool coHost});

  Future<void> revokeInviteCode({required String roomId});

  /// 친구 목록 다중 초대 / 보낸 초대 취소 / 모임 나가기 / 모임 영구 삭제
  Future<void> inviteFriends({required String roomId, required List<String> friendUids});

  Future<void> cancelInvite({required String roomId, required String targetUid}) async {}

  Future<void> leaveRoom({required String roomId});

  Future<void> deleteRoom({required String roomId});

  Stream<List<ScheduleRoom>> watchMyRooms(String uid);
}

class ApiRoomRemote implements RoomRemote {
  ApiRoomRemote(this._api, {required this.authChanges, this.pollInterval = kRoomPollInterval});

  final HaruchipApi _api;
  final Duration pollInterval;

  @override
  final Stream<RoomUser?> authChanges;

  /// 쓰기 직후 구독 중인 목록을 바로 새로고침하기 위한 신호
  final StreamController<void> _refresh = StreamController<void>.broadcast();

  void _changed() => _refresh.add(null);

  /// 서버의 멤버 이름 제한(20자). 이모지가 반으로 잘리지 않게 글자 단위로 자른다.
  static String _memberName(String raw) {
    final name = raw.trim();
    if (name.isEmpty) return '멤버';
    final out = StringBuffer();
    for (final rune in name.runes) {
      final next = String.fromCharCode(rune);
      if (out.length + next.length > 20) break;
      out.write(next);
    }
    return out.toString().trim();
  }

  static String _clampText(String raw, int maxLen) {
    final trimmed = raw.trim();
    return trimmed.length <= maxLen ? trimmed : trimmed.substring(0, maxLen);
  }

  static Map<String, dynamic> _memberBody(RoomMember m) => {
        'name': _memberName(m.name),
        'icon': HaruChipIconRegistry.sanitizeServerIconKey(m.icon),
        'colorHex': m.colorHex,
      };

  @override
  Future<ScheduleRoom> createRoom({
    required RoomUser user,
    required String name,
    String? description,
    String categoryTag = '모임',
    required RoomMember host,
  }) async {
    final safeTag = _clampText(categoryTag, 20);
    final res = await _api.post<Map<String, dynamic>>('/api/rooms', data: {
      'name': _clampText(name, 50),
      'description': description != null ? _clampText(description, 500) : null,
      'categoryTag': safeTag.isEmpty ? '모임' : safeTag,
      'member': _memberBody(host),
    });
    _changed();
    return roomFromJson(res!);
  }

  @override
  Future<String> reissueInviteCode({required RoomUser user, required String roomId}) async {
    final res = await _api.post<Map<String, dynamic>>('/api/rooms/$roomId/invite-code');
    _changed();
    return res!['inviteCode'] as String;
  }

  @override
  Future<JoinRoomResult> joinWithCode({
    required RoomUser user,
    required String rawCode,
    required RoomMember me,
  }) async {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) return JoinRoomResult.notFound;
    final res = await _api.post<Map<String, dynamic>>('/api/rooms/join', data: {
      'code': code,
      'member': _memberBody(me),
    });
    _changed();
    return switch (res?['result']) {
      'joined' => JoinRoomResult.joined,
      'alreadyMember' => JoinRoomResult.alreadyMember,
      'notFound' => JoinRoomResult.notFound,
      'expired' => JoinRoomResult.expired,
      _ => JoinRoomResult.failed,
    };
  }

  @override
  Future<void> setMyAvailability({required String roomId, required String uid, required Set<String> dates}) async {
    await _api.put<void>('/api/rooms/$roomId/availability/me', data: {
      'dates': {for (final d in dates) d: <Map<String, String>>[]},
    });
    _changed();
  }

  @override
  Future<void> confirmDate({required String roomId, required String date}) async {
    await _api.put<void>('/api/rooms/$roomId/confirmed-date', data: {'date': date});
    _changed();
  }

  @override
  Future<void> addMeetingComment({required String roomId, required NoticeComment comment}) async {
    await _api.post<void>('/api/rooms/$roomId/comments', data: {
      'id': comment.id.length <= 64 ? comment.id : generateCompactId('cmt'),
      'content': _clampText(comment.content, 1000),
    });
    _changed();
  }

  @override
  Future<void> addEvent({required String roomId, required RoomSharedEvent event}) async {
    final safeId = event.id.length <= 64 ? event.id : generateCompactId('ev');
    await _api.post<void>('/api/rooms/$roomId/events', data: {
      'id': safeId,
      'title': _clampText(event.title, 200),
      'date': event.date.toIso8601String(),
      if (event.endDate != null) 'endDate': event.endDate!.toIso8601String(),
      if (!event.isAllDay && event.time != null) 'time': event.time,
      'isAllDay': event.isAllDay,
      if (event.location != null) 'location': _clampText(event.location!, 200),
      if (event.memo != null) 'memo': _clampText(event.memo!, 1000),
      'participantUids': event.participantUids,
      'isSharedGroupEvent': event.isSharedGroupEvent,
      if (event.linkedCategoryId != null)
        'linkedCategoryId': event.linkedCategoryId,
      if (event.linkedCategoryKey != null)
        'linkedCategoryKey': event.linkedCategoryKey,
      if (event.linkedEntityId != null) 'linkedEntityId': event.linkedEntityId,
      'isSharedOwner': event.isSharedOwner,
      'detachedFromShared': event.detachedFromShared,
    });
    _changed();
  }

  @override
  Future<void> removeEvent({required String roomId, required String eventId}) async {
    await _api.delete<void>('/api/rooms/$roomId/events/$eventId');
    _changed();
  }

  @override
  Future<void> updateMyMember({
    required String roomId,
    required String uid,
    String? name,
    String? icon,
    String? colorHex,
  }) async {
    await _api.patch<void>('/api/rooms/$roomId/members/me', data: {
      if (name != null) 'name': _memberName(name),
      if (icon != null) 'icon': HaruChipIconRegistry.sanitizeServerIconKey(icon),
      if (colorHex != null) 'colorHex': colorHex,
    });
    _changed();
  }

  @override
  Future<void> updateMyPayout({
    required String roomId,
    String? bankName,
    String? accountNumber,
    String? accountHolder,
    String? kakaoPayLink,
  }) async {
    await _api.put<void>('/api/rooms/$roomId/members/me/payout', data: {
      if (bankName != null) 'bankName': bankName,
      if (accountNumber != null) 'accountNumber': accountNumber,
      if (accountHolder != null) 'accountHolder': accountHolder,
      if (kakaoPayLink != null) 'kakaoPayLink': kakaoPayLink,
    });
    _changed();
  }

  @override
  Future<void> setSharedEventColor({required String roomId, required String colorHex}) async {
    await _api.patch<void>('/api/rooms/$roomId', data: {'sharedEventColorHex': colorHex});
    _changed();
  }

  @override
  Future<void> kickMember({required String roomId, required String uid}) async {
    await _api.delete<void>('/api/rooms/$roomId/members/$uid');
    _changed();
  }

  @override
  Future<void> transferHost({required String roomId, required String newHostUid}) async {
    await _api.post<void>('/api/rooms/$roomId/host', data: {'newHostUid': newHostUid});
    _changed();
  }

  @override
  Future<void> setMemberRole({required String roomId, required String uid, required bool coHost}) async {
    await _api.put<void>('/api/rooms/$roomId/members/$uid/role', data: {'role': coHost ? 'SUB_HOST' : 'MEMBER'});
    _changed();
  }

  @override
  Future<void> revokeInviteCode({required String roomId}) async {
    await _api.delete<void>('/api/rooms/$roomId/invite-code');
    _changed();
  }

  @override
  Future<void> inviteFriends({
    required String roomId,
    required List<String> friendUids,
  }) async {
    if (friendUids.isEmpty) return;
    try {
      await _api.post<void>(
        '/api/rooms/$roomId/invites',
        data: {'friendUids': friendUids},
      );
      _changed();
    } on ApiException catch (e) {
      // 백엔드에 직접 초대 엔드포인트가 아직 배포되지 않은 경우(404/405) 로컬 동작 유지
      if (e.status == 404 || e.status == 405) return;
      rethrow;
    }
  }

  @override
  Future<void> cancelInvite({
    required String roomId,
    required String targetUid,
  }) async {
    try {
      await _api.delete<void>(
        '/api/rooms/$roomId/invites/${Uri.encodeComponent(targetUid)}',
      );
      _changed();
    } on ApiException catch (e) {
      if (e.status == 404 || e.status == 405) return;
      rethrow;
    }
  }

  @override
  Future<void> leaveRoom({required String roomId}) async {
    await _api.delete<void>('/api/rooms/$roomId/members/me');
    _changed();
  }

  @override
  Future<void> deleteRoom({required String roomId}) async {
    await _api.delete<void>('/api/rooms/$roomId');
    _changed();
  }

  /// 내가 멤버인 방 목록 — 구독 즉시 1회 + [pollInterval] 마다 + 쓰기 직후 다시 불러온다.
  @override
  Stream<List<ScheduleRoom>> watchMyRooms(String uid) {
    late final StreamController<List<ScheduleRoom>> controller;
    Timer? timer;
    StreamSubscription<void>? refreshSub;
    var loading = false;

    Future<void> load() async {
      if (loading || controller.isClosed) return;
      loading = true;
      try {
        final list = await _api.get<List<dynamic>>('/api/rooms');
        if (!controller.isClosed) {
          final rooms = (list ?? const [])
              .whereType<Map>()
              .map((m) => roomFromJson(Map<String, dynamic>.from(m)))
              .toList()
            ..sort((a, b) => a.name.compareTo(b.name));
          controller.add(rooms);
        }
      } catch (e) {
        if (!controller.isClosed) controller.addError(e);
      } finally {
        loading = false;
      }
    }

    controller = StreamController<List<ScheduleRoom>>(
      onListen: () {
        load();
        timer = Timer.periodic(pollInterval, (_) => load());
        refreshSub = _refresh.stream.listen((_) => load());
      },
      onCancel: () async {
        timer?.cancel();
        await refreshSub?.cancel();
      },
    );
    return controller.stream;
  }

  /// 서버 RoomResponse JSON → [ScheduleRoom]
  static ScheduleRoom roomFromJson(Map<String, dynamic> j) {
    final members = ((j['members'] as List?) ?? const [])
        .whereType<Map>()
        .map((m) => RoomMember.fromJson({
              ...Map<String, dynamic>.from(m),
              'name': m['name'] ?? '멤버',
              'icon': m['icon'] ?? '🙂',
            }))
        .toList();
    final dates = <String, List<String>>{};
    ((j['dates'] as Map?) ?? const {}).forEach((k, v) {
      dates[k.toString()] = ((v as List?) ?? const []).map((e) => e.toString()).toList();
    });
    return ScheduleRoom(
      id: j['id'] as String,
      name: j['name'] as String? ?? '모임',
      description: j['description'] as String?,
      categoryTag: j['categoryTag'] as String? ?? '모임',
      inviteCode: j['inviteCode'] as String? ?? '',
      hostUid: j['hostUid'] as String?,
      inviteCodeExpiresAt: j['inviteCodeExpiresAt'] is String
          ? DateTime.tryParse(j['inviteCodeExpiresAt'] as String)
          : null,
      availability: j['availability'] is Map
          ? Map<String, dynamic>.from(j['availability'] as Map)
          : const {},
      createdAt: j['createdAt'] is String
          ? DateTime.tryParse(j['createdAt'] as String)
          : null,
      sharedEventColorHex: j['sharedEventColorHex'] as String? ?? '#FFE699',
      members: members,
      dates: dates,
      confirmedDate: j['confirmedDate'] as String?,
      events: ((j['events'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) {
            final raw = Map<String, dynamic>.from(e);
            final parsed = RoomSharedEvent.fromJson(raw);
            return parsed.copyWith(
              linkedCategoryId:
                  raw['linkedCategoryId'] as String? ?? parsed.linkedCategoryId,
              linkedCategoryKey:
                  raw['linkedCategoryKey'] as String? ?? parsed.linkedCategoryKey,
              linkedEntityId:
                  raw['linkedEntityId'] as String? ?? parsed.linkedEntityId,
              isSharedOwner: raw['isSharedOwner'] as bool? ?? parsed.isSharedOwner,
              detachedFromShared:
                  raw['detachedFromShared'] as bool? ?? parsed.detachedFromShared,
            );
          })
          .toList(),
      meetingComments: ((j['meetingComments'] as List?) ?? const [])
          .whereType<Map>()
          .map((c) => NoticeComment.fromJson(Map<String, dynamic>.from(c)))
          .toList(),
      pendingInvites: ((j['pendingInvites'] as List?) ?? const [])
          .whereType<Map>()
          .map((p) => SentRoomInvite.fromJson(Map<String, dynamic>.from(p)))
          .toList(),
    );
  }
}

/// 앱에서만 [ApiRoomRemote]로 override된다 (main.dart). 기본값 null =
/// 기존처럼 기기 안 목업 데이터로 동작 — 테스트/오프라인 개발용.
final roomRemoteProvider = Provider<RoomRemote?>((ref) => null);

/// 로그인한 사용자. 원격 동기화가 꺼져 있으면 항상 null.
final roomAuthUserProvider = StreamProvider<RoomUser?>((ref) {
  final remote = ref.watch(roomRemoteProvider);
  if (remote == null) return Stream.value(null);
  return remote.authChanges;
});

/// 모임방 동기화 중 마지막 오류 (화면에서 스낵바로 보여준다).
final roomSyncErrorProvider = StateProvider<String?>((ref) => null);

/// 앱에서 쓰는 하루칩 로그인 → [RoomUser] 스트림.
Stream<RoomUser?> backendRoomUserChanges() {
  return AuthService.instance.authStateChanges.map((u) => u == null
      ? null
      : RoomUser(uid: u.id, displayName: u.nickname.trim().isNotEmpty ? u.nickname.trim() : '나'));
}
