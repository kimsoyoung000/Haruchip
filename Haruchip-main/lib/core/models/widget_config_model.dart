import 'dart:convert';

import 'package:flutter/foundation.dart';

/// 홈/잠금화면 위젯 유형 식별자 (Android · iOS 공통 라인업 6종 + 하위 호환)
abstract final class WidgetTypes {
  /// 1) 고정 D-Day (2x2)
  static const String pinnedDday = 'pinned_dday';

  /// 2) 오늘 일정 (2x2)
  static const String todaySchedule = 'today_schedule';

  /// 3) 오늘 일정 + 미니 달력 (4x2)
  static const String todayMiniCalendar = 'today_mini_calendar';

  /// 4) 이번 주 캘린더 (4x2)
  static const String weeklyCalendar = 'weekly_calendar';

  /// 5) 이번 달 캘린더 (4x4 / Large)
  static const String monthlyCalendar = 'monthly_calendar';

  /// 6) 잠금화면 디데이 / 요약 (iOS Lock Screen · Android 컴팩트 바)
  static const String lockScreenDday = 'lock_screen_dday';

  // --- 하위 호환 식별자 ---
  static const String upcomingList = 'upcoming_list';
  static const String multiGrid = 'multi_grid';

  static const Set<String> all = {
    pinnedDday,
    todaySchedule,
    todayMiniCalendar,
    weeklyCalendar,
    monthlyCalendar,
    lockScreenDday,
    upcomingList,
    multiGrid,
  };

  static String normalize(String? value) {
    if (value != null && all.contains(value)) return value;
    return pinnedDday;
  }
}

/// 위젯 배경 유형 식별자
abstract final class WidgetBackgroundTypes {
  static const String solid = 'solid';
  static const String glass = 'glass';
  static const String photo = 'photo';
  static const String categoryColor = 'category_color';
  static const String categoryPhoto = 'category_photo';
  static const String themeAsset = 'theme_asset';

  static const Set<String> all = {
    solid,
    glass,
    photo,
    categoryColor,
    categoryPhoto,
    themeAsset,
  };

  static String normalize(String? value) {
    if (value != null && all.contains(value)) return value;
    return solid;
  }
}

/// 위젯 테마 프리셋 키 (화이트 / 카테고리 색상 / 카테고리 사진 / 투명·반투명 / 사용자 단색 / 블랙 / 갤러리 사진)
abstract final class WidgetThemePresetKeys {
  static const String white = 'white';
  static const String black = 'black';
  static const String glass = 'glass';
  static const String photo = 'photo';
  static const String categoryColor = 'category_color';
  static const String categoryPhoto = 'category_photo';
  static const String customColor = 'custom_color';

  static const Set<String> all = {
    white,
    black,
    glass,
    photo,
    categoryColor,
    categoryPhoto,
    customColor,
  };

  static String normalize(String? value) {
    if (value != null && all.contains(value)) return value;
    return white;
  }
}

/// 위젯 크기 규격 키 (`1x1` | `2x1` | `2x2` | `4x1` | `4x2`)
abstract final class WidgetSizeKeys {
  static const String size1x1 = '1x1';
  static const String size2x1 = '2x1';
  static const String size2x2 = '2x2';
  static const String size4x1 = '4x1';
  static const String size4x2 = '4x2';

  static const List<String> ordered = [
    size1x1,
    size2x1,
    size2x2,
    size4x1,
    size4x2,
  ];

  static const Set<String> all = {
    size1x1,
    size2x1,
    size2x2,
    size4x1,
    size4x2,
  };

  static String normalize(String? value) {
    if (value != null && all.contains(value)) return value;
    return size2x2;
  }

  static String labelFor(String key) => switch (normalize(key)) {
        size1x1 => '1×1',
        size2x1 => '2×1',
        size2x2 => '2×2',
        size4x1 => '4×1',
        size4x2 => '4×2',
        _ => '2×2',
      };

  static String subtitleFor(String key) => switch (normalize(key)) {
        size1x1 => '잠금/초소형',
        size2x1 => '미니 가로',
        size2x2 => '정사각 감성',
        size4x1 => '와이드 리스트',
        size4x2 => '캘린더/종합',
        _ => '정사각 감성',
      };
}

/// 위젯 표시 대상 모드 (`all_dday` | `category` | `calendar`)
abstract final class WidgetDisplayModes {
  static const String allDday = 'all_dday';
  static const String category = 'category';
  static const String calendar = 'calendar';

  static const Set<String> all = {allDday, category, calendar};

  static String normalize(String? value) {
    if (value != null && all.contains(value)) return value;
    return allDday;
  }
}

/// 배경 사진 위 가독성 오버레이 모드 (`dark` | `light`)
abstract final class WidgetPhotoOverlayModes {
  static const String dark = 'dark';
  static const String light = 'light';

  static const Set<String> all = {dark, light};

  static String normalize(String? value) {
    if (value != null && all.contains(value)) return value;
    return dark;
  }
}

/// 위젯 글자색 모드
abstract final class WidgetTextColorModes {
  /// 배경 밝기에 맞춰 자동 대비 선택
  static const String auto = 'auto';
  static const String white = 'white';
  static const String black = 'black';

  /// 사용자가 고른 포인트 컬러 적용
  static const String accent = 'accent';

  static const Set<String> all = {auto, white, black, accent};

  static String normalize(String? value) {
    if (value != null && all.contains(value)) return value;
    return auto;
  }
}

/// 위젯 글자/포인트 컬러 프리셋 목록
abstract final class WidgetColorPresets {
  static const List<({String label, String hex})> textAccents = [
    (label: '차콜', hex: '#1E293B'),
    (label: '로즈', hex: '#E11D48'),
    (label: '코발트', hex: '#2563EB'),
    (label: '포레스트', hex: '#059669'),
    (label: '앰버', hex: '#D97706'),
    (label: '바이올렛', hex: '#7C3AED'),
  ];
}

String _normalizeHexColor(Object? v, String fallback) {
  if (v is! String) return fallback;
  final raw = v.trim();
  if (raw.isEmpty) return fallback;
  final normalized = raw.startsWith('#') ? raw : '#$raw';
  final valid = RegExp(r'^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$');
  return valid.hasMatch(normalized) ? normalized.toUpperCase() : fallback;
}

String? _optStr(Object? v) =>
    v is String && v.trim().isNotEmpty ? v.trim() : null;

/// `#RRGGBB` / `#AARRGGBB` 색상 문자열이 어두운 배경(흰 글자 권장)인지 WCAG 휘도로 판별한다.
bool isDarkWidgetHexColor(String? hex) {
  if (hex == null || hex.trim().isEmpty) return false;
  try {
    var clean = hex.trim().replaceFirst('#', '');
    if (clean.length == 8) clean = clean.substring(2);
    if (clean.length != 6) return false;
    final r = int.parse(clean.substring(0, 2), radix: 16) / 255.0;
    final g = int.parse(clean.substring(2, 4), radix: 16) / 255.0;
    final b = int.parse(clean.substring(4, 6), radix: 16) / 255.0;
    final lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
    final contrastWithWhite = (1.0 + 0.05) / (lum + 0.05);
    const darkLum = 0.0176;
    final contrastWithDark = (lum + 0.05) / (darkLum + 0.05);
    return contrastWithWhite >= contrastWithDark;
  } catch (_) {
    return false;
  }
}

String _applyOpacityToHex(String rgbHex, double opacity) {
  final normalized = _normalizeHexColor(rgbHex, '#FFFFFF');
  final bare = normalized.replaceFirst('#', '');
  final rgb = bare.length == 8 ? bare.substring(2) : bare;
  final alpha = (opacity.clamp(0.0, 1.0) * 255).round();
  if (alpha >= 255) return '#$rgb';
  final aHex = alpha.toRadixString(16).padLeft(2, '0').toUpperCase();
  return '#$aHex$rgb';
}

/// 위젯 스타일·배경·글자색·필터 통합 설정 모델 (기본 프리셋 저장 + 추후 서버/DB 동기화 규격).
///
/// 모든 Flutter 미리보기 및 Android/iOS 네이티브 위젯에 공통 반영된다.
@immutable
class WidgetStyleConfig {
  const WidgetStyleConfig({
    this.themePreset = WidgetThemePresetKeys.white,
    this.opacity = 0.72,
    this.textColorMode = WidgetTextColorModes.auto,
    this.customTextColorHex = '#1E293B',
    this.accentColorHex = '#1E293B',
    this.backgroundImagePath,
    this.categoryBackgroundColorHex,
    this.categoryBorderColorHex,
    this.categoryAccentTextColorHex,
    this.categoryBackgroundPhotoPath,
    this.customBackgroundColorHex,
    this.photoOverlayMode = WidgetPhotoOverlayModes.dark,
    this.widgetSizeKey = WidgetSizeKeys.size2x2,
    this.displayMode = WidgetDisplayModes.allDday,
    this.selectedCategoryId,
    this.showDate = true,
    this.myEventsOnly = false,
    this.customTitle,
    this.fontStyleKey = 'default',
    this.cardRadius = 20.0,
  });

  /// `white` | `black` | `glass` | `photo` | `category_color` | `category_photo` | `custom_color`
  final String themePreset;

  /// 배경 불투명도(0.0~1.0) 또는 사진 배경 위 오버레이 강도(0.0~1.0)
  final double opacity;

  /// `auto` | `white` | `black` | `accent`
  final String textColorMode;

