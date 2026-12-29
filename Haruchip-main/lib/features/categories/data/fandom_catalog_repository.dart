import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/fandom_catalog_spec.dart';
import 'fandom_catalog_seed.dart';

/// K-POP / 아티스트 카탈로그 저장소 인터페이스
///
/// 추후 서버 API(`GET /api/v1/fandom/catalog`, `GET /api/v1/fandom/groups?q=...`) 또는
/// 로컬 캐시 DB로 교체할 때 이 인터페이스를 구현한 Repository만 주입하면
/// UI 위젯 수정 없이 즉시 교체된다.
abstract class FandomCatalogRepository {
  /// 동기식 카탈로그 조회 (로컬 폴백 시드 + 사용자 직접 추가 항목 포함)
  List<FandomGroupSpec> getSyncGroups();

  /// 비동기 원격/DB 카탈로그 조회 (추후 HTTP API 연동 지점)
  Future<List<FandomGroupSpec>> fetchGroups({bool forceRefresh = false});

  /// 그룹 ID(slug) 단건 조회
  FandomGroupSpec? findGroupById(String id);

  /// 한글·영문·약칭·팬덤명·멤버명 통합 검색 (공백/대소문자/기호 무시)
  List<FandomGroupSpec> searchGroups(String query);

  /// 카탈로그 멤버 검색 (`groupId` 지정 시 해당 그룹 우선/제한 가능)
  List<({FandomGroupSpec group, FandomMemberSpec member})> searchMembers(
    String query, {
    String? groupId,
  });

  /// 사용자가 검색 결과 없음 → '직접 추가'로 입력한 커스텀 그룹 등록
  void registerCustomGroup(FandomGroupSpec group);

  /// 사용자가 '직접 추가'로 입력한 커스텀 멤버 등록
  void registerCustomMember(String groupId, FandomMemberSpec member);
}

/// 기본 로컬 폴백 시드 기반 [FandomCatalogRepository] 구현체
class LocalFandomCatalogRepository implements FandomCatalogRepository {
  LocalFandomCatalogRepository({
    Map<String, dynamic>? seedJson,
  }) : _seedGroups = _parseCatalogJson(seedJson ?? kFallbackFandomCatalogJson);

