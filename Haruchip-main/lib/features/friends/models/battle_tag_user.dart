import 'package:flutter/foundation.dart';

import '../../../models/friend/friend_relationship.dart';
import '../../../models/user/app_user.dart';
import 'category_share_request.dart';

export '../../../models/friend/friend_relationship.dart';
export '../../../models/user/app_user.dart';
export 'category_share_request.dart';

/// 하위 호환 Type Alias (`BattleTagUser` -> 단일 표준 `AppUser`)
typedef BattleTagUser = AppUser;

/// 받은 친구 요청 항목 (단일 `FriendRelationship`과 상호 변환 지원)
@immutable
class FriendRequestItem {
  const FriendRequestItem({
    required this.id,
    required this.fromUser,
    required this.createdAt,
  });

  final String id;
  final AppUser fromUser;
  final DateTime createdAt;

  FriendRelationship toRelationship() => FriendRelationship(
        id: id,
        targetUser: fromUser,
        status: FriendStatus.incoming,
        createdAt: createdAt,
      );

  factory FriendRequestItem.fromRelationship(FriendRelationship rel) =>
      FriendRequestItem(
        id: rel.id,
        fromUser: rel.targetUser,
        createdAt: rel.createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'fromUser': fromUser.toJson(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory FriendRequestItem.fromJson(Map<String, dynamic> json) {
    return FriendRequestItem(
      id: json['id'] as String? ?? '',
      fromUser: AppUser.fromJson(
        Map<String, dynamic>.from(json['fromUser'] as Map),
      ),
      createdAt: json['createdAt'] != null
          ? (DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

/// 커플·군대·결혼 카테고리 1:1 파트너 실시간 동기화 연결 정보
@immutable
class CategoryPartnerLink {
  const CategoryPartnerLink({
    required this.categoryKey,
    required this.partner,
    required this.roomId,
    required this.connectedAt,
  });

  final String categoryKey; // 'couple' | 'military' | 'wedding'
  final AppUser partner;
  final String roomId;
  final DateTime connectedAt;

  Map<String, dynamic> toJson() => {
        'categoryKey': categoryKey,
        'partner': partner.toJson(),
        'roomId': roomId,
        'connectedAt': connectedAt.toIso8601String(),
      };

  factory CategoryPartnerLink.fromJson(Map<String, dynamic> json) {
    return CategoryPartnerLink(
      categoryKey: json['categoryKey'] as String? ?? '',
      partner: AppUser.fromJson(
        Map<String, dynamic>.from(json['partner'] as Map),
      ),
      roomId: json['roomId'] as String? ?? '',
      connectedAt: json['connectedAt'] != null
          ? (DateTime.tryParse(json['connectedAt'].toString()) ?? DateTime.now())
          : DateTime.now(),
    );
  }
}

/// 친구·요청·차단·로컬 별명 통합 상태
///
/// 단일 원본 리스트 [relationships] (`List<FriendRelationship>`)를 기준으로
/// 상태(`FriendStatus`)별 필터링 게터를 제공한다.
@immutable
class FriendSystemState {
  const FriendSystemState({
    required this.myProfile,
    this.relationships = const [],
    this.partnerLinks = const {},
    this.categoryShareRequests = const [],
  });

  final AppUser myProfile;

  /// 친구/보낸요청/받은요청/차단/로컬별명 단일 원본 리스트
  final List<FriendRelationship> relationships;

  final Map<String, CategoryPartnerLink> partnerLinks;

  /// 커플 · 여행 · 군대 · 결혼준비 카테고리 연동 요청 목록
  final List<CategoryShareRequest> categoryShareRequests;

  // ── 상태별 단일 필터링 뷰 ─────────────────────────────────────────────

  List<FriendRelationship> get acceptedRelationships => relationships
      .where((r) => r.status == FriendStatus.accepted)
      .toList(growable: false);

  List<FriendRelationship> get pendingRelationships => relationships
      .where((r) => r.status == FriendStatus.pending)
      .toList(growable: false);

  List<FriendRelationship> get incomingRelationships => relationships
      .where((r) => r.status == FriendStatus.incoming)
      .toList(growable: false);

  List<FriendRelationship> get blockedRelationships => relationships
      .where((r) => r.status == FriendStatus.blocked)
      .toList(growable: false);

  /// 받은 카테고리 연동 요청 (대기 중)
  List<CategoryShareRequest> get incomingCategoryRequests =>
      categoryShareRequests
          .where((r) => r.isIncoming && r.isPending)
          .toList(growable: false);

  /// 보낸 카테고리 연동 요청 (대기 중)
  List<CategoryShareRequest> get outgoingCategoryRequests =>
      categoryShareRequests
          .where((r) => r.isOutgoing && r.isPending)
          .toList(growable: false);

  /// 커플·군대·결혼준비 카테고리 보낸 연동 요청 조회
  CategoryShareRequest? pendingOutgoingCategoryRequest({
    String? categoryId,
    required String categoryKey,
    bool allowLegacyKeyFallback = false,
  }) {
    if (categoryId != null && categoryId.isNotEmpty) {
      final byId = outgoingCategoryRequests
          .where((r) => !r.isTripScope && r.categoryId == categoryId)
          .firstOrNull;
      if (byId != null) return byId;
      if (!allowLegacyKeyFallback) return null;
    }
    return outgoingCategoryRequests
        .where(
          (r) =>
              !r.isTripScope &&
              r.categoryKey == categoryKey &&
              (r.categoryId == null ||
                  r.categoryId!.isEmpty ||
                  allowLegacyKeyFallback),
        )
        .firstOrNull;
  }

  /// 특정 여행 일정 1건(`tripId`)에 보낸 연동 요청 목록 조회
  List<CategoryShareRequest> pendingOutgoingTripRequests(String tripId) =>
      outgoingCategoryRequests
          .where((r) => r.isTripScope && r.targetTripId == tripId)
          .toList(growable: false);

  // ── 기존 UI/테스트 호환 파생 게터 ──────────────────────────────────────

  List<AppUser> get friends =>
      acceptedRelationships.map((r) => r.targetUser).toList(growable: false);

  List<FriendRequestItem> get incomingRequests => incomingRelationships
      .map(FriendRequestItem.fromRelationship)
      .toList(growable: false);

  Set<String> get sentRequestUids =>
      pendingRelationships.map((r) => r.targetUser.id).toSet();

  List<AppUser> get blockedUsers =>
      blockedRelationships.map((r) => r.targetUser).toList(growable: false);

  Map<String, String> get friendAliases => {
        for (final r in relationships)
          if (r.alias != null && r.alias!.trim().isNotEmpty)
            r.targetUser.id: r.alias!.trim(),
      };

  FriendRelationship? relationshipFor(String uid) =>
      relationships.where((r) => r.targetUser.id == uid).firstOrNull;

  bool isFriend(String uid) => relationships
      .any((r) => r.targetUser.id == uid && r.status == FriendStatus.accepted);

  bool isBlocked(String uid) => relationships
      .any((r) => r.targetUser.id == uid && r.status == FriendStatus.blocked);

  bool hasSentRequest(String uid) => relationships
      .any((r) => r.targetUser.id == uid && r.status == FriendStatus.pending);

  CategoryPartnerLink? partnerFor(String categoryKey) =>
      partnerLinks[categoryKey];

  /// 고유 `categoryId` 기준 파트너 연결 조회 (레거시 `categoryKey` 폴백은 1번째 인스턴스에만 허용)
  CategoryPartnerLink? partnerForCategory({
    String? categoryId,
    required String categoryKey,
    bool allowLegacyKeyFallback = false,
  }) {
    if (categoryId != null && categoryId.isNotEmpty) {
      final byId = partnerLinks[categoryId];
      if (byId != null) return byId;
      if (!allowLegacyKeyFallback) return null;
    }
    return partnerLinks[categoryKey];
  }

  String? aliasFor(String uid) {
    final v = relationshipFor(uid)?.alias?.trim();
    return (v != null && v.isNotEmpty) ? v : null;
  }

  /// 별명이 있으면 `설정한 별명 (본래 닉네임#태그)` 표기, 없으면 `본래 닉네임#태그`
  String displayLabelFor(AppUser user) {
    final rel = relationshipFor(user.id);
    if (rel != null) return rel.displayHandleLabel;
    return user.fullHandle;
  }

  /// 모임 대화상대 목록용 표시명: 별명이 있으면 `설정한 별명 (원래이름#태그 또는 원래이름)`
  String displayMemberName(String uid, String fallbackName) {
    final rel = relationshipFor(uid);
    final alias = rel?.alias?.trim();
    if (alias == null || alias.isEmpty) return fallbackName;
    if (rel != null && rel.status == FriendStatus.accepted) {
      return rel.displayHandleLabel;
    }
    return '$alias ($fallbackName)';
  }

  FriendSystemState copyWith({
    AppUser? myProfile,
    List<FriendRelationship>? relationships,
    Map<String, CategoryPartnerLink>? partnerLinks,
    List<CategoryShareRequest>? categoryShareRequests,
  }) {
    return FriendSystemState(
      myProfile: myProfile ?? this.myProfile,
      relationships: relationships ?? this.relationships,
      partnerLinks: partnerLinks ?? this.partnerLinks,
      categoryShareRequests:
          categoryShareRequests ?? this.categoryShareRequests,
    );
  }

  Map<String, dynamic> toJson() => {
        'myProfile': myProfile.toJson(),
        'relationships': relationships.map((r) => r.toJson()).toList(),
        'partnerLinks': partnerLinks.map((k, v) => MapEntry(k, v.toJson())),
        if (categoryShareRequests.isNotEmpty)
          'categoryShareRequests':
              categoryShareRequests.map((r) => r.toJson()).toList(),
      };

  factory FriendSystemState.fromJson(Map<String, dynamic> json) {
    final rawLinks = json['partnerLinks'] as Map<String, dynamic>? ?? const {};
    final partnerLinks = rawLinks.map(
      (k, v) => MapEntry(
        k,
        CategoryPartnerLink.fromJson(Map<String, dynamic>.from(v as Map)),
      ),
    );
    final categoryShareRequests = (json['categoryShareRequests'] as List?)
            ?.whereType<Map>()
            .map(
              (e) => CategoryShareRequest.fromJson(
                Map<String, dynamic>.from(e),
              ),
            )
            .toList() ??
        const <CategoryShareRequest>[];

    final myProfile = AppUser.fromJson(
      Map<String, dynamic>.from(json['myProfile'] as Map),
    );

    // 신규 단일 스키마(`relationships`) 우선 복원
    if (json['relationships'] is List) {
      final rels = (json['relationships'] as List<dynamic>)
          .whereType<Map>()
          .map((e) => FriendRelationship.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      return FriendSystemState(
        myProfile: myProfile,
        relationships: rels,
        partnerLinks: partnerLinks,
        categoryShareRequests: categoryShareRequests,
      );
    }

    // 레거시 5분할 스키마 자동 마이그레이션
    final rawAliases =
        json['friendAliases'] as Map<String, dynamic>? ?? const {};
    final aliases = rawAliases.map((k, v) => MapEntry(k, v.toString()));
    final migrated = <String, FriendRelationship>{};

    for (final raw in (json['friends'] as List<dynamic>? ?? const [])) {
      if (raw is! Map) continue;
      final user = AppUser.fromJson(Map<String, dynamic>.from(raw));
      migrated[user.id] = FriendRelationship(
        id: 'rel_${user.id}',
        targetUser: user,
        status: FriendStatus.accepted,
        alias: aliases[user.id],
      );
    }

    for (final raw in (json['incomingRequests'] as List<dynamic>? ?? const [])) {
      if (raw is! Map) continue;
      final req = FriendRequestItem.fromJson(Map<String, dynamic>.from(raw));
      migrated.putIfAbsent(
        req.fromUser.id,
        () => FriendRelationship(
          id: req.id,
          targetUser: req.fromUser,
          status: FriendStatus.incoming,
          alias: aliases[req.fromUser.id],
          createdAt: req.createdAt,
        ),
      );
    }

    for (final rawUid in (json['sentRequestUids'] as List<dynamic>? ?? const [])) {
      final targetId = rawUid.toString();
      if (targetId.isEmpty) continue;
      migrated.putIfAbsent(
        targetId,
        () => FriendRelationship(
          id: 'req_out_$targetId',
          targetUser: AppUser(
            id: targetId,
            nickname: '요청 대기 중',
            tag: generateBattleTag(),
          ),
          status: FriendStatus.pending,
          alias: aliases[targetId],
        ),
      );
    }

    for (final raw in (json['blockedUsers'] as List<dynamic>? ?? const [])) {
      if (raw is! Map) continue;
      final user = AppUser.fromJson(Map<String, dynamic>.from(raw));
      migrated[user.id] = FriendRelationship(
        id: 'block_${user.id}',
        targetUser: user,
        status: FriendStatus.blocked,
      );
    }

    return FriendSystemState(
      myProfile: myProfile,
      relationships: migrated.values.toList(),
      partnerLinks: partnerLinks,
    );
  }
}