  /// `textColorMode == 'accent'`일 때 사용하는 글자색 Hex
  final String customTextColorHex;

  /// 강조(D-Day 숫자·배지) 기본 컬러 Hex
  final String accentColorHex;

  /// 기기 로컬 배경 사진 키(`file:<샌드박스 경로>`) 또는 네이티브 전달 절대 경로
  final String? backgroundImagePath;

  /// 카테고리 테마 3단계 토큰(`cardTintColor`) 기반 카드 배경색 Hex
  final String? categoryBackgroundColorHex;

  /// 카테고리 테마 3단계 토큰(`borderColor`) 기반 카드 테두리색 Hex
  final String? categoryBorderColorHex;

  /// 카테고리 테마 3단계 토큰(`accentTextColor`) 기반 강조 텍스트색 Hex
  final String? categoryAccentTextColorHex;

  /// 카테고리 꾸미기에서 설정한 사진 배경 경로/URI (`category_photo`용)
  final String? categoryBackgroundPhotoPath;

  /// 사용자 지정 6×6 팔레트 단색 배경 Hex (`custom_color`용)
  final String? customBackgroundColorHex;

  /// 배경 사진 위 오버레이 톤 (`dark` | `light`)
  final String photoOverlayMode;

  /// 선택된 위젯 크기 규격 (`1x1` | `2x1` | `2x2` | `4x1` | `4x2`)
  final String widgetSizeKey;

  /// 위젯 표시 대상 모드 (`all_dday` | `category` | `calendar`)
  final String displayMode;

  /// `category` 또는 `calendar` 모드에서 선택된 고유 `category_id`
  final String? selectedCategoryId;

  /// 목표 날짜(YYYY.MM.DD) 표시 여부
  final bool showDate;

  /// 공통 필터: 내 개인 일정만 보기 (공유 모임/커플 공유 일정 제외)
  final bool myEventsOnly;

  /// 사용자가 직접 입력한 D-Day 표시 제목 (이모지 지원, 예: `🐻♥🐰`)
  final String? customTitle;

  /// 폰트 스타일 키 (`default`, `rounded`, `serif`, `mono`)
  final String fontStyleKey;

  /// 카드 모서리 라운드 (dp)
  final double cardRadius;

  static const WidgetStyleConfig defaultConfig = WidgetStyleConfig();

  bool get isGlass => themePreset == WidgetThemePresetKeys.glass;
  bool get isBlack => themePreset == WidgetThemePresetKeys.black;
  bool get isCategoryColor =>
      themePreset == WidgetThemePresetKeys.categoryColor;
  bool get isCategoryPhoto =>
      themePreset == WidgetThemePresetKeys.categoryPhoto;
  bool get isCustomColor => themePreset == WidgetThemePresetKeys.customColor;
  bool get isLightPhotoOverlay =>
      photoOverlayMode == WidgetPhotoOverlayModes.light;
  bool get hasCategoryPhoto =>
      isCategoryPhoto &&
      categoryBackgroundPhotoPath != null &&
      categoryBackgroundPhotoPath!.isNotEmpty;
  bool get isPhoto =>
      (themePreset == WidgetThemePresetKeys.photo &&
          backgroundImagePath != null &&
          backgroundImagePath!.isNotEmpty) ||
      hasCategoryPhoto;

  /// `category_color` 또는 `category_photo` 폴백용 실효 카테고리 배경색 Hex
  String get effectiveCategoryColorHex =>
      _normalizeHexColor(categoryBackgroundColorHex, '#F7E4E6');

  /// `custom_color` 실효 단색 배경 Hex
  String get effectiveCustomBackgroundColorHex =>
      _normalizeHexColor(customBackgroundColorHex, '#F2F4F8');

  /// 현재 배경이 어두운 톤인지 판별 (자동 글자색 대비 계산용)
  bool get isDarkEffectiveBackground {
    if (isPhoto) {
      return !isLightPhotoOverlay;
    }
    if (isBlack) return opacity >= 0.25 || opacity < 0.35;
    if (isCustomColor) {
      if (opacity < 0.35) return true;
      return isDarkWidgetHexColor(effectiveCustomBackgroundColorHex);
    }
    if (isCategoryColor || (isCategoryPhoto && !hasCategoryPhoto)) {
      if (opacity < 0.35) return true;
      return isDarkWidgetHexColor(effectiveCategoryColorHex);
    }
    if (isGlass) return opacity < 0.35;
    // white 등도 투명도를 35% 미만으로 낮추면 배경화면 대비를 위해 흰색 텍스트 자동 전환
    return opacity < 0.35;
  }

  /// 현재 테마/배경·투명도·글자색 모드에 따라 실제 렌더링할 텍스트 Hex 계산
  String resolvedTextColorHex() {
    switch (textColorMode) {
      case WidgetTextColorModes.white:
        return '#FFFFFF';
      case WidgetTextColorModes.black:
        return '#191F28';
      case WidgetTextColorModes.accent:
        return customTextColorHex;
      case WidgetTextColorModes.auto:
      default:
        return isDarkEffectiveBackground ? '#FFFFFF' : '#191F28';
    }
  }

  /// 보조 텍스트(날짜/카테고리/요일) Hex 계산
  String resolvedMutedTextColorHex() {
    switch (textColorMode) {
      case WidgetTextColorModes.white:
        return '#D9FFFFFF';
      case WidgetTextColorModes.black:
        return '#4B5563';
      case WidgetTextColorModes.accent:
        return isDarkEffectiveBackground ? '#D9FFFFFF' : '#6B7684';
      case WidgetTextColorModes.auto:
      default:
        if (isPhoto) {
          return isLightPhotoOverlay ? '#4B5563' : '#E0FFFFFF';
        }
        if (isBlack) return '#B8C0CC';
        if (isDarkEffectiveBackground) return '#E0FFFFFF';
        if (isGlass) return '#333D4B';
        return '#5B6472';
    }
  }

  /// 배경 단색 Hex 계산 (모든 테마에 opacity 투명도 반영 ARGB)
  String resolvedBackgroundColorHex() {
    switch (themePreset) {
      case WidgetThemePresetKeys.black:
        return _applyOpacityToHex('#181A20', opacity);
      case WidgetThemePresetKeys.glass:
        return _applyOpacityToHex('#FFFFFF', opacity);
      case WidgetThemePresetKeys.customColor:
        return _applyOpacityToHex(effectiveCustomBackgroundColorHex, opacity);
      case WidgetThemePresetKeys.categoryColor:
        return _applyOpacityToHex(effectiveCategoryColorHex, opacity);
      case WidgetThemePresetKeys.categoryPhoto:
        return hasCategoryPhoto
            ? (isLightPhotoOverlay ? '#FFFFFF' : '#181A20')
            : _applyOpacityToHex(effectiveCategoryColorHex, opacity);
      case WidgetThemePresetKeys.photo:
        return isLightPhotoOverlay ? '#FFFFFF' : '#181A20';
      case WidgetThemePresetKeys.white:
      default:
        return _applyOpacityToHex('#FFFFFF', opacity);
    }
  }

  /// 테두리 컬러 Hex
  String resolvedBorderColorHex() {
    switch (themePreset) {
      case WidgetThemePresetKeys.black:
        return '#2D313A';
      case WidgetThemePresetKeys.glass:
        return opacity <= 0.05 ? '#33FFFFFF' : '#99FFFFFF';
      case WidgetThemePresetKeys.customColor:
        return isDarkWidgetHexColor(effectiveCustomBackgroundColorHex)
            ? '#33FFFFFF'
            : '#1A000000';
      case WidgetThemePresetKeys.categoryColor:
        if (categoryBorderColorHex != null &&
            categoryBorderColorHex!.trim().isNotEmpty) {
          return _normalizeHexColor(categoryBorderColorHex, '#E5E8EB');
        }
        return isDarkWidgetHexColor(effectiveCategoryColorHex)
            ? '#33FFFFFF'
            : '#1A000000';
      case WidgetThemePresetKeys.categoryPhoto:
      case WidgetThemePresetKeys.photo:
        return isLightPhotoOverlay ? '#33000000' : '#33FFFFFF';
      case WidgetThemePresetKeys.white:
      default:
        return opacity < 0.95 ? '#80E5E8EB' : '#E5E8EB';
    }
  }

