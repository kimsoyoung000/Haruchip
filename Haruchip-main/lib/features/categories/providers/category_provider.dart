import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_registry.dart';
import '../../../core/theme/category_theme_config.dart';
import '../../../core/theme/category_theme_repository.dart';
import '../../../services/storage/local_store.dart';
import '../data/category_types.dart';
import '../models/category.dart';

/// D-Day 카테고리 프리셋에서 영구 제거된 키 ('group'/'meeting', 'solo')
const Set<String> kRemovedDdayCategoryKeys = <String>{'group', 'meeting', 'solo'};

/// 사용자가 만든 카테고리 인스턴스 전체 목록 및 순서/숨김 상태 관리
class CategoryListNotifier extends Notifier<List<Category>> {
  /// 로컬 저장소에서 복원(첫 실행이면 빈 목록), 변경 시마다 저장한다.
  /// 대시보드 숨김 상태(isDashboardHidden/hiddenAt)도 같이 저장된다.
  @override
  List<Category> build() {
    final store = ref.watch(localStoreProvider);
    listenSelf((_, next) {
      CategoryThemeRegistry.instance.syncActiveCategories(next);
      writeJsonList(store, LocalStoreKeys.categories, next, (c) => c.toJson());
    });
    final restored =
        readJsonList(store, LocalStoreKeys.categories, Category.fromJson) ??
            const <Category>[];
    final upgradedList = restored
        .where((c) => !kRemovedDdayCategoryKeys.contains(c.categoryKey))
        .map((c) {
          final upgradedIcon = HaruChipIconRegistry.upgradeLegacyCategoryIcon(
            c.categoryKey,
            c.emoji,
          );
          final registry = CategoryThemeRegistry.instance;
          final rawSkinBg = c.skinTheme?.backgroundColor;
          final sourceHex = (rawSkinBg != null && rawSkinBg.trim().isNotEmpty)
              ? rawSkinBg
              : c.colorHex;
          final isCustomCategory = c.categoryKey.startsWith('custom');
          final resolvedHex = isCustomCategory && sourceHex.trim().isNotEmpty
              ? normalizeCategoryHex(sourceHex)
              : registry.resolveCategorySeedHex(
                  categoryKey: c.categoryKey,
                  storedHex: sourceHex,
                  storedPaletteKey: c.metadata?['paletteKey'] as String?,
                );
          final matchedSwatch = registry.config.swatchByHex(resolvedHex);
          final needsColorUpgrade =
              normalizeCategoryHex(c.colorHex) != resolvedHex;
          final currentPaletteKey = c.metadata?['paletteKey'] as String?;
          final needsPaletteMeta = matchedSwatch != null &&
              currentPaletteKey != matchedSwatch.paletteKey;

          if (upgradedIcon == c.emoji &&
              !needsColorUpgrade &&
              !needsPaletteMeta) {
            return c;
          }

          final nextMeta = Map<String, dynamic>.from(
            c.metadata ?? const <String, dynamic>{},
          );
          if (matchedSwatch != null) {
            nextMeta['paletteKey'] = matchedSwatch.paletteKey;
          }
          if (needsColorUpgrade && nextMeta['skinTheme'] is Map<String, dynamic>) {
            final skinMap = Map<String, dynamic>.from(
              nextMeta['skinTheme'] as Map<String, dynamic>,
            );
            skinMap['backgroundColor'] = resolvedHex;
            nextMeta['skinTheme'] = skinMap;
          }

          return c.copyWith(
            emoji: upgradedIcon,
            colorHex: resolvedHex,
            metadata: nextMeta,
          );
        })
        .toList();
    CategoryThemeRegistry.instance.syncActiveCategories(upgradedList);
    return upgradedList;
  }

  static int _idCounter = 0;

  Category addCategory({
    required String categoryKey,
    required String name,
    required String emoji,
    required String colorHex,
    String? backgroundImageUrl,
    bool fillCalendarLabelBg = false,
    bool isDashboardHidden = false,
  }) {
    final category = newDraft(
      categoryKey: categoryKey,
      name: name,
      emoji: emoji,
      colorHex: colorHex,
      backgroundImageUrl: backgroundImageUrl,
      fillCalendarLabelBg: fillCalendarLabelBg,
      isDashboardHidden: isDashboardHidden,
    );
    state = [...state, category];
    return category;
  }

