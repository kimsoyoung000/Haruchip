import 'dart:async';
import '../../../core/sample_data.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/input_sanitizer.dart';
import '../../../services/api/haruchip_api.dart';
import '../../../services/auth/auth_service.dart';
import '../../../services/storage/local_store.dart';
import '../../../services/storage/user_session.dart';
import '../../auth/providers/auth_provider.dart';
import '../../categories/providers/category_provider.dart';
import '../../onboarding/providers/legal_consent_provider.dart';
import '../models/battle_tag_user.dart';

const String _kFriendSystemStoreKey = 'haruchip.friends.system.v1';

/// 오프라인/테스트 환경에서도 `닉네임#TAG` 검색 및 접두사 자동완성을 검증할 수 있는 기본 디렉토리
const List<AppUser> kDiscoverableSampleUsers = [
  AppUser(
    id: 'user_soyoung_7f2k',
    nickname: '소영',
    tag: '7F2K',
    avatarIcon: 'simple_rabbit',
  ),
  AppUser(
    id: 'user_yong_9a4m',
    nickname: '용이',
    tag: '9A4M',
    avatarIcon: 'simple_bear',
  ),
  AppUser(
    id: 'user_minji_3c8p',
    nickname: '민지',
    tag: '3C8P',
    avatarIcon: 'simple_cat',
  ),
  AppUser(
    id: 'user_harubyeol_abcd',
    nickname: '하루별',
    tag: 'ABCD',
    avatarIcon: 'simple_chick',
  ),
  AppUser(
    id: 'user_harumaru_1234',
    nickname: '하루마루',
    tag: '1234',
    avatarIcon: 'simple_puppy',
  ),
  AppUser(
    id: 'user_haruko_5678',
    nickname: '하루코',
    tag: '5678',
    avatarIcon: 'simple_hamster',
  ),
];

/// 커플·군대·결혼 파트너 공유방 새로고침 주기 (Firestore 실시간 리스너 대체)
const Duration kPartnerPollInterval = Duration(seconds: 10);

/// 서버 사용자 ID 는 공개 UUID(예전 형식은 숫자) — 로컬 샘플 사용자(`user_soyoung_7f2k` 등)는 서버 호출 대상이 아니다.
final RegExp _serverUserId = RegExp(
    r'^(\d{1,19}|[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})$');
bool _isServerUserId(String id) => _serverUserId.hasMatch(id);

/// 배틀태그(`닉네임#TAG`) 친구 관리 & 커플·군대·결혼 1:1 파트너 동기화 Notifier
///
/// 모든 친구/요청/차단/별명 상태는 단일 `List<FriendRelationship>` 리스트를 통해 관리한다.
/// 로그인 상태면 하루칩 백엔드(`/api/friends`, `/api/users/search`, `/api/shared-rooms`)와 동기화한다
/// (2026-12-01 Firestore 에서 이전). 화면은 즉시(낙관적) 바뀌고, 서버 호출은 뒤에서 처리된다.
class FriendSystemNotifier extends Notifier<FriendSystemState> {
  final Map<String, Timer> _partnerSubs = {};
  final Map<String, int> _partnerVersions = {};

  /// 테스트에서 특정 `linkKey`의 10초 주기 파트너 폴링 타이머 활성 여부를 검증하기 위한 헬퍼
  @visibleForTesting
  bool hasActivePartnerTimer(String linkKey) =>
      _partnerSubs[linkKey]?.isActive ?? false;

  HaruchipApi? get _api => ref.read(haruchipApiProvider);

  /// 로그인해서 서버를 쓸 수 있는 상태
  bool get _online => _api != null && ref.read(currentUserProvider) != null;

  /// 기기 샘플 사용자는 로그인하지 않았을 때만 검색에 섞는다
  List<AppUser> get _samples => _online || !showSampleData ? const [] : kDiscoverableSampleUsers;

  /// 서버 호출 (실패해도 앱 흐름은 계속 — 로컬 상태 유지)
  Future<T?> _server<T>(Future<T?> Function(HaruchipApi api) call) async {
    final api = _api;
    if (api == null || ref.read(currentUserProvider) == null) return null;
    try {
      return await call(api);
    } catch (_) {
      return null;
    }
  }

  @override
  FriendSystemState build() {
    final store = ref.watch(localStoreProvider);
    final authUser = ref.watch(currentUserProvider);
    final sessionUser = ref.watch(userSessionProvider).currentUser;

    ref.onDispose(() {
      for (final t in _partnerSubs.values) {
        t.cancel();
      }
      _partnerSubs.clear();
    });

    listenSelf((_, next) {
      store.writeString(_kFriendSystemStoreKey, jsonEncode(next.toJson()));
    });

    final raw = store.readString(_kFriendSystemStoreKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        var restored = FriendSystemState.fromJson(
          Map<String, dynamic>.from(jsonDecode(raw) as Map),
        );
        // 로그인 계정이 바뀌었거나 서버 값이 있으면 내 프로필(id·닉네임·태그)은 서버 기준
        final server = sessionUser ?? authUser;
        if (server != null) {
          restored = restored.copyWith(
            myProfile: restored.myProfile.copyWith(
              id: server.id,
              email: server.email,
              provider: server.provider,
              nickname: server.nickname,
              tag: server.tag,
              avatarIcon: server.avatarIcon,
              profileImageUrl: server.profileImageUrl ?? restored.myProfile.profileImageUrl,
            ),
          );
        }
        for (final entry in restored.partnerLinks.entries) {
          Future.microtask(
            () => _attachPartnerSyncStream(entry.key, entry.value.roomId),
          );
        }
        Future.microtask(refreshFromServer);
        return restored;
      } catch (_) {}
    }

