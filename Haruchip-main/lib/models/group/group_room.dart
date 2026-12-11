import 'package:flutter/foundation.dart';

/// 모임 내 멤버 권한 단일 Enum (JPA `HOST / SUB_HOST / MEMBER` 대응)
enum GroupRole {
  host,
  subHost,
  member;

  bool get isHost => this == GroupRole.host;
  bool get isSubHost => this == GroupRole.subHost;
  bool get canManageRoom =>
      this == GroupRole.host || this == GroupRole.subHost;

  String toJson() => name;

  static GroupRole fromJson(String? raw) {
    if (raw == null) return GroupRole.member;
    final normalized = raw.trim().toLowerCase();
    return switch (normalized) {
      'host' => GroupRole.host,
      'subhost' || 'sub_host' || 'cohost' || 'co_host' => GroupRole.subHost,
      _ => GroupRole.member,
    };
  }
}

/// 하루칩 단일 표준 모임 멤버 모델 (`GroupMember`)
///
/// 기존 `RoomMember`의 `isHost` / `isCoHost` 이중 불리언을 단일 `GroupRole`로 통합한다.
@immutable
class GroupMember {
  const GroupMember({
    String? userId,
    String? uid,
    String? nickname,
    String? name,
    String? profileImageUrl,
    String? customPhotoUrl,
    String? memberColorHex,
    String? colorHex,
    GroupRole? role,
    bool isHost = false,
    bool isCoHost = false,
    this.icon = '👤',
    this.usesCustomProfile = false,
    this.payoutBankName,
    this.payoutAccountNumber,
    this.payoutAccountHolder,
    this.payoutKakaoPayLink,
  })  : userId = userId ?? uid ?? '',
        nickname = nickname ?? name ?? '',
        profileImageUrl = profileImageUrl ?? customPhotoUrl,
        memberColorHex = memberColorHex ?? colorHex ?? '#DFE7FD',
        role = role ??
            (isHost
                ? GroupRole.host
                : (isCoHost ? GroupRole.subHost : GroupRole.member));

  /// 멤버 사용자 ID
  final String userId;

  /// 모임 내 표시 닉네임
  final String nickname;

  /// 모임 전용 또는 전역 프로필 이미지 URL
  final String? profileImageUrl;

  /// 1인 1색 고유 칩 컬러 Hex (예: '#DFE7FD')
  final String memberColorHex;

  /// 멤버 역할 (`host`, `subHost`, `member`)
  final GroupRole role;

  /// 프리셋 아바타 아이콘 키/이모지 (기존 UI 호환)
  final String icon;

  /// 모임 전용 프로필 사용 여부 (기존 UI 호환)
  final bool usesCustomProfile;

  /// 수취인이 등록한 계좌 표시용 정보. 서버 등록 API가 연결되기 전에는 null.
  final String? payoutBankName;
  final String? payoutAccountNumber;
  final String? payoutAccountHolder;

  /// 카카오페이 송금코드 링크 (`https://qr.kakaopay.com/...`). 미등록이면 null.
  final String? payoutKakaoPayLink;

  /// 하위 호환용 게터 (`RoomMember` 인터페이스 유지)
  String get uid => userId;
  String get name => nickname;
  String? get customPhotoUrl => profileImageUrl;
  String get colorHex => memberColorHex;
  bool get isHost => role.isHost;
  bool get isCoHost => role.isSubHost;
  bool get canManageRoom => role.canManageRoom;

