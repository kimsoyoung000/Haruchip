import 'dart:convert';

import '../../../core/icons/haruchip_icon_registry.dart';
import '../../../core/models/widget_config_model.dart';
import '../../../core/services/home_widget_sync_service.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';

/// 특정 위젯 크기(`2x1`, `2x2`, `4x1`, `4x2`, `1x1`) 또는 개별 위젯 인스턴스(`appWidgetId`)의
/// 독립 설정 슬롯 (다른 크기/인스턴스의 스타일을 덮어쓰지 않고 개별 유지한다).
class WidgetSlotConfig {
  const WidgetSlotConfig({
    this.planId,
    this.iconKey,
    this.photoKey,
    required this.styleConfig,
  });

  final String? planId;
  final String? iconKey;
  final String? photoKey;
  final WidgetStyleConfig styleConfig;

  HomeWidgetSettings toSettings({
    String widgetType = WidgetTypes.pinnedDday,
  }) {
    final theme = styleConfig.toThemeConfig(
      widgetType: widgetType,
      pinnedItemId: planId,
      pinnedCategoryId: styleConfig.selectedCategoryId,
    );
    return HomeWidgetSettings(
      planId: planId,
      iconKey: iconKey,
      photoKey: photoKey,
      themeConfig: theme,
      styleConfig: styleConfig,
    );
  }

  WidgetSlotConfig copyWith({
    String? planId,
    String? iconKey,
    String? photoKey,
    WidgetStyleConfig? styleConfig,
    bool clearPlan = false,
    bool clearIcon = false,
    bool clearPhoto = false,
  }) =>
      WidgetSlotConfig(
        planId: clearPlan ? null : (planId ?? this.planId),
        iconKey: clearIcon ? null : (iconKey ?? this.iconKey),
        photoKey: clearPhoto ? null : (photoKey ?? this.photoKey),
        styleConfig: styleConfig ?? this.styleConfig,
      );

  Map<String, dynamic> toJson() => {
        if (planId != null) 'planId': planId,
        if (iconKey != null) 'iconKey': iconKey,
        if (photoKey != null) 'photoKey': photoKey,
        'styleConfig': styleConfig.toJson(),
      };

  static WidgetSlotConfig? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    String? s(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    final styleRaw = map['styleConfig'];
    final style = styleRaw is Map
        ? WidgetStyleConfig.fromJson(Map<String, dynamic>.from(styleRaw))
        : WidgetStyleConfig.defaultConfig;
    return WidgetSlotConfig(
      planId: s(map['planId']),
      iconKey: s(map['iconKey']),
      photoKey: s(map['photoKey']),
      styleConfig: style,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WidgetSlotConfig &&
      other.planId == planId &&
      other.iconKey == iconKey &&
      other.photoKey == photoKey &&
      other.styleConfig == styleConfig;

  @override
  int get hashCode => Object.hash(planId, iconKey, photoKey, styleConfig);
}

bool _slotMapsEqual(
  Map<String, WidgetSlotConfig> a,
  Map<String, WidgetSlotConfig> b,
) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) return false;
  }
  return true;
}

int _slotMapHash(Map<String, WidgetSlotConfig> map) {
  if (map.isEmpty) return 0;
  final keys = map.keys.toList()..sort();
  return Object.hashAll([
    for (final k in keys) Object.hash(k, map[k]),
  ]);
}

/// 홈 화면 위젯 꾸미기 설정 (이 기기에만 저장 — 사진 경로는 기기마다 다르므로 서버 동기화 안 함).
///
/// - [sizeConfigs]: 위젯 크기(`1x1`, `2x1`, `2x2`, `4x1`, `4x2`)별 독립 설정 맵
/// - [instanceConfigs]: Android `appWidgetId`별 독립 설정 맵
class HomeWidgetSettings {
  const HomeWidgetSettings({
    this.planId,
    this.iconKey,
    this.photoKey,
    this.themeConfig = WidgetThemeConfig.defaultConfig,
    this.styleConfig,
    this.sizeConfigs = const {},
    this.instanceConfigs = const {},
  });

  /// 위젯에 보여줄 D-Day 항목 ID (PlanItem ID 또는 `couple:together`, `military:discharge` 등).
  /// null 이면 "가장 가까운 다가오는 D-Day" 자동.
  final String? planId;

  /// 아이콘: 하루칩 아이콘 레지스트리 키(`simple_heart` 등) 또는 사진(`file:<샌드박스 경로>`). null 이면 기본 칩.
  final String? iconKey;

  /// 배경 사진 (`file:<샌드박스 경로>`). null 이면 선택된 테마 단색/글래스 배경.
  final String? photoKey;

  /// 확장형 위젯 테마 설정 (하위 호환 + 네이티브 전달용)
  final WidgetThemeConfig themeConfig;

