import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../features/categories/models/category.dart';
import 'category_theme_config.dart';
import 'category_theme_repository.dart';

String? _safeString(Object? value) => value is String ? value : null;

double? _safeDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

Map<String, dynamic>? _safeMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((k, v) => MapEntry(k.toString(), v));
  }
  return null;
}

/// 추후 디자인 스킨(배경 패턴·스티커 팩·사진 오버레이) 확장을 위한 메타 명세
@immutable
class CategorySkinSpec {
  const CategorySkinSpec({
    this.skinKey = 'soft_card',
    this.patternId,
    this.stickerPackId,
    this.backgroundImageUrl,
    this.photoOverlayOpacity = 0.28,
  });

  final String skinKey;
  final String? patternId;
  final String? stickerPackId;
  final String? backgroundImageUrl;
  final double photoOverlayOpacity;

  bool get hasBackgroundImage =>
      backgroundImageUrl != null && backgroundImageUrl!.trim().isNotEmpty;

  factory CategorySkinSpec.fromCategory(CategoryModel category) {
    final meta = category.metadata;
    final rawSkin = _safeMap(meta?['themeSkin']);
    if (rawSkin != null) {
      return CategorySkinSpec.fromJson(
        rawSkin,
        fallbackBackgroundImageUrl: category.backgroundImageUrl,
      );
    }

    final rawSkinTheme = meta?['skinTheme'];
    final skinThemeMap = _safeMap(rawSkinTheme);
    if (skinThemeMap != null) {
      return CategorySkinSpec(
        skinKey: _safeString(skinThemeMap['skin_key']) ??
            _safeString(skinThemeMap['skinKey']) ??
            _safeString(skinThemeMap['themeId']) ??
            'soft_card',
        patternId: _safeString(skinThemeMap['pattern_id']) ??
            _safeString(skinThemeMap['patternId']) ??
            _safeString(skinThemeMap['patternType']) ??
            _safeString(meta?['skinPatternId']),
        stickerPackId: _safeString(skinThemeMap['sticker_pack_id']) ??
            _safeString(skinThemeMap['stickerPackId']) ??
            _safeString(meta?['skinStickerPackId']),
        backgroundImageUrl: _safeString(skinThemeMap['background_image_url']) ??
            _safeString(skinThemeMap['backgroundImageUrl']) ??
            category.backgroundImageUrl,
        photoOverlayOpacity: _safeDouble(skinThemeMap['photo_overlay_opacity']) ??
            _safeDouble(skinThemeMap['photoOverlayOpacity']) ??
            _safeDouble(skinThemeMap['patternOpacity']) ??
            0.28,
      );
    }

    return CategorySkinSpec(
      skinKey: _safeString(rawSkinTheme) ?? 'soft_card',
      patternId: _safeString(meta?['skinPatternId']),
      stickerPackId: _safeString(meta?['skinStickerPackId']),
      backgroundImageUrl: category.backgroundImageUrl,
    );
  }

  factory CategorySkinSpec.fromJson(
    Map<String, dynamic> json, {
    String? fallbackBackgroundImageUrl,
  }) {
    return CategorySkinSpec(
      skinKey: _safeString(json['skin_key']) ??
          _safeString(json['skinKey']) ??
          'soft_card',
      patternId: _safeString(json['pattern_id']) ??
          _safeString(json['patternId']) ??
          _safeString(json['patternType']),
      stickerPackId: _safeString(json['sticker_pack_id']) ??
          _safeString(json['stickerPackId']),
      backgroundImageUrl: _safeString(json['background_image_url']) ??
          _safeString(json['backgroundImageUrl']) ??
          fallbackBackgroundImageUrl,
      photoOverlayOpacity: _safeDouble(json['photo_overlay_opacity']) ??
          _safeDouble(json['photoOverlayOpacity']) ??
          0.28,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'skin_key': skinKey,
        if (patternId != null) 'pattern_id': patternId,
        if (stickerPackId != null) 'sticker_pack_id': stickerPackId,
        if (backgroundImageUrl != null)
          'background_image_url': backgroundImageUrl,
        'photo_overlay_opacity': photoOverlayOpacity,
      };
}

/// 다중 기능 내부 위젯(아기 수유/이유식/수면/기저귀, 예방접종·예산 상태 등)을 위한
/// 저채도 뉴트럴/밀크 파스텔 서브 톤 단위
@immutable
class CategoryMutedSubTone {
  const CategoryMutedSubTone({
    required this.background,
    required this.border,
    required this.foreground,
    required this.dot,
  });

