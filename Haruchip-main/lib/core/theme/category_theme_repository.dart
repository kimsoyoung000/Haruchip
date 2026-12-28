import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/categories/models/category.dart';
import '../../features/categories/providers/category_provider.dart';
import 'category_theme_config.dart';
import 'category_theme_tokens.dart';

/// 카테고리 테마(6×6 팔레트 + 카테고리별 기본 매핑) 저장소 인터페이스
///
/// 추후 서버 API(`/api/v1/theme/category-config`) 또는 로컬 DB 캐시로 교체할 때
/// 이 인터페이스를 구현한 Repository만 주입하면 UI/도메인 수정 없이 전역 테마가 반영된다.
abstract class CategoryThemeRepository {
  /// 동기식 초기 조회 (앱 부팅·위젯 빌드 중 즉시 참조용, 로컬 캐시 또는 폴백 시드 반환)
  CategoryThemeConfig getSyncConfig();

  /// 비동기 원격/DB 조회 (추후 API 응답 JSON 역직렬화 지점)
  Future<CategoryThemeConfig> fetchConfig();
}

/// 기본 로컬 시드 Repository (API 미연결 상태의 폴백 구현체)
class LocalCategoryThemeRepository implements CategoryThemeRepository {
  LocalCategoryThemeRepository({
    Map<String, dynamic>? seedJson,
  }) : _cached = CategoryThemeConfig.fromJson(
          seedJson ?? kFallbackCategoryThemeConfigJson,
        );

  /// 추후 API에서 받은 원시 JSON 문자열로 즉시 인스턴스를 생성하는 팩토리
  factory LocalCategoryThemeRepository.fromJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is Map<String, dynamic>) {
      return LocalCategoryThemeRepository(seedJson: decoded);
    }
    return LocalCategoryThemeRepository();
  }

  final CategoryThemeConfig _cached;

  @override
  CategoryThemeConfig getSyncConfig() => _cached;

  @override
  Future<CategoryThemeConfig> fetchConfig() async => _cached;
}

/// 전역 테마 설정 레지스트리 (비-Riverpod 모델/헬퍼 및 Riverpod 프로바이더 공용 단일 진입점)
class CategoryThemeRegistry {
  CategoryThemeRegistry._();

  static final CategoryThemeRegistry instance = CategoryThemeRegistry._();

  CategoryThemeRepository _repository = LocalCategoryThemeRepository();
  CategoryThemeConfig? _overrideConfig;
  final Map<String, ({String hex, String? paletteKey})> _activeCategorySeeds =
      <String, ({String hex, String? paletteKey})>{};

  CategoryThemeRepository get repository => _repository;

  CategoryThemeConfig get config =>
      _overrideConfig ?? _repository.getSyncConfig();

  List<CategoryPaletteGroup> get paletteGroups => config.paletteGroups;

  /// 활성 카테고리 목록이 변경될 때마다 호출해 키별 실시간 색상 캐시를 동기화한다.
  /// (모달·비-Riverpod 하위 위젯에서도 현재 사용자가 꾸민 색상을 즉시 참조하기 위함)
  void syncActiveCategories(Iterable<CategoryModel> categories) {
    _activeCategorySeeds.clear();
    for (final cat in categories) {
      if (cat.isDeleted) continue;
      final canonical = CategoryThemeConfig.canonicalCategoryKey(cat.categoryKey);
      final entry = (
        hex: resolveCategorySeedHex(
          categoryKey: cat.categoryKey,
          storedHex: cat.skinTheme?.backgroundColor ?? cat.colorHex,
          storedPaletteKey: cat.metadata?['paletteKey'] as String?,
        ),
        paletteKey: cat.metadata?['paletteKey'] as String?,
      );
      _activeCategorySeeds.putIfAbsent(cat.categoryKey.toLowerCase(), () => entry);
      _activeCategorySeeds.putIfAbsent(canonical, () => entry);
    }
  }

