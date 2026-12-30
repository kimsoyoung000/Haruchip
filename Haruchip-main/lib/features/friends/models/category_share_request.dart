import 'package:flutter/foundation.dart';

import '../../../models/user/app_user.dart';

/// 카테고리 연동 요청 상태 (`PENDING / ACCEPTED / REJECTED / CANCELED`)
enum CategoryShareRequestStatus {
  pending,
  accepted,
  rejected,
  canceled;

  String toJson() => name.toUpperCase();

  static CategoryShareRequestStatus fromJson(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return CategoryShareRequestStatus.values.firstWhere(
      (e) => e.name == normalized,
      orElse: () => CategoryShareRequestStatus.pending,
    );
  }
}

/// 연동 범위: 커플·군대·결혼준비는 카테고리 전체(`category`), 여행은 특정 일정 1건(`trip`)
enum CategoryShareScope {
  category,
  trip;

  String toJson() => name.toUpperCase();

  static CategoryShareScope fromJson(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return normalized == 'trip'
        ? CategoryShareScope.trip
        : CategoryShareScope.category;
  }
}

/// 연동 지원 카테고리 키(`couple`, `travel`, `military`, `wedding`)의 한글 라벨
String categoryShareLabelForKey(String categoryKey) => switch (categoryKey) {
      'couple' => '커플',
      'travel' => '여행',
      'military' => '군대',
      'wedding' => '결혼준비',
      _ => categoryKey,
    };

/// 커플 · 여행 · 군대 · 결혼준비 카테고리 연동 요청 모델
@immutable
class CategoryShareRequest {
  const CategoryShareRequest({
    required this.id,
    required this.categoryKey,
    this.categoryId,
    String? categoryName,
    this.scope = CategoryShareScope.category,
    this.targetTripId,
    this.targetTripTitle,
    this.tripSnapshot,
    this.categorySnapshot,
    required this.roomId,
    required this.fromUser,
    required this.toUser,
    required this.direction,
    this.status = CategoryShareRequestStatus.pending,
    this.version = 0,
    required this.createdAt,
    DateTime? updatedAt,
  })  : categoryName = categoryName ?? '',
        _updatedAt = updatedAt;

  final String id;

  /// 'couple' | 'travel' | 'military' | 'wedding'
  final String categoryKey;

  /// 보낸 사람의 카테고리 인스턴스 ID
  final String? categoryId;

  /// 표시용 카테고리 이름
  final String categoryName;

  /// 'category' (커플/군대/결혼준비 전체) | 'trip' (여행 특정 일정 1건)
  final CategoryShareScope scope;

  /// 여행 1건 연동 시 대상 여행 ID
  final String? targetTripId;

  /// 여행 1건 연동 시 대상 여행명
  final String? targetTripTitle;

  /// 여행 1건 연동 수락 시 받는 사람(B)의 여행 목록에 추가·연동할 스냅샷
  final Map<String, dynamic>? tripSnapshot;

  /// 커플/군대/결혼준비 초기 공유 메타 스냅샷
  final Map<String, dynamic>? categorySnapshot;

  /// 수락 시 읽기/쓰기 공유에 사용하는 공유방 코드
  final String roomId;

  /// 요청 보낸 사람(A)
  final AppUser fromUser;

  /// 요청 받는 사람(B)
  final AppUser toUser;

  /// 내 입장의 방향: 'outgoing' (내가 보냄) | 'incoming' (내가 받음)
  final String direction;

  /// PENDING / ACCEPTED / REJECTED / CANCELED
  final CategoryShareRequestStatus status;

  /// 동시 수정 충돌 방지용 낙관적 락 버전
  final int version;

  final DateTime createdAt;
  final DateTime? _updatedAt;

  DateTime get updatedAt => _updatedAt ?? createdAt;

  bool get isPending => status == CategoryShareRequestStatus.pending;
  bool get isOutgoing => direction == 'outgoing';
  bool get isIncoming => direction == 'incoming';
  bool get isTripScope =>
      scope == CategoryShareScope.trip || categoryKey == 'travel';

  /// 표시 카테고리 라벨 ('커플' | '여행' | '군대' | '결혼준비')
  String get categoryLabel => categoryShareLabelForKey(categoryKey);

  /// 받는 사람(B) 화면 요청 목록 문구:
  /// `OOO #태그님에게 [커플 / 여행 / 군대 / 결혼준비] 카테고리 요청이 왔습니다.`
  String get incomingMessage =>
      '${fromUser.nickname} #${fromUser.tag}님에게 [$categoryLabel] 카테고리 요청이 왔습니다.';

