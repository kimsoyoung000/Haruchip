import 'dart:convert';

import 'package:flutter/foundation.dart';

/// 홈/잠금화면 위젯 유형 식별자
abstract final class WidgetTypes {
  static const String pinnedDday = 'pinned_dday';
  static const String upcomingList = 'upcoming_list';
  static const String multiGrid = 'multi_grid';

  static const Set<String> all = {pinnedDday, upcomingList, multiGrid};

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
  static const String themeAsset = 'theme_asset';

  static const Set<String> all = {solid, glass, photo, themeAsset};

  static String normalize(String? value) {
    if (value != null && all.contains(value)) return value;
    return solid;
  }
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
  });

  static const String kDefaultThemeId = 'haruchip_pure_white';
  static const String kGlassThemeId = 'haruchip_glass';

  /// `pinned_dday` | `upcoming_list` | `multi_grid`
  final String widgetType;

  /// 고정 D-Day 위젯에 지정된 항목 ID (null이면 가장 가까운 D-Day 자동)
  final String? pinnedItemId;

  /// 고정 D-Day 위젯에 지정된 카테고리 ID 또는 키
  final String? pinnedCategoryId;

  /// 테마 식별자 (기본: `haruchip_pure_white`)
  final String themeId;

  /// 유료 테마 여부 (구매 권한 검증은 서버에서 수행)
  final bool isPremiumTheme;

  /// `solid` | `photo` | `theme_asset`
  final String backgroundType;

  /// 단색 배경 Hex (`#RRGGBB`)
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
    bool clearPinnedItemId = false,
    bool clearPinnedCategoryId = false,
    bool clearBackgroundImagePath = false,
    bool clearThemeAssetKey = false,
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
      };

  factory WidgetThemeConfig.fromJson(Map<String, dynamic> json) {
    String? optStr(Object? v) =>
        v is String && v.trim().isNotEmpty ? v.trim() : null;
    String hexOr(Object? v, String fallback) {
      final raw = optStr(v);
      if (raw == null) return fallback;
      final normalized = raw.startsWith('#') ? raw : '#$raw';
      final valid = RegExp(r'^#[0-9A-Fa-f]{6}([0-9A-Fa-f]{2})?$');
      return valid.hasMatch(normalized) ? normalized.toUpperCase() : fallback;
    }

    return WidgetThemeConfig(
      widgetType: WidgetTypes.normalize(optStr(json['widgetType'])),
      pinnedItemId: optStr(json['pinnedItemId']),
      pinnedCategoryId: optStr(json['pinnedCategoryId']),
      themeId: optStr(json['themeId']) ?? kDefaultThemeId,
      isPremiumTheme: json['isPremiumTheme'] == true,
      backgroundType:
          WidgetBackgroundTypes.normalize(optStr(json['backgroundType'])),
      backgroundColorHex: hexOr(json['backgroundColorHex'], '#FFFFFF'),
      backgroundImagePath: optStr(json['backgroundImagePath']),
      textColorHex: hexOr(json['textColorHex'], '#191F28'),
      accentColorHex: hexOr(json['accentColorHex'], '#1E293B'),
      fontStyleKey: optStr(json['fontStyleKey']) ?? 'default',
      showDate: json['showDate'] is bool ? json['showDate'] as bool : true,
      borderColorHex: hexOr(json['borderColorHex'], '#E5E8EB'),
      cardRadius: (json['cardRadius'] is num)
          ? (json['cardRadius'] as num).toDouble().clamp(8.0, 32.0)
          : 20.0,
      themeAssetKey: optStr(json['themeAssetKey']),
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
      other.themeAssetKey == themeAssetKey;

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
      );
}

/// Android/iOS 네이티브 위젯과 공유하는 단일 활성 D-Day 항목 모델.
///
/// 커플·아기·군대·여행·목표·취미·웨딩·일반 일정 등 모든 카테고리의
/// 활성 D-Day를 공통 규격으로 직렬화한다.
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
  });

  /// 고유 항목 ID (예: plan ID, `couple:together`, `military:discharge`, `trip:<id>`)
  final String id;

  /// 카테고리 ID (없으면 [categoryKey]와 동일)
  final String categoryId;

  /// 카테고리 키 (`couple`, `baby`, `military`, `travel`, `goal`, `hobby`, `plan` 등)
  final String categoryKey;

  /// 화면 표기용 카테고리 이름 (예: `커플`, `아기`, `군대`, `여행`)
  final String categoryName;

  /// 항목 제목 (예: `우리 함께한 지`, `전역일`, `제주도 여행`)
  final String title;

  /// 목표일 / 기준일 ISO (`yyyy-MM-dd`) — 네이티브 위젯 자정 자동 재계산용
  final String targetDateIso;

  /// 계산된 D-Day 표기 (`1352일`, `D-38`, `D-day`, `D+5` 등)
  final String ddayText;

  /// 카운트업(N일째) 여부
  final bool isCountUp;

  /// 카테고리 포인트 컬러 (`#RRGGBB`, WCAG 가독성 확보된 강조색)
  final String accentColorHex;

  /// 아이콘 키 또는 심볼 식별자
  final String? iconKey;

  /// 기기 로컬 사진 경로 (선택 사항)
  final String? localPhotoPath;

  /// `yyyy.MM.dd` 표시 문자열
  String get formattedDate {
    final parts = targetDateIso.split('-');
    if (parts.length != 3) return targetDateIso;
    return '${parts[0]}.${parts[1]}.${parts[2]}';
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
      other.localPhotoPath == localPhotoPath;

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
      );
}