  /// 현재 사용자가 선택한(또는 기본 6×6) 카테고리 테마 토큰 반환
  CategoryThemeTokens activeTokensForKey(String categoryKey) {
    final lower = categoryKey.trim().toLowerCase();
    final canonical = CategoryThemeConfig.canonicalCategoryKey(lower);
    final seed = _activeCategorySeeds[lower] ?? _activeCategorySeeds[canonical];
    if (seed != null) {
      return CategoryThemeTokens.fromHex(
        seed.hex,
        categoryKey: categoryKey,
        paletteKey: seed.paletteKey,
        config: config,
      );
    }
    return CategoryThemeTokens.forCategoryKey(categoryKey, config: config);
  }

  /// 추후 API/DB Repository 교체 지점
  void configure(CategoryThemeRepository repository) {
    _repository = repository;
    _overrideConfig = null;
  }

  /// 원격 JSON으로 설정을 즉시 갱신할 때 사용
  Future<CategoryThemeConfig> refreshFromRepository() async {
    final fetched = await _repository.fetchConfig();
    _overrideConfig = fetched;
    return fetched;
  }

  /// 외부 JSON Map을 직접 적용(테스트·원격 설정 프리로드용)
  CategoryThemeConfig applyJson(Map<String, dynamic> json) {
    final parsed = CategoryThemeConfig.fromJson(json);
    _overrideConfig = parsed;
    return parsed;
  }

  String resolveDefaultHex(String categoryKey) =>
      config.defaultHexForCategory(categoryKey);

  String resolveDefaultPaletteKey(String categoryKey) =>
      config.defaultPaletteKeyForCategory(categoryKey);

  String resolveCategorySeedHex({
    required String categoryKey,
    String? storedHex,
    String? storedPaletteKey,
  }) {
    return config.resolveCategorySeedHex(
      categoryKey: categoryKey,
      storedHex: storedHex,
      storedPaletteKey: storedPaletteKey,
    );
  }

  String enforcePaletteHexForNewCategory({
    required String categoryKey,
    String? requestedHex,
    String? requestedPaletteKey,
  }) {
    return config.enforcePaletteHexForNewCategory(
      categoryKey: categoryKey,
      requestedHex: requestedHex,
      requestedPaletteKey: requestedPaletteKey,
    );
  }

  String upgradeLegacyColorHex(String categoryKey, String? storedHex) {
    return config.upgradeLegacyColorHex(categoryKey, storedHex);
  }
}

/// DI 교체 지점: 추후 API 연동 시 `ProviderScope.overrides`로 원격 Repository 주입
final categoryThemeRepositoryProvider = Provider<CategoryThemeRepository>((ref) {
  return CategoryThemeRegistry.instance.repository;
});

/// 전역 테마 설정(6×6 팔레트 + 카테고리 기본 매핑) Provider
final categoryThemeConfigProvider = Provider<CategoryThemeConfig>((ref) {
  final repo = ref.watch(categoryThemeRepositoryProvider);
  return repo.getSyncConfig();
});

/// 특정 [CategoryModel] 인스턴스에서 3단계 테마 토큰을 파생하는 Provider
final categoryThemeTokensProvider =
    Provider.family<CategoryThemeTokens, CategoryModel>((ref, category) {
  final config = ref.watch(categoryThemeConfigProvider);
  return CategoryThemeTokens.fromCategory(category, config: config);
});

/// `categoryKey`만으로 현재 활성 카테고리의 3단계 테마 토큰을 실시간 구독하는 Provider
///
/// 사용자가 `카테고리 꾸미기`에서 색상을 변경하면 [categoryListProvider]가 갱신되고,
/// 이를 구독하는 모든 대시보드 카드·상세 뷰·설정 시트가 즉시 동일 톤으로 동기화된다.
final categoryThemeTokensByKeyProvider =
    Provider.family<CategoryThemeTokens, String>((ref, categoryKey) {
  final config = ref.watch(categoryThemeConfigProvider);
  final categories = ref.watch(categoryListProvider);
  final canonical = CategoryThemeConfig.canonicalCategoryKey(categoryKey);

  CategoryModel? matched;
  for (final cat in categories) {
    if (cat.isDeleted) continue;
    if (cat.categoryKey == categoryKey ||
        CategoryThemeConfig.canonicalCategoryKey(cat.categoryKey) == canonical) {
      matched = cat;
      break;
    }
  }

  if (matched != null) {
    return CategoryThemeTokens.fromCategory(matched, config: config);
  }
  return CategoryThemeTokens.forCategoryKey(categoryKey, config: config);
});
