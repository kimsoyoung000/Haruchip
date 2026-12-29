import 'package:flutter/foundation.dart';

import 'fandom_profile.dart';

/// 검색용 문자열 정규화 (소문자 변환 + 공백/특수기호 제거)
///
/// 한글·영문·약칭·공백/특수문자 변형(예: `GIDLE` ↔ `(G)I-DLE`,
/// `IZONE` ↔ `IZ*ONE`, `NCT DREAM` ↔ `nctdream`)을 동일하게 매칭한다.
String normalizeFandomSearchToken(String value) {
  return value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'''[\s\-_.*!'"()\[\]/·&]+'''), '');
}

DateTime? _parseOptionalDate(Object? raw) {
  if (raw == null) return null;
  if (raw is DateTime) return raw;
  final text = raw.toString().trim();
  if (text.isEmpty) return null;
  return DateTime.tryParse(text);
}

String? _formatOptionalIsoDate(DateTime? date) {
  if (date == null) return null;
  final y = date.year.toString().padLeft(4, '0');
  final m = date.month.toString().padLeft(2, '0');
  final d = date.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}

List<String> _parseStringList(Object? raw) {
  if (raw is! List) return const <String>[];
  return raw
      .map((e) => e?.toString().trim() ?? '')
      .where((e) => e.isNotEmpty)
      .toList(growable: false);
}

/// 카탈로그 멤버 JSON 모델 (로컬 폴백 시드 / 원격 API 응답 공용)
@immutable
class FandomMemberSpec {
  const FandomMemberSpec({
    required this.id,
    required this.nameKo,
    this.nameEn = '',
    this.birthDate,
    this.position = '',
    this.emoji = '🎤',
    this.searchAliases = const <String>[],
  });

  final String id;
  final String nameKo;
  final String nameEn;

  /// 미확실한 생일은 임의로 채우지 않고 null 허용
  final DateTime? birthDate;
  final String position;
  final String emoji;
  final List<String> searchAliases;

  /// UI 표시용 이름 (한글 우선, 없으면 영문)
  String get displayName =>
      nameKo.trim().isNotEmpty ? nameKo.trim() : nameEn.trim();

  bool matchesQuery(String rawQuery) {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) return true;
    final normQuery = normalizeFandomSearchToken(trimmed);
    if (normQuery.isEmpty) return true;

    final candidates = <String>[
      nameKo,
      nameEn,
      displayName,
      ...searchAliases,
    ];
    for (final candidate in candidates) {
      if (candidate.isEmpty) continue;
      if (candidate.toLowerCase().contains(trimmed.toLowerCase())) {
        return true;
      }
      if (normalizeFandomSearchToken(candidate).contains(normQuery)) {
        return true;
      }
    }
    return false;
  }

  /// 사용자 카테고리 멤버 모델([FandomMember])로 변환
  FandomMember toFandomMember({
    String? idOverride,
    BiasRank biasRank = BiasRank.member,
  }) {
    return FandomMember(
      id: idOverride ?? id,
      name: displayName,
      birthDate: birthDate ?? DateTime(2000, 1, 1),
      emoji: emoji,
      position: position,
      biasRank: biasRank,
    );
  }

  factory FandomMemberSpec.fromJson(Map<String, dynamic> json) {
    final nameKo = (json['name_ko'] ?? json['nameKo'] ?? json['name'] ?? '')
        .toString()
        .trim();
    final nameEn = (json['name_en'] ?? json['nameEn'] ?? '').toString().trim();
    final idRaw = (json['id'] ?? json['member_id'] ?? '').toString().trim();
    final fallbackId = normalizeFandomSearchToken(
      nameEn.isNotEmpty ? nameEn : nameKo,
    );

    return FandomMemberSpec(
      id: idRaw.isNotEmpty ? idRaw : fallbackId,
      nameKo: nameKo,
      nameEn: nameEn,
      birthDate: _parseOptionalDate(json['birth_date'] ?? json['birthDate']),
      position: (json['position'] ?? '').toString().trim(),
      emoji: (json['emoji'] ?? '🎤').toString().trim().isEmpty
          ? '🎤'
          : (json['emoji'] ?? '🎤').toString().trim(),
      searchAliases: _parseStringList(
        json['search_aliases'] ?? json['searchAliases'],
      ),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name_ko': nameKo,
        'name_en': nameEn,
        'birth_date': _formatOptionalIsoDate(birthDate),
        'position': position,
        'emoji': emoji,
        'search_aliases': searchAliases,
      };
}

/// 카탈로그 그룹/아티스트 JSON 모델 (로컬 폴백 시드 / 원격 API 응답 공용)
@immutable
class FandomGroupSpec {
  const FandomGroupSpec({
    required this.id,
    required this.nameKo,
    this.nameEn = '',
    this.groupType = 'other',
    this.fandomName = '',
    this.debutDate,
    this.officialColorHex = '#FAF5FF',
    this.emoji = '✨',
    this.searchAliases = const <String>[],
    this.members = const <FandomMemberSpec>[],
    this.isCustom = false,
  });

  final String id;
  final String nameKo;
  final String nameEn;