  /// [WidgetThemeConfig]로 변환 (기존 네이티브 키·하위 호환 동기화용)
  WidgetThemeConfig toThemeConfig({
    String widgetType = WidgetTypes.pinnedDday,
    String? pinnedItemId,
    String? pinnedCategoryId,
  }) {
    final bgType = switch (themePreset) {
      WidgetThemePresetKeys.glass => WidgetBackgroundTypes.glass,
      WidgetThemePresetKeys.photo => WidgetBackgroundTypes.photo,
      WidgetThemePresetKeys.categoryColor =>
        WidgetBackgroundTypes.categoryColor,
      WidgetThemePresetKeys.categoryPhoto =>
        WidgetBackgroundTypes.categoryPhoto,
      WidgetThemePresetKeys.customColor => WidgetBackgroundTypes.solid,
      _ => WidgetBackgroundTypes.solid,
    };
    final themeId = switch (themePreset) {
      WidgetThemePresetKeys.black => WidgetThemeConfig.kDarkThemeId,
      WidgetThemePresetKeys.glass => WidgetThemeConfig.kGlassThemeId,
      WidgetThemePresetKeys.photo => WidgetThemeConfig.kPhotoThemeId,
      WidgetThemePresetKeys.categoryColor =>
        WidgetThemeConfig.kCategoryColorThemeId,
      WidgetThemePresetKeys.categoryPhoto =>
        WidgetThemeConfig.kCategoryPhotoThemeId,
      WidgetThemePresetKeys.customColor =>
        WidgetThemeConfig.kCustomColorThemeId,
      _ => WidgetThemeConfig.kDefaultThemeId,
    };
    return WidgetThemeConfig(
      widgetType: widgetType,
      pinnedItemId: pinnedItemId,
      pinnedCategoryId: pinnedCategoryId ?? selectedCategoryId,
      themeId: themeId,
      isPremiumTheme: false,
      backgroundType: bgType,
      backgroundColorHex: resolvedBackgroundColorHex(),
      backgroundImagePath:
          isCategoryPhoto ? categoryBackgroundPhotoPath : backgroundImagePath,
      textColorHex: resolvedTextColorHex(),
      accentColorHex: textColorMode == WidgetTextColorModes.accent
          ? customTextColorHex
          : (categoryAccentTextColorHex ?? accentColorHex),
      fontStyleKey: fontStyleKey,
      showDate: showDate,
      borderColorHex: resolvedBorderColorHex(),
      cardRadius: cardRadius,
      opacity: opacity,
      textColorMode: textColorMode,
      customTextColorHex: customTextColorHex,
      myEventsOnly: myEventsOnly,
      customTitle: customTitle,
    );
  }

  factory WidgetStyleConfig.fromThemeConfig(WidgetThemeConfig cfg) {
    final preset = cfg.backgroundType == WidgetBackgroundTypes.categoryPhoto ||
            cfg.themeId == WidgetThemeConfig.kCategoryPhotoThemeId
        ? WidgetThemePresetKeys.categoryPhoto
        : (cfg.backgroundType == WidgetBackgroundTypes.categoryColor ||
                cfg.themeId == WidgetThemeConfig.kCategoryColorThemeId
            ? WidgetThemePresetKeys.categoryColor
            : (cfg.themeId == WidgetThemeConfig.kCustomColorThemeId
                ? WidgetThemePresetKeys.customColor
                : (cfg.backgroundType == WidgetBackgroundTypes.photo &&
                        cfg.backgroundImagePath != null
                    ? WidgetThemePresetKeys.photo
                    : (cfg.backgroundType == WidgetBackgroundTypes.glass ||
                            cfg.themeId == WidgetThemeConfig.kGlassThemeId
                        ? WidgetThemePresetKeys.glass
                        : (cfg.themeId == WidgetThemeConfig.kDarkThemeId ||
                                cfg.backgroundColorHex == '#181A20' ||
                                cfg.backgroundColorHex == '#111827'
                            ? WidgetThemePresetKeys.black
                            : WidgetThemePresetKeys.white)))));
    return WidgetStyleConfig(
      themePreset: preset,
      opacity: cfg.opacity,
      textColorMode: cfg.textColorMode,
      customTextColorHex: cfg.customTextColorHex,
      accentColorHex: cfg.accentColorHex,
      backgroundImagePath: preset == WidgetThemePresetKeys.photo
          ? cfg.backgroundImagePath
          : null,
      categoryBackgroundColorHex:
          preset == WidgetThemePresetKeys.categoryColor ||
                  preset == WidgetThemePresetKeys.categoryPhoto
              ? cfg.backgroundColorHex
              : null,
      categoryBackgroundPhotoPath: preset == WidgetThemePresetKeys.categoryPhoto
          ? cfg.backgroundImagePath
          : null,
      customBackgroundColorHex: preset == WidgetThemePresetKeys.customColor
          ? cfg.backgroundColorHex
          : null,
      selectedCategoryId: cfg.pinnedCategoryId,
      showDate: cfg.showDate,
      myEventsOnly: cfg.myEventsOnly,
      customTitle: cfg.customTitle,
      fontStyleKey: cfg.fontStyleKey,
      cardRadius: cfg.cardRadius,
    );
  }

  WidgetStyleConfig copyWith({
    String? themePreset,
    double? opacity,
    String? textColorMode,
    String? customTextColorHex,
    String? accentColorHex,
    String? backgroundImagePath,
    String? categoryBackgroundColorHex,
    String? categoryBorderColorHex,
    String? categoryAccentTextColorHex,
    String? categoryBackgroundPhotoPath,
    String? customBackgroundColorHex,
    String? photoOverlayMode,
    String? widgetSizeKey,
    String? displayMode,
    String? selectedCategoryId,
    bool? showDate,
    bool? myEventsOnly,
    String? customTitle,
    String? fontStyleKey,
    double? cardRadius,
    bool clearBackgroundImagePath = false,
    bool clearCategoryBackgroundColorHex = false,
    bool clearCategoryBorderColorHex = false,
    bool clearCategoryAccentTextColorHex = false,
    bool clearCategoryBackgroundPhotoPath = false,
    bool clearCustomBackgroundColorHex = false,
    bool clearSelectedCategoryId = false,
    bool clearCustomTitle = false,
  }) {
    return WidgetStyleConfig(
      themePreset: themePreset ?? this.themePreset,
      opacity: (opacity ?? this.opacity).clamp(0.0, 1.0),
      textColorMode: textColorMode ?? this.textColorMode,
      customTextColorHex: customTextColorHex ?? this.customTextColorHex,
      accentColorHex: accentColorHex ?? this.accentColorHex,
      backgroundImagePath: clearBackgroundImagePath
          ? null
          : (backgroundImagePath ?? this.backgroundImagePath),
      categoryBackgroundColorHex: clearCategoryBackgroundColorHex
          ? null
          : (categoryBackgroundColorHex ?? this.categoryBackgroundColorHex),
      categoryBorderColorHex: clearCategoryBorderColorHex
          ? null
          : (categoryBorderColorHex ?? this.categoryBorderColorHex),
      categoryAccentTextColorHex: clearCategoryAccentTextColorHex
          ? null
          : (categoryAccentTextColorHex ?? this.categoryAccentTextColorHex),
      categoryBackgroundPhotoPath: clearCategoryBackgroundPhotoPath
          ? null
          : (categoryBackgroundPhotoPath ?? this.categoryBackgroundPhotoPath),
      customBackgroundColorHex: clearCustomBackgroundColorHex
          ? null
          : (customBackgroundColorHex ?? this.customBackgroundColorHex),
      photoOverlayMode: photoOverlayMode != null
          ? WidgetPhotoOverlayModes.normalize(photoOverlayMode)
          : this.photoOverlayMode,
      widgetSizeKey: widgetSizeKey != null
          ? WidgetSizeKeys.normalize(widgetSizeKey)
          : this.widgetSizeKey,
      displayMode: displayMode != null
          ? WidgetDisplayModes.normalize(displayMode)
          : this.displayMode,
      selectedCategoryId: clearSelectedCategoryId
          ? null
          : (selectedCategoryId ?? this.selectedCategoryId),
      showDate: showDate ?? this.showDate,
      myEventsOnly: myEventsOnly ?? this.myEventsOnly,
      customTitle: clearCustomTitle ? null : (customTitle ?? this.customTitle),
      fontStyleKey: fontStyleKey ?? this.fontStyleKey,
      cardRadius: cardRadius ?? this.cardRadius,
    );
  }

  Map<String, dynamic> toJson() => {
        'themePreset': themePreset,
        'opacity': opacity,
        'textColorMode': textColorMode,
        'customTextColorHex': customTextColorHex,
        'accentColorHex': accentColorHex,
        if (backgroundImagePath != null)
          'backgroundImagePath': backgroundImagePath,
        if (categoryBackgroundColorHex != null)
          'categoryBackgroundColorHex': categoryBackgroundColorHex,
        if (categoryBorderColorHex != null)
          'categoryBorderColorHex': categoryBorderColorHex,
        if (categoryAccentTextColorHex != null)
          'categoryAccentTextColorHex': categoryAccentTextColorHex,
        if (categoryBackgroundPhotoPath != null)
          'categoryBackgroundPhotoPath': categoryBackgroundPhotoPath,
        if (customBackgroundColorHex != null)
          'customBackgroundColorHex': customBackgroundColorHex,
        if (photoOverlayMode != WidgetPhotoOverlayModes.dark)
          'photoOverlayMode': photoOverlayMode,
        if (widgetSizeKey != WidgetSizeKeys.size2x2)
          'widgetSizeKey': widgetSizeKey,
        if (displayMode != WidgetDisplayModes.allDday)
          'displayMode': displayMode,
        if (selectedCategoryId != null)
          'selectedCategoryId': selectedCategoryId,
        'showDate': showDate,
        'myEventsOnly': myEventsOnly,
        if (customTitle != null && customTitle!.trim().isNotEmpty)
          'customTitle': customTitle!.trim(),
        'fontStyleKey': fontStyleKey,
        'cardRadius': cardRadius,
        // 네이티브에서 바로 사용할 수 있는 사전 계산 색상 값 포함
        'resolvedTextColorHex': resolvedTextColorHex(),
        'resolvedMutedTextColorHex': resolvedMutedTextColorHex(),
        'resolvedBackgroundColorHex': resolvedBackgroundColorHex(),
        'resolvedBorderColorHex': resolvedBorderColorHex(),
      };