  final Color background;
  final Color border;
  final Color foreground;
  final Color dot;
}

/// 메인 테마 톤을 해치지 않는 저채도 밀크 파스텔/뉴트럴 보조 팔레트
///
/// 쨍한 원색(Colors.green, Colors.blue, Colors.yellow, Colors.red) 대신
/// 기능 구분이 꼭 필요한 하위 배지·퀵바에만 사용한다.
@immutable
class CategoryThemeSubTones {
  const CategoryThemeSubTones({
    required this.milkSky,
    required this.milkMint,
    required this.milkPeach,
    required this.milkLavender,
    required this.milkButter,
    required this.milkRose,
    required this.neutral,
    required this.statusDone,
    required this.statusWarning,
    required this.statusDanger,
    required this.statusInfo,
  });

  final CategoryMutedSubTone milkSky;
  final CategoryMutedSubTone milkMint;
  final CategoryMutedSubTone milkPeach;
  final CategoryMutedSubTone milkLavender;
  final CategoryMutedSubTone milkButter;
  final CategoryMutedSubTone milkRose;
  final CategoryMutedSubTone neutral;

  /// 완료/정상 상태 (저채도 세이지)
  final CategoryMutedSubTone statusDone;

  /// 주의/마감임박/보류 상태 (저채도 허니 오커)
  final CategoryMutedSubTone statusWarning;

  /// 삭제/초과/미완료 경고 상태 (저채도 더스티 로즈)
  final CategoryMutedSubTone statusDanger;

  /// 안내/진행중 상태 (저채도 스틸 블루)
  final CategoryMutedSubTone statusInfo;

  /// 기본 저채도 밀크 파스텔 세트 (전 카테고리 공용)
  static const CategoryThemeSubTones standard = CategoryThemeSubTones(
    milkSky: CategoryMutedSubTone(
      background: Color(0xFFF1F5F8),
      border: Color(0xFFD8E3EC),
      foreground: Color(0xFF425E75),
      dot: Color(0xFF7392AD),
    ),
    milkMint: CategoryMutedSubTone(
      background: Color(0xFFF2F6F3),
      border: Color(0xFFD9E5DC),
      foreground: Color(0xFF3F5E48),
      dot: Color(0xFF7D9B84),
    ),
    milkPeach: CategoryMutedSubTone(
      background: Color(0xFFF9F3EE),
      border: Color(0xFFEAD9CC),
      foreground: Color(0xFF7A533C),
      dot: Color(0xFFC67B5C),
    ),
    milkLavender: CategoryMutedSubTone(
      background: Color(0xFFF4F2F8),
      border: Color(0xFFE0DBE9),
      foreground: Color(0xFF554A6E),
      dot: Color(0xFF8E84A3),
    ),
    milkButter: CategoryMutedSubTone(
      background: Color(0xFFF9F6EC),
      border: Color(0xFFE9DFC3),
      foreground: Color(0xFF705C2E),
      dot: Color(0xFFCFB073),
    ),
    milkRose: CategoryMutedSubTone(
      background: Color(0xFFF9F1F2),
      border: Color(0xFFEBD6D9),
      foreground: Color(0xFF7E424D),
      dot: Color(0xFFC87D87),
    ),
    neutral: CategoryMutedSubTone(
      background: Color(0xFFF5F4F1),
      border: Color(0xFFE3E0DA),
      foreground: Color(0xFF525863),
      dot: Color(0xFF9CA3AE),
    ),
    statusDone: CategoryMutedSubTone(
      background: Color(0xFFF1F6F2),
      border: Color(0xFFD6E4D9),
      foreground: Color(0xFF395944),
      dot: Color(0xFF5F8575),
    ),
    statusWarning: CategoryMutedSubTone(
      background: Color(0xFFF9F5EA),
      border: Color(0xFFE8DAB8),
      foreground: Color(0xFF735726),
      dot: Color(0xFFC89B54),
    ),
    statusDanger: CategoryMutedSubTone(
      background: Color(0xFFFAF1F2),
      border: Color(0xFFECD5D8),
      foreground: Color(0xFF8C3D4C),
      dot: Color(0xFFB85D6E),
    ),
    statusInfo: CategoryMutedSubTone(
      background: Color(0xFFF1F5F8),
      border: Color(0xFFD6E1EB),
      foreground: Color(0xFF3F5970),
      dot: Color(0xFF647A92),
    ),
  );
}

/// 모든 카테고리 화면·대시보드 카드·바텀시트가 공유하는
/// **전역 3단계 테마 파생 헬퍼 (`CategoryThemeTokens`)**
///
/// - **60% 영역 (`cardTintColor`)**: 눈부심 없는 은은한 파스텔 배경 (대시보드 카드·상세 헤더)
/// - **30% 영역 (`borderAndBadgeColor`, `borderColor`, `iconBadgeBgColor`)**: 1px 테두리·아이콘 원 배경·서브 배지
/// - **10% 영역 (`accentColor`, `accentTextColor`, `onAccentColor`)**: D-Day·진행률 바·선택 칩·완료 버튼 (WCAG 명암 대비 자동 보정)
@immutable
class CategoryThemeTokens {
  const CategoryThemeTokens({
    required this.seedColor,
    required this.seedHex,
    this.paletteKey,
    required this.cardTintColor,
    required this.cardTintStrongColor,
    required this.sheetHeaderTintColor,
    required this.borderColor,
    required this.borderStrongColor,
    required this.borderAndBadgeColor,
    required this.iconBadgeBgColor,
    required this.progressTrackColor,
    required this.accentColor,
    required this.accentTextColor,
    required this.onAccentColor,
    required this.mutedTextColor,
    this.subTones = CategoryThemeSubTones.standard,
    this.skin = const CategorySkinSpec(),
  });

