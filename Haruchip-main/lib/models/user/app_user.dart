import 'dart:math';

import 'package:flutter/foundation.dart';

const String _kBattleTagChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

const List<String> _kRandomNicknameAdjectives = [
  '귀여운',
  '포근한',
  '반짝이는',
  '행복한',
  '달콤한',
  '다정한',
  '신나는',
  '졸린',
  '명랑한',
  '느긋한',
  '용감한',
  '말랑한',
  '따뜻한',
  '상큼한',
  '똑똑한',
  '부드러운',
];

const List<String> _kRandomNicknameNouns = [
  '수달',
  '토끼',
  '고양이',
  '강아지',
  '여우',
  '판다',
  '펭귄',
  '코알라',
  '병아리',
  '곰돌이',
  '다람쥐',
  '햄스터',
  '돌고래',
  '사슴',
  '부엉이',
  '아기새',
];

/// 최초 소셜 로그인 시 자동 배정하는 랜덤 한글 닉네임 생성 (2~10자, 공백·금칙어 없음)
/// 예: `귀여운수달`, `포근한토끼` (기존 users 테이블의 nickname + 4자리 tag 구조 그대로 유지)
String generateRandomNickname() {
  final rng = Random.secure();
  final adj =
      _kRandomNicknameAdjectives[rng.nextInt(_kRandomNicknameAdjectives.length)];
  final noun = _kRandomNicknameNouns[rng.nextInt(_kRandomNicknameNouns.length)];
  final combined = '$adj$noun';
  return combined.length <= 10 ? combined : combined.substring(0, 10);
}

/// 영문 대문자/숫자 4자리 암호학적 난수 배틀태그 생성 (예: '7F2K')
String generateBattleTag() {
  final rng = Random.secure();
  return List.generate(
    4,
    (_) => _kBattleTagChars[rng.nextInt(_kBattleTagChars.length)],
  ).join();
}

/// 4자리 영문 대문자/숫자 태그 유효성 검사
bool isValidBattleTag(String raw) {
  return RegExp(r'^[A-Z0-9]{4}$').hasMatch(raw.trim().toUpperCase());
}

/// 하루칩 단일 표준 사용자 도메인 모델 (`AppUser`)
///
/// 기존 로그인 사용자, `AuthIdentity`, `BattleTagUser`, `LegalConsentState`로
/// 분산되어 있던 회원 필드를 JPA `User` 엔티티 규격과 1:1로 통합한다.
@immutable
class AppUser {
  const AppUser({
    String? id,
    String? uid,
    this.email = '',
    this.provider = 'local',
    required this.nickname,
    required this.tag,
    String? profileImageUrl,
    String? photoUrl,
    this.avatarIcon = 'simple_chick',
    this.marketingAgreedAt,
    this.requiredTermsAgreed = false,
    this.isDeleted = false,
    this.nicknameConfirmed = true,
    DateTime? createdAt,
  })  : id = id ?? uid ?? '',
        profileImageUrl = profileImageUrl ?? photoUrl,
        _createdAt = createdAt;

  static final DateTime _epochFallback =
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  /// 하루칩 서버 사용자 ID (숫자 문자열, 예: "12")
  final String id;

  /// 이메일 주소
  final String email;

  /// 로그인 제공자 ('google', 'kakao', 'naver', 'local')
  final String provider;

  /// 닉네임 (2~10자, 금칙어/공백 검증 필터 통과값)
  final String nickname;

  /// 4자리 영문 대문자/숫자 난수 태그 (예: '7F2K')
  final String tag;

  /// 프로필 이미지 URL (네트워크 URL, 로컬 에셋 또는 파일 경로)
  final String? profileImageUrl;

  /// 기본 프리셋 아바타 아이콘 키 (기존 아이콘 피커 UI 호환)
  final String avatarIcon;

  /// 마케팅 수신 동의 일시 (미동의 시 null)
  final DateTime? marketingAgreedAt;

  /// 필수 이용약관·개인정보처리방침 동의 여부 (서버 `AppUserResponse.requiredTermsAgreed`)
  final bool requiredTermsAgreed;

  /// 회원 탈퇴(Soft Delete) 여부 (기본값: false)
  final bool isDeleted;

  /// 닉네임을 직접 정했는지 (서버가 false 로 줄 때만 설정 화면을 띄운다)
  final bool nicknameConfirmed;

  final DateTime? _createdAt;

  /// 계정 생성 일시
  DateTime get createdAt => _createdAt ?? _epochFallback;