  factory WidgetStyleConfig.fromJson(Map<String, dynamic> json) {
    final rawOpacity = json['opacity'];
    final parsedOpacity = rawOpacity is num
        ? rawOpacity.toDouble().clamp(0.0, 1.0)
        : 0.72;
    return WidgetStyleConfig(
      themePreset: WidgetThemePresetKeys.normalize(_optStr(json['themePreset'])),
      opacity: parsedOpacity,
      textColorMode:
          WidgetTextColorModes.normalize(_optStr(json['textColorMode'])),
      customTextColorHex:
          _normalizeHexColor(json['customTextColorHex'], '#1E293B'),
      accentColorHex: _normalizeHexColor(json['accentColorHex'], '#1E293B'),
      backgroundImagePath: _optStr(json['backgroundImagePath']),
      categoryBackgroundColorHex: json['categoryBackgroundColorHex'] != null
          ? _normalizeHexColor(json['categoryBackgroundColorHex'], '#F7E4E6')
          : null,
      categoryBorderColorHex: json['categoryBorderColorHex'] != null
          ? _normalizeHexColor(json['categoryBorderColorHex'], '#E5E8EB')
          : null,
      categoryAccentTextColorHex: json['categoryAccentTextColorHex'] != null
          ? _normalizeHexColor(json['categoryAccentTextColorHex'], '#1E293B')
          : null,
      categoryBackgroundPhotoPath: _optStr(json['categoryBackgroundPhotoPath']),
      customBackgroundColorHex: json['customBackgroundColorHex'] != null
          ? _normalizeHexColor(json['customBackgroundColorHex'], '#F2F4F8')
          : null,
      photoOverlayMode: WidgetPhotoOverlayModes.normalize(
        _optStr(json['photoOverlayMode']),
      ),
      widgetSizeKey: WidgetSizeKeys.normalize(_optStr(json['widgetSizeKey'])),
      displayMode: WidgetDisplayModes.normalize(_optStr(json['displayMode'])),
      selectedCategoryId: _optStr(json['selectedCategoryId']),
      showDate: json['showDate'] is bool ? json['showDate'] as bool : true,
      myEventsOnly: json['myEventsOnly'] == true,
      customTitle: _optStr(json['customTitle']),
      fontStyleKey: _optStr(json['fontStyleKey']) ?? 'default',
      cardRadius: (json['cardRadius'] is num)
          ? (json['cardRadius'] as num).toDouble().clamp(8.0, 32.0)
          : 20.0,
    );
  }

  static WidgetStyleConfig fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return defaultConfig;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return WidgetStyleConfig.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return defaultConfig;
  }

  String toJsonString() => jsonEncode(toJson());

  @override
  bool operator ==(Object other) =>
      other is WidgetStyleConfig &&
      other.themePreset == themePreset &&
      other.opacity == opacity &&
      other.textColorMode == textColorMode &&
      other.customTextColorHex == customTextColorHex &&
      other.accentColorHex == accentColorHex &&
      other.backgroundImagePath == backgroundImagePath &&
      other.categoryBackgroundColorHex == categoryBackgroundColorHex &&
      other.categoryBorderColorHex == categoryBorderColorHex &&
      other.categoryAccentTextColorHex == categoryAccentTextColorHex &&
      other.categoryBackgroundPhotoPath == categoryBackgroundPhotoPath &&
      other.customBackgroundColorHex == customBackgroundColorHex &&
      other.photoOverlayMode == photoOverlayMode &&
      other.widgetSizeKey == widgetSizeKey &&
      other.displayMode == displayMode &&
      other.selectedCategoryId == selectedCategoryId &&
      other.showDate == showDate &&
      other.myEventsOnly == myEventsOnly &&
      other.customTitle == customTitle &&
      other.fontStyleKey == fontStyleKey &&
      other.cardRadius == cardRadius;

  @override
  int get hashCode => Object.hash(
        themePreset,
        opacity,
        textColorMode,
        customTextColorHex,
        accentColorHex,
        backgroundImagePath,
        categoryBackgroundColorHex,
        categoryBorderColorHex,
        categoryAccentTextColorHex,
        categoryBackgroundPhotoPath,
        customBackgroundColorHex,
        photoOverlayMode,
        widgetSizeKey,
        displayMode,
        selectedCategoryId,
        showDate,
        myEventsOnly,
        customTitle,
        fontStyleKey,
        cardRadius,
      );
}

/// 확장형 위젯 꾸미기 및 테마 설정 모델.
///
/// 추후 유료 테마 팩(배경 에셋, 커스텀 폰트, 포인트 컬러, 카드 테두리/라운드 스타일)과
/// 서버 백업·동기화를 그대로 얹을 수 있도록 JSON 직렬화 규격을 표준화한다.
/// - 보안: [isPremiumTheme]의 실제 구매 권한 검증은 반드시 백엔드 서버에서 수행한다.
@immutable
class WidgetThemeConfig {
  const WidgetThemeConfig({
    this.widgetType = WidgetTypes.pinnedDday,
    this.pinnedItemId,
    this.pinnedCategoryId,
    this.themeId = kDefaultThemeId,
    this.isPremiumTheme = false,
    this.backgroundType = WidgetBackgroundTypes.solid,
    this.backgroundColorHex = '#FFFFFF',
    this.backgroundImagePath,
    this.textColorHex = '#191F28',
    this.accentColorHex = '#1E293B',
    this.fontStyleKey = 'default',
    this.showDate = true,
    this.borderColorHex = '#E5E8EB',
    this.cardRadius = 20.0,
    this.themeAssetKey,
    this.opacity = 0.72,
    this.textColorMode = WidgetTextColorModes.auto,
    this.customTextColorHex = '#1E293B',
    this.myEventsOnly = false,
    this.customTitle,
  });

  static const String kDefaultThemeId = 'haruchip_pure_white';
  static const String kDarkThemeId = 'haruchip_dark_black';
  static const String kGlassThemeId = 'haruchip_glass';
  static const String kPhotoThemeId = 'haruchip_photo';
  static const String kCategoryColorThemeId = 'haruchip_category_color';
  static const String kCategoryPhotoThemeId = 'haruchip_category_photo';
  static const String kCustomColorThemeId = 'haruchip_custom_color';

  /// `pinned_dday` | `today_schedule` | `today_mini_calendar` | `weekly_calendar` | `monthly_calendar` | `lock_screen_dday`
  final String widgetType;

  /// 고정 D-Day 위젯에 지정된 항목 ID (null이면 가장 가까운 D-Day 자동)
  final String? pinnedItemId;

  /// 고정 D-Day 위젯에 지정된 카테고리 ID 또는 키
  final String? pinnedCategoryId;

  /// 테마 식별자 (기본: `haruchip_pure_white`)
  final String themeId;

  /// 유료 테마 여부 (구매 권한 검증은 서버에서 수행)
  final bool isPremiumTheme;

  /// `solid` | `glass` | `photo` | `theme_asset`
  final String backgroundType;

  /// 단색 배경 Hex (`#RRGGBB` 또는 `#AARRGGBB`)
  final String backgroundColorHex;

  /// 로컬 배경 사진 키(`file:<샌드박스 경로>`) 또는 네이티브 전달용 절대 경로
  final String? backgroundImagePath;

  /// 기본 텍스트 컬러 Hex (`#RRGGBB`)
  final String textColorHex;

  /// 강조(D-Day 숫자·배지) 컬러 Hex (`#RRGGBB`)
  final String accentColorHex;

  /// 폰트 스타일 키 (`default`, `rounded`, `serif`, `mono` 등)
  final String fontStyleKey;

  /// 목표 날짜 표시 여부
  final bool showDate;

  /// 카드 테두리 색상 Hex (확장 테마용)
  final String borderColorHex;

  /// 카드 모서리 라운드 (dp)
  final double cardRadius;

  /// 추후 유료 테마 팩 번들/리모트 에셋 식별 키
  final String? themeAssetKey;

  /// 글래스 투명도 / 사진 딤 강도 (0.15~0.95)
  final double opacity;

  /// 글자색 모드 (`auto` | `white` | `black` | `accent`)
  final String textColorMode;

  /// 포인트 글자색 Hex
  final String customTextColorHex;

  /// 내 개인 일정만 보기 토글
  final bool myEventsOnly;

  /// 고정 D-Day 사용자 직접 입력 제목 (이모지 지원)
  final String? customTitle;

  static const WidgetThemeConfig defaultConfig = WidgetThemeConfig();

  WidgetThemeConfig copyWith({
    String? widgetType,
    String? pinnedItemId,
    String? pinnedCategoryId,
    String? themeId,
    bool? isPremiumTheme,
    String? backgroundType,
    String? backgroundColorHex,
    String? backgroundImagePath,
    String? textColorHex,
    String? accentColorHex,
    String? fontStyleKey,
    bool? showDate,
    String? borderColorHex,
    double? cardRadius,
    String? themeAssetKey,
    double? opacity,
    String? textColorMode,
    String? customTextColorHex,
    bool? myEventsOnly,
    String? customTitle,
    bool clearPinnedItemId = false,
    bool clearPinnedCategoryId = false,
    bool clearBackgroundImagePath = false,
    bool clearThemeAssetKey = false,
    bool clearCustomTitle = false,
  }) {
    return WidgetThemeConfig(
      widgetType: widgetType ?? this.widgetType,
      pinnedItemId:
          clearPinnedItemId ? null : (pinnedItemId ?? this.pinnedItemId),
      pinnedCategoryId: clearPinnedCategoryId
          ? null
          : (pinnedCategoryId ?? this.pinnedCategoryId),
      themeId: themeId ?? this.themeId,
      isPremiumTheme: isPremiumTheme ?? this.isPremiumTheme,
      backgroundType: backgroundType ?? this.backgroundType,
      backgroundColorHex: backgroundColorHex ?? this.backgroundColorHex,
      backgroundImagePath: clearBackgroundImagePath
          ? null
          : (backgroundImagePath ?? this.backgroundImagePath),
      textColorHex: textColorHex ?? this.textColorHex,
      accentColorHex: accentColorHex ?? this.accentColorHex,
      fontStyleKey: fontStyleKey ?? this.fontStyleKey,
      showDate: showDate ?? this.showDate,
      borderColorHex: borderColorHex ?? this.borderColorHex,
      cardRadius: cardRadius ?? this.cardRadius,
      themeAssetKey:
          clearThemeAssetKey ? null : (themeAssetKey ?? this.themeAssetKey),
      opacity: (opacity ?? this.opacity).clamp(0.0, 1.0),
      textColorMode: textColorMode ?? this.textColorMode,
      customTextColorHex: customTextColorHex ?? this.customTextColorHex,
      myEventsOnly: myEventsOnly ?? this.myEventsOnly,
      customTitle: clearCustomTitle ? null : (customTitle ?? this.customTitle),
    );
  }