  /// `'boy'` | `'girl'` | `'coed'` | `'band'` | `'virtual'` | `'other'`
  final String groupType;

  /// 공식 팬덤명 (미발표/미확정 시 빈 문자열 허용)
  final String fandomName;

  /// 공식 데뷔일 (미확정 시 null 허용)
  final DateTime? debutDate;
  final String officialColorHex;
  final String emoji;

  /// 한글/영문/약칭 검색 별칭 목록 (예: `['투바투', 'TXT', '모아']`)
  final List<String> searchAliases;
  final List<FandomMemberSpec> members;

  /// 사용자가 '직접 추가'로 등록한 로컬 커스텀 그룹 여부
  final bool isCustom;

  /// UI 표시용 통합 그룹명 (예: `투모로우바이투게더 (TXT)`, 영문 단독 그룹은 `SF9`)
  String get displayName {
    final ko = nameKo.trim();
    final en = nameEn.trim();
    if (ko.isEmpty) return en;
    if (en.isEmpty) return ko;
    if (normalizeFandomSearchToken(ko) == normalizeFandomSearchToken(en)) {
      return ko;
    }
    return '$ko ($en)';
  }

  bool matchesQuery(String rawQuery) {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) return true;
    final lower = trimmed.toLowerCase();
    final normQuery = normalizeFandomSearchToken(trimmed);
    if (normQuery.isEmpty) return true;

    final candidates = <String>[
      id,
      nameKo,
      nameEn,
      displayName,
      fandomName,
      ...searchAliases,
    ];
    for (final candidate in candidates) {
      if (candidate.isEmpty) continue;
      if (candidate.toLowerCase().contains(lower)) return true;
      if (normalizeFandomSearchToken(candidate).contains(normQuery)) {
        return true;
      }
    }
    return members.any((m) => m.matchesQuery(trimmed));
  }

  FandomGroupSpec copyWith({
    String? id,
    String? nameKo,
    String? nameEn,
    String? groupType,
    String? fandomName,
    DateTime? debutDate,
    bool clearDebutDate = false,
    String? officialColorHex,
    String? emoji,
    List<String>? searchAliases,
    List<FandomMemberSpec>? members,
    bool? isCustom,
  }) {
    return FandomGroupSpec(
      id: id ?? this.id,
      nameKo: nameKo ?? this.nameKo,
      nameEn: nameEn ?? this.nameEn,
      groupType: groupType ?? this.groupType,
      fandomName: fandomName ?? this.fandomName,
      debutDate: clearDebutDate ? null : (debutDate ?? this.debutDate),
      officialColorHex: officialColorHex ?? this.officialColorHex,
      emoji: emoji ?? this.emoji,
      searchAliases: searchAliases ?? this.searchAliases,
      members: members ?? this.members,
      isCustom: isCustom ?? this.isCustom,
    );
  }

  factory FandomGroupSpec.fromJson(Map<String, dynamic> json) {
    final rawMembers = json['members'];
    final parsedMembers = rawMembers is List
        ? rawMembers
            .whereType<Map>()
            .map(
              (m) => FandomMemberSpec.fromJson(
                m.map((k, v) => MapEntry(k.toString(), v)),
              ),
            )
            .toList(growable: false)
        : const <FandomMemberSpec>[];

    final nameKo =
        (json['name_ko'] ?? json['nameKo'] ?? json['group_name'] ?? json['groupName'] ?? '')
            .toString()
            .trim();
    final nameEn = (json['name_en'] ?? json['nameEn'] ?? '').toString().trim();
    final idRaw = (json['id'] ?? json['group_id'] ?? '').toString().trim();

    return FandomGroupSpec(
      id: idRaw.isNotEmpty
          ? idRaw
          : normalizeFandomSearchToken(nameEn.isNotEmpty ? nameEn : nameKo),
      nameKo: nameKo,
      nameEn: nameEn,
      groupType: (json['group_type'] ?? json['groupType'] ?? 'other')
          .toString()
          .trim(),
      fandomName:
          (json['fandom_name'] ?? json['fandomName'] ?? '').toString().trim(),
      debutDate: _parseOptionalDate(json['debut_date'] ?? json['debutDate']),
      officialColorHex:
          (json['official_color_hex'] ?? json['officialColorHex'] ?? '#FAF5FF')
              .toString()
              .trim(),
      emoji: (json['emoji'] ?? '✨').toString().trim().isEmpty
          ? '✨'
          : (json['emoji'] ?? '✨').toString().trim(),
      searchAliases: _parseStringList(
        json['search_aliases'] ?? json['searchAliases'],
      ),
      members: parsedMembers,
      isCustom: json['is_custom'] == true || json['isCustom'] == true,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name_ko': nameKo,
        'name_en': nameEn,
        'group_type': groupType,
        'fandom_name': fandomName,
        'debut_date': _formatOptionalIsoDate(debutDate),
        'official_color_hex': officialColorHex,
        'emoji': emoji,
        'search_aliases': searchAliases,
        'members': members.map((m) => m.toJson()).toList(growable: false),
        if (isCustom) 'is_custom': true,
      };
}
