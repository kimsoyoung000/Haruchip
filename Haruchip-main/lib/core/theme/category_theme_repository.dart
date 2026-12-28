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
  final Map<String, ({String categoryKey, String hex, String? paletteKey})>
      _activeCategorySeedsById =
      <String, ({String categoryKey, String hex, String? paletteKey})>{};
  final Map<String, CategoryThemeTokens> _activeTokensCache =
      <String, CategoryThemeTokens>{};
  final Map<String, CategoryThemeTokens> _activeTokensByIdCache =
      <String, CategoryThemeTokens>{};

  CategoryThemeRepository get repository => _repository;

  CategoryThemeConfig get config =>
      _overrideConfig ?? _repository.getSyncConfig();

  List<CategoryPaletteGroup> get paletteGroups => config.paletteGroups;

  /// 활성 카테고리 목록이 변경될 때마다 호출해 키/ID별 실시간 색상 캐시를 동기화한다.
  /// 실제 색상/팔레트 매핑이 이전과 동일하면 캐시를 무효화하지 않고 즉시 스킵한다.
  void syncActiveCategories(Iterable<CategoryModel> categories) {
    final nextSeeds = <String, ({String hex, String? paletteKey})>{};
    final nextSeedsById =
        <String, ({String categoryKey, String hex, String? paletteKey})>{};
    for (final cat in categories) {
      if (cat.isDeleted) continue;
      final canonical = CategoryThemeConfig.canonicalCategoryKey(cat.categoryKey);
      final rawPaletteKey = cat.metadata?['paletteKey'];
      final paletteKey = rawPaletteKey is String ? rawPaletteKey : null;
      final resolvedHex = resolveCategorySeedHex(
        categoryKey: cat.categoryKey,
        storedHex: cat.skinTheme?.backgroundColor ?? cat.colorHex,
        storedPaletteKey: paletteKey,
      );
      final entry = (hex: resolvedHex, paletteKey: paletteKey);
      nextSeeds.putIfAbsent(cat.categoryKey.toLowerCase(), () => entry);
      nextSeeds.putIfAbsent(canonical, () => entry);
      nextSeedsById[cat.id] = (
        categoryKey: cat.categoryKey,
        hex: resolvedHex,
        paletteKey: paletteKey,
      );
    }

    if (_mapsEqual(_activeCategorySeeds, nextSeeds) &&
        _idMapsEqual(_activeCategorySeedsById, nextSeedsById)) {
      return;
    }

    _activeCategorySeeds
      ..clear()
      ..addAll(nextSeeds);
    _activeCategorySeedsById
      ..clear()
      ..addAll(nextSeedsById);
    _activeTokensCache.clear();
    _activeTokensByIdCache.clear();
  }

  static bool _idMapsEqual(
    Map<String, ({String categoryKey, String hex, String? paletteKey})> a,
    Map<String, ({String categoryKey, String hex, String? paletteKey})> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      final other = b[entry.key];
      if (other == null || other != entry.value) return false;
    }
    return true;
  }

  static bool _mapsEqual(
    Map<String, ({String hex, String? paletteKey})> a,
    Map<String, ({String hex, String? paletteKey})> b,
  ) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      final other = b[entry.key];
      if (other == null || other != entry.value) return false;
    }
    return true;
  }

  /// 현재 사용자가 선택한(또는 기본 6×6) 카테고리 테마 토큰 반환 (O(1) 캐시)
  CategoryThemeTokens activeTokensForKey(String categoryKey) {
    final lower = categoryKey.trim().toLowerCase();
    final cached = _activeTokensCache[lower];
    if (cached != null) return cached;

    final canonical = CategoryThemeConfig.canonicalCategoryKey(lower);
    final seed = _activeCategorySeeds[lower] ?? _activeCategorySeeds[canonical];
    final tokens = seed != null
        ? CategoryThemeTokens.fromHex(
            seed.hex,
            categoryKey: categoryKey,
            paletteKey: seed.paletteKey,
            config: config,
          )
        : CategoryThemeTokens.forCategoryKey(categoryKey, config: config);
    _activeTokensCache[lower] = tokens;
    return tokens;
  }

  /// 고유 `categoryId` 기준으로 해당 인스턴스만의 3단계 테마 토큰 반환 (O(1) 캐시)
  CategoryThemeTokens activeTokensForCategoryId(
    String? categoryId, {
    required String fallbackCategoryKey,
  }) {
    if (categoryId == null || categoryId.isEmpty) {
      return activeTokensForKey(fallbackCategoryKey);
    }
    final cached = _activeTokensByIdCache[categoryId];
    if (cached != null) return cached;

    final seed = _activeCategorySeedsById[categoryId];
    if (seed == null) {
      return CategoryThemeTokens.forCategoryKey(
        fallbackCategoryKey,
        config: config,
      );
    }
    final tokens = CategoryThemeTokens.fromHex(
      seed.hex,
      categoryKey: seed.categoryKey,
      paletteKey: seed.paletteKey,
      config: config,
    );
    _activeTokensByIdCache[categoryId] = tokens;
    return tokens;
  }

  /// 추후 API/DB Repository 교체 지점
  void configure(CategoryThemeRepository repository) {
    _repository = repository;
    _overrideConfig = null;
    _activeTokensCache.clear();
    _activeTokensByIdCache.clear();
  }

  /// 원격 JSON으로 설정을 즉시 갱신할 때 사용
  Future<CategoryThemeConfig> refreshFromRepository() async {
    final fetched = await _repository.fetchConfig();
    _overrideConfig = fetched;
    _activeTokensCache.clear();
    _activeTokensByIdCache.clear();
    return fetched;
  }

  /// 외부 JSON Map을 직접 적용(테스트·원격 설정 프리로드용)
  CategoryThemeConfig applyJson(Map<String, dynamic> json) {
    final parsed = CategoryThemeConfig.fromJson(json);
    _overrideConfig = parsed;
    _activeTokensCache.clear();
    _activeTokensByIdCache.clear();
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
/// `select()`로 해당 카테고리의 색상·팔레트·스킨 메타 값만 구독하므로,
/// 목표/일정/아기 로그 등 무관한 메타데이터 변경 시 불필요한 전체 리빌드를 차단한다.
final categoryThemeTokensByKeyProvider =
    Provider.family<CategoryThemeTokens, String>((ref, categoryKey) {
  final config = ref.watch(categoryThemeConfigProvider);
  final canonical = CategoryThemeConfig.canonicalCategoryKey(categoryKey);

  final signature = ref.watch(
    categoryListProvider.select((categories) {
      for (final cat in categories) {
        if (cat.isDeleted) continue;
        if (cat.categoryKey == categoryKey ||
            CategoryThemeConfig.canonicalCategoryKey(cat.categoryKey) ==
                canonical) {
          final rawPk1 = cat.metadata?['paletteKey'];
          final rawPk2 = cat.metadata?['palette_key'];
          final paletteKey =
              rawPk1 is String ? rawPk1 : (rawPk2 is String ? rawPk2 : null);
          final skin = CategorySkinSpec.fromCategory(cat);
          return (
            hex: cat.skinTheme?.backgroundColor ?? cat.colorHex,
            paletteKey: paletteKey,
            skinKey: skin.skinKey,
            patternId: skin.patternId,
            stickerPackId: skin.stickerPackId,
            backgroundImageUrl: skin.backgroundImageUrl,
            photoOverlayOpacity: skin.photoOverlayOpacity,
          );
        }
      }
      return null;
    }),
  );

  if (signature != null) {
    return CategoryThemeTokens.fromHex(
      signature.hex,
      categoryKey: categoryKey,
      paletteKey: signature.paletteKey,
      config: config,
      skin: CategorySkinSpec(
        skinKey: signature.skinKey,
        patternId: signature.patternId,
        stickerPackId: signature.stickerPackId,
        backgroundImageUrl: signature.backgroundImageUrl,
        photoOverlayOpacity: signature.photoOverlayOpacity,
      ),
    );
  }
  return CategoryThemeTokens.forCategoryKey(categoryKey, config: config);
});

/// 고유 `categoryId` 기준으로 해당 카테고리 인스턴스만의 3단계 테마 토큰을 구독하는 Provider
final categoryThemeTokensByIdProvider = Provider.family<CategoryThemeTokens,
    ({String? categoryId, String categoryKey})>((ref, args) {
  if (args.categoryId == null || args.categoryId!.isEmpty) {
    return ref.watch(categoryThemeTokensByKeyProvider(args.categoryKey));
  }
  final config = ref.watch(categoryThemeConfigProvider);
  final signature = ref.watch(
    categoryListProvider.select((categories) {
      for (final cat in categories) {
        if (cat.isDeleted) continue;
        if (cat.id == args.categoryId) {
          final rawPk1 = cat.metadata?['paletteKey'];
          final rawPk2 = cat.metadata?['palette_key'];
          final paletteKey =
              rawPk1 is String ? rawPk1 : (rawPk2 is String ? rawPk2 : null);
          final skin = CategorySkinSpec.fromCategory(cat);
          return (
            hex: cat.skinTheme?.backgroundColor ?? cat.colorHex,
            paletteKey: paletteKey,
            skinKey: skin.skinKey,
            patternId: skin.patternId,
            stickerPackId: skin.stickerPackId,
            backgroundImageUrl: skin.backgroundImageUrl,
            photoOverlayOpacity: skin.photoOverlayOpacity,
          );
        }
      }
      return null;
    }),
  );

  if (signature != null) {
    return CategoryThemeTokens.fromHex(
      signature.hex,
      categoryKey: args.categoryKey,
      paletteKey: signature.paletteKey,
      config: config,
      skin: CategorySkinSpec(
        skinKey: signature.skinKey,
        patternId: signature.patternId,
        stickerPackId: signature.stickerPackId,
        backgroundImageUrl: signature.backgroundImageUrl,
        photoOverlayOpacity: signature.photoOverlayOpacity,
      ),
    );
  }
  return CategoryThemeTokens.forCategoryKey(args.categoryKey, config: config);
});