  Map<String, dynamic> toJson() => {
        'widgetType': widgetType,
        if (pinnedItemId != null) 'pinnedItemId': pinnedItemId,
        if (pinnedCategoryId != null) 'pinnedCategoryId': pinnedCategoryId,
        'themeId': themeId,
        'isPremiumTheme': isPremiumTheme,
        'backgroundType': backgroundType,
        'backgroundColorHex': backgroundColorHex,
        if (backgroundImagePath != null)
          'backgroundImagePath': backgroundImagePath,
        'textColorHex': textColorHex,
        'accentColorHex': accentColorHex,
        'fontStyleKey': fontStyleKey,
        'showDate': showDate,
        'borderColorHex': borderColorHex,
        'cardRadius': cardRadius,
        if (themeAssetKey != null) 'themeAssetKey': themeAssetKey,
        'opacity': opacity,
        'textColorMode': textColorMode,
        'customTextColorHex': customTextColorHex,
        'myEventsOnly': myEventsOnly,
        if (customTitle != null && customTitle!.trim().isNotEmpty)
          'customTitle': customTitle!.trim(),
      };

  factory WidgetThemeConfig.fromJson(Map<String, dynamic> json) {
    return WidgetThemeConfig(
      widgetType: WidgetTypes.normalize(_optStr(json['widgetType'])),
      pinnedItemId: _optStr(json['pinnedItemId']),
      pinnedCategoryId: _optStr(json['pinnedCategoryId']),
      themeId: _optStr(json['themeId']) ?? kDefaultThemeId,
      isPremiumTheme: json['isPremiumTheme'] == true,
      backgroundType:
          WidgetBackgroundTypes.normalize(_optStr(json['backgroundType'])),
      backgroundColorHex: _normalizeHexColor(json['backgroundColorHex'], '#FFFFFF'),
      backgroundImagePath: _optStr(json['backgroundImagePath']),
      textColorHex: _normalizeHexColor(json['textColorHex'], '#191F28'),
      accentColorHex: _normalizeHexColor(json['accentColorHex'], '#1E293B'),
      fontStyleKey: _optStr(json['fontStyleKey']) ?? 'default',
      showDate: json['showDate'] is bool ? json['showDate'] as bool : true,
      borderColorHex: _normalizeHexColor(json['borderColorHex'], '#E5E8EB'),
      cardRadius: (json['cardRadius'] is num)
          ? (json['cardRadius'] as num).toDouble().clamp(8.0, 32.0)
          : 20.0,
      themeAssetKey: _optStr(json['themeAssetKey']),
      opacity: (json['opacity'] is num)
          ? (json['opacity'] as num).toDouble().clamp(0.0, 1.0)
          : 0.72,
      textColorMode:
          WidgetTextColorModes.normalize(_optStr(json['textColorMode'])),
      customTextColorHex:
          _normalizeHexColor(json['customTextColorHex'], '#1E293B'),
      myEventsOnly: json['myEventsOnly'] == true,
      customTitle: _optStr(json['customTitle']),
    );
  }

  static WidgetThemeConfig fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return defaultConfig;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return WidgetThemeConfig.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {}
    return defaultConfig;
  }

  String toJsonString() => jsonEncode(toJson());

  @override
  bool operator ==(Object other) =>
      other is WidgetThemeConfig &&
      other.widgetType == widgetType &&
      other.pinnedItemId == pinnedItemId &&
      other.pinnedCategoryId == pinnedCategoryId &&
      other.themeId == themeId &&
      other.isPremiumTheme == isPremiumTheme &&
      other.backgroundType == backgroundType &&
      other.backgroundColorHex == backgroundColorHex &&
      other.backgroundImagePath == backgroundImagePath &&
      other.textColorHex == textColorHex &&
      other.accentColorHex == accentColorHex &&
      other.fontStyleKey == fontStyleKey &&
      other.showDate == showDate &&
      other.borderColorHex == borderColorHex &&
      other.cardRadius == cardRadius &&
      other.themeAssetKey == themeAssetKey &&
      other.opacity == opacity &&
      other.textColorMode == textColorMode &&
      other.customTextColorHex == customTextColorHex &&
      other.myEventsOnly == myEventsOnly &&
      other.customTitle == customTitle;

  @override
  int get hashCode => Object.hash(
        widgetType,
        pinnedItemId,
        pinnedCategoryId,
        themeId,
        isPremiumTheme,
        backgroundType,
        backgroundColorHex,
        backgroundImagePath,
        textColorHex,
        accentColorHex,
        fontStyleKey,
        showDate,
        borderColorHex,
        cardRadius,
        themeAssetKey,
        opacity,
        textColorMode,
        customTextColorHex,
        myEventsOnly,
        customTitle,
      );
}

/// Android/iOS 네이티브 위젯과 공유하는 단일 활성 D-Day 항목 모델.
@immutable
class WidgetDdayItem {
  const WidgetDdayItem({
    required this.id,
    required this.categoryId,
    required this.categoryKey,
    required this.categoryName,
    required this.title,
    required this.targetDateIso,
    required this.ddayText,
    this.isCountUp = false,
    this.accentColorHex = '#1E293B',
    this.iconKey,
    this.localPhotoPath,
    this.categoryBgColorHex,
    this.categoryBorderColorHex,
    this.categoryAccentTextColorHex,
    this.categoryBgPhotoKey,
    this.subtitle,
    this.progressRatio,
  });

  final String id;
  final String categoryId;
  final String categoryKey;
  final String categoryName;
  final String title;
  final String targetDateIso;
  final String ddayText;
  final bool isCountUp;
  final String accentColorHex;
  final String? iconKey;
  final String? localPhotoPath;
  final String? categoryBgColorHex;
  final String? categoryBorderColorHex;
  final String? categoryAccentTextColorHex;
  final String? categoryBgPhotoKey;
  final String? subtitle;
  final double? progressRatio;

  String get formattedDate {
    final parts = targetDateIso.split('-');
    if (parts.length != 3) return targetDateIso;
    return '${parts[0]}.${parts[1]}.${parts[2]}';
  }

  /// 목표 날짜 + 요일 표기 (예: `2026.12.23 (수)`)
  String get formattedDateWithWeekday {
    final parsed = DateTime.tryParse(targetDateIso);
    if (parsed == null) return formattedDate;
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    final wd = weekdays[(parsed.weekday - 1).clamp(0, 6)];
    return '$formattedDate ($wd)';
  }

