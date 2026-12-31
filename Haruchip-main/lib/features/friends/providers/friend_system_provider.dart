import 'dart:async';
import '../../../core/sample_data.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_registry.dart';
import '../../../core/security/input_sanitizer.dart';
import '../../../core/utils/compact_id.dart';
import '../../../services/api/haruchip_api.dart';
import '../../../services/auth/auth_service.dart';
import '../../../services/storage/local_store.dart';
import '../../../services/storage/user_session.dart';
import '../../auth/providers/auth_provider.dart';
import '../../categories/models/category.dart';
import '../../categories/providers/category_provider.dart';
import '../../couple/models/couple_relationship.dart';
import '../../couple/providers/couple_provider.dart';
import '../../onboarding/providers/legal_consent_provider.dart';
import '../../travel/models/trip_item.dart';
import '../../travel/providers/travel_provider.dart';
import '../models/battle_tag_user.dart';

const String _kFriendSystemStoreKey = 'haruchip.friends.system.v1';
const String _kHandledShareReqIdsStoreKey = 'haruchip.friends.handledShareReqs.v1';
const String _kTrackedOutgoingShareReqsStoreKey =
    'haruchip.friends.trackedOutgoingShares.v1';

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
  Timer? _serverRefreshTimer;
  bool _isApplyingRemoteTripSync = false;
  bool _isApplyingRemoteCategorySync = false;

  /// 테스트에서 특정 `linkKey`의 10초 주기 파트너 폴링 타이머 활성 여부를 검증하기 위한 헬퍼
  @visibleForTesting
  bool hasActivePartnerTimer(String linkKey) =>
      _partnerSubs[linkKey]?.isActive ?? false;

  /// 컨테이너가 폐기된 뒤(테스트 종료·로그아웃 등) 비동기 후속 작업이 ref 를 읽어
  /// "already disposed" 로 터지지 않도록 막는 플래그.
  bool _disposed = false;

  HaruchipApi? get _api => _disposed ? null : ref.read(haruchipApiProvider);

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
    _disposed = false;
    final store = ref.watch(localStoreProvider);
    final authUser = ref.watch(currentUserProvider);
    final sessionUser = ref.watch(userSessionProvider).currentUser;

    ref.onDispose(() {
      _disposed = true;
      _serverRefreshTimer?.cancel();
      _serverRefreshTimer = null;
      for (final t in _partnerSubs.values) {
        t.cancel();
      }
      _partnerSubs.clear();
      _partnerVersions.clear();
    });

    listenSelf((_, next) {
      store.writeString(_kFriendSystemStoreKey, jsonEncode(next.toJson()));
    });

    _loadHandledShareReqIds(store);
    _loadTrackedOutgoingShareRequests(store);

    // 로그인 상태에서는 친구·카테고리 연동 요청 수락 감지를 15초 주기로 자동 폴링한다.
    if (authUser != null && _api != null) {
      _serverRefreshTimer?.cancel();
      _serverRefreshTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => unawaited(refreshFromServer()),
      );
    }

    // 공유된 여행 1건이 수정되면 자동으로 상대방 공유방에 실시간 푸시 (원격 반영 에코 차단)
    ref.listen<List<TripItem>>(travelTripListProvider, (prev, next) {
      if (_isApplyingRemoteTripSync || prev == null) return;
      final prevById = {for (final t in prev) t.id: t};
      for (final trip in next) {
        if (trip.detachedFromShared) continue;
        final linkPrefix = 'travel_trip:${trip.id}';
        final hasSharedRoom = state.partnerLinks.keys.any(
              (k) => k == linkPrefix || k.startsWith('$linkPrefix:'),
            ) ||
            (trip.linkedRoomId != null &&
                trip.linkedRoomId!.startsWith('travel_trip_'));
        if (!hasSharedRoom) continue;
        final before = prevById[trip.id];
        if (before != null &&
            jsonEncode(before.toJson()) == jsonEncode(trip.toJson())) {
          continue;
        }
        unawaited(pushSharedTripUpdate(trip));
      }
    });

    // 공유 연결된 카테고리의 허용 메타데이터가 수정되면 자동으로 상대방 공유방에 실시간 푸시
    ref.listen<List<Category>>(categoryListProvider, (prev, next) {
      if (_isApplyingRemoteCategorySync || prev == null) return;
      final prevById = {for (final c in prev) c.id: c};
      for (final cat in next) {
        final link = resolvePartnerLink(
          categoryKey: cat.categoryKey,
          categoryId: cat.id,
          categoryMetadata: cat.metadata,
        );
        if (link == null) continue;
        final nextSafeMeta = sanitizeSharedCategoryMetadata(
          cat.metadata ?? const <String, dynamic>{},
        );
        if (nextSafeMeta.isEmpty) continue;
        final before = prevById[cat.id];
        final prevSafeMeta = sanitizeSharedCategoryMetadata(
          before?.metadata ?? const <String, dynamic>{},
        );
        if (jsonEncode(prevSafeMeta) == jsonEncode(nextSafeMeta)) continue;
        unawaited(
          pushSharedCategoryUpdate(
            categoryKey: cat.categoryKey,
            categoryId: cat.id,
            sharedMetadata: nextSafeMeta,
          ),
        );
      }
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
              email: server.email.isNotEmpty
                  ? server.email
                  : restored.myProfile.email,
              provider: server.provider,
              nickname: server.nickname,
              tag: server.tag,
              avatarIcon: server.avatarIcon,
              profileImageUrl: server.profileImageUrl ?? restored.myProfile.profileImageUrl,
            ),
          );
        }
        for (final entry in restored.partnerLinks.entries) {
          if (entry.key.startsWith('travel_trip:')) {
            final tripId = entry.key.substring('travel_trip:'.length);
            Future.microtask(
              () => _attachTripSyncStream(entry.key, entry.value.roomId, tripId),
            );
          } else {
            Future.microtask(
              () => _attachPartnerSyncStream(entry.key, entry.value.roomId),
            );
          }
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
          nickname: '하루칩',
          tag: generateBattleTag(),
          avatarIcon: 'simple_chick',
          createdAt: DateTime.now(),
        );
    if (server != null) Future.microtask(refreshFromServer);

    return FriendSystemState(myProfile: initialProfile);
  }

  /// 내 닉네임 / 4자리 태그 / 아바타 / 사진 수정 (`users/{uid}` 즉시 상태 갱신 + 변경 필드만 동기화)
  bool updateMyProfile({
    String? nickname,
    String? tag,
    String? avatarIcon,
    String? photoUrl,
    bool clearPhotoUrl = false,
  }) {
    final hasNick = nickname != null && nickname.trim().isNotEmpty;
    final nextNick = hasNick ? nickname.trim() : state.myProfile.nickname;
    var nextTag = state.myProfile.tag;
    final hasTag = tag != null && tag.trim().isNotEmpty;
    if (hasTag) {
      final upper = tag.trim().toUpperCase();
      if (!isValidBattleTag(upper)) return false;
      nextTag = upper;
    }
    final safeAvatarIcon = avatarIcon != null
        ? HaruChipIconRegistry.sanitizeServerIconKey(
            avatarIcon,
            fallback: HaruChipIconRegistry.sanitizeServerIconKey(
              state.myProfile.avatarIcon,
            ),
          )
        : null;
    final updated = state.myProfile.copyWith(
      nickname: nextNick,
      tag: nextTag,
      avatarIcon: safeAvatarIcon ?? state.myProfile.avatarIcon,
      profileImageUrl: photoUrl,
      clearProfileImageUrl: clearPhotoUrl,
    );
    state = state.copyWith(myProfile: updated);
    _syncMyProfileToServer(
      updated,
      sendNickname: hasNick,
      sendTag: hasTag,
      sendAvatarIcon: safeAvatarIcon != null,
      sendPhotoUrl: photoUrl != null || clearPhotoUrl,
    );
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

    final safeAvatarIcon = avatarIcon != null
        ? HaruChipIconRegistry.sanitizeServerIconKey(
            avatarIcon,
            fallback: HaruChipIconRegistry.sanitizeServerIconKey(
              state.myProfile.avatarIcon,
            ),
          )
        : null;
    final updated = state.myProfile.copyWith(
      nickname: trimmedNick,
      tag: candidateTag,
      avatarIcon: safeAvatarIcon ?? state.myProfile.avatarIcon,
      profileImageUrl: photoUrl,
      clearProfileImageUrl: clearPhotoUrl,
    );

    // Riverpod 상태 즉시 강제 갱신 + 서버(PATCH /api/users/me) 반영
    state = state.copyWith(myProfile: updated);
    await _syncMyProfileToServer(
      updated,
      sendNickname: true,
      sendTag: true,
      sendAvatarIcon: safeAvatarIcon != null,
      sendPhotoUrl: photoUrl != null || clearPhotoUrl,
    );

    return (
      ok: true,
      error: null,
      profile: updated,
      tagRegenerated: regenerated,
    );
  }

  Future<bool> _isFullHandleTakenByOther(String fullHandle) async {
    final lower = fullHandle.toLowerCase();
    // 1) 로컬 샘플 디렉토리 중복 검사 (오프라인+샘플 모드 전용)
    for (final u in _samples) {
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
    await _refreshCategoryShareRequestsFromServer();
  }

  /// 자동 연결 처리를 마쳤거나 수동 해제한 수락 완료(`ACCEPTED`) 발신 요청 ID 영속 캐시
  final Set<String> _handledAcceptedOutgoingShareReqIds = <String>{};

  /// 백엔드 `GET /api/category-share-requests`가 `PENDING`만 반환하더라도
  /// 요청자(A)가 수락을 감지할 수 있도록 내가 보낸 발신 요청을 영속 추적한다.
  final Map<String, CategoryShareRequest> _trackedOutgoingShareReqs = {};

  void _loadTrackedOutgoingShareRequests(LocalStore store) {
    _trackedOutgoingShareReqs.clear();
    final raw = store.readString(_kTrackedOutgoingShareReqsStoreKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is! Map) continue;
          try {
            final req =
                CategoryShareRequest.fromJson(Map<String, dynamic>.from(item));
            if (req.id.isNotEmpty && req.roomId.isNotEmpty) {
              _trackedOutgoingShareReqs[req.id] = req;
            }
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  void _persistTrackedOutgoingShareRequests() {
    try {
      final store = ref.read(localStoreProvider);
      final list = _trackedOutgoingShareReqs.values.toList();
      if (list.length > 80) {
        list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        list.removeRange(80, list.length);
        _trackedOutgoingShareReqs
          ..clear()
          ..addEntries(list.map((r) => MapEntry(r.id, r)));
      }
      store.writeString(
        _kTrackedOutgoingShareReqsStoreKey,
        jsonEncode(list.map((r) => r.toJson()).toList()),
      );
    } catch (_) {}
  }

  void _trackOutgoingShareRequest(CategoryShareRequest req) {
    if (req.id.isEmpty || req.roomId.isEmpty) return;
    if (_handledAcceptedOutgoingShareReqIds.contains(req.id)) return;
    _trackedOutgoingShareReqs[req.id] = req;
    _persistTrackedOutgoingShareRequests();
  }

  void _untrackOutgoingShareRequest(String reqId) {
    if (_trackedOutgoingShareReqs.remove(reqId) != null) {
      _persistTrackedOutgoingShareRequests();
    }
  }

  void _loadHandledShareReqIds(LocalStore store) {
    _handledAcceptedOutgoingShareReqIds.clear();
    final raw = store.readString(_kHandledShareReqIdsStoreKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        for (final item in decoded) {
          if (item is String && item.isNotEmpty) {
            _handledAcceptedOutgoingShareReqIds.add(item);
          }
        }
      }
    } catch (_) {}
  }

  void _markHandledShareReqId(String reqId) {
    if (reqId.isEmpty) return;
    if (_handledAcceptedOutgoingShareReqIds.add(reqId)) {
      try {
        final store = ref.read(localStoreProvider);
        final list = _handledAcceptedOutgoingShareReqIds.toList();
        if (list.length > 300) {
          list.removeRange(0, list.length - 300);
          _handledAcceptedOutgoingShareReqIds
            ..clear()
            ..addAll(list);
        }
        store.writeString(_kHandledShareReqIdsStoreKey, jsonEncode(list));
      } catch (_) {}
    }
  }

  String _buildSafeTripRoomCode(String tripId, List<String> sortedUids) {
    final safeTripToken = toCompactAsciiToken(tripId, maxLength: 24);
    return 'travel_trip_${safeTripToken}_${sortedUids.join('_')}';
  }

  String _buildSafeCategoryRoomCode(
    String categoryKey,
    String? categoryId,
    List<String> sortedUids,
  ) {
    if (categoryId != null && categoryId.isNotEmpty) {
      final prefix = categoryId.startsWith('cat-')
          ? 'cat-${toCompactAsciiToken(categoryId.substring(4), maxLength: 24)}'
          : toCompactAsciiToken(categoryKey, maxLength: 24);
      return '${prefix}_${sortedUids.join('_')}';
    }
    return '${categoryKey}_${sortedUids.join('_')}';
  }

  static final RegExp _validSharedRoomCodePattern = RegExp(
    r'^(?:MIL-[A-Za-z0-9-]{4,56}|(?:[a-z_]{2,32}|cat-[A-Za-z0-9-]{1,36}|travel_trip_[A-Za-z0-9-]{1,32})_[A-Za-z0-9-]+_[A-Za-z0-9-]+)$',
  );

  bool _isValidSharedRoomCode(String roomId) =>
      roomId.length <= 128 && _validSharedRoomCodePattern.hasMatch(roomId);

  /// 서버에서 받은 상대방 공유 메타데이터 병합 시 허용하는 도메인 키 화이트리스트.
  /// 제어용 키(`partnerUid`, `partnerRoomId`, `coEditors`, `isolatedInstance`, `linkedRoomId`,
  /// `roomLinks`, `isInitialized`) 덮어쓰기를 차단한다.
  static const Set<String> _kAllowedSharedMetadataKeys = {
    // 공통 / 표시
    'coupleStartDate',
    'coupleReunions',
    'partnerName',
    'myName',
    'anniversaryTitle',
    'coupleNote',
    'anniversaries',
    'sharedCalendarEvents',
    // 군대
    'soldierName',
    'enlistDate',
    'dischargeDate',
    'branch',
    'militaryBranch',
    'nextLeaveDate',
    'leaves',
    'militaryNote',
    // 결혼 준비
    'weddingDate',
    'venueName',
    'groomName',
    'brideName',
    'weddingBudget',
    'weddingNote',
    // 여행 / 공통 메모
    'tripNote',
    'memo',
  };

  /// 상대방 공유 페이로드(`categorySnapshot` / `sharedMetadata`)를 화이트리스트 기준으로 정화한다.
  static Map<String, dynamic> sanitizeSharedCategoryMetadata(
    Map<dynamic, dynamic> raw,
  ) {
    final clean = <String, dynamic>{};
    for (final entry in raw.entries) {
      final key = entry.key.toString();
      if (!_kAllowedSharedMetadataKeys.contains(key)) continue;
      clean[key] = entry.value;
    }
    return clean;
  }

  /// 서버의 카테고리 연동 요청 목록 동기화 (V9 미배포 서버 404/405 시 로컬 상태 안전 유지)
  Future<void> _refreshCategoryShareRequestsFromServer() async {
    final api = _api;
    if (api == null || ref.read(currentUserProvider) == null) return;
    try {
      final rawList = await api.get<List<dynamic>>('/api/category-share-requests');
      if (rawList == null) return;
      final serverReqs = <CategoryShareRequest>[];
      for (final raw in rawList) {
        if (raw is! Map) continue;
        try {
          serverReqs.add(
            CategoryShareRequest.fromJson(Map<String, dynamic>.from(raw)),
          );
        } catch (_) {}
      }
      final serverIds = serverReqs.map((r) => r.id).toSet();
      final localOnly = state.categoryShareRequests
          .where(
            (r) =>
                !serverIds.contains(r.id) &&
                (r.id.startsWith('csr-') || r.id.startsWith('csr_local_')),
          )
          .toList();
      state = state.copyWith(
        categoryShareRequests: [...localOnly, ...serverReqs],
      );

      // 1) 서버가 직접 내려준 outgoing PENDING 요청을 영속 추적 목록에 동기화
      final pendingOutgoingServerIds = <String>{};
      for (final req in serverReqs) {
        if (req.isOutgoing && req.isPending) {
          pendingOutgoingServerIds.add(req.id);
          _trackOutgoingShareRequest(req);
        }
      }

      // 2) 요청자(A) 측 자동 연결: 서버가 ACCEPTED를 직접 반환한 경우 즉시 연결
      for (final req in serverReqs) {
        if (!req.isOutgoing ||
            req.status != CategoryShareRequestStatus.accepted) {
          continue;
        }
        if (_handledAcceptedOutgoingShareReqIds.contains(req.id)) {
          // 이미 연결을 마친 요청 — 서버 목록에서 빠지도록 확인(ack)만 다시 보낸다
          unawaited(_ackShareRequest(req.id));
          continue;
        }
        final partner = req.toUser;
        if (partner.id.isEmpty ||
            state.isBlocked(partner.id) ||
            !state.isFriend(partner.id)) {
          continue;
        }
        _markHandledShareReqId(req.id);
        _untrackOutgoingShareRequest(req.id);
        await _autoConnectAcceptedOutgoingShare(req);
        // 연결을 반영했으니 서버에 확인(ack) → 이후 목록에서 ACCEPTED 요청이 사라진다
        unawaited(_ackShareRequest(req.id));
      }

      // 3) 백엔드 GET /api/category-share-requests가 PENDING만 반환하는 경우 보완:
      //    추적 중인 발신 요청이 PENDING 목록에서 사라졌거나(수락·거절됨) 아직 연결 전이면
      //    해당 공유방(/api/shared-rooms/{roomCode})의 수락 마커를 확인해 A 측도 즉시 연동한다.
      final trackedSnapshot = _trackedOutgoingShareReqs.values.toList();
      for (final tracked in trackedSnapshot) {
        if (_handledAcceptedOutgoingShareReqIds.contains(tracked.id)) {
          _untrackOutgoingShareRequest(tracked.id);
          continue;
        }
        final partner = tracked.toUser;
        if (partner.id.isEmpty || !_isServerUserId(partner.id)) continue;
        if (state.isBlocked(partner.id) || !state.isFriend(partner.id)) {
          _untrackOutgoingShareRequest(tracked.id);
          continue;
        }
        final stillPendingOnServer =
            pendingOutgoingServerIds.contains(tracked.id);
        final alreadyLinked = tracked.isTripScope || tracked.categoryKey == 'travel'
            ? (tracked.targetTripId != null &&
                state.partnerLinks.entries.any((e) {
                  final prefix = 'travel_trip:${tracked.targetTripId}';
                  return (e.key == prefix || e.key.startsWith('$prefix:')) &&
                      e.value.partner.id == partner.id;
                }))
            : ((tracked.categoryId != null &&
                    tracked.categoryId!.isNotEmpty &&
                    state.partnerLinks.containsKey(tracked.categoryId!)) ||
                state.partnerLinks[tracked.categoryKey]?.partner.id ==
                    partner.id);
        if (alreadyLinked) {
          _markHandledShareReqId(tracked.id);
          _untrackOutgoingShareRequest(tracked.id);
          continue;
        }

        // 아직 PENDING 목록에 있더라도 상대가 방금 수락했을 수 있으므로,
        // 목록에서 사라졌을 때를 우선적으로(및 유효 코드일 때) 공유방 존재 여부를 확인한다.
        if (tracked.roomId.isEmpty || !_isValidSharedRoomCode(tracked.roomId)) {
          if (!stillPendingOnServer) {
            _untrackOutgoingShareRequest(tracked.id);
          }
          continue;
        }
        try {
          final roomData = await api.get<Map<String, dynamic>>(
            '/api/shared-rooms/${Uri.encodeComponent(tracked.roomId)}',
          );
          if (roomData != null) {
            final payload = roomData['payload'];
            final acceptedBy =
                payload is Map ? payload['_shareAcceptedBy']?.toString() : null;
            final updatedBy = roomData['updatedBy']?.toString();
            final partnerConfirmed = acceptedBy == partner.id ||
                updatedBy == partner.id ||
                (!stillPendingOnServer);
            if (partnerConfirmed) {
              _markHandledShareReqId(tracked.id);
              _untrackOutgoingShareRequest(tracked.id);
              await _autoConnectAcceptedOutgoingShare(tracked);
            }
          }
        } on ApiException catch (e) {
          // PENDING 목록에서 사라졌는데 공유방도 404면 상대가 거절/취소한 것 → 추적 정리
          if (!stillPendingOnServer && (e.status == 404 || e.status == 403)) {
            _untrackOutgoingShareRequest(tracked.id);
          }
        } catch (_) {}
      }
    } on ApiException catch (e) {
      if (e.status == 404 || e.status == 405) return;
    } catch (_) {}
  }

  /// `POST /api/category-share-requests/{id}/ack` — 수락 결과를 반영했다고 서버에 알린다.
  /// 구버전 서버(404/405)나 일시 오류는 무시한다 (다음 동기화 때 다시 시도).
  Future<void> _ackShareRequest(String requestId) async {
    final api = _api;
    if (api == null || requestId.isEmpty || !requestId.startsWith('csr_')) return;
    try {
      await api.post<void>(
        '/api/category-share-requests/${Uri.encodeComponent(requestId)}/ack',
      );
    } catch (_) {}
  }

  /// 요청자(A)의 현재 카테고리 데이터(커플 시작일·재회 기록 포함)를 공유용 화이트리스트 스냅샷으로 추출한다.
  Map<String, dynamic>? _collectCategoryShareSnapshot({
    required String categoryKey,
    String? categoryId,
  }) {
    try {
      final cats = ref.read(categoryListProvider);
      final target = (categoryId != null && categoryId.isNotEmpty)
          ? cats.where((c) => c.id == categoryId && !c.isDeleted).firstOrNull
          : cats
              .where((c) => c.categoryKey == categoryKey && !c.isDeleted)
              .firstOrNull;
      final combined = <String, dynamic>{};
      if (target?.metadata != null) {
        combined.addAll(sanitizeSharedCategoryMetadata(target!.metadata!));
      }
      if (categoryKey == 'couple' && target != null) {
        final couple = ref.read(coupleByCategoryProvider(target.id));
        combined['coupleStartDate'] = couple.startDate.toIso8601String();
        if (couple.reunions.isNotEmpty) {
          combined['coupleReunions'] =
              couple.reunions.map((r) => r.toJson()).toList();
        }
        if (couple.partnerName.trim().isNotEmpty) {
          combined.putIfAbsent('partnerName', () => couple.partnerName.trim());
        }
      }
      return combined.isEmpty ? null : combined;
    } catch (_) {
      return null;
    }
  }

  /// 공유받은 커플 스냅샷(`coupleStartDate`, `coupleReunions`)을 `coupleByCategoryProvider`에 반영한다.
  void _applyCoupleSnapshotIfPresent(
    String categoryId,
    Map<String, dynamic> safeMeta,
  ) {
    final rawStart = safeMeta['coupleStartDate']?.toString();
    if (rawStart == null || rawStart.isEmpty) return;
    final parsedStart = DateTime.tryParse(rawStart);
    if (parsedStart == null) return;
    final reunions = <ReunionPeriod>[];
    final rawReunions = safeMeta['coupleReunions'];
    if (rawReunions is List) {
      for (final item in rawReunions) {
        if (item is Map) {
          try {
            reunions.add(
              ReunionPeriod.fromJson(Map<String, dynamic>.from(item)),
            );
          } catch (_) {}
        }
      }
    }
    try {
      ref.read(coupleByCategoryProvider(categoryId).notifier).updateRelationship(
            startDate: parsedStart,
            reunions: reunions,
          );
    } catch (_) {}
  }

  /// 내가 보낸 카테고리/여행 연동 요청이 수락(`ACCEPTED`)되었을 때 요청자(A) 측 파트너 링크·공유방 동기화를 자동 시작한다.
  Future<void> _autoConnectAcceptedOutgoingShare(
    CategoryShareRequest req,
  ) async {
    final partner = req.toUser;
    if (req.isTripScope || req.categoryKey == 'travel') {
      final tripId = req.targetTripId?.trim();
      if (tripId == null || tripId.isEmpty) return;
      final baseLinkKey = 'travel_trip:$tripId';
      final alreadyLinkedPartner = state.partnerLinks.entries.any(
        (e) =>
            (e.key == baseLinkKey || e.key.startsWith('$baseLinkKey:')) &&
            e.value.partner.id == partner.id,
      );
      if (alreadyLinkedPartner) return;
      final linkKey = state.partnerLinks.containsKey(baseLinkKey)
          ? '$baseLinkKey:${partner.id}'
          : baseLinkKey;

      final roomId = req.roomId.isNotEmpty
          ? req.roomId
          : _buildSafeTripRoomCode(tripId, [state.myProfile.id, partner.id]..sort());

      try {
        final trips = ref.read(travelTripListProvider);
        final existing = trips.where((t) => t.id == tripId).firstOrNull;
        if (existing != null) {
          final nextIds = <String>{
            ...existing.companionUserIds,
            partner.id,
          }.toList();
          final nextNames = <String>{
            ...existing.companionNames.where((n) => n.trim().isNotEmpty),
            if (partner.nickname.trim().isNotEmpty) partner.nickname.trim(),
          }.toList();
          _isApplyingRemoteTripSync = true;
          try {
            ref.read(travelTripListProvider.notifier).updateTrip(
                  existing.copyWith(
                    linkedRoomId: existing.linkedRoomId ?? roomId,
                    companionUserIds: nextIds,
                    companionNames: nextNames,
                    detachedFromShared: false,
                  ),
                );
          } finally {
            _isApplyingRemoteTripSync = false;
          }
        }
      } catch (_) {}

      final link = CategoryPartnerLink(
        categoryKey: linkKey,
        partner: partner,
        roomId: roomId,
        connectedAt: DateTime.now(),
      );
      state = state.copyWith(
        partnerLinks: Map<String, CategoryPartnerLink>.from(state.partnerLinks)
          ..[linkKey] = link,
      );
      if (_isServerUserId(partner.id)) {
        await _server((api) => api.post<Map<String, dynamic>>(
              '/api/shared-rooms/${Uri.encodeComponent(roomId)}/join',
              data: {'type': 'CATEGORY_PARTNER', 'partnerUserId': partner.id},
            ));
      }
      _attachTripSyncStream(linkKey, roomId, tripId);
      return;
    }

    final linkKey = (req.categoryId != null && req.categoryId!.isNotEmpty)
        ? req.categoryId!
        : req.categoryKey;
    final alreadyLinked = state.partnerLinks.containsKey(linkKey) ||
        state.partnerLinks[req.categoryKey]?.partner.id == partner.id;
    if (alreadyLinked) return;

    await connectCategoryPartner(
      categoryKey: req.categoryKey,
      categoryId: req.categoryId,
      partner: partner,
      explicitRoomId: req.roomId.isNotEmpty ? req.roomId : null,
    );

    // 연결 완료 직후 A의 현재 카테고리 데이터도 공유방에 1회 푸시해 양측 초기 상태를 맞춘다.
    final currentSnapshot = _collectCategoryShareSnapshot(
      categoryKey: req.categoryKey,
      categoryId: req.categoryId,
    );
    if (currentSnapshot != null && currentSnapshot.isNotEmpty) {
      unawaited(
        pushSharedCategoryUpdate(
          categoryKey: req.categoryKey,
          categoryId: req.categoryId,
          sharedMetadata: currentSnapshot,
        ),
      );
    }
  }

  /// 커플 · 여행 · 군대 · 결혼준비 카테고리 연동 요청 전송
  ///
  /// - 전제 조건: 먼저 친구로 수락되어 친구 목록에 떠 있는 사람에게만 요청 가능
  /// - 커플/군대/결혼준비: 카테고리 전체 연동(`scope: category`)
  /// - 여행: 특정 여행 일정 1건(`trip`)만 연동(`scope: trip`)
  Future<({bool ok, String? error, CategoryShareRequest? request})>
      sendCategoryShareRequest({
    required String categoryKey,
    String? categoryId,
    String? categoryName,
    required AppUser target,
    TripItem? trip,
    Map<String, dynamic>? categorySnapshot,
  }) async {
    if (target.id == state.myProfile.id) {
      return (ok: false, error: '자기 자신에게는 요청할 수 없어요.', request: null);
    }
    if (!state.isFriend(target.id)) {
      return (
        ok: false,
        error: '먼저 친구 목록에 등록된 친구에게만 연동 요청을 보낼 수 있어요.',
        request: null,
      );
    }
    if (state.isBlocked(target.id)) {
      return (ok: false, error: '차단한 사용자에게는 요청할 수 없어요.', request: null);
    }

    final isTrip = categoryKey == 'travel';
    if (isTrip && trip == null) {
      return (ok: false, error: '연동할 여행 일정을 선택해 주세요.', request: null);
    }

    // 중복 대기 요청 방지
    final alreadyPending = state.outgoingCategoryRequests.any((r) {
      if (isTrip) {
        return r.isTripScope &&
            r.targetTripId == trip!.id &&
            r.toUser.id == target.id;
      }
      final sameTargetCat = (categoryId != null && categoryId.isNotEmpty)
          ? (r.categoryId == categoryId ||
              (r.categoryId == null && r.categoryKey == categoryKey))
          : r.categoryKey == categoryKey;
      return !r.isTripScope && sameTargetCat && r.toUser.id == target.id;
    });
    if (alreadyPending) {
      return (ok: false, error: '이미 연동 요청을 보냈어요.', request: null);
    }

    final uids = [state.myProfile.id, target.id]..sort();
    final roomId = isTrip
        ? _buildSafeTripRoomCode(trip!.id, uids)
        : _buildSafeCategoryRoomCode(categoryKey, categoryId, uids);

    final resolvedCategorySnapshot = isTrip
        ? null
        : (categorySnapshot ??
            _collectCategoryShareSnapshot(
              categoryKey: categoryKey,
              categoryId: categoryId,
            ));

    final now = DateTime.now();
    var req = CategoryShareRequest(
      id: generateCompactId('csr'),
      categoryKey: categoryKey,
      categoryId: categoryId,
      categoryName: categoryName ?? categoryShareLabelForKey(categoryKey),
      scope: isTrip ? CategoryShareScope.trip : CategoryShareScope.category,
      targetTripId: trip?.id,
      targetTripTitle: trip?.destination,
      tripSnapshot: trip?.toJson(),
      categorySnapshot: resolvedCategorySnapshot,
      roomId: roomId,
      fromUser: state.myProfile,
      toUser: target,
      direction: 'outgoing',
      status: CategoryShareRequestStatus.pending,
      version: 0,
      createdAt: now,
      updatedAt: now,
    );

    final prevReqs = state.categoryShareRequests;
    state = state.copyWith(categoryShareRequests: [req, ...prevReqs]);

    final api = _api;
    if (api != null &&
        ref.read(currentUserProvider) != null &&
        _isServerUserId(target.id)) {
      try {
        final res = await api.post<Map<String, dynamic>>(
          '/api/category-share-requests',
          data: {
            'recipientUserId': target.id,
            'categoryKey': categoryKey,
            'shareScope': req.scope.toJson(),
            if (categoryId != null) 'sourceCategoryId': categoryId,
            'sourceCategoryName': req.categoryName,
            if (trip != null) 'targetTripId': trip.id,
            if (trip != null) 'targetTripTitle': trip.destination,
            'sharedRoomCode': roomId,
            if (trip != null)
              'snapshotPayload': trip.toJson()
            else if (resolvedCategorySnapshot != null)
              'snapshotPayload': resolvedCategorySnapshot,
          },
        );
        if (res != null) {
          final localId = req.id;
          final serverReq = CategoryShareRequest.fromJson(res).copyWith(
            direction: 'outgoing',
            fromUser: state.myProfile,
            toUser: target,
          );
          req = serverReq;
          _trackOutgoingShareRequest(serverReq);
          state = state.copyWith(
            categoryShareRequests: [
              serverReq,
              ...state.categoryShareRequests.where(
                (r) => r.id != localId && r.id != serverReq.id,
              ),
            ],
          );
        }
      } on ApiException catch (e) {
        if (e.status != 404 && e.status != 405) {
          state = state.copyWith(categoryShareRequests: prevReqs);
          return (
            ok: false,
            error: e.message.trim().isNotEmpty
                ? e.message.trim()
                : '연동 요청을 보내지 못했어요.',
            request: null,
          );
        }
      } catch (_) {
        // 오프라인/미연결 상태에서는 로컬 대기 상태 유지
      }
    }

    return (ok: true, error: null, request: req);
  }

  /// 보낸 카테고리 연동 요청 취소 (`CANCELED`)
  Future<({bool ok, String? error})> cancelCategoryShareRequest(
    String requestId,
  ) async {
    final idx = state.categoryShareRequests.indexWhere(
      (r) => r.id == requestId && r.isOutgoing && r.isPending,
    );
    if (idx < 0) {
      return (ok: false, error: '취소할 연동 요청을 찾을 수 없어요.');
    }
    final prevReqs = state.categoryShareRequests;
    _untrackOutgoingShareRequest(requestId);
    state = state.copyWith(
      categoryShareRequests:
          prevReqs.where((r) => r.id != requestId).toList(),
    );

    final api = _api;
    if (api != null &&
        ref.read(currentUserProvider) != null &&
        !requestId.startsWith('csr_local_')) {
      try {
        await api.delete<void>(
          '/api/category-share-requests/${Uri.encodeComponent(requestId)}',
        );
      } on ApiException catch (e) {
        if (e.status != 404 && e.status != 405) {
          state = state.copyWith(categoryShareRequests: prevReqs);
          return (
            ok: false,
            error: e.message.trim().isNotEmpty
                ? e.message.trim()
                : '연동 요청을 취소하지 못했어요.',
          );
        }
      } catch (_) {}
    }

    return (ok: true, error: null);
  }

  /// 상대방에게서 받은 카테고리 연동 요청 추가 (서버 폴링/테스트 공용)
  void receiveCategoryShareRequest(CategoryShareRequest request) {
    if (state.isBlocked(request.fromUser.id)) return;
    final incoming = request.copyWith(
      direction: 'incoming',
      status: CategoryShareRequestStatus.pending,
    );
    final exists = state.categoryShareRequests.any(
      (r) => r.id == incoming.id && r.isPending,
    );
    if (exists) return;
    state = state.copyWith(
      categoryShareRequests: [incoming, ...state.categoryShareRequests],
    );
  }

  /// 받은 카테고리 연동 요청 수락 (`ACCEPTED`)
  ///
  /// - 커플 / 군대 / 결혼준비: 해당 카테고리 전체 읽기/쓰기 공유 연동 (없으면 자동 생성)
  /// - 여행: 여행 카테고리 전체가 아니라 **요청한 특정 여행 일정 1개만** 연동
  ///   - B에게 여행 카테고리가 없으면 여행 카테고리 자동 생성 후 해당 여행 1개 추가·연동
  ///   - B에게 이미 여행 카테고리가 있으면 기존 여행 목록 안에 해당 여행 1개만 추가·연동
  Future<({bool ok, String? error})> acceptCategoryShareRequest(
    String requestId,
  ) async {
    final idx = state.categoryShareRequests.indexWhere(
      (r) => r.id == requestId && r.isIncoming && r.isPending,
    );
    if (idx < 0) {
      return (ok: false, error: '처리할 카테고리 요청을 찾을 수 없어요.');
    }
    final req = state.categoryShareRequests[idx];
    final prevReqs = state.categoryShareRequests;

    // 서버에 수락 반영 (V9 미배포 404/405 시 로컬 수락 처리 진행)
    final api = _api;
    if (api != null &&
        ref.read(currentUserProvider) != null &&
        !requestId.startsWith('csr_local_')) {
      try {
        await api.post<void>(
          '/api/category-share-requests/${Uri.encodeComponent(requestId)}/accept',
        );
      } on ApiException catch (e) {
        if (e.status != 404 && e.status != 405) {
          return (
            ok: false,
            error: e.message.trim().isNotEmpty
                ? e.message.trim()
                : '카테고리 요청을 수락하지 못했어요.',
          );
        }
      } catch (_) {}
    }

    // 수락된 요청 상태 업데이트
    final updatedReqs = [
      for (final r in prevReqs)
        if (r.id == requestId)
          r.copyWith(
            status: CategoryShareRequestStatus.accepted,
            updatedAt: DateTime.now(),
          )
        else
          r,
    ];
    state = state.copyWith(categoryShareRequests: updatedReqs);

    if (req.isTripScope) {
      await _applyAcceptedTravelTripShare(req);
    } else {
      await _applyAcceptedCategoryShare(req);
    }

    return (ok: true, error: null);
  }

  /// 받은 카테고리 연동 요청 거절 (`REJECTED`)
  Future<({bool ok, String? error})> rejectCategoryShareRequest(
    String requestId,
  ) async {
    final idx = state.categoryShareRequests.indexWhere(
      (r) => r.id == requestId && r.isIncoming && r.isPending,
    );
    if (idx < 0) {
      return (ok: false, error: '거절할 카테고리 요청을 찾을 수 없어요.');
    }
    final prevReqs = state.categoryShareRequests;
    _untrackOutgoingShareRequest(requestId);
    state = state.copyWith(
      categoryShareRequests:
          prevReqs.where((r) => r.id != requestId).toList(),
    );

    final api = _api;
    if (api != null &&
        ref.read(currentUserProvider) != null &&
        !requestId.startsWith('csr_local_')) {
      try {
        await api.post<void>(
          '/api/category-share-requests/${Uri.encodeComponent(requestId)}/reject',
        );
      } on ApiException catch (e) {
        if (e.status != 404 && e.status != 405) {
          state = state.copyWith(categoryShareRequests: prevReqs);
          return (
            ok: false,
            error: e.message.trim().isNotEmpty
                ? e.message.trim()
                : '카테고리 요청을 거절하지 못했어요.',
          );
        }
      } catch (_) {}
    }

    return (ok: true, error: null);
  }

  /// 커플 · 군대 · 결혼준비 카테고리 전체 연동 적용
  Future<void> _applyAcceptedCategoryShare(CategoryShareRequest req) async {
    final categories = ref.read(categoryListProvider);
    final existing = categories
        .where((c) => !c.isDeleted && c.categoryKey == req.categoryKey)
        .firstOrNull;

    String? targetCategoryId = existing?.id;
    if (existing == null) {
      final (name, emoji, colorHex) = switch (req.categoryKey) {
        'couple' => ('커플', 'simple_heart', '#FF8DA1'),
        'military' => ('군대 (곰신)', 'simple_medal', '#A3E635'),
        'wedding' => ('결혼 준비', 'simple_ring', '#FDA4AF'),
        _ => (req.categoryName.isNotEmpty ? req.categoryName : '공유 카테고리', 'simple_star', '#FFE699'),
      };
      final created = ref.read(categoryListProvider.notifier).addCategory(
            categoryKey: req.categoryKey,
            name: name,
            emoji: emoji,
            colorHex: colorHex,
          );
      targetCategoryId = created.id;
    }

    await connectCategoryPartner(
      categoryKey: req.categoryKey,
      categoryId: targetCategoryId,
      partner: req.fromUser,
      explicitRoomId: req.roomId.isNotEmpty ? req.roomId : null,
    );

    Map<String, dynamic> appliedSafeSnapshot = const <String, dynamic>{};
    if (targetCategoryId != null) {
      final freshCats = ref.read(categoryListProvider);
      final target =
          freshCats.where((c) => c.id == targetCategoryId).firstOrNull;
      if (target != null) {
        final merged = Map<String, dynamic>.from(target.metadata ?? const {});
        // 연동 수락으로 생성/연결된 카테고리는 초기 설정을 건너뛰고 바로 연동 화면으로 진입한다.
        merged['isInitialized'] = true;
        if (req.categorySnapshot != null) {
          final safeSnapshot =
              sanitizeSharedCategoryMetadata(req.categorySnapshot!);
          if (safeSnapshot.isNotEmpty) {
            appliedSafeSnapshot = safeSnapshot;
            merged.addAll(safeSnapshot);
            if (req.categoryKey == 'couple') {
              _applyCoupleSnapshotIfPresent(targetCategoryId, safeSnapshot);
            }
          }
        }
        _isApplyingRemoteCategorySync = true;
        try {
          ref
              .read(categoryListProvider.notifier)
              .updateCategory(target.copyWith(metadata: merged));
        } finally {
          _isApplyingRemoteCategorySync = false;
        }
      }
    }

    // 요청자(A)가 백엔드 PENDING 전용 목록에서도 수락을 즉시 감지할 수 있도록 공유방에 수락 마커를 기록한다.
    final resolvedRoomId = state.partnerLinks[targetCategoryId ?? req.categoryKey]?.roomId ??
        (req.roomId.isNotEmpty ? req.roomId : null);
    if (resolvedRoomId != null &&
        _isServerUserId(req.fromUser.id) &&
        _isValidSharedRoomCode(resolvedRoomId)) {
      await _server(
        (api) => api.put<Map<String, dynamic>>(
          '/api/shared-rooms/${Uri.encodeComponent(resolvedRoomId)}/payload',
          data: {
            'merge': true,
            'payload': {
              '_shareAcceptedBy': state.myProfile.id,
              '_shareAcceptedAt': DateTime.now().toUtc().toIso8601String(),
              '_shareRequestId': req.id,
              if (appliedSafeSnapshot.isNotEmpty)
                'sharedMetadata': appliedSafeSnapshot,
            },
          },
        ),
      );
    }
  }

  /// 여행 특정 일정 1건 연동 적용:
  /// - B에게 여행 카테고리가 없으면 자동 생성 후 해당 여행 1개 추가·연동
  /// - B에게 이미 여행 카테고리가 있으면 기존 여행 목록 안에 해당 여행 1개만 추가·연동
  Future<void> _applyAcceptedTravelTripShare(CategoryShareRequest req) async {
    final categories = ref.read(categoryListProvider);
    var travelCat = categories
        .where((c) => !c.isDeleted && c.categoryKey == 'travel')
        .firstOrNull;

    travelCat ??= ref.read(categoryListProvider.notifier).addCategory(
          categoryKey: 'travel',
          name: '여행',
          emoji: 'simple_airplane',
          colorHex: '#A9DEF9',
        );

    final tripId = req.targetTripId ??
        'shared-trip-${DateTime.now().millisecondsSinceEpoch}';
    final TripItem incomingTrip;
    if (req.tripSnapshot != null) {
      final parsed = TripItem.fromJson(req.tripSnapshot!);
      final companionIds = <String>{
        ...parsed.companionUserIds.where((id) => id != state.myProfile.id),
        req.fromUser.id,
      }.toList();
      final companionNames = <String>{
        ...parsed.companionNames
            .where((n) => n.trim().isNotEmpty && n != state.myProfile.nickname),
        req.fromUser.nickname,
      }.toList();
      incomingTrip = parsed.copyWith(
        id: tripId,
        categoryId: travelCat.id,
        linkedRoomId: req.roomId.isNotEmpty ? req.roomId : parsed.linkedRoomId,
        companionUserIds: companionIds,
        companionNames: companionNames,
        isSharedOwner: false,
        detachedFromShared: false,
      );
    } else {
      final now = DateTime.now();
      incomingTrip = TripItem(
        id: tripId,
        destination: req.targetTripTitle ?? '공유 여행',
        startDate: now,
        endDate: now.add(const Duration(days: 2)),
        themeColorHex: '#0369A1',
        categoryId: travelCat.id,
        linkedRoomId: req.roomId,
        companionUserIds: [req.fromUser.id],
        companionNames: [req.fromUser.nickname],
        isSharedOwner: false,
        detachedFromShared: false,
      );
    }

    final existingTrips = ref.read(travelTripListProvider);
    final tripNotifier = ref.read(travelTripListProvider.notifier);
    _isApplyingRemoteTripSync = true;
    try {
      if (existingTrips.any((t) => t.id == incomingTrip.id)) {
        tripNotifier.updateTrip(incomingTrip);
      } else {
        tripNotifier.addTrip(incomingTrip);
      }
    } finally {
      _isApplyingRemoteTripSync = false;
    }

    final roomId = req.roomId.isNotEmpty
        ? req.roomId
        : _buildSafeTripRoomCode(
            incomingTrip.id,
            [state.myProfile.id, req.fromUser.id]..sort(),
          );
    final baseLinkKey = 'travel_trip:${incomingTrip.id}';
    final existingPartnerEntry = state.partnerLinks.entries
        .where((e) =>
            (e.key == baseLinkKey || e.key.startsWith('$baseLinkKey:')) &&
            e.value.partner.id == req.fromUser.id)
        .firstOrNull;
    final linkKey = existingPartnerEntry?.key ??
        (state.partnerLinks.containsKey(baseLinkKey)
            ? '$baseLinkKey:${req.fromUser.id}'
            : baseLinkKey);
    final link = CategoryPartnerLink(
      categoryKey: linkKey,
      partner: req.fromUser,
      roomId: roomId,
      connectedAt: DateTime.now(),
    );
    state = state.copyWith(
      partnerLinks: Map<String, CategoryPartnerLink>.from(state.partnerLinks)
        ..[linkKey] = link,
    );

    if (_isServerUserId(req.fromUser.id)) {
      await _server((api) => api.post<Map<String, dynamic>>(
            '/api/shared-rooms/${Uri.encodeComponent(roomId)}/join',
            data: {'type': 'CATEGORY_PARTNER', 'partnerUserId': req.fromUser.id},
          ));
      // 요청자(A) 측 수락 자동 감지를 위한 수락 마커 및 초기 여행 스냅샷 기록 (폴링 키 'sharedTrip'과 통일)
      await _server((api) => api.put<Map<String, dynamic>>(
            '/api/shared-rooms/${Uri.encodeComponent(roomId)}/payload',
            data: {
              'merge': true,
              'payload': {
                '_shareAcceptedBy': state.myProfile.id,
                '_shareAcceptedAt': DateTime.now().toUtc().toIso8601String(),
                '_shareRequestId': req.id,
                'sharedTrip': incomingTrip.toJson(),
                'updatedBy': state.myProfile.id,
              },
            },
          ));
    }
    _attachTripSyncStream(linkKey, roomId, incomingTrip.id);
  }

  /// 공유된 여행 1건 변경 사항을 연결된 모든 동행 공유방에 낙관적 락(`expectedVersion`)으로 푸시
  Future<void> pushSharedTripUpdate(TripItem trip) async {
    if (trip.detachedFromShared) return;
    final baseLinkKey = 'travel_trip:${trip.id}';
    final targets = <({String linkKey, String roomId})>[];
    for (final entry in state.partnerLinks.entries) {
      if (entry.key == baseLinkKey || entry.key.startsWith('$baseLinkKey:')) {
        if (entry.value.roomId.isNotEmpty) {
          targets.add((linkKey: entry.key, roomId: entry.value.roomId));
        }
      }
    }
    if (targets.isEmpty &&
        trip.linkedRoomId != null &&
        trip.linkedRoomId!.isNotEmpty) {
      targets.add((linkKey: baseLinkKey, roomId: trip.linkedRoomId!));
    }
    if (targets.isEmpty) return;

    final payload = <String, dynamic>{
      'sharedTrip': trip.toJson(),
      'updatedBy': state.myProfile.id,
      'updatedAt': DateTime.now().toIso8601String(),
    };
    for (final target in targets) {
      await _putSharedRoomPayloadWithOptimisticLock(
        linkKey: target.linkKey,
        roomId: target.roomId,
        payload: payload,
      );
    }
  }

  /// 여행 1건 삭제 시 공유방에서 내 멤버십만 탈퇴 (상대방 여행 데이터는 절대 지우지 않음)
  void detachSharedTripLocally(String tripId) {
    final baseLinkKey = 'travel_trip:$tripId';
    final matchingKeys = state.partnerLinks.keys
        .where((k) => k == baseLinkKey || k.startsWith('$baseLinkKey:'))
        .toList();
    final subKeys = _partnerSubs.keys
        .where((k) => k == baseLinkKey || k.startsWith('$baseLinkKey:'))
        .toList();
    for (final k in {...matchingKeys, ...subKeys}) {
      _partnerSubs.remove(k)?.cancel();
      _partnerVersions.remove(k);
    }
    for (final k in matchingKeys) {
      final roomId = state.partnerLinks[k]?.roomId;
      if (roomId != null && roomId.isNotEmpty) {
        _server((api) => api.delete<void>(
              '/api/shared-rooms/${Uri.encodeComponent(roomId)}/members/me',
            ));
      }
    }
    if (matchingKeys.isNotEmpty) {
      final nextLinks = Map<String, CategoryPartnerLink>.from(state.partnerLinks);
      for (final k in matchingKeys) {
        nextLinks.remove(k);
      }
      state = state.copyWith(partnerLinks: nextLinks);
    }
    // 해당 여행에 대해 내가 보냈던 수락/미수락 요청 ID를 영속 차단 및 정리
    for (final r in state.categoryShareRequests) {
      if (r.isTripScope && r.targetTripId == tripId) {
        _markHandledShareReqId(r.id);
      }
    }
    final hasTripReqs = state.categoryShareRequests
        .any((r) => r.isTripScope && r.targetTripId == tripId);
    if (hasTripReqs) {
      state = state.copyWith(
        categoryShareRequests: state.categoryShareRequests
            .where((r) => !(r.isTripScope && r.targetTripId == tripId))
            .toList(),
      );
    }
  }

  /// 여행 단건 공유방 주기적 동기화 (`detachedFromShared == true` 이면 절대 덮어쓰지 않음)
  void _attachTripSyncStream(String linkKey, String roomId, String tripId) {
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
      final remoteTripRaw = payload is Map
          ? (payload['sharedTrip'] ?? payload['trip'])
          : null;
      if (remoteTripRaw is Map) {
        try {
          final currentTrips = ref.read(travelTripListProvider);
          final local =
              currentTrips.where((t) => t.id == tripId).firstOrNull;
          if (local == null || local.detachedFromShared) return;
          final remoteTrip = TripItem.fromJson(
            Map<String, dynamic>.from(remoteTripRaw),
          ).copyWith(
            id: local.id,
            categoryId: local.categoryId,
            linkedRoomId: local.linkedRoomId,
            ownerUserId: local.ownerUserId,
            companionUserIds: local.companionUserIds,
            companionNames: local.companionNames,
            isSharedOwner: local.isSharedOwner,
            detachedFromShared: false,
          );
          _isApplyingRemoteTripSync = true;
          try {
            ref.read(travelTripListProvider.notifier).updateTrip(remoteTrip);
          } finally {
            _isApplyingRemoteTripSync = false;
          }
        } catch (_) {}
      }
    }

    poll();
    _partnerSubs[linkKey] = Timer.periodic(kPartnerPollInterval, (_) => poll());
  }

  /// version + updated_at 기반 낙관적 락 쓰기 (409 충돌 시 최신 버전 새로고침 병합 후 1회 재시도)
  Future<Map<String, dynamic>?> _putSharedRoomPayloadWithOptimisticLock({
    required String linkKey,
    required String roomId,
    required Map<String, dynamic> payload,
  }) async {
    final api = _api;
    if (api == null || ref.read(currentUserProvider) == null) return null;
    final path = '/api/shared-rooms/${Uri.encodeComponent(roomId)}/payload';
    try {
      final expectedVersion = _partnerVersions[linkKey];
      final res = await api.put<Map<String, dynamic>>(
        path,
        data: {
          'payload': payload,
          'merge': true,
          if (expectedVersion != null) 'expectedVersion': expectedVersion,
        },
      );
      final v = res?['version'];
      if (v is int) _partnerVersions[linkKey] = v;
      return res;
    } on ApiException catch (e) {
      if (e.status != 409) return null;
      // 동시 수정 충돌(409) -> 서버 최신 버전 조회 후 마지막 저장 우선 병합 재시도
      try {
        final latest = await api.get<Map<String, dynamic>>(
          '/api/shared-rooms/${Uri.encodeComponent(roomId)}',
        );
        final latestVersion = latest?['version'];
        if (latestVersion is int) _partnerVersions[linkKey] = latestVersion;
        final latestPayload = latest?['payload'];
        final mergedPayload = <String, dynamic>{
          if (latestPayload is Map) ...Map<String, dynamic>.from(latestPayload),
          ...payload,
        };
        final retried = await api.put<Map<String, dynamic>>(
          path,
          data: {
            'payload': mergedPayload,
            'merge': true,
            if (latestVersion is int) 'expectedVersion': latestVersion,
          },
        );
        final v = retried?['version'];
        if (v is int) _partnerVersions[linkKey] = v;
        return retried;
      } catch (_) {
        return null;
      }
    } catch (_) {
      return null;
    }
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

  /// 특정 파트너(`uid`)와 연결된 모든 공유방 폴링 타이머·카테고리 메타·여행 동행·서버 멤버십을 일괄 정리한다.
  void _cleanupPartnerLinksForUser(String uid) {
    final matchedLinks = state.partnerLinks.entries
        .where((entry) => entry.value.partner.id == uid)
        .toList();
    final removedRoomIds = <String>{
      for (final e in matchedLinks)
        if (e.value.roomId.isNotEmpty) e.value.roomId,
    };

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
      if (!linkKey.startsWith('travel_trip:')) {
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
      }

      // 3) 서버 공유방 탈퇴 호출 (오프라인/실패 시 예외 삼키고 로컬 정리 유지)
      if (link.roomId.isNotEmpty) {
        _server(
          (api) => api.delete<void>(
            '/api/shared-rooms/${Uri.encodeComponent(link.roomId)}/members/me',
          ),
        );
      }
    }

    // 4) state.partnerLinks에 없더라도 모든 Category.metadata의 잔류 partnerUid/coEditors 전수 정리
    try {
      final liveCategories = ref.read(categoryListProvider);
      final catNotifier = ref.read(categoryListProvider.notifier);
      for (final cat in liveCategories) {
        final meta = cat.metadata;
        if (meta == null) continue;
        final hasPartner = meta['partnerUid']?.toString() == uid;
        final hasRoom = meta['partnerRoomId'] != null &&
            removedRoomIds.contains(meta['partnerRoomId'].toString());
        final rawEditors = meta['coEditors'];
        final hasEditor = rawEditors is List &&
            rawEditors.any((e) => e.toString() == uid);
        if (!hasPartner && !hasRoom && !hasEditor) continue;

        final nextMeta = Map<String, dynamic>.from(meta);
        if (hasPartner || hasRoom) {
          nextMeta.remove('partnerUid');
          nextMeta.remove('partnerRoomId');
        }
        if (hasEditor) {
          final filtered = rawEditors
              .where((e) => e.toString() != uid)
              .toList();
          if (filtered.isEmpty) {
            nextMeta.remove('coEditors');
          } else {
            nextMeta['coEditors'] = filtered;
          }
        }
        catNotifier.updateCategory(cat.copyWith(metadata: nextMeta));
      }
    } catch (_) {}

    // 5) 여행 공유(`travelTripListProvider`)의 companionUserIds / linkedRoomId 전수 정리
    try {
      final trips = ref.read(travelTripListProvider);
      final tripNotifier = ref.read(travelTripListProvider.notifier);
      final matchedNick = state.relationships
          .where((r) => r.targetUser.id == uid)
          .map((r) => r.targetUser.nickname)
          .firstOrNull;
      for (final trip in trips) {
        final hasCompanion = trip.companionUserIds.contains(uid);
        final hasSharedRoom = trip.linkedRoomId != null &&
            (removedRoomIds.contains(trip.linkedRoomId) ||
                trip.linkedRoomId!.contains(uid));
        if (!hasCompanion && !hasSharedRoom) continue;

        final tripLinkKey = 'travel_trip:${trip.id}';
        _partnerSubs.remove(tripLinkKey)?.cancel();
        _partnerVersions.remove(tripLinkKey);

        final roomIdToLeave = trip.linkedRoomId;
        if (roomIdToLeave != null &&
            roomIdToLeave.isNotEmpty &&
            !removedRoomIds.contains(roomIdToLeave)) {
          _server(
            (api) => api.delete<void>(
              '/api/shared-rooms/${Uri.encodeComponent(roomIdToLeave)}/members/me',
            ),
          );
        }

        final nextCompanionIds =
            trip.companionUserIds.where((id) => id != uid).toList();
        final nextCompanionNames = <String>[];
        for (var i = 0; i < trip.companionNames.length; i++) {
          final correspondsToRemovedUid = i < trip.companionUserIds.length &&
              trip.companionUserIds[i] == uid;
          if (correspondsToRemovedUid) continue;
          if (matchedNick != null &&
              matchedNick.isNotEmpty &&
              trip.companionNames[i] == matchedNick &&
              nextCompanionIds.length < trip.companionNames.length) {
            continue;
          }
          nextCompanionNames.add(trip.companionNames[i]);
        }

        tripNotifier.updateTrip(
          trip.copyWith(
            companionUserIds: nextCompanionIds,
            companionNames: nextCompanionNames,
            clearLinkedRoomId: true,
            detachedFromShared: true,
          ),
        );
      }
    } catch (_) {}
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
    final nextShareReqs = state.categoryShareRequests
        .where((r) => r.fromUser.id != uid && r.toUser.id != uid)
        .toList();
    state = state.copyWith(
      relationships: nextRelationships,
      partnerLinks: nextLinks,
      categoryShareRequests: nextShareReqs,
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
    final nextShareReqs = state.categoryShareRequests
        .where((r) => r.fromUser.id != user.id && r.toUser.id != user.id)
        .toList();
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
      categoryShareRequests: nextShareReqs,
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
    String? explicitRoomId,
  }) async {
    final linkKey =
        (categoryId != null && categoryId.isNotEmpty) ? categoryId : categoryKey;
    final uids = [state.myProfile.id, partner.id]..sort();
    final roomId = (explicitRoomId != null && explicitRoomId.isNotEmpty)
        ? explicitRoomId
        : '${linkKey}_${uids.join('_')}';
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
    for (final req in state.categoryShareRequests) {
      final sameCategory = !req.isTripScope &&
          ((categoryId != null && categoryId.isNotEmpty && req.categoryId == categoryId) ||
              req.categoryKey == categoryKey);
      if (sameCategory) {
        _markHandledShareReqId(req.id);
      }
    }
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
          meta['isInitialized'] = true;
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

  /// 양측 공동 작업자(Co-Editor) 변경 사항을 서버 공유방으로 낙관적 락(`expectedVersion`) 푸시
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
    await _putSharedRoomPayloadWithOptimisticLock(
      linkKey: linkKey,
      roomId: link.roomId,
      payload: {
        'sharedMetadata': sharedMetadata,
        'updatedBy': state.myProfile.id,
        'updatedAt': DateTime.now().toIso8601String(),
      },
    );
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
    List<Map<String, dynamic>> sharedEventsPayload = <Map<String, dynamic>>[entry];
    if (liveCat != null) {
      final meta = Map<String, dynamic>.from(liveCat.metadata ?? const {});
      final existingList = (meta['sharedCalendarEvents'] as List<dynamic>?)
              ?.whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList() ??
          <Map<String, dynamic>>[];
      existingList.removeWhere((e) => e['id'] == eventId);
      existingList.add(entry);
      if (existingList.length > 200) {
        existingList.removeRange(0, existingList.length - 200);
      }
      meta['sharedCalendarEvents'] = existingList;
      sharedEventsPayload = existingList;
      _isApplyingRemoteCategorySync = true;
      try {
        ref
            .read(categoryListProvider.notifier)
            .updateCategory(liveCat.copyWith(metadata: meta));
      } finally {
        _isApplyingRemoteCategorySync = false;
      }
    }

    // 3) 서버 연결 시 유효한 공유방 코드에 한해 'sharedCalendarEvents' 화이트리스트 키로 낙관적 락 푸시
    final res = _isValidSharedRoomCode(roomId)
        ? await _putSharedRoomPayloadWithOptimisticLock(
            linkKey: categoryId,
            roomId: roomId,
            payload: {
              'sharedMetadata': {
                'sharedCalendarEvents': sharedEventsPayload,
              },
              'updatedBy': state.myProfile.id,
              'updatedAt': entry['updatedAt'],
            },
          )
        : null;
    if (res != null) {
      entry['syncedToServer'] = true;
      store.writeString(LocalStoreKeys.partnerSharedQueue, jsonEncode(queue));
    }

    return true;
  }

  /// 내 프로필을 서버에 반영 (변경된 필드만 PATCH — 아바타만 변경 시 nickname 미전송).
  Future<void> _syncMyProfileToServer(
    AppUser profile, {
    bool sendNickname = false,
    bool sendTag = false,
    bool sendAvatarIcon = false,
    bool sendPhotoUrl = false,
  }) async {
    final data = <String, dynamic>{};
    if (sendNickname) data['nickname'] = profile.nickname;
    if (sendTag) data['tag'] = profile.tag;
    if (sendAvatarIcon) {
      data['avatarIcon'] = HaruChipIconRegistry.sanitizeServerIconKey(
        profile.avatarIcon,
      );
    }
    if (sendPhotoUrl) {
      final photo = profile.profileImageUrl;
      final serverPhoto = ref.read(currentUserProvider)?.profileImageUrl;
      // 서버는 "내가 하루칩에 올린 사진"(또는 지금 서버 값)만 받는다 (보안 리뷰 M-3).
      final sendPhoto = photo == null || photo.isEmpty
          ? ''
          : (photo == serverPhoto || photo.contains('/api/files/') ? photo : null);
      if (sendPhoto != null) data['profileImageUrl'] = sendPhoto;
    }
    if (data.isEmpty) return;
    final res = await _server(
      (api) => api.patch<Map<String, dynamic>>('/api/users/me', data: data),
    );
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
        final safeRemoteMeta = sanitizeSharedCategoryMetadata(remoteMeta);
        if (safeRemoteMeta.isEmpty) return;
        try {
          final categories = ref.read(categoryListProvider);
          final targetId = (categoryId != null && categoryId.isNotEmpty)
              ? categoryId
              : (categories.any((c) => c.id == linkKey) ? linkKey : null);
          _isApplyingRemoteCategorySync = true;
          try {
            for (final cat in categories) {
              final matches = targetId != null
                  ? cat.id == targetId
                  : cat.categoryKey == linkKey;
              if (matches) {
                final merged = Map<String, dynamic>.from(cat.metadata ?? {})
                  ..addAll(safeRemoteMeta)
                  ..['isInitialized'] = true;
                if (cat.categoryKey == 'couple') {
                  _applyCoupleSnapshotIfPresent(cat.id, safeRemoteMeta);
                }
                ref
                    .read(categoryListProvider.notifier)
                    .updateCategory(cat.copyWith(metadata: merged));
              }
            }
          } finally {
            _isApplyingRemoteCategorySync = false;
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