  /// 통합 스타일·투명도·글자색·필터·커스텀 제목 설정 (마지막 편집/공통 기본값)
  final WidgetStyleConfig? styleConfig;

  /// 위젯 크기 규격별(`1x1`, `2x1`, `2x2`, `4x1`, `4x2`) 독립 스타일·고정 항목 설정
  final Map<String, WidgetSlotConfig> sizeConfigs;

  /// 개별 위젯 인스턴스(`appWidgetId.toString()`)별 독립 스타일·고정 항목 설정
  final Map<String, WidgetSlotConfig> instanceConfigs;

  WidgetStyleConfig get effectiveStyle {
    final base = styleConfig ?? WidgetStyleConfig.fromThemeConfig(themeConfig);
    if (photoKey != null &&
        photoKey!.startsWith(HaruChipIconRegistry.filePrefix) &&
        base.themePreset == WidgetThemePresetKeys.photo) {
      return base.copyWith(backgroundImagePath: photoKey);
    }
    return base;
  }

  /// 지정 크기 슬롯의 독립 설정을 반환한다 (아직 저장된 적 없으면 기존 공통 설정을 안전 복제).
  WidgetSlotConfig slotForSize(String sizeKey) {
    final normalized = WidgetSizeKeys.normalize(sizeKey);
    final existing = sizeConfigs[normalized];
    if (existing != null) {
      return existing.copyWith(
        styleConfig: existing.styleConfig.copyWith(widgetSizeKey: normalized),
      );
    }
    return WidgetSlotConfig(
      planId: planId,
      iconKey: iconKey,
      photoKey: photoKey,
      styleConfig: effectiveStyle.copyWith(widgetSizeKey: normalized),
    );
  }

  /// 특정 `appWidgetId` 인스턴스의 독립 설정을 반환한다 (없으면 해당 크기 슬롯으로 폴백).
  WidgetSlotConfig slotForInstance(int appWidgetId, String fallbackSizeKey) {
    final existing = instanceConfigs['$appWidgetId'];
    if (existing != null) {
      return existing;
    }
    return slotForSize(fallbackSizeKey);
  }

  /// 특정 위젯 크기(및 선택적 `appWidgetId`)만 독립 갱신한다.
  ///
  /// 이전에 단일 전역 설정만 있던 상태에서 처음 크기별 편집을 저장할 때도,
  /// 다른 크기 위젯들은 수정 직전의 기존 스타일을 그대로 스냅샷 보존하므로
  /// 2×2를 화이트로 바꿔도 4×1의 기존 투명/스타일이 덮어쓰이지 않는다.
  HomeWidgetSettings applySlotForSize({
    required String sizeKey,
    required HomeWidgetSettings editedDraft,
    int? targetAppWidgetId,
  }) {
    final normalizedSize = WidgetSizeKeys.normalize(sizeKey);
    final editedStyle = editedDraft.effectiveStyle.copyWith(
      widgetSizeKey: normalizedSize,
    );
    final editedSlot = WidgetSlotConfig(
      planId: editedDraft.planId,
      iconKey: editedDraft.iconKey,
      photoKey: editedDraft.photoKey,
      styleConfig: editedStyle,
    );

    // 특정 홈 위젯 인스턴스(`appWidgetId`) 전용 편집 시에는 해당 인스턴스 슬롯만 갱신해
    // 같은 크기의 다른 위젯이나 전역 기본 설정을 덮어쓰지 않는다.
    if (targetAppWidgetId != null && targetAppWidgetId > 0) {
      final nextInstanceMap = Map<String, WidgetSlotConfig>.from(instanceConfigs)
        ..['$targetAppWidgetId'] = editedSlot;
      return copyWith(
        instanceConfigs:
            Map<String, WidgetSlotConfig>.unmodifiable(nextInstanceMap),
      );
    }

    final prevBase = effectiveStyle;
    final nextSizeMap = Map<String, WidgetSlotConfig>.from(sizeConfigs);
    for (final key in WidgetSizeKeys.ordered) {
      if (key == normalizedSize) continue;
      nextSizeMap.putIfAbsent(
        key,
        () => WidgetSlotConfig(
          planId: planId,
          iconKey: iconKey,
          photoKey: photoKey,
          styleConfig: prevBase.copyWith(widgetSizeKey: key),
        ),
      );
    }
    nextSizeMap[normalizedSize] = editedSlot;

    return HomeWidgetSettings(
      planId: editedDraft.planId,
      iconKey: editedDraft.iconKey,
      photoKey: editedDraft.photoKey,
      themeConfig: editedDraft.themeConfig,
      styleConfig: editedStyle,
      sizeConfigs: Map<String, WidgetSlotConfig>.unmodifiable(nextSizeMap),
      instanceConfigs: instanceConfigs,
    );
  }