  /// 사용자가 선택한 6×6 팔레트(또는 저장된) 기준 색
  final Color seedColor;
  final String seedHex;
  final String? paletteKey;

  // ── 60% 영역: 은은한 배경 ───────────────────────────────────────────────
  /// 대시보드 바깥 카드 및 상세 화면 카드의 부드러운 파스텔 배경
  final Color cardTintColor;

  /// 상세 화면 상단 히어로 카드·선택된 표면용 살짝 또렷한 파스텔 배경
  final Color cardTintStrongColor;

  /// 바텀시트/모달 상단 요약 카드용 초은은한 배경
  final Color sheetHeaderTintColor;

  // ── 30% 영역: 정돈된 구조 ───────────────────────────────────────────────
  /// 카드 1px 얇은 테두리
  final Color borderColor;

  /// 선택 상태 / 포커스 1.5px 테두리
  final Color borderStrongColor;

  /// 서브 배지·알약 태그 배경 (`badgeBgColor` 별칭 제공)
  final Color borderAndBadgeColor;

  /// 아이콘 원/스쿼클 컨테이너 배경
  final Color iconBadgeBgColor;

  /// 진행률 바(복무율·달성률·예산 등) 배경 트랙
  final Color progressTrackColor;

  // ── 10% 영역: 선명한 포인트 (WCAG 명암 대비 보정) ───────────────────────
  /// 진행률 바 채움, 선택된 탭/칩, 하단 `완료`/`저장` 버튼 배경
  final Color accentColor;

  /// D-Day 숫자, 핵심 수치, 강조 텍스트 (밝은 배경 위 WCAG >= 4.6:1 보장)
  final Color accentTextColor;

  /// `accentColor` 위 텍스트/아이콘 색 (명암 대비 기준 흰색 또는 차콜 자동 선택)
  final Color onAccentColor;

  /// 테마와 어울리는 차분한 보조 텍스트 색
  final Color mutedTextColor;

  /// 다중 기능 내부 위젯용 저채도 밀크 파스텔 서브 톤
  final CategoryThemeSubTones subTones;

  /// 향후 디자인 스킨(패턴·스티커·사진) 확장 명세
  final CategorySkinSpec skin;

  /// 별칭: 배지 배경색
  Color get badgeBgColor => borderAndBadgeColor;

  /// 별칭: 상단 포인트 스트립/바 색
  Color get topAccentBarColor => accentColor.withValues(alpha: 0.72);

  /// 별칭: 대시보드/시트용 부드러운 체크·스위치 활성 색
  Color get activeControlColor => accentColor;

  /// `fromColor` 파생 결과 O(1) 메모리 캐시 (build()/스크롤 중 반복 HSL·WCAG 루프 차단)
  static final Map<Object, CategoryThemeTokens> _derivedCache =
      <Object, CategoryThemeTokens>{};
  static const int _maxDerivedCacheEntries = 128;

  /// 단일 기준 [Color]로부터 3단계 테마 토큰 자동 파생 (동일 입력 O(1) 캐시 반환)
  factory CategoryThemeTokens.fromColor(
    Color seedColor, {
    String? seedHex,
    String? paletteKey,
    CategorySkinSpec skin = const CategorySkinSpec(),
  }) {
    final resolvedHex = seedHex ?? _colorToHex(seedColor);
    final cacheKey = (
      seedColor.toARGB32(),
      resolvedHex,
      paletteKey,
      skin.skinKey,
      skin.patternId,
      skin.stickerPackId,
      skin.backgroundImageUrl,
      skin.photoOverlayOpacity,
    );
    final cached = _derivedCache[cacheKey];
    if (cached != null) return cached;

    final hsl = HSLColor.fromColor(seedColor);
    final isNeutral = hsl.saturation < 0.08;

    // 1) 60% 영역: 은은한 배경 (눈부심 없이 바꾼 색이 한눈에 구분되는 파스텔 틴트)
    final double tintSat = isNeutral
        ? hsl.saturation * 0.6
        : (hsl.saturation * 0.65).clamp(0.16, 0.34);
    final double tintLight = isNeutral
        ? (hsl.lightness > 0.85 ? 0.96 : 0.945)
        : 0.948;
    final cardTintColor = HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      tintSat,
      tintLight,
    ).toColor();