    // 로그인 상태면 서버가 발급한 닉네임#태그를 그대로 쓴다 (예전처럼 기기에서 태그를 새로 만들지 않음)
    final server = sessionUser ?? authUser;
    final initialProfile = server ??
        AppUser(
          id: 'local_user_self',
          nickname: '하루칩 여행자',
          tag: generateBattleTag(),
          avatarIcon: 'simple_chick',
          createdAt: DateTime.now(),
        );
    if (server != null) Future.microtask(refreshFromServer);

    return FriendSystemState(myProfile: initialProfile);
  }

  /// 내 닉네임 / 4자리 태그 / 아바타 / 사진 수정 (`users/{uid}` 즉시 상태 갱신 + 동기화)
  bool updateMyProfile({
    String? nickname,
    String? tag,
    String? avatarIcon,
    String? photoUrl,
    bool clearPhotoUrl = false,
  }) {
    final nextNick =
        nickname != null && nickname.trim().isNotEmpty
            ? nickname.trim()
            : state.myProfile.nickname;
    var nextTag = state.myProfile.tag;
    if (tag != null && tag.trim().isNotEmpty) {
      final upper = tag.trim().toUpperCase();
      if (!isValidBattleTag(upper)) return false;
      nextTag = upper;
    }
    final updated = state.myProfile.copyWith(
      nickname: nextNick,
      tag: nextTag,
      avatarIcon: avatarIcon ?? state.myProfile.avatarIcon,
      profileImageUrl: photoUrl,
      clearProfileImageUrl: clearPhotoUrl,
    );
    state = state.copyWith(myProfile: updated);
    _syncMyProfileToServer(updated);
    return true;
  }

  /// 닉네임 유효성(2~10자 + 금칙어/예약어 차단) + 글로벌 `fullHandle` 유니크 중복 검증 및 자동 난수 재생성
  Future<({bool ok, String? error, AppUser? profile, bool tagRegenerated})>
      updateMyProfileValidated({
    required String nickname,
    String? tag,
    String? avatarIcon,
    String? photoUrl,
    bool clearPhotoUrl = false,
  }) async {
    final trimmedNick = HaruInputSanitizer.sanitizeText(nickname);
    final nickErr = HaruInputSanitizer.validateNickname(trimmedNick);
    if (nickErr != null) {
      return (ok: false, error: nickErr, profile: null, tagRegenerated: false);
    }

    var candidateTag = (tag != null && tag.trim().isNotEmpty)
        ? tag.trim().toUpperCase()
        : state.myProfile.tag;
    if (!isValidBattleTag(candidateTag)) {
      return (
        ok: false,
        error: '영문 대문자 또는 숫자 4자리 태그를 입력해 주세요.',
        profile: null,
        tagRegenerated: false,
      );
    }

    // 글로벌 fullHandle 중복 사전 검증 — 충돌 시 자동으로 다른 4자리 난수 태그 재생성
    var regenerated = false;
    for (var attempt = 0; attempt < 12; attempt++) {
      final handle = '$trimmedNick#$candidateTag';
      final taken = await _isFullHandleTakenByOther(handle);
      if (!taken) break;
      candidateTag = generateBattleTag();
      regenerated = true;
    }

    final updated = state.myProfile.copyWith(
      nickname: trimmedNick,
      tag: candidateTag,
      avatarIcon: avatarIcon ?? state.myProfile.avatarIcon,
      profileImageUrl: photoUrl,
      clearProfileImageUrl: clearPhotoUrl,
    );

    // Riverpod 상태 즉시 강제 갱신 + 서버(PATCH /api/users/me) 반영
    state = state.copyWith(myProfile: updated);
    await _syncMyProfileToServer(updated);

    return (
      ok: true,
      error: null,
      profile: updated,
      tagRegenerated: regenerated,
    );
  }

  Future<bool> _isFullHandleTakenByOther(String fullHandle) async {
    final lower = fullHandle.toLowerCase();
    // 1) 로컬 디렉토리 중복 검사
    for (final u in kDiscoverableSampleUsers) {
      if (u.id != state.myProfile.id &&
          u.fullHandle.toLowerCase() == lower) {
        return true;
      }
    }
    // 2) 서버 글로벌 유니크 검사 (본인이 쓰는 핸들이면 사용 가능으로 응답)
    final idx = fullHandle.lastIndexOf('#');
    if (idx <= 0) return false;
    final res = await _server((api) => api.get<Map<String, dynamic>>(
          '/api/users/check-handle',
          query: {'nickname': fullHandle.substring(0, idx), 'tag': fullHandle.substring(idx + 1)},
        ));
    return res != null && res['available'] == false;
  }

  /// 친구별 로컬 별명(별칭) 설정 (빈 값 전달 시 별명 해제)
  ///
  /// 이미 수락된 친구(`FriendStatus.accepted`)에 한해서만 별명을 변경한다.
  /// 아직 친구가 아닌 uid에 대해 임의로 친구 관계를 생성하지 않는다.
  void setFriendAlias(String uid, String? rawAlias) {
    final cleaned =
        rawAlias != null ? HaruInputSanitizer.sanitizeText(rawAlias) : '';
    final idx = state.relationships.indexWhere(
      (r) => r.targetUser.id == uid && r.status == FriendStatus.accepted,
    );
    if (idx < 0) return;

    final updated = List<FriendRelationship>.from(state.relationships);
    final existing = updated[idx];
    updated[idx] = cleaned.isEmpty
        ? existing.copyWith(clearAlias: true)
        : existing.copyWith(alias: cleaned);
    state = state.copyWith(relationships: updated);
    if (_isServerUserId(uid)) {
      _server((api) => api.put<void>('/api/friends/$uid/alias', data: {'alias': cleaned}));
    }
  }

  /// 친구 검색 실시간 자동완성 추천 (최소 2글자 이상, 접두사·태그 포함 일치 상위 4명)
  Future<List<AppUser>> suggestUsersByPrefix(
    String rawQuery, {
    int limit = 4,
  }) async {
    // "#닉네임" 으로 입력해도 닉네임 검색이 되게 앞의 # 는 뗀다
    final cleaned = HaruInputSanitizer.normalizeBattleTag(
        rawQuery.trim().replaceFirst(RegExp(r'^#+'), ''));
    final compact = cleaned.replaceAll(' ', '');
    if (compact.length < 2) return const [];

    final queryLower = cleaned.toLowerCase();
    final hasHash = queryLower.contains('#');
    final nickPrefix = hasHash ? queryLower.split('#').first : queryLower;
    final tagPrefix = hasHash ? queryLower.split('#').last : '';

    final pool = <String, AppUser>{};

    // 1) 로컬 디렉토리 + 현재 친구 목록 수집
    for (final u in [..._samples, ...state.friends]) {
      if (u.id == state.myProfile.id || state.isBlocked(u.id)) continue;
      pool[u.id] = u;
    }

    // 2) 서버 닉네임 접두사 검색 (온라인 환경)
    final found = await _server((api) => api.get<List<dynamic>>(
          '/api/users/search',
          query: {'q': nickPrefix},
        ));
    for (final raw in found ?? const []) {
      if (raw is! Map) continue;
      final user = AppUser.fromJson(Map<String, dynamic>.from(raw));
      if (user.id == state.myProfile.id || state.isBlocked(user.id)) continue;
      pool[user.id] = user;
    }

    bool matches(AppUser u) {
      final nLower = u.nickname.toLowerCase();
      final tLower = u.tag.toLowerCase();
      final hLower = u.fullHandle.toLowerCase();
      if (hasHash) {
        return nLower.startsWith(nickPrefix) &&
            (tagPrefix.isEmpty || tLower.startsWith(tagPrefix));
      }
      return nLower.startsWith(queryLower) || hLower.startsWith(queryLower);
    }

    final matched = pool.values.where(matches).toList()
      ..sort((a, b) {
        final aExact = a.fullHandle.toLowerCase() == queryLower ? 0 : 1;
        final bExact = b.fullHandle.toLowerCase() == queryLower ? 0 : 1;
        if (aExact != bExact) return aExact.compareTo(bExact);
        return a.fullHandle.compareTo(b.fullHandle);
      });

    return matched.take(limit).toList();
  }

  /// `닉네임#태그` 정확 일치 검색 (공백 자동 정규화 + 인젝션 차단 + 서버 `/api/users/search` 조회 + 로컬 디렉토리 폴백)
  Future<AppUser?> searchByFullHandle(String rawQuery) async {
    final normalizedHandle = HaruInputSanitizer.normalizeBattleTag(
        rawQuery.trim().replaceFirst(RegExp(r'^#+'), ''));
    if (normalizedHandle.isEmpty || !normalizedHandle.contains('#')) {
      return null;
    }

    if (normalizedHandle == state.myProfile.fullHandle) return null;

    // 1) 서버에서 `닉네임#태그` 정확 일치 조회
    final res = await _server((api) => api.get<List<dynamic>>(
          '/api/users/search',
          query: {'q': normalizedHandle},
        ));
    if (res != null && res.isNotEmpty && res.first is Map) {
      final found = AppUser.fromJson(Map<String, dynamic>.from(res.first as Map));
      if (!state.isBlocked(found.id)) return found;
    }

    // 2) 로컬 검색 가능 디렉토리 폴백
    for (final candidate in _samples) {
      if (candidate.fullHandle.toLowerCase() == normalizedHandle.toLowerCase() &&
          !state.isBlocked(candidate.id)) {
        return candidate;
      }
    }
    return null;
  }

  /// 친구 요청 전송 (`FriendStatus.pending`). 상대가 수락해야 친구가 된다.
  /// 서버가 거절하면 화면을 되돌리고 이유를 알려준다.
  Future<({bool ok, String? error})> sendFriendRequest(AppUser target) async {
    if (target.id == state.myProfile.id) {
      return (ok: false, error: '자기 자신에게는 요청할 수 없어요.');
    }
    if (state.isFriend(target.id)) return (ok: false, error: '이미 친구예요.');
    if (state.isBlocked(target.id)) {
      return (ok: false, error: '차단한 사용자예요.');
    }

    final previous = state.relationships;
    if (!previous.any((r) => r.targetUser.id == target.id)) {
      state = state.copyWith(
        relationships: [
          ...previous,
          FriendRelationship(
            id: 'req_out_${target.id}',
            targetUser: target,
            status: FriendStatus.pending,
            createdAt: DateTime.now(),
          ),
        ],
      );
    }

    if (!_online || !_isServerUserId(target.id)) return (ok: true, error: null);
    try {
      await _api!.post<Map<String, dynamic>>(
        '/api/friends/requests',
        data: {'targetUserId': target.id},
      );
    } on ApiException catch (e) {
      state = state.copyWith(relationships: previous);
      return (
        ok: false,
        error: _friendlyFriendActionError(e, fallback: '친구 요청을 보내지 못했어요.'),
      );
    } catch (_) {
      state = state.copyWith(relationships: previous);
      return (ok: false, error: '네트워크 오류로 친구 요청을 보내지 못했어요.');
    }
    // 상대가 이미 나에게 요청한 상태였다면 서버에서 바로 친구가 되므로 목록을 다시 받는다
    await refreshFromServer();
    return (ok: true, error: null);
  }

  /// 보낸 요청을 상대가 놓쳤을 때 다시 알린다 (서버가 10분에 한 번으로 제한).
  Future<({bool ok, String? error})> remindFriendRequest(String targetId) async {
    if (!_online || !_isServerUserId(targetId)) {
      return (ok: false, error: '로그인 후 다시 알림을 보낼 수 있어요.');
    }
    try {
      await _api!.post<Map<String, dynamic>>('/api/friends/$targetId/remind');
    } on ApiException catch (e) {
      // 그 사이 상대가 수락·거절했을 수 있으니 목록을 새로 받는다
      await refreshFromServer();
      return (
        ok: false,
        error: e.message.trim().isNotEmpty ? e.message.trim() : '다시 알림을 보내지 못했어요.',
      );
    } catch (_) {
      return (ok: false, error: '네트워크 오류로 다시 알림을 보내지 못했어요.');
    }
    await refreshFromServer();
    return (ok: true, error: null);
  }

  /// 서버의 친구 관계 목록으로 로컬 목록을 맞춘다 (로그인 상태에서만).
  /// 서버에 없는 로컬 샘플 사용자 관계는 그대로 둔다.
  Future<void> refreshFromServer() async {
    final list = await _server((api) => api.get<List<dynamic>>('/api/friends'));
    if (list == null) return;
    final serverRels = <FriendRelationship>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      try {
        serverRels.add(FriendRelationship.fromJson(Map<String, dynamic>.from(raw)));
      } catch (_) {}
    }
    final serverIds = serverRels.map((r) => r.targetUser.id).toSet();
    final localOnly = state.relationships
        .where((r) => !_isServerUserId(r.targetUser.id) && !serverIds.contains(r.targetUser.id))
        .toList();
    state = state.copyWith(relationships: [...localOnly, ...serverRels]);
  }

  /// 받은 친구 요청 추가 (`FriendStatus.incoming`)
  void receiveFriendRequest(FriendRequestItem request) {
    if (state.isBlocked(request.fromUser.id) ||
        state.isFriend(request.fromUser.id)) {
      return;
    }
    if (state.relationships.any(
      (r) =>
          r.status == FriendStatus.incoming &&
          (r.id == request.id || r.targetUser.id == request.fromUser.id),
    )) {
      return;
    }
    // 기존에 내가 보낸 요청(pending)이 있더라도 받은 요청으로 전환하여 수락 가능하게 유지
    final filtered = state.relationships
        .where((r) => r.targetUser.id != request.fromUser.id)
        .toList();
    state = state.copyWith(
      relationships: [...filtered, request.toRelationship()],
    );
  }

  String _friendlyFriendActionError(ApiException e, {required String fallback}) {
    if (e.status == 404) {
      return '이미 취소되었거나 존재하지 않는 친구 요청이에요.';
    }
    if (e.status == 409) {
      return '이미 처리된 친구 요청이에요.';
    }
    return e.message.trim().isNotEmpty ? e.message.trim() : fallback;
  }

  /// 친구 요청 수락 (`FriendStatus.incoming` -> `FriendStatus.accepted`)
  ///
  /// 서버 연결 상태에서는 응답을 `await`하고, 404/409 등 실패 시 상태를 롤백하며
  /// 사용자 안내 메시지를 반환한다.
  Future<({bool ok, String? error})> acceptFriendRequest(String requestId) async {
    final idx = state.relationships.indexWhere(
      (r) => r.status == FriendStatus.incoming && r.id == requestId,
    );
    if (idx < 0) {
      return (ok: false, error: '처리할 친구 요청을 찾을 수 없어요.');
    }
    final prevRelationships = state.relationships;
    final updated = List<FriendRelationship>.from(prevRelationships);
    updated[idx] = updated[idx].copyWith(status: FriendStatus.accepted);
    final targetId = updated[idx].targetUser.id;
    state = state.copyWith(relationships: updated);

    final api = _api;
    if (api != null &&
        ref.read(currentUserProvider) != null &&
        _isServerUserId(targetId)) {
      try {
        await api.post<void>('/api/friends/$targetId/accept');
      } on ApiException catch (e) {
        state = state.copyWith(relationships: prevRelationships);
        return (
          ok: false,
          error: _friendlyFriendActionError(
            e,
            fallback: '친구 요청을 수락하지 못했어요.',
          ),
        );
      } catch (_) {
        state = state.copyWith(relationships: prevRelationships);
        return (
          ok: false,
          error: '네트워크 오류로 친구 요청을 수락하지 못했어요. 잠시 후 다시 시도해 주세요.',
        );
      }
    }
    return (ok: true, error: null);
  }

  /// 친구 요청 거절
  ///
  /// 서버 연결 상태에서는 응답을 `await`하고, 404/409 등 실패 시 상태를 롤백하며
  /// 사용자 안내 메시지를 반환한다.
  Future<({bool ok, String? error})> rejectFriendRequest(String requestId) async {
    final idx = state.relationships.indexWhere(
      (r) => r.status == FriendStatus.incoming && r.id == requestId,
    );
    if (idx < 0) {
      return (ok: false, error: '거절할 친구 요청을 찾을 수 없어요.');
    }
    final prevRelationships = state.relationships;
    final targetId = prevRelationships[idx].targetUser.id;
    state = state.copyWith(
      relationships: prevRelationships
          .where((r) => !(r.status == FriendStatus.incoming && r.id == requestId))
          .toList(),
    );

    final api = _api;
    if (api != null &&
        ref.read(currentUserProvider) != null &&
        _isServerUserId(targetId)) {
      try {
        await api.delete<void>('/api/friends/$targetId');
      } on ApiException catch (e) {
        state = state.copyWith(relationships: prevRelationships);
        return (
          ok: false,
          error: _friendlyFriendActionError(
            e,
            fallback: '친구 요청을 거절하지 못했어요.',
          ),
        );
      } catch (_) {
        state = state.copyWith(relationships: prevRelationships);
        return (
          ok: false,
          error: '네트워크 오류로 친구 요청을 거절하지 못했어요. 잠시 후 다시 시도해 주세요.',
        );
      }
    }
    return (ok: true, error: null);
  }

  /// 내가 보낸 친구 요청 취소 (`FriendStatus.pending` 제거)
  Future<({bool ok, String? error})> cancelFriendRequest(
    String targetUidOrRequestId,
  ) async {
    final idx = state.relationships.indexWhere(
      (r) =>
          r.status == FriendStatus.pending &&
          (r.targetUser.id == targetUidOrRequestId ||
              r.id == targetUidOrRequestId),
    );
    if (idx < 0) {
      return (ok: false, error: '취소할 친구 요청을 찾을 수 없어요.');
    }
    final prevRelationships = state.relationships;
    final targetId = prevRelationships[idx].targetUser.id;
    state = state.copyWith(
      relationships: prevRelationships
          .where(
            (r) => !(r.status == FriendStatus.pending &&
                (r.targetUser.id == targetId || r.id == targetUidOrRequestId)),
          )
          .toList(),
    );

    final api = _api;
    if (api != null &&
        ref.read(currentUserProvider) != null &&
        _isServerUserId(targetId)) {
      try {
        await api.delete<void>('/api/friends/$targetId');
      } on ApiException catch (e) {
        if (e.status == 404) {
          // 서버에서도 이미 취소/삭제된 요청이면 로컬 제거 상태 유지
          return (ok: true, error: null);
        }
        state = state.copyWith(relationships: prevRelationships);
        return (
          ok: false,
          error: _friendlyFriendActionError(
            e,
            fallback: '친구 요청을 취소하지 못했어요.',
          ),
        );
      } catch (_) {
        // 오프라인/미연결 상태에서는 로컬 취소 상태를 유지
        return (ok: true, error: null);
      }
    }
    return (ok: true, error: null);
  }

  /// 특정 파트너(`uid`)와 연결된 모든 공유방 폴링 타이머·카테고리 메타·서버 멤버십을 일괄 정리한다.
  void _cleanupPartnerLinksForUser(String uid) {
    final matchedLinks = state.partnerLinks.entries
        .where((entry) => entry.value.partner.id == uid)
        .toList();
    if (matchedLinks.isEmpty) return;

    List<dynamic> categories = const [];
    try {
      categories = ref.read(categoryListProvider);
    } catch (_) {}

    for (final entry in matchedLinks) {
      final linkKey = entry.key;
      final link = entry.value;

      // 1) 10초 주기 폴링 타이머 즉시 취소 및 버전 캐시 제거
      _partnerSubs.remove(linkKey)?.cancel();
      _partnerVersions.remove(linkKey);

      // 2) 카테고리 잔류 메타데이터(`partnerUid`, `partnerRoomId`, `coEditors`) 정리
      String resolvedCategoryKey = linkKey;
      String? resolvedCategoryId;
      for (final cat in categories) {
        if (cat.id == linkKey) {
          resolvedCategoryKey = cat.categoryKey as String;
          resolvedCategoryId = linkKey;
          break;
        }
      }
      _updateCategoryPartnerMetadata(
        categoryKey: resolvedCategoryKey,
        categoryId: resolvedCategoryId,
        partnerUid: null,
        partnerRoomId: null,
      );

      // 3) 서버 공유방 탈퇴 호출 (오프라인/실패 시 예외 삼키고 로컬 정리 유지)
      if (link.roomId.isNotEmpty) {
        _server(
          (api) => api.delete<void>(
            '/api/shared-rooms/${Uri.encodeComponent(link.roomId)}/members/me',
          ),
        );
      }
    }
  }

  /// 친구 삭제 (연결된 카테고리 파트너 링크·폴링 타이머·메타·공유방 멤버십도 함께 해제)
  void removeFriend(String uid) {
    _cleanupPartnerLinksForUser(uid);
    if (_isServerUserId(uid)) _server((api) => api.delete<void>('/api/friends/$uid'));
    final nextRelationships = state.relationships
        .where((r) => !(r.targetUser.id == uid && r.status == FriendStatus.accepted))
        .toList();
    final nextLinks = Map<String, CategoryPartnerLink>.from(state.partnerLinks)
      ..removeWhere((_, link) => link.partner.id == uid);
    state = state.copyWith(
      relationships: nextRelationships,
      partnerLinks: nextLinks,
    );
  }

  /// 유저 차단 (기존 관계 제거 + 파트너 링크·폴링 타이머·메타·공유방 멤버십 정리 후 `FriendStatus.blocked`로 일원화)
  void blockUser(AppUser user) {
    _cleanupPartnerLinksForUser(user.id);
    if (_isServerUserId(user.id)) _server((api) => api.post<void>('/api/friends/${user.id}/block'));
    final remaining = state.relationships
        .where((r) => r.targetUser.id != user.id)
        .toList();
    final nextLinks = Map<String, CategoryPartnerLink>.from(state.partnerLinks)
      ..removeWhere((_, link) => link.partner.id == user.id);
    state = state.copyWith(
      relationships: [
        ...remaining,
        FriendRelationship(
          id: 'block_${user.id}',
          targetUser: user,
          status: FriendStatus.blocked,
          createdAt: DateTime.now(),
        ),
      ],
      partnerLinks: nextLinks,
    );
  }

  /// 차단 해제
  void unblockUser(String uid) {
    if (_isServerUserId(uid)) _server((api) => api.delete<void>('/api/friends/$uid/block'));
    state = state.copyWith(
      relationships: state.relationships
          .where((r) => !(r.targetUser.id == uid && r.status == FriendStatus.blocked))
          .toList(),
    );
  }

  /// 커플·군대·결혼 카테고리 1:1 파트너 연결 (`categoryId` 기준 독립 관리)
  Future<void> connectCategoryPartner({
    required String categoryKey,
    String? categoryId,
    required AppUser partner,
  }) async {
    final linkKey =
        (categoryId != null && categoryId.isNotEmpty) ? categoryId : categoryKey;
    final uids = [state.myProfile.id, partner.id]..sort();
    final roomId = '${linkKey}_${uids.join('_')}';
    final link = CategoryPartnerLink(
      categoryKey: linkKey,
      partner: partner,
      roomId: roomId,
      connectedAt: DateTime.now(),
    );

    final nextLinks = Map<String, CategoryPartnerLink>.from(state.partnerLinks)
      ..[linkKey] = link;
    state = state.copyWith(partnerLinks: nextLinks);

    // 로컬 카테고리 문서에 `partnerUid` 저장 (categoryId가 있으면 해당 인스턴스만!)
    _updateCategoryPartnerMetadata(
      categoryKey: categoryKey,
      categoryId: categoryId,
      partnerUid: partner.id,
      partnerRoomId: roomId,
    );

    // 서버 공유방 생성/참가 — 서로 친구인 두 사람만 (서버가 검증)
    if (_isServerUserId(partner.id)) {
      await _server((api) => api.post<Map<String, dynamic>>(
            '/api/shared-rooms/${Uri.encodeComponent(roomId)}/join',
            data: {'type': 'CATEGORY_PARTNER', 'partnerUserId': partner.id},
          ));
    }

    _attachPartnerSyncStream(linkKey, roomId, categoryId: categoryId);
  }

  /// 카테고리 파트너 연결 해제 (`categoryId` 지정 시 해당 인스턴스만 해제)
  void disconnectCategoryPartner(String categoryKey, {String? categoryId}) {
    final linkKey =
        (categoryId != null && categoryId.isNotEmpty) ? categoryId : categoryKey;
    _partnerSubs.remove(linkKey)?.cancel();
    _partnerVersions.remove(linkKey);
    final roomId = state.partnerLinks[linkKey]?.roomId ??
        (categoryId == null ? state.partnerLinks[categoryKey]?.roomId : null);
    if (roomId != null) {
      _server((api) => api.delete<void>('/api/shared-rooms/${Uri.encodeComponent(roomId)}/members/me'));
    }

    final nextLinks = Map<String, CategoryPartnerLink>.from(state.partnerLinks)
      ..remove(linkKey);
    state = state.copyWith(partnerLinks: nextLinks);

    _updateCategoryPartnerMetadata(
      categoryKey: categoryKey,
      categoryId: categoryId,
      partnerUid: null,
      partnerRoomId: null,
    );
  }

  void _updateCategoryPartnerMetadata({
    required String categoryKey,
    String? categoryId,
    required String? partnerUid,
    required String? partnerRoomId,
  }) {
    try {
      final categories = ref.read(categoryListProvider);
      final hasId = categoryId != null && categoryId.isNotEmpty;
      final matching = hasId
          ? categories.where((c) => c.id == categoryId).toList()
          : categories.where((c) => c.categoryKey == categoryKey).toList();

      // 상대방 수락 시 해당 카테고리(커플/군대/웨딩)가 대시보드에 없으면 자동 생성
      if (matching.isEmpty && partnerUid != null && !hasId) {
        final (name, emoji, colorHex) = switch (categoryKey) {
          'couple' => ('커플', 'simple_heart', '#FF8DA1'),
          'military' => ('군대 (곰신)', 'simple_medal', '#A3E635'),
          'wedding' => ('결혼 준비', 'simple_ring', '#FDA4AF'),
          _ => ('공유 카테고리', 'simple_star', '#FFE699'),
        };
        final created = ref.read(categoryListProvider.notifier).addCategory(
              categoryKey: categoryKey,
              name: name,
              emoji: emoji,
              colorHex: colorHex,
            );
        ref.read(categoryListProvider.notifier).updateCategory(
              created.copyWith(
                metadata: {
                  'isInitialized': true,
                  'partnerUid': partnerUid,
                  'partnerRoomId': partnerRoomId,
                  'coEditors': [state.myProfile.id, partnerUid],
                },
              ),
            );
        return;
      }

      for (final cat in matching) {
        final meta = Map<String, dynamic>.from(cat.metadata ?? {});
        if (partnerUid == null) {
          meta.remove('partnerUid');
          meta.remove('partnerRoomId');
          meta.remove('coEditors');
        } else {
          meta['partnerUid'] = partnerUid;
          meta['partnerRoomId'] = partnerRoomId;
          meta['coEditors'] = [state.myProfile.id, partnerUid];
        }
        ref
            .read(categoryListProvider.notifier)
            .updateCategory(cat.copyWith(metadata: meta));
      }
    } catch (_) {}
  }

  /// 양측 공동 작업자(Co-Editor) 변경 사항을 서버 공유방으로 즉시 푸시
  Future<void> pushSharedCategoryUpdate({
    required String categoryKey,
    String? categoryId,
    required Map<String, dynamic> sharedMetadata,
  }) async {
    final linkKey =
        (categoryId != null && categoryId.isNotEmpty) ? categoryId : categoryKey;
    final link = state.partnerLinks[linkKey] ??
        (categoryId == null ? state.partnerFor(categoryKey) : null);
    if (link == null) return;
    final res = await _server((api) => api.put<Map<String, dynamic>>(
          '/api/shared-rooms/${Uri.encodeComponent(link.roomId)}/payload',
          data: {
            'payload': {
              'sharedMetadata': sharedMetadata,
              'updatedBy': state.myProfile.id,
              'updatedAt': DateTime.now().toIso8601String(),
            },
            'merge': true,
          },
        ));
    final v = res?['version'];
    if (v is int) _partnerVersions[linkKey] = v;
  }

  /// 고유 `categoryId` 우선으로 연결된 파트너 정보를 조회한다 (레거시 키 폴백 포함).
  CategoryPartnerLink? resolvePartnerLink({
    required String categoryKey,
    String? categoryId,
    Map<String, dynamic>? categoryMetadata,
  }) {
    if (categoryId != null && categoryId.isNotEmpty) {
      final byId = state.partnerLinks[categoryId];
      if (byId != null) return byId;
    }
    final isIsolated = categoryMetadata?['isolatedInstance'] == true;
    if (!isIsolated) {
      final byKey = state.partnerFor(categoryKey);
      if (byKey != null) return byKey;
    }
    final metaPartnerUid = (categoryMetadata?['partnerUid'] as String?)?.trim();
    if (metaPartnerUid != null && metaPartnerUid.isNotEmpty) {
      final metaRoomId =
          (categoryMetadata?['partnerRoomId'] as String?)?.trim();
      final friendMatch = state.friends.where((f) => f.uid == metaPartnerUid);
      final partnerUser = friendMatch.isNotEmpty
          ? friendMatch.first
          : AppUser(
              id: metaPartnerUid,
              nickname: '파트너',
              tag: '0000',
            );
      return CategoryPartnerLink(
        categoryKey: categoryKey,
        partner: partnerUser,
        connectedAt: DateTime.now(),
        roomId: (metaRoomId != null && metaRoomId.isNotEmpty)
            ? metaRoomId
            : '${categoryId ?? categoryKey}_$metaPartnerUid',
      );
    }
    return null;
  }

  /// 로컬 공유 동기화 큐(`LocalStoreKeys.partnerSharedQueue`)에서 대기/반영 항목 목록을 읽는다.
  List<Map<String, dynamic>> readSharedSyncQueue() {
    final store = ref.read(localStoreProvider);
    final raw = store.readString(LocalStoreKeys.partnerSharedQueue);
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// 결혼·커플 파트너 또는 여행 동행인에게 캘린더 일정을 자동 공유/동기화한다.
  ///
  /// - 서버 미연결(오프라인) 상태에서도 로컬 공유 동기화 큐(`partnerSharedQueue`)와
  ///   카테고리 `metadata['sharedCalendarEvents']`에 즉시 반영되어 유실되지 않는다.
  /// - 온라인/로그인 상태면 `/api/shared-rooms/{roomId}/payload`로도 즉시 푸시한다.
  Future<bool> syncSharedCalendarEvent({
    required String eventId,
    required String categoryKey,
    required String categoryId,
    required String title,
    required DateTime startDate,
    DateTime? endDate,
    required String sourceType,
    bool isAllDay = true,
    String? time,
    List<String> targetUids = const [],
    List<String> targetNames = const [],
    String? explicitRoomId,
  }) async {
    final cats = ref.read(categoryListProvider);
    final catMatch = cats.where((c) => c.id == categoryId && !c.isDeleted);
    final liveCat = catMatch.isNotEmpty ? catMatch.first : null;

    final partnerLink = resolvePartnerLink(
      categoryKey: categoryKey,
      categoryId: categoryId,
      categoryMetadata: liveCat?.metadata,
    );

    final effectiveUids = <String>{
      ...targetUids.where((u) => u.trim().isNotEmpty),
      if (partnerLink != null && partnerLink.partner.uid.isNotEmpty)
        partnerLink.partner.uid,
    }.toList();

    if (effectiveUids.isEmpty) return false;

    final effectiveNames = <String>{
      ...targetNames.where((n) => n.trim().isNotEmpty),
      if (partnerLink != null && partnerLink.partner.nickname.isNotEmpty)
        partnerLink.partner.nickname,
    }.toList();

    final roomId = (explicitRoomId != null && explicitRoomId.isNotEmpty)
        ? explicitRoomId
        : (partnerLink?.roomId ?? '${categoryKey}_$categoryId');

    final entry = <String, dynamic>{
      'id': eventId,
      'categoryKey': categoryKey,
      'categoryId': categoryId,
      'roomId': roomId,
      'sourceType': sourceType,
      'title': title,
      'startDate': startDate.toIso8601String(),
      if (endDate != null) 'endDate': endDate.toIso8601String(),
      'isAllDay': isAllDay,
      if (time != null && time.isNotEmpty) 'time': time,
      'targetUids': effectiveUids,
      'targetNames': effectiveNames,
      'updatedBy': state.myProfile.id,
      'updatedAt': DateTime.now().toIso8601String(),
      'syncedToServer': false,
    };

    // 1) 로컬 공유 동기화 큐에 영속 저장 (오프라인 완전 방어)
    final store = ref.read(localStoreProvider);
    final queue = List<Map<String, dynamic>>.from(readSharedSyncQueue())
      ..removeWhere((e) => e['id'] == eventId);
    queue.add(entry);
    if (queue.length > 200) {
      queue.removeRange(0, queue.length - 200);
    }
    store.writeString(LocalStoreKeys.partnerSharedQueue, jsonEncode(queue));

    // 2) 카테고리 metadata['sharedCalendarEvents']에 공유 페이로드 미러링
    if (liveCat != null) {
      final meta = Map<String, dynamic>.from(liveCat.metadata ?? const {});
      final existingList = (meta['sharedCalendarEvents'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList() ??
          <Map<String, dynamic>>[];
      existingList.removeWhere((e) => e['id'] == eventId);
      existingList.add(entry);
      meta['sharedCalendarEvents'] = existingList;
      ref
          .read(categoryListProvider.notifier)
          .updateCategory(liveCat.copyWith(metadata: meta));
    }

    // 3) 서버 연결 시 공유방 페이로드 즉시 푸시 (오프라인/실패 시 예외 무시)
    final res = await _server((api) => api.put<Map<String, dynamic>>(
          '/api/shared-rooms/${Uri.encodeComponent(roomId)}/payload',
          data: {
            'payload': {
              'sharedMetadata': {
                'lastSharedCalendarEvent': entry,
              },
              'updatedBy': state.myProfile.id,
              'updatedAt': entry['updatedAt'],
            },
            'merge': true,
          },
        ));
    if (res != null) {
      final v = res['version'];
      if (v is int) _partnerVersions[categoryId] = v;
      entry['syncedToServer'] = true;
      store.writeString(LocalStoreKeys.partnerSharedQueue, jsonEncode(queue));
    }

    return true;
  }

  /// 내 프로필을 서버에 반영 (닉네임·태그·아바타·사진). 다른 사람이 이미 쓰는 핸들이면 서버가 409 → 무시.
  Future<void> _syncMyProfileToServer(AppUser profile) async {
    final photo = profile.profileImageUrl;
    final serverPhoto = ref.read(currentUserProvider)?.profileImageUrl;
    // 서버는 "내가 하루칩에 올린 사진"(또는 지금 서버 값)만 받는다 (보안 리뷰 M-3).
    // 기기 로컬 경로·외부 URL 은 보내지 않아야 닉네임 등 다른 변경까지 거절되지 않는다.
    final sendPhoto = photo == null || photo.isEmpty
        ? ''
        : (photo == serverPhoto || photo.contains('/api/files/') ? photo : null);
    final res = await _server((api) => api.patch<Map<String, dynamic>>('/api/users/me', data: {
          'nickname': profile.nickname,
          'tag': profile.tag,
          'avatarIcon': profile.avatarIcon,
          if (sendPhoto != null) 'profileImageUrl': sendPhoto,
        }));
    if (res != null) AuthService.instance.updateCurrentUser(AppUser.fromJson(res));
  }

  /// 파트너 공유방을 주기적으로 불러와 상대가 바꾼 sharedMetadata 를 내 카테고리에 합친다.
  void _attachPartnerSyncStream(
    String linkKey,
    String roomId, {
    String? categoryId,
  }) {
    _partnerSubs[linkKey]?.cancel();
    if (_api == null) return;
    Future<void> poll() async {
      final data = await _server((api) => api.get<Map<String, dynamic>>(
            '/api/shared-rooms/${Uri.encodeComponent(roomId)}',
          ));
      if (data == null) return;
      final version = data['version'];
      if (version is int && _partnerVersions[linkKey] == version) return;
      if (version is int) _partnerVersions[linkKey] = version;
      final payload = data['payload'];
      final remoteMeta = payload is Map ? payload['sharedMetadata'] : null;
      if (remoteMeta is Map) {
        try {
          final categories = ref.read(categoryListProvider);
          final targetId = (categoryId != null && categoryId.isNotEmpty)
              ? categoryId
              : (categories.any((c) => c.id == linkKey) ? linkKey : null);
          for (final cat in categories) {
            final matches =
                targetId != null ? cat.id == targetId : cat.categoryKey == linkKey;
            if (matches) {
              final merged = Map<String, dynamic>.from(cat.metadata ?? {})
                ..addAll(Map<String, dynamic>.from(remoteMeta));
              ref
                  .read(categoryListProvider.notifier)
                  .updateCategory(cat.copyWith(metadata: merged));
            }
          }
        } catch (_) {}
      }
    }

    poll();
    _partnerSubs[linkKey] = Timer.periodic(kPartnerPollInterval, (_) => poll());
  }
}

final friendSystemProvider =
    NotifierProvider<FriendSystemNotifier, FriendSystemState>(
  FriendSystemNotifier.new,
);

/// 앱 전역 단일 표준 사용자 프로바이더 (`AppUser`)
///
/// 서버 로그인 사용자, `UserSession`, `FriendSystemState.myProfile`,
/// `LegalConsentState` 에 분산되어 있던 사용자 정보를 단일 `AppUser`로 통합 제공한다.
final currentAppUserProvider = Provider<AppUser>((ref) {
  final friendProfile = ref.watch(friendSystemProvider).myProfile;
  final sessionUser = ref.watch(userSessionProvider).currentUser;
  final authUser = ref.watch(currentUserProvider);
  final legalConsent = ref.watch(legalConsentProvider);

  final resolvedId = sessionUser?.id ??
      authUser?.id ??
      (friendProfile.id.isNotEmpty ? friendProfile.id : 'local_user_self');

  final resolvedEmail = (authUser?.email.isNotEmpty ?? false)
      ? authUser!.email
      : (sessionUser?.email.isNotEmpty ?? false)
          ? sessionUser!.email
          : friendProfile.email;

  final resolvedProvider = (authUser?.provider.isNotEmpty ?? false)
      ? authUser!.provider
      : (sessionUser?.provider.isNotEmpty ?? false)
          ? sessionUser!.provider
          : friendProfile.provider;

  return friendProfile.copyWith(
    id: resolvedId,
    email: resolvedEmail,
    provider: resolvedProvider,
    profileImageUrl:
        friendProfile.profileImageUrl ?? sessionUser?.profileImageUrl ?? authUser?.profileImageUrl,
    marketingAgreedAt:
        legalConsent.marketingAgreedAt ?? friendProfile.marketingAgreedAt,
    createdAt: authUser?.createdAt ??
        sessionUser?.createdAt ??
        friendProfile.createdAt,
  );
});

/// 내 프로필 실시간 스트림 (예전 Firestore `users/{uid}` 문서 구독 대체).
/// 서버 로그인 사용자가 바뀔 때마다 `AppUser.toJson()` 맵을 내보낸다. 비로그인/다른 uid 면 null.
Stream<Map<String, dynamic>?>? watchUserProfileDocument(String uid) {
  if (uid.isEmpty || uid == 'local_user_self') return null;
  return AuthService.instance.authStateChanges
      .map((u) => (u != null && u.id == uid) ? u.toJson() : null);
}