  HomeWidgetSettings copyWith({
    String? planId,
    String? iconKey,
    String? photoKey,
    WidgetThemeConfig? themeConfig,
    WidgetStyleConfig? styleConfig,
    Map<String, WidgetSlotConfig>? sizeConfigs,
    Map<String, WidgetSlotConfig>? instanceConfigs,
    bool clearPlan = false,
    bool clearIcon = false,
    bool clearPhoto = false,
  }) =>
      HomeWidgetSettings(
        planId: clearPlan ? null : (planId ?? this.planId),
        iconKey: clearIcon ? null : (iconKey ?? this.iconKey),
        photoKey: clearPhoto ? null : (photoKey ?? this.photoKey),
        themeConfig: themeConfig ?? this.themeConfig,
        styleConfig: styleConfig ?? this.styleConfig,
        sizeConfigs: sizeConfigs ?? this.sizeConfigs,
        instanceConfigs: instanceConfigs ?? this.instanceConfigs,
      );

  Map<String, dynamic> toJson() => {
        if (planId != null) 'planId': planId,
        if (iconKey != null) 'iconKey': iconKey,
        if (photoKey != null) 'photoKey': photoKey,
        if (themeConfig != WidgetThemeConfig.defaultConfig)
          'themeConfig': themeConfig.toJson(),
        if (styleConfig != null && styleConfig != WidgetStyleConfig.defaultConfig)
          'styleConfig': styleConfig!.toJson(),
        if (sizeConfigs.isNotEmpty)
          'sizeConfigs': {
            for (final e in sizeConfigs.entries) e.key: e.value.toJson(),
          },
        if (instanceConfigs.isNotEmpty)
          'instanceConfigs': {
            for (final e in instanceConfigs.entries) e.key: e.value.toJson(),
          },
      };

  static HomeWidgetSettings fromJsonString(String? raw) {
    if (raw == null) return const HomeWidgetSettings();
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const HomeWidgetSettings();
      String? s(Object? v) => v is String && v.isNotEmpty ? v : null;
      final themeRaw = m['themeConfig'];
      final theme = themeRaw is Map
          ? WidgetThemeConfig.fromJson(Map<String, dynamic>.from(themeRaw))
          : WidgetThemeConfig.defaultConfig;
      final styleRaw = m['styleConfig'];
      final style = styleRaw is Map
          ? WidgetStyleConfig.fromJson(Map<String, dynamic>.from(styleRaw))
          : null;
      final sizeConfigs = <String, WidgetSlotConfig>{};
      final rawSizes = m['sizeConfigs'];
      if (rawSizes is Map) {
        for (final entry in rawSizes.entries) {
          final parsed = WidgetSlotConfig.fromJson(entry.value);
          if (parsed != null) {
            final normKey = WidgetSizeKeys.normalize(entry.key.toString());
            sizeConfigs[normKey] = parsed.copyWith(
              styleConfig: parsed.styleConfig.copyWith(widgetSizeKey: normKey),
            );
          }
        }
      }
      final instanceConfigs = <String, WidgetSlotConfig>{};
      final rawInstances = m['instanceConfigs'];
      if (rawInstances is Map) {
        for (final entry in rawInstances.entries) {
          final key = entry.key.toString().trim();
          if (key.isEmpty) continue;
          final parsed = WidgetSlotConfig.fromJson(entry.value);
          if (parsed != null) {
            instanceConfigs[key] = parsed;
          }
        }
      }
      return HomeWidgetSettings(
        planId: s(m['planId']),
        iconKey: s(m['iconKey']),
        photoKey: s(m['photoKey']),
        themeConfig: theme,
        styleConfig: style,
        sizeConfigs: sizeConfigs.isEmpty
            ? const {}
            : Map<String, WidgetSlotConfig>.unmodifiable(sizeConfigs),
        instanceConfigs: instanceConfigs.isEmpty
            ? const {}
            : Map<String, WidgetSlotConfig>.unmodifiable(instanceConfigs),
      );
    } catch (_) {
      return const HomeWidgetSettings();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is HomeWidgetSettings &&
      other.planId == planId &&
      other.iconKey == iconKey &&
      other.photoKey == photoKey &&
      other.themeConfig == themeConfig &&
      other.styleConfig == styleConfig &&
      _slotMapsEqual(other.sizeConfigs, sizeConfigs) &&
      _slotMapsEqual(other.instanceConfigs, instanceConfigs);

  @override
  int get hashCode => Object.hash(
        planId,
        iconKey,
        photoKey,
        themeConfig,
        styleConfig,
        _slotMapHash(sizeConfigs),
        _slotMapHash(instanceConfigs),
      );
}

/// 위젯 한 줄 (4x2 목록용, 기존 호환 모델)
class HomeWidgetEntry {
  const HomeWidgetEntry({required this.title, required this.date});
  final String title;
  final DateTime date;

  String get isoDate => formatIsoDate(date);

