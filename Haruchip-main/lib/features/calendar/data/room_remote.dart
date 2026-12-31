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

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  static bool _isUuid(String id) => _uuidPattern.hasMatch(id.trim());

  /// 친구 1:1 모임 초대 우편함 공유방 코드 (`PartnerRoomCodes` `^[a-z_]{2,32}$` 규격 충족).
  static String _inviteMailboxCode(String uidA, String uidB) {
    final ids = [uidA.trim(), uidB.trim()]..sort();
    return 'room_invites_${ids[0]}_${ids[1]}';
  }

  static String _inviteEntryKey(String roomId, String targetUid) {
    final cleanRoom = roomId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final cleanTarget = targetUid.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final rShort =
        cleanRoom.length > 16 ? cleanRoom.substring(0, 16) : cleanRoom;
    final tShort =
        cleanTarget.length > 12 ? cleanTarget.substring(0, 12) : cleanTarget;
    return 'inv_${rShort}_$tShort';
  }

  @override
  Future<void> inviteFriends({
    required String roomId,
    required List<String> friendUids,
  }) async {
    await inviteFriendsWithContext(roomId: roomId, friendUids: friendUids);
  }

  /// 모임 초대 전송:
  /// 1) 정식 `POST /api/rooms/{roomId}/invites` 우선 호출
  /// 2) 백엔드 미배포(404/405) 시 친구별 공유 우편함(`/api/shared-rooms/room_invites_{a}_{b}`)에
  ///    실제 초대 코드와 모임 정보를 기록해 상대방 앱이 폴링으로 즉시 수신·수락할 수 있게 한다.
  Future<void> inviteFriendsWithContext({
    required String roomId,
    required List<String> friendUids,
    String? myUid,
    String? inviterName,
    String? roomName,
    String? categoryTag,
    String? inviteCode,
  }) async {
    if (friendUids.isEmpty) return;
    try {
      await _api.post<void>(
        '/api/rooms/$roomId/invites',
        data: {'friendUids': friendUids},
      );
      _changed();
      return;
    } on ApiException catch (e) {
      if (e.status != 404 && e.status != 405) rethrow;
    }

    // 폴백: 친구 공유 우편함(/api/shared-rooms/room_invites_{uidA}_{uidB})으로 초대 배달
    if (myUid == null || !_isUuid(myUid)) return;
    var resolvedCode = inviteCode?.trim() ?? '';
    var resolvedName = roomName?.trim() ?? '';
    var resolvedTag = categoryTag?.trim() ?? '모임';
    if (resolvedCode.isEmpty || resolvedName.isEmpty) {
      try {
        final roomJson = await _api.get<Map<String, dynamic>>('/api/rooms/$roomId');
        if (roomJson != null) {
          if (resolvedCode.isEmpty) {
            resolvedCode = (roomJson['inviteCode'] as String? ?? '').trim();
          }
          if (resolvedName.isEmpty) {
            resolvedName = (roomJson['name'] as String? ?? '').trim();
          }
          final serverTag = (roomJson['categoryTag'] as String? ?? '').trim();
          if (serverTag.isNotEmpty) resolvedTag = serverTag;
        }
      } catch (_) {}
    }
    // 초대 코드가 만료/폐기되어 비어 있다면 재발급을 시도해 상대가 수락 시 바로 합류할 수 있게 한다.
    if (resolvedCode.isEmpty) {
      try {
        final reissued = await _api.post<Map<String, dynamic>>(
          '/api/rooms/$roomId/invite-code',
        );
        resolvedCode = (reissued?['inviteCode'] as String? ?? '').trim();
      } catch (_) {}
    }
    if (resolvedCode.isEmpty) return;

    final nowIso = DateTime.now().toUtc().toIso8601String();
    for (final friendUid in friendUids) {
      if (!_isUuid(friendUid) || friendUid == myUid) continue;
      final mailboxCode = _inviteMailboxCode(myUid, friendUid);
      final entryKey = _inviteEntryKey(roomId, friendUid);
      try {
        await _api.post<Map<String, dynamic>>(
          '/api/shared-rooms/${Uri.encodeComponent(mailboxCode)}/join',
          data: {
            'type': 'CATEGORY_PARTNER',
            'partnerUserId': friendUid,
          },
        );
        await _api.put<Map<String, dynamic>>(
          '/api/shared-rooms/${Uri.encodeComponent(mailboxCode)}/payload',
          data: {
            'merge': true,
            'payload': {
              entryKey: {
                'id': '${roomId}_$friendUid',
                'roomId': roomId,
                'roomName': resolvedName.isNotEmpty ? resolvedName : '모임',
                'categoryTag': resolvedTag.isNotEmpty ? resolvedTag : '모임',
                'inviteCode': resolvedCode,
                'inviterUid': myUid,
                'inviterName':
                    (inviterName != null && inviterName.trim().isNotEmpty)
                        ? inviterName.trim()
                        : '친구',
                'targetUid': friendUid,
                'status': 'pending',
                'invitedAt': nowIso,
              },
            },
          },
        );
      } catch (_) {}
    }
    _changed();
  }

  @override
  Future<void> cancelInvite({
    required String roomId,
    required String targetUid,
  }) async {
    await cancelInviteWithContext(roomId: roomId, targetUid: targetUid);
  }

  Future<void> cancelInviteWithContext({
    required String roomId,
    required String targetUid,
    String? myUid,
  }) async {
    try {
      await _api.delete<void>(
        '/api/rooms/$roomId/invites/${Uri.encodeComponent(targetUid)}',
      );
      _changed();
      return;
    } on ApiException catch (e) {
      if (e.status != 404 && e.status != 405) rethrow;
    }

    if (myUid == null || !_isUuid(myUid) || !_isUuid(targetUid)) return;
    final mailboxCode = _inviteMailboxCode(myUid, targetUid);
    final entryKey = _inviteEntryKey(roomId, targetUid);
    try {
      await _api.put<Map<String, dynamic>>(
        '/api/shared-rooms/${Uri.encodeComponent(mailboxCode)}/payload',
        data: {
          'merge': true,
          'payload': {
            entryKey: {
              'id': '${roomId}_$targetUid',
              'roomId': roomId,
              'targetUid': targetUid,
              'status': 'canceled',
              'updatedAt': DateTime.now().toUtc().toIso8601String(),
            },
          },
        },
      );
    } catch (_) {}
  }

  /// 내가 받은 대기 중 모임 초대 목록을 서버에서 조회한다.
  /// 1) 정식 `GET /api/rooms/invites` 우선 시도
  /// 2) 404/405 시 친구별 공유 우편함(`/api/shared-rooms/room_invites_{a}_{b}`) 조회
  /// 네트워크/서버 오류(5xx 등) 시 기존 목록을 덮어쓰지 않도록 `null`을 반환한다.
  Future<List<RoomInvitation>?> fetchReceivedInvites({
    required String myUid,
    required List<String> friendUids,
  }) async {
    if (!_isUuid(myUid)) return const [];

    // 1) 정식 백엔드 엔드포인트가 배포되어 있으면 우선 사용
    try {
      final rawList = await _api.get<List<dynamic>>('/api/rooms/invites');
      if (rawList != null) {
        final parsed = <RoomInvitation>[];
        for (final item in rawList) {
          if (item is! Map) continue;
          final m = Map<String, dynamic>.from(item);
          final id = (m['id'] ?? '').toString();
          final roomId = (m['roomId'] ?? '').toString();
          if (id.isEmpty || roomId.isEmpty) continue;
          parsed.add(
            RoomInvitation(
              id: id,
              roomId: roomId,
              roomName: (m['roomName'] ?? '모임').toString(),
              categoryTag: (m['categoryTag'] ?? '모임').toString(),
              inviterName: (m['inviterName'] ?? '친구').toString(),
              createdAt: DateTime.tryParse((m['createdAt'] ?? m['invitedAt'] ?? '').toString()) ??
                  DateTime.now(),
              inviteCode: m['inviteCode']?.toString(),
              inviterUid: m['inviterUid']?.toString(),
            ),
          );
        }
        return parsed;
      }
    } on ApiException catch (e) {
      if (e.status != 404 && e.status != 405) return null;
    } catch (_) {
      return null;
    }

    // 2) 공유 우편함 폴백 조회 (서버 UUID 친구 대상 병렬 조회, 404는 초대 없음으로 무시)
    final validFriends = friendUids.where((u) => _isUuid(u) && u != myUid).toSet().toList();
    if (validFriends.isEmpty) return const [];

    final collected = <RoomInvitation>[];
    var anySucceeded = false;
    var anyUnexpectedError = false;
    await Future.wait(
      validFriends.map((friendUid) async {
        final mailboxCode = _inviteMailboxCode(myUid, friendUid);
        try {
          final res = await _api.get<Map<String, dynamic>>(
            '/api/shared-rooms/${Uri.encodeComponent(mailboxCode)}',
          );
          anySucceeded = true;
          final payload = res?['payload'];
          if (payload is! Map) return;
          for (final entry in payload.entries) {
            final key = entry.key.toString();
            if (!key.startsWith('inv_') || entry.value is! Map) continue;
            final m = Map<String, dynamic>.from(entry.value as Map);
            if (m['targetUid']?.toString() != myUid) continue;
            if ((m['status']?.toString() ?? '') != 'pending') continue;
            final roomId = (m['roomId'] ?? '').toString();
            if (roomId.isEmpty) continue;
            collected.add(
              RoomInvitation(
                id: (m['id'] ?? '${roomId}_$myUid').toString(),
                roomId: roomId,
                roomName: (m['roomName'] ?? '모임').toString(),
                categoryTag: (m['categoryTag'] ?? '모임').toString(),
                inviterName: (m['inviterName'] ?? '친구').toString(),
                createdAt: DateTime.tryParse(
                      (m['invitedAt'] ?? m['createdAt'] ?? '').toString(),
                    ) ??
                    DateTime.now(),
                inviteCode: m['inviteCode']?.toString(),
                inviterUid: m['inviterUid']?.toString(),
                mailboxRoomCode: mailboxCode,
                mailboxEntryKey: key,
              ),
            );
          }
        } on ApiException catch (e) {
          if (e.status == 404) {
            // 아직 우편함이 생성되지 않은 친구(404)는 초대 없음으로 정상 처리
            anySucceeded = true;
          } else {
            anyUnexpectedError = true;
          }
        } catch (_) {
          anyUnexpectedError = true;
        }
      }),
    );

    if (!anySucceeded && anyUnexpectedError) return null;
    collected.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return collected;
  }

  /// 정식 초대 API(`ri_…` ID)의 거절 — `POST /api/rooms/invites/{id}/reject`. 실패는 무시한다(다음 목록 조회 때 정리).
  Future<void> rejectServerInvite(String inviteId) async {
    if (!inviteId.startsWith('ri_')) return;
    try {
      await _api.post<void>('/api/rooms/invites/${Uri.encodeComponent(inviteId)}/reject');
      _changed();
    } catch (_) {}
  }

  /// 공유 우편함의 초대 상태를 수락/거절로 갱신한다.
  Future<void> markMailboxInviteStatus({
    required RoomInvitation invite,
    required String status,
  }) async {
    final mailboxCode = invite.mailboxRoomCode;
    final entryKey = invite.mailboxEntryKey;
    if (mailboxCode == null ||
        mailboxCode.isEmpty ||
        entryKey == null ||
        entryKey.isEmpty) {
      return;
    }
    try {
      await _api.put<Map<String, dynamic>>(
        '/api/shared-rooms/${Uri.encodeComponent(mailboxCode)}/payload',
        data: {
          'merge': true,
          'payload': {
            entryKey: {
              'id': invite.id,
              'roomId': invite.roomId,
              'status': status,
              'updatedAt': DateTime.now().toUtc().toIso8601String(),
            },
          },
        },
      );
    } catch (_) {}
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
