import 'package:flutter/material.dart';

import '../../features/categories/models/category_model.dart';

/// 휴지통 엔티티 유형
enum TrashEntityType {
  plan('일정 / D-Day', '📅', Color(0xFF0284C7)),
  goal('목표 / 버킷리스트', '🎯', Color(0xFFD97706)),
  appointment('약속 / 플랜', '🤝', Color(0xFF4F46E5)),
  routine('루틴 / 주간 계획', '🔄', Color(0xFF059669)),
  diary('다이어리 / 기록', '📝', Color(0xFFDB2777)),
  settlement('모임 정산 영수증', '💰', Color(0xFF7C3AED)),
  notice('모임 공지사항', '📢', Color(0xFFDC2626)),
  vote('모임 투표', '🗳️', Color(0xFF0891B2)),
  event('모임 공유 일정', '🗓️', Color(0xFF2563EB)),
  room('모임 방', '👥', Color(0xFF0D9488)),
  category('카테고리', '🏷️', Color(0xFF475569)),
  exam('시험 일정', '📚', Color(0xFF4F46E5)),
  birthday('생일 친구', '🎂', Color(0xFFEC4899));

  const TrashEntityType(this.labelKo, this.emoji, this.color);

  final String labelKo;
  final String emoji;
  final Color color;

  String toJson() => name;

  static TrashEntityType fromJson(String? value) {
    return TrashEntityType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => TrashEntityType.plan,
    );
  }
}

/// 하루칩 단일 표준 15일 복구 보존 휴지통 아이템 모델 (`TrashItem`)
///
/// 카테고리 Soft Delete(`isDeleted`, `deletedAt`) 및 모든 삭제 엔티티를
/// 동일한 15일 보관·복구 인터페이스로 캡슐화한다.
@immutable
class TrashItem {
  const TrashItem({
    required this.id,
    required this.entityType,
    required this.originalTitle,
    required this.deletedAt,
    required this.originalData,
    this.categoryKey,
    this.roomId,
    this.authorName,
    this.ownerUserId,
    this.trashScope,
    this.detachedFromShared = false,
  });

  /// Soft Delete 처리된 카테고리를 표준 `TrashItem`으로 캡슐화하는 팩토리
  factory TrashItem.fromCategory(CategoryModel category) {
    final deletedTime = category.deletedAt ?? DateTime.now();
    final softDeleted = category.isDeleted
        ? category
        : category.copyWith(isDeleted: true, deletedAt: deletedTime);
    return TrashItem(
      id: softDeleted.id,
      entityType: TrashEntityType.category,
      originalTitle: softDeleted.name,
      deletedAt: deletedTime,
      categoryKey: softDeleted.categoryKey,
      originalData: softDeleted.toJson(),
      trashScope: 'category',
    );
  }

  final String id;
  final TrashEntityType entityType;
  final String originalTitle;
  final DateTime deletedAt;
  final Map<String, dynamic> originalData;
  final String? categoryKey;
  final String? roomId;
  final String? authorName;

  /// 이 휴지통 레코드의 소유 주체(`userId`) — 사용자별 고유 휴지통 격리용
  final String? ownerUserId;

  /// 개별 복구 범위 구분 (`personal_calendar`, `linked_category`, `travel_trip`, `room_shared` 등)
  final String? trashScope;

  /// 공유 격리(내 것만 삭제)로 분리된 레코드 여부 — 복구 시 단독 안전 복구
  final bool detachedFromShared;

  /// 문자열 엔티티 키 (예: 'category', 'plan', 'room')
  String get entityTypeKey => entityType.name;

  /// 휴지통 보관 일수. 서버 `haruchip.retention.trash-days` 와 같은 값으로 맞춘다.
  static const int retentionDays = 15;

  /// 최초 삭제일 기준 [retentionDays]일 보존 후 남은 일수 (0~15)
  int get daysRemaining {
    final now = DateTime.now();
    final diff = now.difference(deletedAt).inDays;
    final remaining = retentionDays - diff;
    return remaining < 0 ? 0 : (remaining > retentionDays ? retentionDays : remaining);
  }

  /// D-Day 라벨 (예: D-28, D-1, D-Day)
  String get daysRemainingLabel {
    final rem = daysRemaining;
    if (rem <= 0) return 'D-Day (오늘 영구 삭제 예정)';
    return '남은 복구 기간 D-$rem';
  }

  /// 남은 보관 일수 라벨 (ex. "28일 남음")
  String get remainingDaysText {
    final rem = daysRemaining;
    if (rem <= 0) return '오늘 만료 예정';
    return '$rem일 남음';
  }

  /// 보관 기간 만료 여부 (영구 Purge 대상)
  bool get isExpired => daysRemaining <= 0;

  Map<String, dynamic> toJson() => {
        'id': id,
        'entityType': entityType.toJson(),
        'originalTitle': originalTitle,
        'deletedAt': deletedAt.toIso8601String(),
        'originalData': originalData,
        'categoryKey': categoryKey,
        'roomId': roomId,
        'authorName': authorName,
        if (ownerUserId != null) 'ownerUserId': ownerUserId,
        if (trashScope != null) 'trashScope': trashScope,
        if (detachedFromShared) 'detachedFromShared': true,
      };

  factory TrashItem.fromJson(Map<String, dynamic> json) {
    return TrashItem(
      id: json['id'] as String? ??
          'trash-${DateTime.now().microsecondsSinceEpoch}',
      entityType: TrashEntityType.fromJson(json['entityType'] as String?),
      originalTitle: json['originalTitle'] as String? ?? '무제 항목',
      deletedAt: json['deletedAt'] != null
          ? (DateTime.tryParse(json['deletedAt'].toString()) ?? DateTime.now())
          : DateTime.now(),
      originalData: json['originalData'] is Map
          ? Map<String, dynamic>.from(json['originalData'] as Map)
          : {},
      categoryKey: json['categoryKey'] as String?,
      roomId: json['roomId'] as String?,
      authorName: json['authorName'] as String?,
      ownerUserId: json['ownerUserId'] as String?,
      trashScope: json['trashScope'] as String?,
      detachedFromShared: json['detachedFromShared'] as bool? ?? false,
    );
  }
}
