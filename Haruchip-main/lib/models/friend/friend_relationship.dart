import 'package:flutter/foundation.dart';

import '../user/app_user.dart';

/// 친구 관계 단일 상태 Enum
enum FriendStatus {
  /// 내가 보낸 친구 요청 (수락 대기)
  pending,

  /// 상대방에게서 받은 친구 요청
  incoming,

  /// 상호 수락된 친구
  accepted,

  /// 차단된 사용자
  blocked;

  String toJson() => name;

  static FriendStatus fromJson(String? raw) {
    return FriendStatus.values.firstWhere(
      (e) => e.name == raw,
      orElse: () => FriendStatus.pending,
    );
  }
}

/// 하루칩 단일 표준 친구/별명 관계 모델 (`FriendRelationship`)
///
/// 기존 `friends`, `incomingRequests`, `sentRequestUids`, `blockedUsers`,
/// `friendAliases` 5개 컬렉션으로 분산되어 있던 친구 상태를 단일 리스트로 통합한다.
@immutable
class FriendRelationship {
  const FriendRelationship({
    required this.id,
    required this.targetUser,
    required this.status,
    this.alias,
    this.remindedAt,
    DateTime? createdAt,
  }) : _createdAt = createdAt;

  static final DateTime _epochFallback =
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  /// 관계 고유 ID (요청 ID 또는 대상 사용자 ID 기반)
  final String id;

  /// 상대방 사용자 표준 모델
  final AppUser targetUser;

  /// 현재 친구 관계 상태 (`pending`, `incoming`, `accepted`, `blocked`)
  final FriendStatus status;

  /// 내가 지정한 로컬 별명 (미지정 시 null)
  final String? alias;

  /// 요청한 사람이 '다시 알림'을 마지막으로 누른 시각
  final DateTime? remindedAt;

  final DateTime? _createdAt;

  /// 관계 생성(요청/수락/차단) 시각
  DateTime get createdAt => _createdAt ?? _epochFallback;

  /// 별명이 있으면 별명 우선, 없으면 상대방 본래 닉네임 반환
  String get displayName {
    final trimmed = alias?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    return targetUser.nickname;
  }

  /// 별명이 있으면 `별명 (닉네임#TAG)`, 없으면 `닉네임#TAG` 반환
  String get displayHandleLabel {
    final trimmed = alias?.trim();
    if (trimmed != null && trimmed.isNotEmpty) {
      return '$trimmed (${targetUser.fullHandle})';
    }
    return targetUser.fullHandle;
  }

  FriendRelationship copyWith({
    String? id,
    AppUser? targetUser,
    FriendStatus? status,
    String? alias,
    bool clearAlias = false,
    DateTime? remindedAt,
    DateTime? createdAt,
  }) {
    return FriendRelationship(
      id: id ?? this.id,
      targetUser: targetUser ?? this.targetUser,
      status: status ?? this.status,
      alias: clearAlias ? null : (alias ?? this.alias),
      remindedAt: remindedAt ?? this.remindedAt,
      createdAt: createdAt ?? _createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'targetUser': targetUser.toJson(),
        'status': status.toJson(),
        if (alias != null && alias!.trim().isNotEmpty) 'alias': alias,
        'createdAt': createdAt.toIso8601String(),
        if (remindedAt != null) 'remindedAt': remindedAt!.toIso8601String(),
      };

  factory FriendRelationship.fromJson(Map<String, dynamic> json) {
    final rawTarget = json['targetUser'] ?? json['fromUser'];
    return FriendRelationship(
      id: json['id'] as String? ?? '',
      targetUser: rawTarget is Map
          ? AppUser.fromJson(Map<String, dynamic>.from(rawTarget))
          : AppUser(
              id: json['targetUserId'] as String? ?? '',
              nickname: '알 수 없는 사용자',
              tag: generateBattleTag(),
            ),
      status: FriendStatus.fromJson(json['status'] as String?),
      alias: json['alias'] as String?,
      remindedAt: DateTime.tryParse(json['remindedAt']?.toString() ?? ''),
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }
}