  /// 아직 목록에 넣지 않은 카테고리를 만든다 — 내용 입력 시트에서 저장을
  /// 눌렀을 때 [upsertCategory]로 비로소 추가된다(빈 카테고리 방지).
  /// 템플릿 카테고리는 [CategoryThemeRegistry.enforcePaletteHexForNewCategory]로
  /// 6×6 팔레트 내부 색상을 보장하며, `custom_*` 사용자 정의 카테고리는
  /// 사용자가 고른 색상이 재실행 시 변형되지 않도록 원색 HEX를 그대로 보존한다.
  Category newDraft({
    required String categoryKey,
    required String name,
    required String emoji,
    required String colorHex,
    String? backgroundImageUrl,
    bool fillCalendarLabelBg = false,
    bool isDashboardHidden = false,
  }) {
    final registry = CategoryThemeRegistry.instance;
    final isCustomCategory = categoryKey.startsWith('custom');
    final paletteHex = isCustomCategory && colorHex.trim().isNotEmpty
        ? normalizeCategoryHex(colorHex)
        : registry.enforcePaletteHexForNewCategory(
            categoryKey: categoryKey,
            requestedHex: colorHex,
          );
    final swatch = registry.config.swatchByHex(paletteHex);
    // 동일 타입 카테고리가 이미 존재(삭제 포함)하면 레거시 미귀속 데이터 승계를 원천 차단
    final hasExistingSameKey = state.any((c) => c.categoryKey == categoryKey);
    final meta = <String, dynamic>{
      if (swatch != null) 'paletteKey': swatch.paletteKey,
      if (fillCalendarLabelBg) 'fillCalendarLabelBg': true,
      if (hasExistingSameKey) 'isolatedInstance': true,
    };

    final now = DateTime.now();
    return Category(
      id: 'cat-${now.microsecondsSinceEpoch}-${++_idCounter}',
      categoryKey: categoryKey,
      name: name,
      emoji: emoji,
      colorHex: paletteHex,
      createdAt: now,
      isDashboardHidden: isDashboardHidden,
      hiddenAt: isDashboardHidden ? now : null,
      backgroundImageUrl: backgroundImageUrl,
      metadata: meta.isEmpty ? null : meta,
    );
  }

  /// 있으면 교체, 없으면(초안이면) 맨 뒤에 추가.
  void upsertCategory(Category category) {
    if (state.any((c) => c.id == category.id)) {
      updateCategory(category);
    } else {
      state = [...state, category];
    }
  }

  /// 온보딩에서 고른 카테고리 타입([keys])마다 기본값으로 인스턴스를 하나씩 만든다.
  void seedFromKeys(
    Iterable<({String key, String labelKo, String emoji})> types,
  ) {
    final existingKeys = state.map((c) => c.categoryKey).toSet();
    final seeded = <Category>[];
    final registry = CategoryThemeRegistry.instance;
    for (final type in types) {
      if (kRemovedDdayCategoryKeys.contains(type.key)) continue;
      if (existingKeys.contains(type.key)) continue;
      final defaultHex = getCategoryColorHex(type.key);
      final defaultPaletteKey = registry.resolveDefaultPaletteKey(type.key);
      seeded.add(
        Category(
          id: 'cat-${DateTime.now().microsecondsSinceEpoch}-${type.key}',
          categoryKey: type.key,
          name: type.labelKo,
          emoji: type.emoji,
          colorHex: defaultHex,
          createdAt: DateTime.now(),
          metadata: <String, dynamic>{
            'paletteKey': defaultPaletteKey,
          },
        ),
      );
    }
    if (seeded.isNotEmpty) {
      state = [...state, ...seeded];
    }
  }

  void removeCategory(String id) {
    state = state.where((c) => c.id != id).toList();
  }

  /// 카테고리 Soft Delete 마킹 (`isDeleted = true`, `deletedAt = now`)
  Category? softDeleteCategory(String id, {DateTime? deletedAt}) {
    final now = deletedAt ?? DateTime.now();
    Category? marked;
    state = state.map((c) {
      if (c.id == id) {
        marked = c.copyWith(isDeleted: true, deletedAt: now);
        return marked!;
      }
      return c;
    }).toList();
    return marked;
  }

  /// Soft Delete된 카테고리 복구 (`isDeleted = false`, `deletedAt = null`)
  void restoreSoftDeletedCategory(Category category) {
    final restored = category.copyWith(
      isDeleted: false,
      clearDeletedAt: true,
    );
    if (state.any((c) => c.id == restored.id)) {
      updateCategory(restored);
    } else {
      state = [...state, restored];
    }
  }

  void updateCategory(Category category) {
    state = state.map((c) => c.id == category.id ? category : c).toList();
  }