  WidgetDdayItem copyWith({
    String? id,
    String? categoryId,
    String? categoryKey,
    String? categoryName,
    String? title,
    String? targetDateIso,
    String? ddayText,
    bool? isCountUp,
    String? accentColorHex,
    String? iconKey,
    String? localPhotoPath,
    String? categoryBgColorHex,
    String? categoryBorderColorHex,
    String? categoryAccentTextColorHex,
    String? categoryBgPhotoKey,
    String? subtitle,
    double? progressRatio,
  }) {
    return WidgetDdayItem(
      id: id ?? this.id,
      categoryId: categoryId ?? this.categoryId,
      categoryKey: categoryKey ?? this.categoryKey,
      categoryName: categoryName ?? this.categoryName,
      title: title ?? this.title,
      targetDateIso: targetDateIso ?? this.targetDateIso,
      ddayText: ddayText ?? this.ddayText,
      isCountUp: isCountUp ?? this.isCountUp,
      accentColorHex: accentColorHex ?? this.accentColorHex,
      iconKey: iconKey ?? this.iconKey,
      localPhotoPath: localPhotoPath ?? this.localPhotoPath,
      categoryBgColorHex: categoryBgColorHex ?? this.categoryBgColorHex,
      categoryBorderColorHex:
          categoryBorderColorHex ?? this.categoryBorderColorHex,
      categoryAccentTextColorHex:
          categoryAccentTextColorHex ?? this.categoryAccentTextColorHex,
      categoryBgPhotoKey: categoryBgPhotoKey ?? this.categoryBgPhotoKey,
      subtitle: subtitle ?? this.subtitle,
      progressRatio: progressRatio ?? this.progressRatio,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'categoryId': categoryId,
        'categoryKey': categoryKey,
        'categoryName': categoryName,
        'title': title,
        'targetDate': targetDateIso,
        'ddayText': ddayText,
        'isCountUp': isCountUp,
        'accentColorHex': accentColorHex,
        if (iconKey != null) 'iconKey': iconKey,
        if (localPhotoPath != null) 'localPhotoPath': localPhotoPath,
        if (categoryBgColorHex != null)
          'categoryBgColorHex': categoryBgColorHex,
        if (categoryBorderColorHex != null)
          'categoryBorderColorHex': categoryBorderColorHex,
        if (categoryAccentTextColorHex != null)
          'categoryAccentTextColorHex': categoryAccentTextColorHex,
        if (categoryBgPhotoKey != null)
          'categoryBgPhotoKey': categoryBgPhotoKey,
        if (subtitle != null) 'subtitle': subtitle,
        if (progressRatio != null) 'progressRatio': progressRatio,
      };

  factory WidgetDdayItem.fromJson(Map<String, dynamic> json) {
    return WidgetDdayItem(
      id: (json['id'] as String?) ?? '',
      categoryId: (json['categoryId'] as String?) ?? '',
      categoryKey: (json['categoryKey'] as String?) ?? 'plan',
      categoryName: (json['categoryName'] as String?) ?? '일정',
      title: (json['title'] as String?) ?? '',
      targetDateIso: (json['targetDate'] as String?) ?? '',
      ddayText: (json['ddayText'] as String?) ?? '',
      isCountUp: json['isCountUp'] == true,
      accentColorHex: (json['accentColorHex'] as String?) ?? '#1E293B',
      iconKey: json['iconKey'] as String?,
      localPhotoPath: json['localPhotoPath'] as String?,
      categoryBgColorHex: json['categoryBgColorHex'] as String?,
      categoryBorderColorHex: json['categoryBorderColorHex'] as String?,
      categoryAccentTextColorHex:
          json['categoryAccentTextColorHex'] as String?,
      categoryBgPhotoKey: json['categoryBgPhotoKey'] as String?,
      subtitle: json['subtitle'] as String?,
      progressRatio: json['progressRatio'] is num
          ? (json['progressRatio'] as num).toDouble().clamp(0.0, 1.0)
          : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WidgetDdayItem &&
      other.id == id &&
      other.categoryId == categoryId &&
      other.categoryKey == categoryKey &&
      other.categoryName == categoryName &&
      other.title == title &&
      other.targetDateIso == targetDateIso &&
      other.ddayText == ddayText &&
      other.isCountUp == isCountUp &&
      other.accentColorHex == accentColorHex &&
      other.iconKey == iconKey &&
      other.localPhotoPath == localPhotoPath &&
      other.categoryBgColorHex == categoryBgColorHex &&
      other.categoryBorderColorHex == categoryBorderColorHex &&
      other.categoryAccentTextColorHex == categoryAccentTextColorHex &&
      other.categoryBgPhotoKey == categoryBgPhotoKey &&
      other.subtitle == subtitle &&
      other.progressRatio == progressRatio;

  @override
  int get hashCode => Object.hash(
        id,
        categoryId,
        categoryKey,
        categoryName,
        title,
        targetDateIso,
        ddayText,
        isCountUp,
        accentColorHex,
        iconKey,
        localPhotoPath,
        categoryBgColorHex,
        categoryBorderColorHex,
        categoryAccentTextColorHex,
        categoryBgPhotoKey,
        subtitle,
        progressRatio,
      );
}

/// 네이티브 캘린더 위젯(오늘 일정 / 미니 달력 / 이번 주 / 이번 달) 공용 일정 항목
@immutable
class WidgetCalendarEventItem {
  const WidgetCalendarEventItem({
    required this.id,
    required this.title,
    required this.dateIso,
    this.endDateIso,
    this.timeLabel,
    this.isAllDay = true,
    this.categoryId,
    this.categoryKey = 'plan',
    this.accentColorHex = '#1E293B',
    this.isPersonal = true,
  });

  final String id;
  final String title;

  /// 시작일 ISO (`yyyy-MM-dd`)
  final String dateIso;

  /// 종료일 ISO (`yyyy-MM-dd`, 단일 일정이면 null 또는 [dateIso]와 동일)
  final String? endDateIso;

  /// 시간 표시 문자열 (예: `오후 6:00~7:00`, `09:00`, 종일이면 null)
  final String? timeLabel;

  final bool isAllDay;
  final String? categoryId;
  final String categoryKey;
  final String accentColorHex;

  /// true = 내 개인 일정, false = 공유 모임방 / 커플 공유 일정 (`내 일정만 보기` 필터 기준)
  final bool isPersonal;

  bool get isShared => !isPersonal;

  bool occursOnIso(String dayIso) {
    final end = (endDateIso != null && endDateIso!.isNotEmpty)
        ? endDateIso!
        : dateIso;
    return dayIso.compareTo(dateIso) >= 0 && dayIso.compareTo(end) <= 0;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'dateIso': dateIso,
        if (endDateIso != null) 'endDateIso': endDateIso,
        if (timeLabel != null) 'timeLabel': timeLabel,
        'isAllDay': isAllDay,
        if (categoryId != null) 'categoryId': categoryId,
        'categoryKey': categoryKey,
        'accentColorHex': accentColorHex,
        'isPersonal': isPersonal,
      };

  factory WidgetCalendarEventItem.fromJson(Map<String, dynamic> json) {
    return WidgetCalendarEventItem(
      id: (json['id'] as String?) ?? '',
      title: (json['title'] as String?) ?? '',
      dateIso: (json['dateIso'] as String?) ?? '',
      endDateIso: _optStr(json['endDateIso']),
      timeLabel: _optStr(json['timeLabel']),
      isAllDay: json['isAllDay'] != false,
      categoryId: _optStr(json['categoryId']),
      categoryKey: (json['categoryKey'] as String?) ?? 'plan',
      accentColorHex: _normalizeHexColor(json['accentColorHex'], '#1E293B'),
      isPersonal: json['isPersonal'] != false,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WidgetCalendarEventItem &&
      other.id == id &&
      other.title == title &&
      other.dateIso == dateIso &&
      other.endDateIso == endDateIso &&
      other.timeLabel == timeLabel &&
      other.isAllDay == isAllDay &&
      other.categoryId == categoryId &&
      other.categoryKey == categoryKey &&
      other.accentColorHex == accentColorHex &&
      other.isPersonal == isPersonal;

  @override
  int get hashCode => Object.hash(
        id,
        title,
        dateIso,
        endDateIso,
        timeLabel,
        isAllDay,
        categoryId,
        categoryKey,
        accentColorHex,
        isPersonal,
      );
}

/// 캘린더 계열 위젯(오늘 일정 / 오늘+미니 달력 / 이번 주 / 이번 달) 통합 페이로드
@immutable
class WidgetCalendarPayload {
  const WidgetCalendarPayload({
    required this.todayIso,
    required this.todayLabel,
    required this.monthLabel,
    required this.weekRangeLabel,
    required this.myEventsOnly,
    required this.events,
    required this.style,
    required this.updatedAtIso,
  });

  final String todayIso;
  final String todayLabel;
  final String monthLabel;
  final String weekRangeLabel;
  final bool myEventsOnly;
  final List<WidgetCalendarEventItem> events;
  final WidgetStyleConfig style;
  final String updatedAtIso;

  /// `내 일정만 보기` 및 선택된 `category_id` 필터 적용 여부에 따른 이벤트 조회
  List<WidgetCalendarEventItem> filteredEvents({
    bool? overrideMyEventsOnly,
    String? filterCategoryId,
  }) {
    final onlyMine = overrideMyEventsOnly ?? myEventsOnly;
    final targetCatId = filterCategoryId ??
        (style.displayMode == WidgetDisplayModes.calendar
            ? style.selectedCategoryId
            : null);
    return events.where((e) {
      if (onlyMine && !e.isPersonal) return false;
      if (targetCatId != null && targetCatId.isNotEmpty) {
        if (e.categoryId != null && e.categoryId!.isNotEmpty) {
          return e.categoryId == targetCatId;
        }
        return e.categoryKey == targetCatId;
      }
      return true;
    }).toList();
  }

  Map<String, dynamic> toJson() => {
        'todayIso': todayIso,
        'todayLabel': todayLabel,
        'monthLabel': monthLabel,
        'weekRangeLabel': weekRangeLabel,
        'myEventsOnly': myEventsOnly,
        'events': events.map((e) => e.toJson()).toList(),
        'style': style.toJson(),
        'updatedAt': updatedAtIso,
      };

  String toJsonString() => jsonEncode(toJson());
}

/// 1) 고정 D-Day 위젯용 페이로드 (`pinned_dday_payload`)
@immutable
class WidgetPinnedPayload {
  const WidgetPinnedPayload({
    required this.item,
    required this.theme,
    required this.updatedAtIso,
    this.customTitle,
  });

  final WidgetDdayItem? item;
  final WidgetThemeConfig theme;
  final String updatedAtIso;

  /// 사용자가 직접 입력한 커스텀 제목 (비어 있지 않으면 원본 title 대신 표시)
  final String? customTitle;

  String get effectiveTitle {
    final trimmed = (customTitle ?? theme.customTitle)?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    return item?.title ?? '등록된 D-Day가 없어요';
  }

  Map<String, dynamic> toJson() => {
        'item': item?.toJson(),
        'theme': theme.toJson(),
        if (customTitle != null && customTitle!.trim().isNotEmpty)
          'customTitle': customTitle!.trim(),
        'updatedAt': updatedAtIso,
      };

  String toJsonString() => jsonEncode(toJson());
}

/// 2) 다가오는 일정 요약 리스트 위젯용 페이로드 (`upcoming_list_payload`)
@immutable
class WidgetUpcomingListPayload {
  const WidgetUpcomingListPayload({
    required this.todayLabel,
    required this.items,
    required this.theme,
    required this.updatedAtIso,
  });

  final String todayLabel;
  final List<WidgetDdayItem> items;
  final WidgetThemeConfig theme;
  final String updatedAtIso;

  Map<String, dynamic> toJson() => {
        'todayLabel': todayLabel,
        'items': items.map((e) => e.toJson()).toList(),
        'theme': theme.toJson(),
        'updatedAt': updatedAtIso,
      };

  String toJsonString() => jsonEncode(toJson());
}

/// 위젯/테마 보유 및 잠금 권한 모델 (추후 백엔드 서버 영수증 검증 연동 전제).
///
/// 보안 원칙:
/// - 클라이언트에 결제 검증 키나 시크릿을 절대 하드코딩하지 않는다.
/// - `isFree == false` 항목의 `isOwned == true` 판정은 반드시 백엔드 영수증 검증 응답으로만 갱신한다.
@immutable
class WidgetEntitlement {
  const WidgetEntitlement({
    required this.itemId,
    required this.isFree,
    required this.isOwned,
    this.priceLabel,
    this.storeProductId,
    this.verifiedAtIso,
  });

  final String itemId;
  final bool isFree;
  final bool isOwned;
  final String? priceLabel;
  final String? storeProductId;
  final String? verifiedAtIso;

  bool get isUnlocked => isFree || isOwned;

  Map<String, dynamic> toJson() => {
        'itemId': itemId,
        'isFree': isFree,
        'isOwned': isOwned,
        if (priceLabel != null) 'priceLabel': priceLabel,
        if (storeProductId != null) 'storeProductId': storeProductId,
        if (verifiedAtIso != null) 'verifiedAt': verifiedAtIso,
      };

  factory WidgetEntitlement.fromJson(Map<String, dynamic> json) {
    final free = json['isFree'] == true;
    return WidgetEntitlement(
      itemId: (json['itemId'] as String?) ?? '',
      isFree: free,
      isOwned: free || json['isOwned'] == true,
      priceLabel: _optStr(json['priceLabel']),
      storeProductId: _optStr(json['storeProductId']),
      verifiedAtIso: _optStr(json['verifiedAt']),
    );
  }
}

/// 위젯 갤러리 카탈로그 항목 (보유 무료 위젯 6종 + 추후 위젯 스토어 확장 카드)
@immutable
class WidgetCatalogItem {
  const WidgetCatalogItem({
    required this.id,
    required this.widgetType,
    required this.name,
    required this.sizeLabel,
    required this.description,
    required this.iosSupportNote,
    required this.androidSupportNote,
    this.isFree = true,
    this.isOwned = true,
    this.priceLabel,
    this.storeProductId,
    this.badgeLabel,
  });

  final String id;
  final String widgetType;
  final String name;
  final String sizeLabel;
  final String description;
  final String iosSupportNote;
  final String androidSupportNote;
  final bool isFree;
  final bool isOwned;
  final String? priceLabel;
  final String? storeProductId;
  final String? badgeLabel;

  bool get isUnlocked => isFree || isOwned;

  WidgetEntitlement toEntitlement() => WidgetEntitlement(
        itemId: id,
        isFree: isFree,
        isOwned: isOwned,
        priceLabel: priceLabel,
        storeProductId: storeProductId,
      );
}

/// 위젯 보유 권한 조회 및 추후 결제 검증 인터페이스
abstract class WidgetEntitlementRepository {
  List<WidgetCatalogItem> getWidgetCatalogSync();
  Future<Map<String, WidgetEntitlement>> fetchEntitlements();
  Future<WidgetThemePurchaseResult> verifyStorePurchase(
    WidgetThemePurchaseVerificationRequest request,
  );
}

/// 기본 무료 위젯 6종 보유 + 추후 스토어 위젯(잠금 플레이스홀더) 카탈로그 구현체
class LocalWidgetEntitlementRepository implements WidgetEntitlementRepository {
  const LocalWidgetEntitlementRepository();

  static const List<WidgetCatalogItem> defaultCatalog = [
    WidgetCatalogItem(
      id: 'widget_pinned_dday',
      widgetType: WidgetTypes.pinnedDday,
      name: '고정 D-Day',
      sizeLabel: '2x2',
      description: '선택한 D-Day 1개와 커스텀 제목(이모지)을 깔끔하게 고정해요',
      iosSupportNote: 'iOS 홈 화면 소형(2x2) · 중형(4x2)',
      androidSupportNote: 'Android 홈 화면 2x2 (크기 조절 가능)',
      isFree: true,
      isOwned: true,
      badgeLabel: '기본',
    ),
    WidgetCatalogItem(
      id: 'widget_today_schedule',
      widgetType: WidgetTypes.todaySchedule,
      name: '오늘 일정',
      sizeLabel: '2x2',
      description: '오늘 날짜와 오늘 해야 할 일정을 한눈에 보여줘요',
      iosSupportNote: 'iOS 홈 화면 소형(2x2) · 내 일정만 보기 지원',
      androidSupportNote: 'Android 홈 화면 2x2 · 내 일정만 보기 지원',
      isFree: true,
      isOwned: true,
      badgeLabel: '기본',
    ),
    WidgetCatalogItem(
      id: 'widget_today_mini_calendar',
      widgetType: WidgetTypes.todayMiniCalendar,
      name: '오늘 일정 + 미니 달력',
      sizeLabel: '4x2',
      description: '좌측 오늘 일정과 우측 이번 달 미니 달력을 함께 확인해요',
      iosSupportNote: 'iOS 홈 화면 중형(4x2) · 내 일정만 보기 지원',
      androidSupportNote: 'Android 홈 화면 4x2 · 내 일정만 보기 지원',
      isFree: true,
      isOwned: true,
      badgeLabel: '인기',
    ),
    WidgetCatalogItem(
      id: 'widget_weekly_calendar',
      widgetType: WidgetTypes.weeklyCalendar,
      name: '이번 주 캘린더',
      sizeLabel: '4x2',
      description: '일주일 스케줄을 요일별 컬러 칩으로 빠르게 훑어봐요',
      iosSupportNote: 'iOS 홈 화면 중형(4x2) · 내 일정만 보기 지원',
      androidSupportNote: 'Android 홈 화면 4x2 · 내 일정만 보기 지원',
      isFree: true,
      isOwned: true,
      badgeLabel: '기본',
    ),
    WidgetCatalogItem(
      id: 'widget_monthly_calendar',
      widgetType: WidgetTypes.monthlyCalendar,
      name: '이번 달 캘린더',
      sizeLabel: '4x4',
      description: '한 달 전체 일정 흐름을 핵심 칩 위주로 깔끔하게 보여줘요',
      iosSupportNote: 'iOS 홈 화면 대형(Large)',
      androidSupportNote: 'Android 홈 화면 4x4 (크기 조절 가능)',
      isFree: true,
      isOwned: true,
      badgeLabel: '기본',
    ),
    WidgetCatalogItem(
      id: 'widget_lock_screen_dday',
      widgetType: WidgetTypes.lockScreenDday,
      name: '잠금화면 디데이',
      sizeLabel: '잠금화면',
      description: '커스텀 이모지 제목과 D-Day를 잠금화면에서 바로 확인해요',
      iosSupportNote: 'iOS 잠금화면 직사각형 · 원형 · 인라인',
      androidSupportNote: 'Android 소형 1줄 요약 바 (홈/잠금화면 대응)',
      isFree: true,
      isOwned: true,
      badgeLabel: '기본',
    ),
    // --- 추후 위젯 스토어 확장 플레이스홀더 (잠금 상태, 결제 미연동) ---
    WidgetCatalogItem(
      id: 'store_widget_polaroid_dday',
      widgetType: WidgetTypes.pinnedDday,
      name: '폴라로이드 감성 D-Day',
      sizeLabel: '2x2',
      description: '필름 테두리와 손글씨 날짜 스탬프가 담긴 감성 D-Day 위젯',
      iosSupportNote: '위젯 스토어 오픈 예정',
      androidSupportNote: '위젯 스토어 오픈 예정',
      isFree: false,
      isOwned: false,
      priceLabel: '₩1,100',
      storeProductId: 'com.haruchip.widget.pack.polaroid_dday',
      badgeLabel: '스토어',
    ),
    WidgetCatalogItem(
      id: 'store_widget_sticker_month',
      widgetType: WidgetTypes.monthlyCalendar,
      name: '다꾸 스티커 월간 달력',
      sizeLabel: '4x4',
      description: '기념일 스티커와 파스텔 프레임으로 꾸미는 월간 캘린더 위젯',
      iosSupportNote: '위젯 스토어 오픈 예정',
      androidSupportNote: '위젯 스토어 오픈 예정',
      isFree: false,
      isOwned: false,
      priceLabel: '₩1,500',
      storeProductId: 'com.haruchip.widget.pack.sticker_month',
      badgeLabel: '스토어',
    ),
  ];

  @override
  List<WidgetCatalogItem> getWidgetCatalogSync() => defaultCatalog;

  @override
  Future<Map<String, WidgetEntitlement>> fetchEntitlements() async {
    return {
      for (final item in defaultCatalog) item.id: item.toEntitlement(),
    };
  }

  @override
  Future<WidgetThemePurchaseResult> verifyStorePurchase(
    WidgetThemePurchaseVerificationRequest request,
  ) async {
    // TODO(billing): 백엔드 POST /api/users/me/widget-purchases/verify 연동.
    // 클라이언트 자체 잠금 해제는 절대 허용하지 않는다.
    return WidgetThemePurchaseResult(
      verified: false,
      themeId: request.themeId,
      message: '추후 위젯 스토어에서 구매할 수 있어요.',
    );
  }
}

/// 위젯 테마 프리셋 메타데이터 (무료 기본 테마 + 추후 유료 테마 샵 공용)
@immutable
class WidgetThemePreset {
  const WidgetThemePreset({
    required this.themeId,
    required this.name,
    required this.description,
    required this.config,
    this.themePresetKey = WidgetThemePresetKeys.white,
    bool? isFree,
    bool? isOwned,
    this.isPremium = false,
    this.priceLabel,
    this.storeProductId,
  })  : isFree = isFree ?? !isPremium,
        isOwned = isOwned ?? !isPremium;

  final String themeId;
  final String name;
  final String description;
  final WidgetThemeConfig config;
  final String themePresetKey;
  final bool isFree;
  final bool isOwned;
  final bool isPremium;
  final String? priceLabel;

  /// App Store / Play Console 인앱결제 상품 ID (서버 검증용)
  final String? storeProductId;

  bool get isUnlocked => isFree || isOwned;
}

/// 추후 유료 테마 인앱결제 영수증 서버 검증 요청 모델.
@immutable
class WidgetThemePurchaseVerificationRequest {
  const WidgetThemePurchaseVerificationRequest({
    required this.themeId,
    required this.platform,
    required this.storeProductId,
    required this.receiptOrPurchaseToken,
    this.transactionId,
  });

  final String themeId;
  final String platform; // 'ios' | 'android'
  final String storeProductId;
  final String receiptOrPurchaseToken;
  final String? transactionId;

  Map<String, dynamic> toJson() => {
        'themeId': themeId,
        'platform': platform,
        'storeProductId': storeProductId,
        'receiptOrPurchaseToken': receiptOrPurchaseToken,
        if (transactionId != null) 'transactionId': transactionId,
      };
}

/// 서버 영수증 검증 결과 모델
@immutable
class WidgetThemePurchaseResult {
  const WidgetThemePurchaseResult({
    required this.verified,
    required this.themeId,
    this.message,
  });

  final bool verified;
  final String themeId;
  final String? message;
}

/// 위젯 테마 카탈로그 및 유료 테마 권한 저장소 인터페이스.
abstract class WidgetThemeRepository {
  List<WidgetThemePreset> getPresetCatalogSync();
  Future<List<WidgetThemePreset>> fetchAvailableThemes();
  Future<Set<String>> fetchUnlockedThemeIds();
  Future<WidgetThemePurchaseResult> verifyAndUnlockPurchase(
    WidgetThemePurchaseVerificationRequest request,
  );
}

/// 기본 로컬 무료 테마 저장소 (화이트 / 블랙 / 투명 글래스 + 스토어 준비 중 테마)
class LocalWidgetThemeRepository implements WidgetThemeRepository {
  const LocalWidgetThemeRepository();

  static const List<WidgetThemePreset> defaultPresets = [
    WidgetThemePreset(
      themeId: 'haruchip_pure_white',
      themePresetKey: WidgetThemePresetKeys.white,
      name: '화이트(기본)',
      description: '깔끔한 순백색 기본 카드',
      isFree: true,
      isOwned: true,
      config: WidgetThemeConfig(
        themeId: 'haruchip_pure_white',
        backgroundType: WidgetBackgroundTypes.solid,
        backgroundColorHex: '#FFFFFF',
        textColorHex: '#191F28',
        accentColorHex: '#1E293B',
        borderColorHex: '#E5E8EB',
        fontStyleKey: 'default',
        opacity: 1.0,
      ),
    ),
    WidgetThemePreset(
      themeId: 'haruchip_category_color',
      themePresetKey: WidgetThemePresetKeys.categoryColor,
      name: '카테고리 색상',
      description: '카테고리 꾸미기 배경색 그대로 적용',
      isFree: true,
      isOwned: true,
      config: WidgetThemeConfig(
        themeId: 'haruchip_category_color',
        backgroundType: WidgetBackgroundTypes.categoryColor,
        backgroundColorHex: '#F7E4E6',
        textColorHex: '#191F28',
        accentColorHex: '#1E293B',
        borderColorHex: '#E5E8EB',
        fontStyleKey: 'default',
        opacity: 1.0,
      ),
    ),
    WidgetThemePreset(
      themeId: 'haruchip_category_photo',
      themePresetKey: WidgetThemePresetKeys.categoryPhoto,
      name: '카테고리 사진',
      description: '카테고리 꾸미기 사진 그대로 (사진이 없으면 테마 색상 적용)',
      isFree: true,
      isOwned: true,
      config: WidgetThemeConfig(
        themeId: 'haruchip_category_photo',
        backgroundType: WidgetBackgroundTypes.categoryPhoto,
        backgroundColorHex: '#F7E4E6',
        textColorHex: '#FFFFFF',
        accentColorHex: '#FFFFFF',
        borderColorHex: '#33FFFFFF',
        fontStyleKey: 'default',
        opacity: 0.45,
      ),
    ),
    WidgetThemePreset(
      themeId: 'haruchip_glass',
      themePresetKey: WidgetThemePresetKeys.glass,
      name: '투명 / 반투명',
      description: '투명도 조절 가능한 반투명 유리 카드',
      isFree: true,
      isOwned: true,
      config: WidgetThemeConfig(
        themeId: 'haruchip_glass',
        backgroundType: WidgetBackgroundTypes.glass,
        backgroundColorHex: '#4DFFFFFF',
        textColorHex: '#191F28',
        accentColorHex: '#1E293B',
        borderColorHex: '#80FFFFFF',
        fontStyleKey: 'default',
        opacity: 0.55,
      ),
    ),
    WidgetThemePreset(
      themeId: 'haruchip_dark_black',
      themePresetKey: WidgetThemePresetKeys.black,
      name: '블랙(다크)',
      description: '차분한 다크 차콜 카드',
      isFree: true,
      isOwned: true,
      config: WidgetThemeConfig(
        themeId: 'haruchip_dark_black',
        backgroundType: WidgetBackgroundTypes.solid,
        backgroundColorHex: '#181A20',
        textColorHex: '#FFFFFF',
        accentColorHex: '#93C5FD',
        borderColorHex: '#2D313A',
        fontStyleKey: 'default',
        opacity: 1.0,
      ),
    ),
    // 추후 스토어 확장용 잠금 테마 프리셋
    WidgetThemePreset(
      themeId: 'store_cream_paper',
      themePresetKey: WidgetThemePresetKeys.white,
      name: '크림 페이퍼',
      description: '따뜻한 종이 질감의 감성 테마',
      isPremium: true,
      isFree: false,
      isOwned: false,
      priceLabel: '₩1,100',
      storeProductId: 'com.haruchip.widget.theme.cream_paper',
      config: WidgetThemeConfig(
        themeId: 'store_cream_paper',
        isPremiumTheme: true,
        backgroundType: WidgetBackgroundTypes.solid,
        backgroundColorHex: '#FBF7F0',
        textColorHex: '#3B2F2F',
        accentColorHex: '#B45309',
        borderColorHex: '#EDE3D2',
        fontStyleKey: 'serif',
      ),
    ),
    WidgetThemePreset(
      themeId: 'store_pastel_ribbon',
      themePresetKey: WidgetThemePresetKeys.white,
      name: '파스텔 리본',
      description: '포근한 파스텔 포인트 카드 테마',
      isPremium: true,
      isFree: false,
      isOwned: false,
      priceLabel: '₩1,100',
      storeProductId: 'com.haruchip.widget.theme.pastel_ribbon',
      config: WidgetThemeConfig(
        themeId: 'store_pastel_ribbon',
        isPremiumTheme: true,
        backgroundType: WidgetBackgroundTypes.solid,
        backgroundColorHex: '#FFF5F7',
        textColorHex: '#4A1D32',
        accentColorHex: '#E11D48',
        borderColorHex: '#FBCFE8',
        fontStyleKey: 'rounded',
      ),
    ),
  ];

  static WidgetThemePreset? findPresetById(String themeId) {
    for (final preset in defaultPresets) {
      if (preset.themeId == themeId) return preset;
    }
    return null;
  }

  @override
  List<WidgetThemePreset> getPresetCatalogSync() => defaultPresets;

  @override
  Future<List<WidgetThemePreset>> fetchAvailableThemes() async => defaultPresets;

  @override
  Future<Set<String>> fetchUnlockedThemeIds() async => defaultPresets
      .where((p) => p.isUnlocked)
      .map((p) => p.themeId)
      .toSet();

  @override
  Future<WidgetThemePurchaseResult> verifyAndUnlockPurchase(
    WidgetThemePurchaseVerificationRequest request,
  ) async {
    // 보안 원칙: 클라이언트에서 임의로 유료 테마를 잠금 해제하지 않고
    // 서버 결제 검증 API 연결 전까지 명시적으로 거부 상태를 반환한다.
    // TODO(billing): 서버 영수증 검증 API 연동 지점
    return WidgetThemePurchaseResult(
      verified: false,
      themeId: request.themeId,
      message: '추후 위젯 스토어에서 구매할 수 있어요.',
    );
  }
}