  Map<String, String> toJson() => {'t': title, 'd': isoDate};
}

/// 위젯에 보낼 내용 한 벌. 같은 내용이면 다시 보내지 않도록 값 비교를 지원한다.
class HomeWidgetSnapshot {
  const HomeWidgetSnapshot({
    required this.main,
    required this.upcoming,
    required this.iconKey,
    required this.photoKey,
  });

  final HomeWidgetEntry? main;
  final List<HomeWidgetEntry> upcoming;
  final String iconKey;
  final String? photoKey;

  String get upcomingJson =>
      jsonEncode(upcoming.map((e) => e.toJson()).toList());

  @override
  bool operator ==(Object other) =>
      other is HomeWidgetSnapshot &&
      other.main?.title == main?.title &&
      other.main?.isoDate == main?.isoDate &&
      other.upcomingJson == upcomingJson &&
      other.iconKey == iconKey &&
      other.photoKey == photoKey;

  @override
  int get hashCode =>
      Object.hash(main?.title, main?.isoDate, upcomingJson, iconKey, photoKey);
}

const int kHomeWidgetListSize = 4;
const int kHomeWidgetUpcomingPayloadMax = 6;

String formatIsoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

/// 한국어 받침 유무에 따라 올바른 조사(`와`/`과`)를 붙인다.
/// 예: `'민수'` → `'민수와'`, `'지훈'` → `'지훈과'`
String attachKoreanWaGwa(String raw) {
  final word = raw.trim();
  if (word.isEmpty) return '';
  final runes = word.runes.toList();
  if (runes.isEmpty) return word;
  final last = runes.last;
  // 한글 음절 (가 ~ 힣)
  if (last >= 0xAC00 && last <= 0xD7A3) {
    final hasBatchim = (last - 0xAC00) % 28 != 0;
    return hasBatchim ? '$word과' : '$word와';
  }
  // 숫자 끝자리 (0영/1일/3삼/6육/7칠/8팔 = 받침 있음, 2이/4사/5오/9구 = 받침 없음)
  if (last >= 0x30 && last <= 0x39) {
    const batchimDigits = {0x30, 0x31, 0x33, 0x36, 0x37, 0x38};
    return batchimDigits.contains(last) ? '$word과' : '$word와';
  }
  return '$word와';
}

/// 위젯 목표 날짜 + 요일 표기 (예: `2026-12-23` → `2026.12.23 (수)`)
String formatWidgetTargetDateWithWeekday(String isoDate) {
  final parsed = DateTime.tryParse(isoDate.trim());
  if (parsed == null) return isoDate.replaceAll('-', '.');
  const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
  final wd = weekdays[(parsed.weekday - 1).clamp(0, 6)];
  final y = parsed.year.toString().padLeft(4, '0');
  final m = parsed.month.toString().padLeft(2, '0');
  final d = parsed.day.toString().padLeft(2, '0');
  return '$y.$m.$d ($wd)';
}

/// 위젯에 실제로 표시할 아이콘 키를 결정한다.
/// 우선순위: 사용자 직접 지정 위젯 아이콘 → 고정 항목의 카테고리 아이콘 → 카테고리 기본 아이콘 → 기본 칩
String resolveEffectiveWidgetIconKey({
  String? userIconKey,
  String? itemIconKey,
  String? categoryKey,
}) {
  bool isUsableIcon(String? raw) {
    if (raw == null) return false;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.startsWith(HaruChipIconRegistry.filePrefix)) return true;
    if (HaruChipIconRegistry.isSafeRegistryKey(trimmed)) return true;
    // 경로 조작/미등록 에셋 키 시도가 아닌 일반 이모지(예: 💖, 🐻) 허용
    if (!HaruChipIconRegistry.isAssetKeyAttempt(trimmed)) return true;
    return false;
  }

  if (isUsableIcon(userIconKey)) {
    return userIconKey!.trim();
  }
  if (isUsableIcon(itemIconKey)) {
    final trimmed = itemIconKey!.trim();
    if (categoryKey != null && categoryKey.isNotEmpty) {
      return HaruChipIconRegistry.upgradeLegacyCategoryIcon(
        categoryKey,
        trimmed,
      );
    }
    return trimmed;
  }
  if (categoryKey != null && categoryKey.trim().isNotEmpty) {
    return HaruChipIconRegistry.defaultIconForCategoryKey(categoryKey.trim());
  }
  return HaruChipIconRegistry.defaultIconKey;
}

/// 위젯 헤더용 오늘 날짜 한국어 표기 (예: `12월 11일 금요일`)
String formatWidgetTodayLabel(DateTime now) {
  const weekdays = ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'];
  final wd = weekdays[(now.weekday - 1).clamp(0, 6)];
  return '${now.month}월 ${now.day}일 $wd';
}