  /// 보낸 사람(A) 화면 대기 문구: `OOO님 요청중...`
  String get outgoingPendingLabel => '${toUser.nickname}님 요청중...';

  CategoryShareRequest copyWith({
    String? id,
    String? categoryKey,
    String? categoryId,
    String? categoryName,
    CategoryShareScope? scope,
    String? targetTripId,
    String? targetTripTitle,
    Map<String, dynamic>? tripSnapshot,
    Map<String, dynamic>? categorySnapshot,
    String? roomId,
    AppUser? fromUser,
    AppUser? toUser,
    String? direction,
    CategoryShareRequestStatus? status,
    int? version,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CategoryShareRequest(
      id: id ?? this.id,
      categoryKey: categoryKey ?? this.categoryKey,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      scope: scope ?? this.scope,
      targetTripId: targetTripId ?? this.targetTripId,
      targetTripTitle: targetTripTitle ?? this.targetTripTitle,
      tripSnapshot: tripSnapshot ?? this.tripSnapshot,
      categorySnapshot: categorySnapshot ?? this.categorySnapshot,
      roomId: roomId ?? this.roomId,
      fromUser: fromUser ?? this.fromUser,
      toUser: toUser ?? this.toUser,
      direction: direction ?? this.direction,
      status: status ?? this.status,
      version: version ?? this.version,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? _updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'categoryKey': categoryKey,
        if (categoryId != null) 'categoryId': categoryId,
        if (categoryName.isNotEmpty) 'categoryName': categoryName,
        'scope': scope.toJson(),
        if (targetTripId != null) 'targetTripId': targetTripId,
        if (targetTripTitle != null) 'targetTripTitle': targetTripTitle,
        if (tripSnapshot != null) 'tripSnapshot': tripSnapshot,
        if (categorySnapshot != null) 'categorySnapshot': categorySnapshot,
        'roomId': roomId,
        'fromUser': fromUser.toJson(),
        'toUser': toUser.toJson(),
        'direction': direction,
        'status': status.toJson(),
        'version': version,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory CategoryShareRequest.fromJson(Map<String, dynamic> json) {
    final rawFrom = json['fromUser'] ?? json['requester'];
    final rawTo = json['toUser'] ?? json['recipient'];
    final categoryKey = json['categoryKey'] as String? ?? 'couple';
    final rawScope = json['scope'] as String? ?? json['shareScope'] as String?;
    return CategoryShareRequest(
      id: json['id'] as String? ??
          'csr_${DateTime.now().microsecondsSinceEpoch}',
      categoryKey: categoryKey,
      categoryId:
          json['categoryId'] as String? ?? json['sourceCategoryId'] as String?,
      categoryName: json['categoryName'] as String? ??
          json['sourceCategoryName'] as String? ??
          categoryShareLabelForKey(categoryKey),
      scope: rawScope != null
          ? CategoryShareScope.fromJson(rawScope)
          : (categoryKey == 'travel'
              ? CategoryShareScope.trip
              : CategoryShareScope.category),
      targetTripId: json['targetTripId'] as String?,
      targetTripTitle: json['targetTripTitle'] as String?,
      tripSnapshot: json['tripSnapshot'] is Map
          ? Map<String, dynamic>.from(json['tripSnapshot'] as Map)
          : (json['snapshotPayload'] is Map && categoryKey == 'travel'
              ? Map<String, dynamic>.from(json['snapshotPayload'] as Map)
              : null),
      categorySnapshot: json['categorySnapshot'] is Map
          ? Map<String, dynamic>.from(json['categorySnapshot'] as Map)
          : (json['snapshotPayload'] is Map && categoryKey != 'travel'
              ? Map<String, dynamic>.from(json['snapshotPayload'] as Map)
              : null),
      roomId: json['roomId'] as String? ??
          json['sharedRoomCode'] as String? ??
          '',
      fromUser: rawFrom is Map
          ? AppUser.fromJson(Map<String, dynamic>.from(rawFrom))
          : AppUser(
              id: json['requesterId']?.toString() ?? '',
              nickname: '친구',
              tag: generateBattleTag(),
            ),
      toUser: rawTo is Map
          ? AppUser.fromJson(Map<String, dynamic>.from(rawTo))
          : AppUser(
              id: json['recipientId']?.toString() ?? '',
              nickname: '친구',
              tag: generateBattleTag(),
            ),
      direction: json['direction'] as String? ?? 'incoming',
      status: CategoryShareRequestStatus.fromJson(json['status'] as String?),
      version: (json['version'] as num?)?.toInt() ?? 0,
      createdAt: json['createdAt'] != null
          ? (DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now())
          : DateTime.now(),
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())
          : null,
    );
  }
}