  /// 원격 API에서 내려받은 원시 JSON 문자열로 즉시 인스턴스 생성
  factory LocalFandomCatalogRepository.fromJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is Map<String, dynamic>) {
      return LocalFandomCatalogRepository(seedJson: decoded);
    }
    return LocalFandomCatalogRepository();
  }

  final List<FandomGroupSpec> _seedGroups;
  final List<FandomGroupSpec> _customGroups = <FandomGroupSpec>[];
  final Map<String, List<FandomMemberSpec>> _customMembersByGroup =
      <String, List<FandomMemberSpec>>{};

  static List<FandomGroupSpec> _parseCatalogJson(Map<String, dynamic> json) {
    final rawGroups = json['groups'];
    if (rawGroups is! List) return const <FandomGroupSpec>[];
    return rawGroups
        .whereType<Map>()
        .map(
          (entry) => FandomGroupSpec.fromJson(
            entry.map((k, v) => MapEntry(k.toString(), v)),
          ),
        )
        .toList(growable: false);
  }

  FandomGroupSpec _withCustomMembers(FandomGroupSpec group) {
    final extra = _customMembersByGroup[group.id.toLowerCase()];
    if (extra == null || extra.isEmpty) return group;
    return group.copyWith(
      members: <FandomMemberSpec>[...group.members, ...extra],
    );
  }

  @override
  List<FandomGroupSpec> getSyncGroups() {
    return <FandomGroupSpec>[
      ..._customGroups.map(_withCustomMembers),
      ..._seedGroups.map(_withCustomMembers),
    ];
  }

  @override
  Future<List<FandomGroupSpec>> fetchGroups({bool forceRefresh = false}) async {
    return getSyncGroups();
  }

  @override
  FandomGroupSpec? findGroupById(String id) {
    final target = id.trim().toLowerCase();
    if (target.isEmpty) return null;
    for (final group in getSyncGroups()) {
      if (group.id.toLowerCase() == target) return group;
    }
    return null;
  }

  @override
  List<FandomGroupSpec> searchGroups(String query) {
    final groups = getSyncGroups();
    if (query.trim().isEmpty) return groups;
    return groups.where((g) => g.matchesQuery(query)).toList(growable: false);
  }

  @override
  List<({FandomGroupSpec group, FandomMemberSpec member})> searchMembers(
    String query, {
    String? groupId,
  }) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    final groups = groupId != null && groupId.trim().isNotEmpty
        ? getSyncGroups()
            .where((g) => g.id.toLowerCase() == groupId.trim().toLowerCase())
            .toList(growable: false)
        : getSyncGroups();

    final matches = <({FandomGroupSpec group, FandomMemberSpec member})>[];
    for (final group in groups) {
      for (final member in group.members) {
        if (member.matchesQuery(trimmed)) {
          matches.add((group: group, member: member));
        }
      }
    }
    return matches;
  }

  @override
  void registerCustomGroup(FandomGroupSpec group) {
    final normalizedId = group.id.toLowerCase();
    _customGroups.removeWhere((g) => g.id.toLowerCase() == normalizedId);
    _customGroups.insert(0, group.copyWith(isCustom: true));
  }

  @override
  void registerCustomMember(String groupId, FandomMemberSpec member) {
    final key = groupId.trim().toLowerCase();
    if (key.isEmpty) return;
    final list = _customMembersByGroup.putIfAbsent(
      key,
      () => <FandomMemberSpec>[],
    );
    list.removeWhere((m) => m.id == member.id);
    list.add(member);
  }
}

/// 전역 덕질 카탈로그 레지스트리 (비-Riverpod 유틸 및 Riverpod Provider 공용 단일 진입점)
class FandomCatalogRegistry {
  FandomCatalogRegistry._();

  static final FandomCatalogRegistry instance = FandomCatalogRegistry._();

  FandomCatalogRepository _repository = LocalFandomCatalogRepository();

  FandomCatalogRepository get repository => _repository;

  /// 추후 원격 API Repository로 교체하는 단일 진입점
  void configure(FandomCatalogRepository repository) {
    _repository = repository;
  }

  /// 원격 JSON Map으로 즉시 카탈로그를 갱신할 때 사용
  void applyJson(Map<String, dynamic> json) {
    _repository = LocalFandomCatalogRepository(seedJson: json);
  }

  /// 테스트/초기화용 기본 시드 복원
  void resetToFallback() {
    _repository = LocalFandomCatalogRepository();
  }

  List<FandomGroupSpec> get groups => _repository.getSyncGroups();

  FandomGroupSpec? findGroupById(String id) => _repository.findGroupById(id);

  List<FandomGroupSpec> searchGroups(String query) =>
      _repository.searchGroups(query);

  List<({FandomGroupSpec group, FandomMemberSpec member})> searchMembers(
    String query, {
    String? groupId,
  }) =>
      _repository.searchMembers(query, groupId: groupId);

  void registerCustomGroup(FandomGroupSpec group) =>
      _repository.registerCustomGroup(group);

  void registerCustomMember(String groupId, FandomMemberSpec member) =>
      _repository.registerCustomMember(groupId, member);
}

/// DI 교체 지점: 추후 API 연동 시 `ProviderScope.overrides`로 원격 Repository 주입
final fandomCatalogRepositoryProvider = Provider<FandomCatalogRepository>((ref) {
  return FandomCatalogRegistry.instance.repository;
});

/// 현재 카탈로그 그룹 전체 목록 Provider
final fandomCatalogGroupsProvider = Provider<List<FandomGroupSpec>>((ref) {
  final repo = ref.watch(fandomCatalogRepositoryProvider);
  return repo.getSyncGroups();
});
