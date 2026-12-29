import 'package:flutter/material.dart';

/// 6×6 전역 단일 팔레트의 개별 스와치 모델 (DB/API JSON 직렬화 대응)
@immutable
class CategoryPaletteSwatch {
  const CategoryPaletteSwatch({
    required this.paletteKey,
    required this.groupKey,
    required this.row,
    required this.col,
    required this.hex,
    required this.labelKo,
  });

  /// DB 저장 및 API 연동용 불변 키 (예: `basic_calm_sage`)
  final String paletteKey;

  /// 팔레트 행 그룹 키 (예: `basic`, `simple`, `vivid`, `pastel`, `cool`, `refined`)
  final String groupKey;

  /// 6×6 그리드 행 인덱스 (0~5)
  final int row;

  /// 6×6 그리드 열 인덱스 (0~5)
  final int col;

  /// 대문자 `#RRGGBB` 형식의 HEX 색상 코드
  final String hex;

  /// 한글 표시명
  final String labelKo;

  Color get color => parseCategoryHexColor(hex);

  factory CategoryPaletteSwatch.fromJson(Map<String, dynamic> json) {
    return CategoryPaletteSwatch(
      paletteKey: json['palette_key'] as String? ??
          json['paletteKey'] as String? ??
          '',
      groupKey:
          json['group_key'] as String? ?? json['groupKey'] as String? ?? '',
      row: (json['row_index'] as num?)?.toInt() ??
          (json['row'] as num?)?.toInt() ??
          0,
      col: (json['col_index'] as num?)?.toInt() ??
          (json['col'] as num?)?.toInt() ??
          0,
      hex: normalizeCategoryHex(
        json['color_hex'] as String? ?? json['hex'] as String? ?? '#D8CFC4',
      ),
      labelKo:
          json['label_ko'] as String? ?? json['labelKo'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'palette_key': paletteKey,
        'group_key': groupKey,
        'row_index': row,
        'col_index': col,
        'color_hex': hex,
        'label_ko': labelKo,
      };
}

/// 6×6 팔레트의 행(그룹) 모델 (기본 / 단순 / 화려한 / 파스텔 / 시원한 / 세련된)
@immutable
class CategoryPaletteGroup {
  const CategoryPaletteGroup({
    required this.groupKey,
    required this.labelKo,
    required this.row,
    required this.swatches,
  });

  final String groupKey;
  final String labelKo;
  final int row;
  final List<CategoryPaletteSwatch> swatches;

  List<String> get hexColors =>
      swatches.map((swatch) => swatch.hex).toList(growable: false);

  factory CategoryPaletteGroup.fromJson(Map<String, dynamic> json) {
    final groupKey =
        json['group_key'] as String? ?? json['groupKey'] as String? ?? '';
    final row = (json['row_index'] as num?)?.toInt() ??
        (json['row'] as num?)?.toInt() ??
        0;
    final rawSwatches = (json['swatches'] as List<dynamic>? ?? const []);
    final swatches = <CategoryPaletteSwatch>[];
    for (var i = 0; i < rawSwatches.length; i++) {
      final item = rawSwatches[i];
      if (item is Map<String, dynamic>) {
        swatches.add(
          CategoryPaletteSwatch.fromJson(<String, dynamic>{
            'group_key': groupKey,
            'row_index': row,
            'col_index': i,
            ...item,
          }),
        );
      }
    }
    return CategoryPaletteGroup(
      groupKey: groupKey,
      labelKo:
          json['label_ko'] as String? ?? json['labelKo'] as String? ?? groupKey,
      row: row,
      swatches: List<CategoryPaletteSwatch>.unmodifiable(swatches),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'group_key': groupKey,
        'label_ko': labelKo,
        'row_index': row,
        'swatches': swatches.map((s) => s.toJson()).toList(growable: false),
      };
}

/// 카테고리 키와 기본 팔레트 키 매핑 모델 (DB `category_default_themes` 대응)
@immutable
class CategoryDefaultThemeBinding {
  const CategoryDefaultThemeBinding({
    required this.categoryKey,
    required this.paletteKey,
    this.hex,
  });

  final String categoryKey;
  final String paletteKey;
  final String? hex;

  factory CategoryDefaultThemeBinding.fromJson(Map<String, dynamic> json) {
    final rawHex =
        json['color_hex'] as String? ?? json['hex'] as String?;
    return CategoryDefaultThemeBinding(
      categoryKey: (json['category_key'] as String? ??
              json['categoryKey'] as String? ??
              '')
          .trim()
          .toLowerCase(),
      paletteKey: (json['palette_key'] as String? ??
              json['paletteKey'] as String? ??
              '')
          .trim(),
      hex: rawHex != null && rawHex.trim().isNotEmpty
          ? normalizeCategoryHex(rawHex)
          : null,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'category_key': categoryKey,
        'palette_key': paletteKey,
        if (hex != null) 'color_hex': hex,
      };
}

/// 전역 카테고리 테마 설정 모델 (6×6 팔레트 36색 + 카테고리별 기본 매핑 + 레거시 자동 변환)
///
/// 추후 서버/DB에서 내려주는 JSON 응답을 [CategoryThemeConfig.fromJson]으로
/// 그대로 역직렬화해 주입하면 UI 코드 수정 없이 전역 테마가 즉시 반영된다.
@immutable
class CategoryThemeConfig {
  CategoryThemeConfig({
    required this.version,
    required this.fallbackPaletteKey,
    required List<CategoryPaletteGroup> paletteGroups,
    required List<CategoryDefaultThemeBinding> categoryDefaults,
    Set<String> legacyDefaultHexes = const <String>{},
  })  : paletteGroups = List<CategoryPaletteGroup>.unmodifiable(paletteGroups),
        categoryDefaults =
            List<CategoryDefaultThemeBinding>.unmodifiable(categoryDefaults),
        legacyDefaultHexes = Set<String>.unmodifiable(
          legacyDefaultHexes.map(normalizeCategoryHex),
        ),
        _swatchByKey = Map<String, CategoryPaletteSwatch>.unmodifiable({
          for (final group in paletteGroups)
            for (final swatch in group.swatches) swatch.paletteKey: swatch,
        }),
        _swatchByHex = Map<String, CategoryPaletteSwatch>.unmodifiable({
          for (final group in paletteGroups)
            for (final swatch in group.swatches)
              normalizeCategoryHex(swatch.hex): swatch,
        }),
        _defaultByCategoryKey =
            Map<String, CategoryDefaultThemeBinding>.unmodifiable({
          for (final binding in categoryDefaults)
            binding.categoryKey.toLowerCase(): binding,
        });

  final int version;
  final String fallbackPaletteKey;
  final List<CategoryPaletteGroup> paletteGroups;
  final List<CategoryDefaultThemeBinding> categoryDefaults;

  /// 기존 버전에서 사용되던 팔레트 외부 기본 HEX 목록 (자동 6×6 업그레이드용)
  final Set<String> legacyDefaultHexes;

  final Map<String, CategoryPaletteSwatch> _swatchByKey;
  final Map<String, CategoryPaletteSwatch> _swatchByHex;
  final Map<String, CategoryDefaultThemeBinding> _defaultByCategoryKey;

  List<CategoryPaletteSwatch> get allSwatches => <CategoryPaletteSwatch>[
        for (final group in paletteGroups) ...group.swatches,
      ];

  /// HEX가 6×6 전역 팔레트에 정확히 포함되는지 확인
  bool isInPalette(String? hex) {
    if (hex == null || hex.trim().isEmpty) return false;
    return _swatchByHex.containsKey(normalizeCategoryHex(hex));
  }

  /// HEX로 팔레트 스와치 조회
  CategoryPaletteSwatch? swatchByHex(String? hex) {
    if (hex == null || hex.trim().isEmpty) return null;
    return _swatchByHex[normalizeCategoryHex(hex)];
  }

  /// `palette_key`로 팔레트 스와치 조회
  CategoryPaletteSwatch? swatchByKey(String? paletteKey) {
    if (paletteKey == null || paletteKey.trim().isEmpty) return null;
    return _swatchByKey[paletteKey.trim()];
  }

  /// 카테고리 키 별칭 정규화
  static String canonicalCategoryKey(String rawKey) {
    final normalized = rawKey.trim().toLowerCase();
    return switch (normalized) {
      'study' => 'exam',
      'appointment' => 'plan',
      'meeting' => 'group',
      'work' => 'goal',
      'event' => 'plan',
      '' => 'custom',
      _ => normalized,
    };
  }

  /// 임의의 카테고리 키(기존 + 신규 커스텀 포함)에 대해 반드시 6×6 팔레트 내부의 기본 스와치 반환
  CategoryPaletteSwatch defaultSwatchForCategory(String categoryKey) {
    final raw = categoryKey.trim().toLowerCase();
    final canonical = canonicalCategoryKey(raw);
    final binding =
        _defaultByCategoryKey[raw] ?? _defaultByCategoryKey[canonical];
    if (binding != null) {
      final byKey = _swatchByKey[binding.paletteKey];
      if (byKey != null) return byKey;
      if (binding.hex != null) {
        final byHex = _swatchByHex[normalizeCategoryHex(binding.hex!)];
        if (byHex != null) return byHex;
      }
    }
    return _swatchByKey[fallbackPaletteKey] ?? allSwatches.first;
  }

  /// 카테고리 기본 HEX (항상 6×6 팔레트 내부)
  String defaultHexForCategory(String categoryKey) =>
      defaultSwatchForCategory(categoryKey).hex;

  /// 카테고리 기본 `palette_key` (항상 6×6 팔레트 내부)
  String defaultPaletteKeyForCategory(String categoryKey) =>
      defaultSwatchForCategory(categoryKey).paletteKey;

  /// 저장된 HEX가 팔레트 외부 레거시 기본색인지 여부
  bool isLegacyDefaultHex(String? hex) {
    if (hex == null || hex.trim().isEmpty) return true;
    final normalized = normalizeCategoryHex(hex);
    if (_swatchByHex.containsKey(normalized)) return false;
    return legacyDefaultHexes.contains(normalized);
  }

  /// 기존 저장된 카테고리 색상을 안전하게 해석:
  /// 1) `storedPaletteKey`가 6×6에 있으면 해당 스와치 HEX 사용
  /// 2) `storedHex`가 6×6에 있으면 그대로 사용
  /// 3) `storedHex`가 비어 있거나 레거시 기본 HEX면 카테고리의 6×6 기본 HEX로 자동 매핑
  /// 4) 그 외 사용자가 직접 입력한 커스텀 색상은 보존
  String resolveCategorySeedHex({
    required String categoryKey,
    String? storedHex,
    String? storedPaletteKey,
  }) {
    final byKey = swatchByKey(storedPaletteKey);
    if (byKey != null) {
      if (storedHex == null ||
          storedHex.trim().isEmpty ||
          normalizeCategoryHex(storedHex) == byKey.hex ||
          isLegacyDefaultHex(storedHex)) {
        return byKey.hex;
      }
    }

    if (storedHex != null && storedHex.trim().isNotEmpty) {
      final normalized = normalizeCategoryHex(storedHex);
      if (_swatchByHex.containsKey(normalized)) {
        return normalized;
      }
      if (!isLegacyDefaultHex(normalized)) {
        return normalized;
      }
    }

    return defaultHexForCategory(categoryKey);
  }

  /// 레거시 기본 HEX만 6×6 팔레트 기본 HEX로 업그레이드 (사용자 직접 지정 색상은 유지)
  String upgradeLegacyColorHex(String categoryKey, String? storedHex) {
    return resolveCategorySeedHex(
      categoryKey: categoryKey,
      storedHex: storedHex,
    );
  }

  /// 신규 카테고리 생성 시 반드시 6×6 팔레트 내부 색상으로 강제 스냅
  String enforcePaletteHexForNewCategory({
    required String categoryKey,
    String? requestedHex,
    String? requestedPaletteKey,
  }) {
    final byKey = swatchByKey(requestedPaletteKey);
    if (byKey != null) return byKey.hex;

    if (requestedHex != null && requestedHex.trim().isNotEmpty) {
      final normalized = normalizeCategoryHex(requestedHex);
      if (_swatchByHex.containsKey(normalized)) {
        return normalized;
      }
      if (!isLegacyDefaultHex(normalized)) {
        return snapToPaletteSwatch(normalized).hex;
      }
    }

    return defaultHexForCategory(categoryKey);
  }

  /// 임의 HEX를 sRGB 거리 기준 가장 가까운 6×6 팔레트 스와치로 스냅
  CategoryPaletteSwatch snapToPaletteSwatch(String hex) {
    final exact = swatchByHex(hex);
    if (exact != null) return exact;

    final target = parseCategoryHexColor(hex);
    final tr = (target.r * 255.0).round();
    final tg = (target.g * 255.0).round();
    final tb = (target.b * 255.0).round();

    CategoryPaletteSwatch best = allSwatches.first;
    var bestDist = 1 << 30;
    for (final swatch in allSwatches) {
      final c = swatch.color;
      final dr = tr - (c.r * 255.0).round();
      final dg = tg - (c.g * 255.0).round();
      final db = tb - (c.b * 255.0).round();
      final dist = dr * dr + dg * dg + db * db;
      if (dist < bestDist) {
        bestDist = dist;
        best = swatch;
      }
    }
    return best;
  }

  factory CategoryThemeConfig.fromJson(Map<String, dynamic> json) {
    final rawGroups = (json['palette_groups'] as List<dynamic>? ??
        json['paletteGroups'] as List<dynamic>? ??
        const []);
    final groups = rawGroups
        .whereType<Map<String, dynamic>>()
        .map(CategoryPaletteGroup.fromJson)
        .toList(growable: false);

    final rawDefaults = (json['category_defaults'] as List<dynamic>? ??
        json['categoryDefaults'] as List<dynamic>? ??
        const []);
    final defaults = rawDefaults
        .whereType<Map<String, dynamic>>()
        .map(CategoryDefaultThemeBinding.fromJson)
        .where((b) => b.categoryKey.isNotEmpty)
        .toList(growable: false);

    final rawLegacy = (json['legacy_default_hexes'] as List<dynamic>? ??
        json['legacyDefaultHexes'] as List<dynamic>? ??
        const []);
    final legacy = rawLegacy.map((e) => normalizeCategoryHex('$e')).toSet();

    return CategoryThemeConfig(
      version: (json['version'] as num?)?.toInt() ?? 1,
      fallbackPaletteKey: json['fallback_palette_key'] as String? ??
          json['fallbackPaletteKey'] as String? ??
          'simple_sand_taupe',
      paletteGroups: groups,
      categoryDefaults: defaults,
      legacyDefaultHexes: legacy,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'version': version,
        'fallback_palette_key': fallbackPaletteKey,
        'palette_groups':
            paletteGroups.map((g) => g.toJson()).toList(growable: false),
        'category_defaults':
            categoryDefaults.map((d) => d.toJson()).toList(growable: false),
        'legacy_default_hexes': legacyDefaultHexes.toList(growable: false),
      };
}

/// `#RRGGBB` 대문자 정규화 헬퍼
String normalizeCategoryHex(String rawHex) {
  var cleaned = rawHex.trim().toUpperCase().replaceAll('#', '');
  if (cleaned.length == 8) {
    cleaned = cleaned.substring(2);
  }
  if (cleaned.length == 3) {
    cleaned = cleaned.split('').map((c) => '$c$c').join();
  }
  if (cleaned.length != 6 || int.tryParse(cleaned, radix: 16) == null) {
    return '#D8CFC4';
  }
  return '#$cleaned';
}

/// HEX 문자열을 [Color]로 안전 변환
Color parseCategoryHexColor(String hex, {Color fallback = const Color(0xFFD8CFC4)}) {
  final normalized = normalizeCategoryHex(hex).substring(1);
  final parsed = int.tryParse('FF$normalized', radix: 16);
  return parsed != null ? Color(parsed) : fallback;
}

/// 로컬 폴백용 시드 JSON (추후 DB/API `/api/v1/theme/category-config` 응답 스펙과 1:1 일치)
const Map<String, dynamic> kFallbackCategoryThemeConfigJson = <String, dynamic>{
  'version': 1,
  'fallback_palette_key': 'simple_sand_taupe',
  'palette_groups': <Map<String, dynamic>>[
    <String, dynamic>{
      'group_key': 'basic',
      'label_ko': '기본',
      'row_index': 0,
      'swatches': <Map<String, dynamic>>[
        {'palette_key': 'basic_dusty_rose', 'col_index': 0, 'color_hex': '#C87D87', 'label_ko': '더스티 로즈'},
        {'palette_key': 'basic_soft_terracotta', 'col_index': 1, 'color_hex': '#D49A79', 'label_ko': '소프트 테라코타'},
        {'palette_key': 'basic_honey_ochre', 'col_index': 2, 'color_hex': '#CFB073', 'label_ko': '허니 오커'},
        {'palette_key': 'basic_calm_sage', 'col_index': 3, 'color_hex': '#7D9B84', 'label_ko': '캄 세이지'},
        {'palette_key': 'basic_steel_mist_blue', 'col_index': 4, 'color_hex': '#7392AD', 'label_ko': '스틸 미스트 블루'},
        {'palette_key': 'basic_muted_mauve', 'col_index': 5, 'color_hex': '#8E84A3', 'label_ko': '뮤트 모브'},
      ],
    },
    <String, dynamic>{
      'group_key': 'simple',
      'label_ko': '단순',
      'row_index': 1,
      'swatches': <Map<String, dynamic>>[
        {'palette_key': 'simple_warm_ivory', 'col_index': 0, 'color_hex': '#F6F3EE', 'label_ko': '웜 아이보리'},
        {'palette_key': 'simple_oatmeal_beige', 'col_index': 1, 'color_hex': '#EAE3D8', 'label_ko': '오트밀 베이지'},
        {'palette_key': 'simple_sand_taupe', 'col_index': 2, 'color_hex': '#D8CFC4', 'label_ko': '샌드 토프'},
        {'palette_key': 'simple_warm_stone', 'col_index': 3, 'color_hex': '#C4C2BC', 'label_ko': '웜 스톤'},
        {'palette_key': 'simple_cool_mist_gray', 'col_index': 4, 'color_hex': '#9CA3AE', 'label_ko': '쿨 미스트 그레이'},
        {'palette_key': 'simple_urban_slate', 'col_index': 5, 'color_hex': '#6E747E', 'label_ko': '어반 슬레이트'},
      ],
    },
    <String, dynamic>{
      'group_key': 'vivid',
      'label_ko': '화려한',
      'row_index': 2,
      'swatches': <Map<String, dynamic>>[
        {'palette_key': 'vivid_vintage_berry', 'col_index': 0, 'color_hex': '#B85D6E', 'label_ko': '빈티지 베리'},
        {'palette_key': 'vivid_coral_clay', 'col_index': 1, 'color_hex': '#C67B5C', 'label_ko': '코랄 클레이'},
        {'palette_key': 'vivid_antique_mustard', 'col_index': 2, 'color_hex': '#C89B54', 'label_ko': '앤티크 머스타드'},
        {'palette_key': 'vivid_botanical_eucalyptus', 'col_index': 3, 'color_hex': '#5F8575', 'label_ko': '보태니컬 유칼립투스'},
        {'palette_key': 'vivid_denim_blue', 'col_index': 4, 'color_hex': '#557A95', 'label_ko': '데님 블루'},
        {'palette_key': 'vivid_dusty_plum', 'col_index': 5, 'color_hex': '#7B6D96', 'label_ko': '더스티 플럼'},
      ],
    },
    <String, dynamic>{
      'group_key': 'pastel',
      'label_ko': '파스텔',
      'row_index': 3,
      'swatches': <Map<String, dynamic>>[
        {'palette_key': 'pastel_cream_rose', 'col_index': 0, 'color_hex': '#F7E4E6', 'label_ko': '크림 로즈'},
        {'palette_key': 'pastel_peach_beige', 'col_index': 1, 'color_hex': '#F6E7DC', 'label_ko': '피치 베이지'},
        {'palette_key': 'pastel_butter_yellow', 'col_index': 2, 'color_hex': '#F7F0D6', 'label_ko': '버터 옐로우'},
        {'palette_key': 'pastel_sage_green', 'col_index': 3, 'color_hex': '#E4ECE4', 'label_ko': '세이지 그린'},
        {'palette_key': 'pastel_mist_blue', 'col_index': 4, 'color_hex': '#E2ECF4', 'label_ko': '미스트 블루'},
        {'palette_key': 'pastel_lavender_gray', 'col_index': 5, 'color_hex': '#EAE6F2', 'label_ko': '라벤더 그레이'},
      ],
    },
    <String, dynamic>{
      'group_key': 'cool',
      'label_ko': '시원한',
      'row_index': 4,
      'swatches': <Map<String, dynamic>>[
        {'palette_key': 'cool_pale_glacier', 'col_index': 0, 'color_hex': '#DCE5EC', 'label_ko': '페일 글레이셔'},
        {'palette_key': 'cool_fog_blue', 'col_index': 1, 'color_hex': '#BAC9D6', 'label_ko': '포그 블루'},
        {'palette_key': 'cool_nordic_blue', 'col_index': 2, 'color_hex': '#8FA4B8', 'label_ko': '노르딕 블루'},
        {'palette_key': 'cool_eucalyptus_mist', 'col_index': 3, 'color_hex': '#8EA4A2', 'label_ko': '유칼립투스 미스트'},
        {'palette_key': 'cool_dusk_blue', 'col_index': 4, 'color_hex': '#647A92', 'label_ko': '더스크 블루'},
        {'palette_key': 'cool_deep_slate_blue', 'col_index': 5, 'color_hex': '#495E75', 'label_ko': '딥 슬레이트 블루'},
      ],
    },
    <String, dynamic>{
      'group_key': 'refined',
      'label_ko': '세련된',
      'row_index': 5,
      'swatches': <Map<String, dynamic>>[
        {'palette_key': 'refined_deep_wine_rose', 'col_index': 0, 'color_hex': '#6E3F4B', 'label_ko': '딥 와인 로즈'},
        {'palette_key': 'refined_espresso_brown', 'col_index': 1, 'color_hex': '#6B5344', 'label_ko': '에스프레소 브라운'},
        {'palette_key': 'refined_deep_olive_forest', 'col_index': 2, 'color_hex': '#4E5D52', 'label_ko': '딥 올리브 포레스트'},
        {'palette_key': 'refined_deep_dusty_plum', 'col_index': 3, 'color_hex': '#4B485B', 'label_ko': '딥 더스티 플럼'},
        {'palette_key': 'refined_midnight_slate', 'col_index': 4, 'color_hex': '#37414C', 'label_ko': '미드나잇 슬레이트'},
        {'palette_key': 'refined_deep_charcoal', 'col_index': 5, 'color_hex': '#23252A', 'label_ko': '딥 차콜'},
      ],
    },
  ],
  'category_defaults': <Map<String, dynamic>>[
    {'category_key': 'couple', 'palette_key': 'basic_dusty_rose'},
    {'category_key': 'fandom', 'palette_key': 'basic_muted_mauve'},
    {'category_key': 'baby', 'palette_key': 'basic_honey_ochre'},
    {'category_key': 'military', 'palette_key': 'basic_calm_sage'},
    {'category_key': 'exam', 'palette_key': 'cool_dusk_blue'},
    {'category_key': 'study', 'palette_key': 'cool_dusk_blue'},
    {'category_key': 'wedding', 'palette_key': 'pastel_cream_rose'},
    {'category_key': 'birthday', 'palette_key': 'vivid_vintage_berry'},
    {'category_key': 'pet', 'palette_key': 'basic_soft_terracotta'},
    {'category_key': 'plan', 'palette_key': 'basic_steel_mist_blue'},
    {'category_key': 'appointment', 'palette_key': 'basic_steel_mist_blue'},
    {'category_key': 'goal', 'palette_key': 'vivid_dusty_plum'},
    {'category_key': 'routine', 'palette_key': 'cool_eucalyptus_mist'},
    {'category_key': 'hobby', 'palette_key': 'vivid_botanical_eucalyptus'},
    {'category_key': 'travel', 'palette_key': 'vivid_denim_blue'},
    {'category_key': 'group', 'palette_key': 'cool_nordic_blue'},
    {'category_key': 'solo', 'palette_key': 'simple_cool_mist_gray'},
    {'category_key': 'custom', 'palette_key': 'simple_sand_taupe'},
  ],
  'legacy_default_hexes': <String>[
    '#FF8DA1',
    '#FBBF24',
    '#818CF8',
    '#A3E635',
    '#F472B6',
    '#FDE047',
    '#FB923C',
    '#FDA4AF',
    '#5E8B7E',
    '#38BDF8',
    '#60A5FA',
    '#94A3B8',
    '#FFF0F5',
    '#FFF0F3',
    '#FFE066',
    '#F8C650',
    '#8F9779',
    '#2E6B3E',
    '#D6336C',
    '#FF7A9C',
    '#0284C7',
    '#22C55E',
  ],
};