  GroupMember copyWith({
    String? userId,
    String? uid,
    String? nickname,
    String? name,
    String? profileImageUrl,
    String? customPhotoUrl,
    bool clearProfileImageUrl = false,
    bool clearCustomPhotoUrl = false,
    String? memberColorHex,
    String? colorHex,
    GroupRole? role,
    bool? isHost,
    bool? isCoHost,
    String? icon,
    bool? usesCustomProfile,
    String? payoutBankName,
    String? payoutAccountNumber,
    String? payoutAccountHolder,
    String? payoutKakaoPayLink,
    bool clearPayout = false,
  }) {
    final shouldClearImage = clearProfileImageUrl || clearCustomPhotoUrl;
    GroupRole resolvedRole = role ?? this.role;
    if (role == null && (isHost != null || isCoHost != null)) {
      final nextHost = isHost ?? this.isHost;
      final nextCoHost = isCoHost ?? this.isCoHost;
      resolvedRole = nextHost
          ? GroupRole.host
          : (nextCoHost ? GroupRole.subHost : GroupRole.member);
    }

    return GroupMember(
      userId: userId ?? uid ?? this.userId,
      nickname: nickname ?? name ?? this.nickname,
      profileImageUrl: shouldClearImage
          ? null
          : (profileImageUrl ?? customPhotoUrl ?? this.profileImageUrl),
      memberColorHex: memberColorHex ?? colorHex ?? this.memberColorHex,
      role: resolvedRole,
      icon: icon ?? this.icon,
      usesCustomProfile: usesCustomProfile ?? this.usesCustomProfile,
      payoutBankName: clearPayout ? payoutBankName : (payoutBankName ?? this.payoutBankName),
      payoutAccountNumber:
          clearPayout ? payoutAccountNumber : (payoutAccountNumber ?? this.payoutAccountNumber),
      payoutAccountHolder:
          clearPayout ? payoutAccountHolder : (payoutAccountHolder ?? this.payoutAccountHolder),
      payoutKakaoPayLink:
          clearPayout ? payoutKakaoPayLink : (payoutKakaoPayLink ?? this.payoutKakaoPayLink),
    );
  }

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'uid': userId,
        'nickname': nickname,
        'name': nickname,
        if (profileImageUrl != null && profileImageUrl!.isNotEmpty) ...{
          'profileImageUrl': profileImageUrl,
          'customPhotoUrl': profileImageUrl,
        },
        'memberColorHex': memberColorHex,
        'colorHex': memberColorHex,
        'role': role.toJson(),
        'isHost': isHost,
        'isCoHost': isCoHost,
        'icon': icon,
        'usesCustomProfile': usesCustomProfile,
        if (payoutBankName != null ||
            payoutAccountNumber != null ||
            payoutAccountHolder != null ||
            payoutKakaoPayLink != null)
          'payout': {
            if (payoutBankName != null) 'bankName': payoutBankName,
            if (payoutAccountNumber != null) 'accountNumber': payoutAccountNumber,
            if (payoutAccountHolder != null) 'accountHolder': payoutAccountHolder,
            if (payoutKakaoPayLink != null) 'kakaoPayLink': payoutKakaoPayLink,
          },
      };

  factory GroupMember.fromJson(Map<String, dynamic> json) {
    final payout = json['payout'];
    String? payoutText(String key) {
      final value = payout is Map ? payout[key] : null;
      return value is String && value.trim().isNotEmpty ? value.trim() : null;
    }
    final rawRole = json['role'] as String?;
    final parsedRole = rawRole != null
        ? GroupRole.fromJson(rawRole)
        : ((json['isHost'] as bool? ?? false)
            ? GroupRole.host
            : ((json['isCoHost'] as bool? ?? false)
                ? GroupRole.subHost
                : GroupRole.member));

    return GroupMember(
      userId: (json['userId'] as String?) ?? (json['uid'] as String?) ?? '',
      nickname:
          (json['nickname'] as String?) ?? (json['name'] as String?) ?? '',
      profileImageUrl: (json['profileImageUrl'] as String?) ??
          (json['customPhotoUrl'] as String?),
      memberColorHex: (json['memberColorHex'] as String?) ??
          (json['colorHex'] as String?) ??
          '#DFE7FD',
      role: parsedRole,
      icon: json['icon'] as String? ?? '👤',
      usesCustomProfile: json['usesCustomProfile'] as bool? ?? false,
      payoutBankName: payoutText('bankName'),
      payoutAccountNumber: payoutText('accountNumber'),
      payoutAccountHolder: payoutText('accountHolder'),
      payoutKakaoPayLink: payoutText('kakaoPayLink'),
    );
  }
}

/// 하루칩 단일 표준 모임 모델 (`GroupRoom`)
///
/// 협업 모임(`ScheduleRoom`)과 개인 D-Day 모임(`GroupCategoryItem`)을
/// JPA `Group` 엔티티 규격에 맞춰 단일 파이프라인으로 통합한다.
@immutable
class GroupRoom {
  const GroupRoom({
    required this.id,
    required this.title,
    this.categoryTag = '모임',
    this.groupCommonColorHex = '#FFE699',
    required this.creatorId,
    required this.createdAt,
    this.members = const [],
  });

  /// 모임 고유 ID
  final String id;

  /// 모임 이름
  final String title;

  /// 모임 성격 뱃지 (예: '동창/동문', '스터디', '여행', '모임')
  final String categoryTag;

  /// 2인 이상 공통 일정 대표 색상 Hex
  final String groupCommonColorHex;

  /// 모임 생성자(최초 방장) ID
  final String creatorId;

  /// 모임 생성 일시
  final DateTime createdAt;

  /// 소속 멤버 목록
  final List<GroupMember> members;

  GroupMember? get host =>
      members.where((m) => m.role == GroupRole.host).firstOrNull;

  GroupRoom copyWith({
    String? id,
    String? title,
    String? categoryTag,
    String? groupCommonColorHex,
    String? creatorId,
    DateTime? createdAt,
    List<GroupMember>? members,
  }) {
    return GroupRoom(
      id: id ?? this.id,
      title: title ?? this.title,
      categoryTag: categoryTag ?? this.categoryTag,
      groupCommonColorHex: groupCommonColorHex ?? this.groupCommonColorHex,
      creatorId: creatorId ?? this.creatorId,
      createdAt: createdAt ?? this.createdAt,
      members: members ?? this.members,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'categoryTag': categoryTag,
        'groupCommonColorHex': groupCommonColorHex,
        'creatorId': creatorId,
        'createdAt': createdAt.toIso8601String(),
        'members': members.map((m) => m.toJson()).toList(),
      };

  factory GroupRoom.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['members'] as List<dynamic>? ?? const [];
    final members = rawMembers
        .whereType<Map>()
        .map((m) => GroupMember.fromJson(Map<String, dynamic>.from(m)))
        .toList();
    final fallbackCreator = members
            .where((m) => m.role == GroupRole.host)
            .map((m) => m.userId)
            .firstOrNull ??
        '';
    return GroupRoom(
      id: json['id'] as String? ?? '',
      title: (json['title'] as String?) ?? (json['name'] as String?) ?? '',
      categoryTag: json['categoryTag'] as String? ?? '모임',
      groupCommonColorHex: (json['groupCommonColorHex'] as String?) ??
          (json['sharedEventColorHex'] as String?) ??
          '#FFE699',
      creatorId: (json['creatorId'] as String?) ?? fallbackCreator,
      createdAt: json['createdAt'] != null
          ? (DateTime.tryParse(json['createdAt'].toString()) ?? DateTime.now())
          : DateTime.now(),
      members: members,
    );
  }
}