    final cardTintStrongColor = HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      isNeutral
          ? hsl.saturation * 0.7
          : (hsl.saturation * 0.72).clamp(0.20, 0.38),
      isNeutral ? 0.92 : 0.922,
    ).toColor();

    final sheetHeaderTintColor = HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      isNeutral
          ? hsl.saturation * 0.5
          : (hsl.saturation * 0.55).clamp(0.12, 0.26),
      0.965,
    ).toColor();

    // 2) 30% 영역: 1px 테두리 · 아이콘 원 배경 · 서브 배지
    final borderColor = HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      isNeutral
          ? hsl.saturation * 0.75
          : (hsl.saturation * 0.62).clamp(0.16, 0.34),
      isNeutral ? 0.855 : 0.855,
    ).toColor();

    final borderAndBadgeColor = HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      isNeutral
          ? hsl.saturation * 0.75
          : (hsl.saturation * 0.68).clamp(0.18, 0.38),
      isNeutral ? 0.905 : 0.90,
    ).toColor();

    final iconBadgeBgColor = HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      isNeutral
          ? hsl.saturation * 0.78
          : (hsl.saturation * 0.72).clamp(0.20, 0.40),
      isNeutral ? 0.895 : 0.888,
    ).toColor();

    final progressTrackColor = HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      isNeutral
          ? hsl.saturation * 0.65
          : (hsl.saturation * 0.55).clamp(0.14, 0.30),
      0.875,
    ).toColor();

    // 3) 10% 영역: 선명한 포인트 (WCAG 명암 대비 자동 보정)
    final double baseAccentSat = isNeutral
        ? hsl.saturation.clamp(0.0, 0.09)
        : (hsl.saturation < 0.28
            ? 0.34
            : hsl.saturation.clamp(0.28, 0.50));
    // 버튼·진행률 바·선택 칩용 포인트 색: 밝은 파스텔에서도 흰 글자가 또렷하도록 명도 보정
    final accentColor = _ensureMinContrastOnWhite(
      HSLColor.fromAHSL(
        1.0,
        hsl.hue,
        baseAccentSat,
        hsl.lightness.clamp(0.26, 0.46),
      ),
      minRatio: 4.5,
    );

    // D-Day 숫자·강조 텍스트용: 흰 배경과 cardTintColor 모두에서 WCAG AA (>= 4.7:1) 보장
    final accentTextColor = _ensureMinContrast(
      HSLColor.fromAHSL(
        1.0,
        hsl.hue,
        isNeutral
            ? hsl.saturation.clamp(0.0, 0.10)
            : (baseAccentSat + 0.04).clamp(0.30, 0.54),
        hsl.lightness.clamp(0.22, 0.40),
      ),
      backgrounds: <Color>[Colors.white, cardTintColor, borderAndBadgeColor],
      minRatio: 4.7,
    );

    final borderStrongColor = HSLColor.fromAHSL(
      1.0,
      hsl.hue,
      baseAccentSat * 0.85,
      0.60,
    ).toColor();

    final onAccentColor = _contrastRatio(accentColor, Colors.white) >= 4.5
        ? Colors.white
        : const Color(0xFF1E242B);

    final mutedTextColor = Color.lerp(
      const Color(0xFF5F6672),
      accentTextColor,
      0.16,
    )!;

    final tokens = CategoryThemeTokens(
      seedColor: seedColor,
      seedHex: resolvedHex,
      paletteKey: paletteKey,
      cardTintColor: cardTintColor,
      cardTintStrongColor: cardTintStrongColor,
      sheetHeaderTintColor: sheetHeaderTintColor,
      borderColor: borderColor,
      borderStrongColor: borderStrongColor,
      borderAndBadgeColor: borderAndBadgeColor,
      iconBadgeBgColor: iconBadgeBgColor,
      progressTrackColor: progressTrackColor,
      accentColor: accentColor,
      accentTextColor: accentTextColor,
      onAccentColor: onAccentColor,
      mutedTextColor: mutedTextColor,
      subTones: CategoryThemeSubTones.standard,
      skin: skin,
    );
    if (_derivedCache.length >= _maxDerivedCacheEntries) {
      _derivedCache.clear();
    }
    _derivedCache[cacheKey] = tokens;
    return tokens;
  }

  /// HEX + 카테고리 키로부터 3단계 테마 토큰 생성
  factory CategoryThemeTokens.fromHex(
    String? hex, {
    String categoryKey = 'custom',
    String? paletteKey,
    CategoryThemeConfig? config,
    CategorySkinSpec skin = const CategorySkinSpec(),
  }) {
    final resolvedConfig = config ?? CategoryThemeRegistry.instance.config;
    final resolvedHex = resolvedConfig.resolveCategorySeedHex(
      categoryKey: categoryKey,
      storedHex: hex,
      storedPaletteKey: paletteKey,
    );
    final matchedSwatch = resolvedConfig.swatchByHex(resolvedHex);
    return CategoryThemeTokens.fromColor(
      parseCategoryHexColor(resolvedHex),
      seedHex: resolvedHex,
      paletteKey: matchedSwatch?.paletteKey ?? paletteKey,
      skin: skin,
    );
  }

  /// [CategoryModel]에서 직접 3단계 테마 토큰 생성
  factory CategoryThemeTokens.fromCategory(
    CategoryModel category, {
    CategoryThemeConfig? config,
  }) {
    final resolvedConfig = config ?? CategoryThemeRegistry.instance.config;
    final storedPaletteKey = _safeString(category.metadata?['paletteKey']) ??
        _safeString(category.metadata?['palette_key']);
    return CategoryThemeTokens.fromHex(
      category.colorHex,
      categoryKey: category.categoryKey,
      paletteKey: storedPaletteKey,
      config: resolvedConfig,
      skin: CategorySkinSpec.fromCategory(category),
    );
  }

  /// `categoryKey`의 기본 6×6 팔레트 색으로부터 3단계 테마 토큰 생성
  factory CategoryThemeTokens.forCategoryKey(
    String categoryKey, {
    CategoryThemeConfig? config,
  }) {
    final resolvedConfig = config ?? CategoryThemeRegistry.instance.config;
    final swatch = resolvedConfig.defaultSwatchForCategory(categoryKey);
    return CategoryThemeTokens.fromColor(
      swatch.color,
      seedHex: swatch.hex,
      paletteKey: swatch.paletteKey,
    );
  }

  /// WCAG 상대 휘도 대비비 계산
  static double _contrastRatio(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    final lighter = math.max(la, lb);
    final darker = math.min(la, lb);
    return (lighter + 0.05) / (darker + 0.05);
  }

  /// 흰 텍스트가 올라가는 포인트 배경이 최소 명암비를 만족하도록 명도 보정
  static Color _ensureMinContrastOnWhite(
    HSLColor hsl, {
    required double minRatio,
  }) {
    var current = hsl;
    var color = current.toColor();
    while (_contrastRatio(color, Colors.white) < minRatio &&
        current.lightness > 0.16) {
      current = current.withLightness(
        (current.lightness - 0.025).clamp(0.14, 0.90),
      );
      color = current.toColor();
    }
    return color;
  }

  /// 주어진 여러 밝은 배경 위에서 모두 최소 명암비를 만족하도록 텍스트 색 보정
  static Color _ensureMinContrast(
    HSLColor hsl, {
    required List<Color> backgrounds,
    required double minRatio,
  }) {
    var current = hsl;
    var color = current.toColor();
    while (backgrounds.any((bg) => _contrastRatio(color, bg) < minRatio) &&
        current.lightness > 0.14) {
      current = current.withLightness(
        (current.lightness - 0.025).clamp(0.12, 0.90),
      );
      color = current.toColor();
    }
    return color;
  }

  static String _colorToHex(Color c) {
    final r = (c.r * 255.0).round().toRadixString(16).padLeft(2, '0');
    final g = (c.g * 255.0).round().toRadixString(16).padLeft(2, '0');
    final b = (c.b * 255.0).round().toRadixString(16).padLeft(2, '0');
    return '#${(r + g + b).toUpperCase()}';
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CategoryThemeTokens &&
          runtimeType == other.runtimeType &&
          seedHex == other.seedHex &&
          paletteKey == other.paletteKey &&
          skin.skinKey == other.skin.skinKey &&
          skin.backgroundImageUrl == other.skin.backgroundImageUrl;

  @override
  int get hashCode =>
      Object.hash(seedHex, paletteKey, skin.skinKey, skin.backgroundImageUrl);
}