  /// 전역 유니크 식별 핸들 (예: '소영#7F2K')
  String get fullHandle => '$nickname#$tag';

  /// 하위 호환용 게터 (`BattleTagUser.uid` / `photoUrl`)
  String get uid => id;
  String? get photoUrl => profileImageUrl;

  AppUser copyWith({
    String? id,
    String? uid,
    String? email,
    String? provider,
    String? nickname,
    String? tag,
    String? profileImageUrl,
    String? photoUrl,
    bool clearProfileImageUrl = false,
    bool clearPhotoUrl = false,
    String? avatarIcon,
    DateTime? marketingAgreedAt,
    bool clearMarketingAgreedAt = false,
    bool? requiredTermsAgreed,
    bool? isDeleted,
    bool? nicknameConfirmed,
    DateTime? createdAt,
  }) {
    final shouldClearImage = clearProfileImageUrl || clearPhotoUrl;
    return AppUser(
      id: id ?? uid ?? this.id,
      email: email ?? this.email,
      provider: provider ?? this.provider,
      nickname: nickname ?? this.nickname,
      tag: tag ?? this.tag,
      profileImageUrl: shouldClearImage
          ? null
          : (profileImageUrl ?? photoUrl ?? this.profileImageUrl),
      avatarIcon: avatarIcon ?? this.avatarIcon,
      marketingAgreedAt: clearMarketingAgreedAt
          ? null
          : (marketingAgreedAt ?? this.marketingAgreedAt),
      requiredTermsAgreed: requiredTermsAgreed ?? this.requiredTermsAgreed,
      isDeleted: isDeleted ?? this.isDeleted,
      nicknameConfirmed: nicknameConfirmed ?? this.nicknameConfirmed,
      createdAt: createdAt ?? _createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'uid': id,
        'email': email,
        'provider': provider,
        'nickname': nickname,
        'tag': tag,
        'fullHandle': fullHandle,
        if (profileImageUrl != null && profileImageUrl!.isNotEmpty) ...{
          'profileImageUrl': profileImageUrl,
          'photoUrl': profileImageUrl,
        },
        'avatarIcon': avatarIcon,
        if (marketingAgreedAt != null)
          'marketingAgreedAt': marketingAgreedAt!.toIso8601String(),
        'requiredTermsAgreed': requiredTermsAgreed,
        'isDeleted': isDeleted,
        'nicknameConfirmed': nicknameConfirmed,
        'createdAt': createdAt.toIso8601String(),
      };

  factory AppUser.fromJson(Map<String, dynamic> json) {
    final rawTag = (json['tag'] as String?)?.trim().toUpperCase();
    final rawId = (json['id'] as String?) ?? (json['uid'] as String?) ?? '';
    final rawImage =
        (json['profileImageUrl'] as String?) ?? (json['photoUrl'] as String?);
    return AppUser(
      id: rawId,
      email: json['email'] as String? ?? '',
      provider: json['provider'] as String? ?? 'local',
      nickname: json['nickname'] as String? ?? '하루칩 여행자',
      tag: (rawTag != null && isValidBattleTag(rawTag))
          ? rawTag
          : generateBattleTag(),
      profileImageUrl: rawImage,
      avatarIcon: json['avatarIcon'] as String? ?? 'simple_chick',
      marketingAgreedAt: json['marketingAgreedAt'] != null
          ? DateTime.tryParse(json['marketingAgreedAt'].toString())
          : null,
      requiredTermsAgreed: json['requiredTermsAgreed'] as bool? ?? false,
      isDeleted: json['isDeleted'] as bool? ?? false,
      nicknameConfirmed: json['nicknameConfirmed'] as bool? ?? true,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppUser &&
        other.id == id &&
        other.email == email &&
        other.provider == provider &&
        other.nickname == nickname &&
        other.tag == tag &&
        other.profileImageUrl == profileImageUrl &&
        other.avatarIcon == avatarIcon &&
        other.marketingAgreedAt == marketingAgreedAt &&
        other.requiredTermsAgreed == requiredTermsAgreed &&
        other.isDeleted == isDeleted &&
        other.nicknameConfirmed == nicknameConfirmed &&
        other._createdAt == _createdAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        email,
        provider,
        nickname,
        tag,
        profileImageUrl,
        avatarIcon,
        marketingAgreedAt,
        requiredTermsAgreed,
        isDeleted,
        nicknameConfirmed,
        _createdAt,
      );
}