/// 위젯 주간 범위 헤더 (예: `12월` 또는 `11월 - 12월`)
String formatWidgetWeekRangeLabel(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  // 일요일 시작 7일 주간 기준 (한국 캘린더 표준)
  final sundayOffset = today.weekday % 7;
  final start = today.subtract(Duration(days: sundayOffset));
  final end = start.add(const Duration(days: 6));
  if (start.month == end.month) {
    return '${start.year}년 ${start.month}월';
  }
  return '${start.month}월 - ${end.month}월';
}

/// 날짜 기준 D-Day 텍스트 계산 (카운트업/카운트다운 공용)
String computeWidgetDdayText({
  required DateTime targetDate,
  required DateTime now,
  required bool isCountUp,
  int? overrideCountUpDays,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(targetDate.year, targetDate.month, targetDate.day);
  if (isCountUp) {
    final days = overrideCountUpDays ?? (today.difference(target).inDays + 1);
    return '${days < 1 ? 1 : days}일';
  }
  final diff = target.difference(today).inDays;
  if (diff == 0) return 'D-day';
  return diff > 0 ? 'D-$diff' : 'D+${diff.abs()}';
}

/// 일정 목록 + 설정 → 기존 호환 위젯 스냅샷.
HomeWidgetSnapshot buildHomeWidgetSnapshot({
  required List<PlanItem> plans,
  required HomeWidgetSettings settings,
  required DateTime now,
}) {
  final upcomingPlans = upcomingDdayPlans(plans, now);

  PlanItem? chosen;
  if (settings.planId != null) {
    for (final p in plans) {
      if (p.id == settings.planId) {
        chosen = p;
        break;
      }
    }
  }
  chosen ??= upcomingPlans.isEmpty ? null : upcomingPlans.first;

  DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
  HomeWidgetEntry entry(PlanItem p) => HomeWidgetEntry(
        title: p.title.trim().isEmpty ? '이름 없는 일정' : p.title.trim(),
        date: dayOf(p.date),
      );

  return HomeWidgetSnapshot(
    main: chosen == null ? null : entry(chosen),
    upcoming: upcomingPlans.take(kHomeWidgetListSize).map(entry).toList(),
    iconKey: safeWidgetIconKey(settings.iconKey),
    photoKey: (settings.photoKey?.startsWith(HaruChipIconRegistry.filePrefix) ??
            false)
        ? settings.photoKey
        : null,
  );
}

String? _formatPlanTimeRange(PlanItem p) {
  if (p.isAllDay || p.deadlineTime == null) return null;
  String fmt(int h, int m) {
    final period = h < 12 ? '오전' : '오후';
    final hour12 = h % 12 == 0 ? 12 : h % 12;
    return '$period $hour12:${m.toString().padLeft(2, '0')}';
  }

  final start = fmt(p.deadlineTime!.hour, p.deadlineTime!.minute);
  if (p.endDeadlineTime == null) return start;
  final endHour = p.endDeadlineTime!.hour;
  final endMin = p.endDeadlineTime!.minute;
  final samePeriod = (p.deadlineTime!.hour < 12) == (endHour < 12);
  if (samePeriod) {
    final hour12 = endHour % 12 == 0 ? 12 : endHour % 12;
    return '$start~$hour12:${endMin.toString().padLeft(2, '0')}';
  }
  return '$start~${fmt(endHour, endMin)}';
}

/// 전체 활성 D-Day 목록 + 캘린더 일정 + 설정 → 네이티브 위젯 통합 페이로드 생성.
HomeWidgetSyncPayload buildHomeWidgetSyncPayload({
  required List<WidgetDdayItem> allDdays,
  required List<PlanItem> plans,
  required HomeWidgetSettings settings,
  required DateTime now,
  List<WidgetCalendarEventItem>? calendarEvents,
}) {
  final baseLegacySnapshot = buildHomeWidgetSnapshot(
    plans: plans,
    settings: settings,
    now: now,
  );

  final today = DateTime(now.year, now.month, now.day);
  final todayIso = formatIsoDate(today);

  // 다가오는 일정 (오늘 포함, 카운트업 제외, 날짜 오름차순 최대 6개)
  final upcomingItems = allDdays.where((item) {
    if (item.isCountUp) return false;
    final parsed = DateTime.tryParse(item.targetDateIso);
    if (parsed == null) return false;
    final d = DateTime(parsed.year, parsed.month, parsed.day);
    return !d.isBefore(today);
  }).toList()
    ..sort((a, b) {
      final c = a.targetDateIso.compareTo(b.targetDateIso);
      return c != 0 ? c : a.title.compareTo(b.title);
    });

  final baseStyle = settings.effectiveStyle;

  // 고정 D-Day 선택: 설정된 pinnedItemId/planId → 선택된 category_id → 다가오는 첫 일정 → 전체 첫 항목
  final preferredId = settings.planId ?? settings.themeConfig.pinnedItemId;
  WidgetDdayItem? pinnedItem;
  if (preferredId != null) {
    for (final item in allDdays) {
      if (item.id == preferredId) {
        pinnedItem = item;
        break;
      }
    }
    // 레거시 단일 ID(`couple:together`, `military:discharge`) 하위 호환 매핑
    if (pinnedItem == null && preferredId == 'couple:together') {
      for (final item in allDdays) {
        if (item.id.startsWith('couple:') && item.id.endsWith(':together')) {
          pinnedItem = item;
          break;
        }
      }
    }
    if (pinnedItem == null && preferredId == 'military:discharge') {
      for (final item in allDdays) {
        if (item.id.startsWith('military:') && item.id.endsWith(':discharge')) {
          pinnedItem = item;
          break;
        }
      }
    }
  }
  final targetCat =
      baseStyle.selectedCategoryId ?? settings.themeConfig.pinnedCategoryId;
  if (pinnedItem == null && targetCat != null && targetCat.isNotEmpty) {
    final catMatches = allDdays
        .where((item) => item.categoryId == targetCat)
        .toList();
    if (catMatches.isNotEmpty) {
      pinnedItem = catMatches.first;
    } else {
      for (final item in allDdays) {
        if (item.categoryKey == targetCat) {
          pinnedItem = item;
          break;
        }
      }
    }
  }
  pinnedItem ??= upcomingItems.isNotEmpty
      ? upcomingItems.first
      : (allDdays.isNotEmpty ? allDdays.first : null);

  final effectiveIconKey = resolveEffectiveWidgetIconKey(
    userIconKey: settings.iconKey,
    itemIconKey: pinnedItem?.iconKey,
    categoryKey: pinnedItem?.categoryKey,
  );
  final legacySnapshot = HomeWidgetSnapshot(
    main: baseLegacySnapshot.main,
    upcoming: baseLegacySnapshot.upcoming,
    iconKey: effectiveIconKey,
    photoKey: baseLegacySnapshot.photoKey,
  );

  final safePhotoKey =
      (settings.photoKey?.startsWith(HaruChipIconRegistry.filePrefix) ?? false)
          ? settings.photoKey
          : null;

  final resolvedPreset = safePhotoKey != null &&
          (baseStyle.themePreset == WidgetThemePresetKeys.photo ||
              settings.styleConfig == null)
      ? WidgetThemePresetKeys.photo
      : (baseStyle.themePreset == WidgetThemePresetKeys.photo &&
              safePhotoKey == null &&
              baseStyle.backgroundImagePath == null
          ? WidgetThemePresetKeys.white
          : baseStyle.themePreset);

  final resolvedCategoryBgHex =
      pinnedItem?.categoryBgColorHex ?? baseStyle.categoryBackgroundColorHex;
  final resolvedCategoryBorderHex =
      pinnedItem?.categoryBorderColorHex ?? baseStyle.categoryBorderColorHex;
  final resolvedCategoryAccentHex =
      pinnedItem?.categoryAccentTextColorHex ??
      baseStyle.categoryAccentTextColorHex;
  final resolvedCategoryBgPhoto =
      pinnedItem?.categoryBgPhotoKey ?? baseStyle.categoryBackgroundPhotoPath;

  final normalizedStyle = baseStyle.copyWith(
    themePreset: resolvedPreset,
    backgroundImagePath: safePhotoKey ?? baseStyle.backgroundImagePath,
    clearBackgroundImagePath:
        safePhotoKey == null && baseStyle.backgroundImagePath == null,
    categoryBackgroundColorHex: resolvedCategoryBgHex,
    clearCategoryBackgroundColorHex: resolvedCategoryBgHex == null,
    categoryBorderColorHex: resolvedCategoryBorderHex,
    clearCategoryBorderColorHex: resolvedCategoryBorderHex == null,
    categoryAccentTextColorHex: resolvedCategoryAccentHex,
    clearCategoryAccentTextColorHex: resolvedCategoryAccentHex == null,
    categoryBackgroundPhotoPath: resolvedCategoryBgPhoto,
    clearCategoryBackgroundPhotoPath: resolvedCategoryBgPhoto == null,
  );

  final normalizedTheme = settings.themeConfig.copyWith(
    pinnedItemId: pinnedItem?.id,
    clearPinnedItemId: pinnedItem == null,
    pinnedCategoryId: baseStyle.selectedCategoryId ??
        pinnedItem?.categoryId ??
        settings.themeConfig.pinnedCategoryId,
    backgroundImagePath: resolvedPreset == WidgetThemePresetKeys.categoryPhoto
        ? resolvedCategoryBgPhoto
        : (safePhotoKey ?? settings.themeConfig.backgroundImagePath),
    clearBackgroundImagePath: resolvedPreset == WidgetThemePresetKeys.categoryPhoto
        ? resolvedCategoryBgPhoto == null
        : (safePhotoKey == null && settings.themeConfig.backgroundImagePath == null),
    backgroundType: switch (resolvedPreset) {
      WidgetThemePresetKeys.photo => WidgetBackgroundTypes.photo,
      WidgetThemePresetKeys.glass => WidgetBackgroundTypes.glass,
      WidgetThemePresetKeys.categoryColor => WidgetBackgroundTypes.categoryColor,
      WidgetThemePresetKeys.categoryPhoto => WidgetBackgroundTypes.categoryPhoto,
      WidgetThemePresetKeys.customColor => WidgetBackgroundTypes.solid,
      _ => WidgetBackgroundTypes.solid,
    },
    backgroundColorHex: normalizedStyle.resolvedBackgroundColorHex(),
    textColorHex: normalizedStyle.resolvedTextColorHex(),
    borderColorHex: normalizedStyle.resolvedBorderColorHex(),
    opacity: normalizedStyle.opacity,
    textColorMode: normalizedStyle.textColorMode,
    customTextColorHex: normalizedStyle.customTextColorHex,
    myEventsOnly: normalizedStyle.myEventsOnly,
    customTitle: normalizedStyle.customTitle,
    clearCustomTitle: normalizedStyle.customTitle == null,
    showDate: normalizedStyle.showDate,
  );

  // 캘린더 위젯용 이벤트가 별도로 전달되지 않으면 plans에서 기본 파생
  final resolvedCalendarEvents = calendarEvents ??
      plans.map((p) {
        final start = DateTime(p.date.year, p.date.month, p.date.day);
        final end = p.endDate != null
            ? DateTime(p.endDate!.year, p.endDate!.month, p.endDate!.day)
            : null;
        final isShared =
            p.roomLinks.isNotEmpty || p.categoryKey == 'couple';
        return WidgetCalendarEventItem(
          id: p.id,
          title: p.title.trim().isEmpty ? '이름 없는 일정' : p.title.trim(),
          dateIso: formatIsoDate(start),
          endDateIso: end != null && end.isAfter(start)
              ? formatIsoDate(end)
              : null,
          timeLabel: _formatPlanTimeRange(p),
          isAllDay: p.isAllDay,
          categoryId: p.categoryInstanceId,
          categoryKey: p.categoryKey,
          accentColorHex: '#1E293B',
          isPersonal: !isShared,
        );
      }).toList();

  final updatedIso = now.toIso8601String();
  final pinnedPayload = WidgetPinnedPayload(
    item: pinnedItem,
    theme: normalizedTheme,
    customTitle: normalizedStyle.customTitle,
    updatedAtIso: updatedIso,
  );
  final upcomingPayload = WidgetUpcomingListPayload(
    todayLabel: formatWidgetTodayLabel(now),
    items: upcomingItems.take(kHomeWidgetUpcomingPayloadMax).toList(),
    theme: normalizedTheme.copyWith(widgetType: WidgetTypes.upcomingList),
    updatedAtIso: updatedIso,
  );
  final calendarPayload = WidgetCalendarPayload(
    todayIso: todayIso,
    todayLabel: formatWidgetTodayLabel(now),
    monthLabel: '${now.year}년 ${now.month}월',
    weekRangeLabel: formatWidgetWeekRangeLabel(now),
    myEventsOnly: normalizedStyle.myEventsOnly,
    events: resolvedCalendarEvents,
    style: normalizedStyle,
    updatedAtIso: updatedIso,
  );

  // 크기별·인스턴스별 독립 스타일/고정 항목 페이로드 생성
  ({WidgetStyleConfig style, WidgetPinnedPayload pinned}) resolveSlotBundle(
    WidgetSlotConfig slot,
  ) {
    final slotBaseStyle = slot.styleConfig;
    final slotPreferredId = slot.planId;
    WidgetDdayItem? slotItem;
    if (slotPreferredId != null) {
      for (final item in allDdays) {
        if (item.id == slotPreferredId) {
          slotItem = item;
          break;
        }
      }
    }
    final slotTargetCat = slotBaseStyle.selectedCategoryId;
    if (slotItem == null && slotTargetCat != null && slotTargetCat.isNotEmpty) {
      final catMatches =
          allDdays.where((e) => e.categoryId == slotTargetCat).toList();
      if (catMatches.isNotEmpty) {
        slotItem = catMatches.first;
      } else {
        for (final item in allDdays) {
          if (item.categoryKey == slotTargetCat) {
            slotItem = item;
            break;
          }
        }
      }
    }
    slotItem ??= upcomingItems.isNotEmpty
        ? upcomingItems.first
        : (allDdays.isNotEmpty ? allDdays.first : null);

    final slotSafePhoto =
        (slot.photoKey?.startsWith(HaruChipIconRegistry.filePrefix) ?? false)
            ? slot.photoKey
            : null;
    final slotPreset = slotBaseStyle.themePreset == WidgetThemePresetKeys.photo &&
            slotSafePhoto == null &&
            slotBaseStyle.backgroundImagePath == null
        ? WidgetThemePresetKeys.white
        : slotBaseStyle.themePreset;

    final slotCatBgHex =
        slotItem?.categoryBgColorHex ?? slotBaseStyle.categoryBackgroundColorHex;
    final slotCatBorderHex =
        slotItem?.categoryBorderColorHex ?? slotBaseStyle.categoryBorderColorHex;
    final slotCatAccentHex = slotItem?.categoryAccentTextColorHex ??
        slotBaseStyle.categoryAccentTextColorHex;
    final slotCatPhoto = slotItem?.categoryBgPhotoKey ??
        slotBaseStyle.categoryBackgroundPhotoPath;

    final slotStyle = slotBaseStyle.copyWith(
      themePreset: slotPreset,
      backgroundImagePath: slotSafePhoto ?? slotBaseStyle.backgroundImagePath,
      clearBackgroundImagePath:
          slotSafePhoto == null && slotBaseStyle.backgroundImagePath == null,
      categoryBackgroundColorHex: slotCatBgHex,
      clearCategoryBackgroundColorHex: slotCatBgHex == null,
      categoryBorderColorHex: slotCatBorderHex,
      clearCategoryBorderColorHex: slotCatBorderHex == null,
      categoryAccentTextColorHex: slotCatAccentHex,
      clearCategoryAccentTextColorHex: slotCatAccentHex == null,
      categoryBackgroundPhotoPath: slotCatPhoto,
      clearCategoryBackgroundPhotoPath: slotCatPhoto == null,
    );
    final slotTheme = slotStyle.toThemeConfig(
      pinnedItemId: slotItem?.id,
      pinnedCategoryId: slotStyle.selectedCategoryId ?? slotItem?.categoryId,
    );
    return (
      style: slotStyle,
      pinned: WidgetPinnedPayload(
        item: slotItem,
        theme: slotTheme,
        customTitle: slotStyle.customTitle,
        updatedAtIso: updatedIso,
      ),
    );
  }

  final perSizeStyles = <String, WidgetStyleConfig>{};
  final perSizePinned = <String, WidgetPinnedPayload>{};
  for (final entry in settings.sizeConfigs.entries) {
    final normKey = WidgetSizeKeys.normalize(entry.key);
    final bundle = resolveSlotBundle(entry.value);
    perSizeStyles[normKey] = bundle.style;
    perSizePinned[normKey] = bundle.pinned;
  }

  final perInstanceStyles = <String, WidgetStyleConfig>{};
  final perInstancePinned = <String, WidgetPinnedPayload>{};
  for (final entry in settings.instanceConfigs.entries) {
    final key = entry.key.trim();
    if (key.isEmpty) continue;
    final bundle = resolveSlotBundle(entry.value);
    perInstanceStyles[key] = bundle.style;
    perInstancePinned[key] = bundle.pinned;
  }

  return HomeWidgetSyncPayload(
    pinnedPayload: pinnedPayload,
    upcomingPayload: upcomingPayload,
    allDdays: allDdays,
    legacySnapshot: legacySnapshot,
    themeConfig: normalizedTheme,
    calendarPayload: calendarPayload,
    styleConfig: normalizedStyle,
    perSizeStyles: perSizeStyles,
    perSizePinnedPayloads: perSizePinned,
    perInstanceStyles: perInstanceStyles,
    perInstancePinnedPayloads: perInstancePinned,
  );
}

/// 위젯에 올릴 수 있는 D-Day: 오늘 이후(오늘 포함) 날짜순.
List<PlanItem> upcomingDdayPlans(List<PlanItem> plans, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
  return plans
      .where((p) =>
          p.displayMode != DdayDisplayMode.daysCount &&
          !dayOf(p.date).isBefore(today))
      .toList()
    ..sort((a, b) {
      final c = dayOf(a.date).compareTo(dayOf(b.date));
      return c != 0 ? c : a.title.compareTo(b.title);
    });
}

/// 위젯 아이콘 키 정리 — 레지스트리에 있는 키나 `file:` 사진만 허용, 나머지는 기본 칩.
String safeWidgetIconKey(String? raw) {
  if (raw == null || raw.isEmpty) return HaruChipIconRegistry.defaultIconKey;
  if (raw.startsWith(HaruChipIconRegistry.filePrefix)) return raw;
  return HaruChipIconRegistry.isSafeRegistryKey(raw)
      ? raw
      : HaruChipIconRegistry.defaultIconKey;
}

/// 미리보기·대체 표시용 라벨 (네이티브 위젯은 날짜로 직접 계산)
String homeWidgetLabel(HomeWidgetEntry? e, {DateTime? now}) {
  if (e == null) return '';
  if (now == null) return dDayLabel(e.date);
  final diff = e.date.difference(DateTime(now.year, now.month, now.day)).inDays;
  return diff == 0 ? 'D-day' : (diff > 0 ? 'D-$diff' : 'D+${diff.abs()}');
}