  /// 카테고리 고유 색상 및 라벨 배경 채우기 옵션 즉시 변경 (로컬 + 서버 자동 동기화)
  void updateCategoryColor({
    required String categoryKey,
    String? id,
    required String name,
    required String emoji,
    required String colorHex,
    bool? fillCalendarLabelBg,
  }) {
    final normalizedHex = normalizeCategoryHex(colorHex);
    final matchedSwatch =
        CategoryThemeRegistry.instance.config.swatchByHex(normalizedHex);
    final hasSpecificId = id != null && id.isNotEmpty;
    final hasMatch = state.any(
      (c) => hasSpecificId ? c.id == id : c.categoryKey == categoryKey,
    );
    if (hasMatch) {
      state = state.map((c) {
        final matches =
            hasSpecificId ? c.id == id : c.categoryKey == categoryKey;
        if (!matches) return c;
        final nextMeta = Map<String, dynamic>.from(
          c.metadata ?? const <String, dynamic>{},
        );
        if (fillCalendarLabelBg != null) {
          nextMeta['fillCalendarLabelBg'] = fillCalendarLabelBg;
        }
        if (matchedSwatch != null) {
          nextMeta['paletteKey'] = matchedSwatch.paletteKey;
        } else {
          nextMeta.remove('paletteKey');
        }
        if (nextMeta['skinTheme'] is Map<String, dynamic>) {
          final skinMap = Map<String, dynamic>.from(
            nextMeta['skinTheme'] as Map<String, dynamic>,
          );
          skinMap['backgroundColor'] = normalizedHex;
          nextMeta['skinTheme'] = skinMap;
        }
        return c.copyWith(colorHex: normalizedHex, metadata: nextMeta);
      }).toList();
    } else {
      addCategory(
        categoryKey: categoryKey,
        name: name,
        emoji: emoji,
        colorHex: normalizedHex,
        fillCalendarLabelBg: fillCalendarLabelBg ?? false,
      );
    }
  }

  /// 대시보드 카테고리 순서 재배치 (드래그 앤 드롭)
  void reorderCategories(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= state.length || newIndex < 0 || newIndex > state.length) {
      return;
    }
    final list = List<Category>.from(state);
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    state = list;
  }

  /// 대시보드에서 카테고리 숨기기 (영구 삭제 아님)
  void hideCategory(String id) {
    state = state.map((c) {
      if (c.id == id) {
        return c.copyWith(
          isDashboardHidden: true,
          hiddenAt: DateTime.now(),
        );
      }
      return c;
    }).toList();
  }

  /// 숨긴 카테고리를 대시보드로 다시 복구(노출)
  void unhideCategory(String id) {
    state = state.map((c) {
      if (c.id == id) {
        return c.copyWith(
          isDashboardHidden: false,
          hiddenAt: null,
        );
      }
      return c;
    }).toList();
  }

  /// 백업 복원 시 카테고리 전체 교체
  void replaceAll(List<Category> categories) {
    state = categories;
  }
}

final categoryListProvider =
    NotifierProvider<CategoryListNotifier, List<Category>>(
  CategoryListNotifier.new,
);

/// 대시보드에 정상 노출되는 (숨겨지지 않았고 삭제되지 않은) 카테고리 목록
final visibleCategoriesProvider = Provider<List<Category>>((ref) {
  return ref
      .watch(categoryListProvider)
      .where((c) =>
          !c.isDeleted &&
          !c.isDashboardHidden &&
          !kRemovedDdayCategoryKeys.contains(c.categoryKey))
      .toList();
});

/// 대시보드에서 숨김 처리된 (삭제되지 않은) 카테고리 보관함 목록
final hiddenCategoriesProvider = Provider<List<Category>>((ref) {
  return ref
      .watch(categoryListProvider)
      .where((c) =>
          !c.isDeleted &&
          c.isDashboardHidden &&
          !kRemovedDdayCategoryKeys.contains(c.categoryKey))
      .toList();
});

/// categoryKey별로 필터링한 활성 인스턴스 목록
final categoriesOfKeyProvider =
    Provider.family<List<Category>, String>((ref, categoryKey) {
  return ref
      .watch(categoryListProvider)
      .where((c) => !c.isDeleted && c.categoryKey == categoryKey)
      .toList();
});

/// 전용 카드 노출 조건
final hasCategoryOfKeyProvider = Provider.family<bool, String>((ref, key) {
  return ref.watch(categoriesOfKeyProvider(key)).isNotEmpty;
});

/// 단일 인스턴스 시절(`categoryInstanceId == null`) 레거시 데이터의 안전 귀속 여부를 판정한다.
///
/// - `metadata['isolatedInstance'] == true`로 생성된 복수 인스턴스는 절대 레거시 데이터를 승계하지 않는다.
/// - 삭제된 카테고리까지 포함한 동일 `categoryKey` 목록 중 가장 먼저 생성된 1번째 인스턴스만 true.
final isPrimaryLegacyCategoryProvider =
    Provider.family<bool, ({String categoryId, String categoryKey})>((ref, args) {
  final all = ref.watch(categoryListProvider);
  final sameKey = all.where((c) => c.categoryKey == args.categoryKey).toList();
  if (sameKey.isEmpty) return true;
  final matched = sameKey.where((c) => c.id == args.categoryId);
  if (matched.isNotEmpty && matched.first.metadata?['isolatedInstance'] == true) {
    return false;
  }
  return sameKey.first.id == args.categoryId;
});