/// 1) 고정 D-Day 위젯용 페이로드 (`pinned_dday_payload`)
@immutable
class WidgetPinnedPayload {
  const WidgetPinnedPayload({
    required this.item,
    required this.theme,
    required this.updatedAtIso,
  });

  final WidgetDdayItem? item;
  final WidgetThemeConfig theme;
  final String updatedAtIso;

  Map<String, dynamic> toJson() => {
        'item': item?.toJson(),
        'theme': theme.toJson(),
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

/// 위젯 테마 프리셋 메타데이터 (무료 기본 테마 + 추후 유료 테마 샵 공용)
@immutable
class WidgetThemePreset {
  const WidgetThemePreset({
    required this.themeId,
    required this.name,
    required this.description,
    required this.config,
    this.isPremium = false,
    this.priceLabel,
    this.storeProductId,
  });

  final String themeId;
  final String name;
  final String description;
  final WidgetThemeConfig config;
  final bool isPremium;
  final String? priceLabel;

  /// App Store / Play Console 인앱결제 상품 ID (서버 검증용)
  final String? storeProductId;
}

/// 추후 유료 테마 인앱결제 영수증 서버 검증 요청 모델.
///
/// 클라이언트에서 절대 자체 잠금 해제하지 않고, 영수증 토큰을 백엔드 API로 전달해
/// Google Play / App Store 서버 검증을 통과한 뒤에만 테마를 활성화한다.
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
///
/// 현재는 [LocalWidgetThemeRepository]가 무료 기본 테마를 제공하며,
/// 추후 `RemoteWidgetThemeRepository` 구현체를 DI로 교체하면
/// 서버 카탈로그 조회 및 인앱결제 영수증 검증(WidgetThemeStore)으로 자연스럽게 확장된다.
abstract class WidgetThemeRepository {
  /// 사용 가능한 테마 프리셋 목록 (무료 + 유료 샵 예고)
  List<WidgetThemePreset> getPresetCatalogSync();

  /// 비동기 카탈로그 조회 (추후 서버 테마 샵 API 연동 지점)
  Future<List<WidgetThemePreset>> fetchAvailableThemes();

  /// 현재 계정이 보유(잠금 해제)한 테마 ID 집합 (추후 서버 소유 목록 조회)
  Future<Set<String>> fetchUnlockedThemeIds();

  /// 인앱결제 영수증 서버 검증 요청 (클라이언트 자체 잠금 해제 금지)
  Future<WidgetThemePurchaseResult> verifyAndUnlockPurchase(
    WidgetThemePurchaseVerificationRequest request,
  );
}

/// 기본 로컬 무료 테마 저장소 (순백 화이트 / 투명 유리 2종)
class LocalWidgetThemeRepository implements WidgetThemeRepository {
  const LocalWidgetThemeRepository();

  static const List<WidgetThemePreset> defaultPresets = [
    WidgetThemePreset(
      themeId: 'haruchip_pure_white',
      name: '순백 화이트',
      description: '깔끔한 흰색 둥근 사각형 기본 카드',
      config: WidgetThemeConfig(
        themeId: 'haruchip_pure_white',
        backgroundType: WidgetBackgroundTypes.solid,
        backgroundColorHex: '#FFFFFF',
        textColorHex: '#191F28',
        accentColorHex: '#1E293B',
        borderColorHex: '#E5E8EB',
        fontStyleKey: 'default',
      ),
    ),
    WidgetThemePreset(
      themeId: 'haruchip_glass',
      name: '투명 유리',
      description: '바탕화면이 은은하게 비치는 반투명 실리콘 카드',
      config: WidgetThemeConfig(
        themeId: 'haruchip_glass',
        backgroundType: WidgetBackgroundTypes.glass,
        backgroundColorHex: '#4DFFFFFF',
        textColorHex: '#191F28',
        accentColorHex: '#1E293B',
        borderColorHex: '#80FFFFFF',
        fontStyleKey: 'default',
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
      .where((p) => !p.isPremium)
      .map((p) => p.themeId)
      .toSet();

  @override
  Future<WidgetThemePurchaseResult> verifyAndUnlockPurchase(
    WidgetThemePurchaseVerificationRequest request,
  ) async {
    // 보안 원칙: 클라이언트에서 임의로 유료 테마를 잠금 해제하지 않고
    // 서버 결제 검증 API 연결 전까지 명시적으로 거부 상태를 반환한다.
    return WidgetThemePurchaseResult(
      verified: false,
      themeId: request.themeId,
      message: '유료 테마 팩 결제 및 서버 영수증 검증 기능이 곧 오픈됩니다.',
    );
  }
}
