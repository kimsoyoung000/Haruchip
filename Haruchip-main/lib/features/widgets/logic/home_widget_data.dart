import 'dart:convert';

import '../../../core/icons/haruchip_icon_registry.dart';
import '../../../core/models/widget_config_model.dart';
import '../../../core/services/home_widget_sync_service.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';

/// 홈 화면 위젯 꾸미기 설정 (이 기기에만 저장 — 사진 경로는 기기마다 다르므로 서버 동기화 안 함).
class HomeWidgetSettings {
  const HomeWidgetSettings({
    this.planId,
    this.iconKey,
    this.photoKey,
    this.themeConfig = WidgetThemeConfig.defaultConfig,
  });

  /// 위젯에 보여줄 D-Day 항목 ID (PlanItem ID 또는 `couple:together`, `military:discharge` 등).
  /// null 이면 "가장 가까운 다가오는 D-Day" 자동.
  final String? planId;

  /// 아이콘: 하루칩 아이콘 레지스트리 키(`simple_heart` 등) 또는 사진(`file:<샌드박스 경로>`). null 이면 기본 칩.
  final String? iconKey;

  /// 배경 사진 (`file:<샌드박스 경로>`). null 이면 선택된 테마 단색/에셋 배경.
  final String? photoKey;

  /// 확장형 위젯 테마 설정 (무료/유료 테마, 색상, 폰트, 날짜 표시 여부 등)
  final WidgetThemeConfig themeConfig;

  HomeWidgetSettings copyWith({
    String? planId,
    String? iconKey,
    String? photoKey,
    WidgetThemeConfig? themeConfig,
    bool clearPlan = false,
    bool clearIcon = false,
    bool clearPhoto = false,
  }) =>
      HomeWidgetSettings(
        planId: clearPlan ? null : (planId ?? this.planId),
        iconKey: clearIcon ? null : (iconKey ?? this.iconKey),
        photoKey: clearPhoto ? null : (photoKey ?? this.photoKey),
        themeConfig: themeConfig ?? this.themeConfig,
      );

  Map<String, dynamic> toJson() => {
        if (planId != null) 'planId': planId,
        if (iconKey != null) 'iconKey': iconKey,
        if (photoKey != null) 'photoKey': photoKey,
        if (themeConfig != WidgetThemeConfig.defaultConfig)
          'themeConfig': themeConfig.toJson(),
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
      return HomeWidgetSettings(
        planId: s(m['planId']),
        iconKey: s(m['iconKey']),
        photoKey: s(m['photoKey']),
        themeConfig: theme,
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
      other.themeConfig == themeConfig;

  @override
  int get hashCode => Object.hash(planId, iconKey, photoKey, themeConfig);
}

/// 위젯 한 줄 (4x2 목록용, 기존 호환 모델)
class HomeWidgetEntry {
  const HomeWidgetEntry({required this.title, required this.date});
  final String title;
  final DateTime date;

  /// 네이티브 위젯이 날짜가 바뀌면 직접 D-Day 를 다시 계산하도록 날짜만 넘긴다.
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

  /// 2x2 대표 D-Day (없으면 null → "등록된 D-Day가 없어요")
  final HomeWidgetEntry? main;

  /// 4x2 목록 — 다가오는 D-Day 최대 4개
  final List<HomeWidgetEntry> upcoming;

  /// 레지스트리 키 또는 `file:` 사진 (안전 검증된 값만)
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

/// 위젯 헤더용 오늘 날짜 한국어 표기 (예: `12월 11일 금요일`)
String formatWidgetTodayLabel(DateTime now) {
  const weekdays = ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'];
  final wd = weekdays[(now.weekday - 1).clamp(0, 6)];
  return '${now.month}월 ${now.day}일 $wd';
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
///
/// - 대표 D-Day: 설정에서 고른 일정(아직 있으면) → 없으면 오늘 이후 가장 가까운 일정
/// - 목록: 오늘 이후(오늘 포함) 일정을 날짜순으로 최대 4개
/// - 아이콘 키는 레지스트리 화이트리스트 / `file:` 사진만 통과 (그 외는 기본 칩)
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

/// 전체 활성 D-Day 목록 + 설정 → 네이티브 위젯 통합 페이로드 생성.
HomeWidgetSyncPayload buildHomeWidgetSyncPayload({
  required List<WidgetDdayItem> allDdays,
  required List<PlanItem> plans,
  required HomeWidgetSettings settings,
  required DateTime now,
}) {
  final legacySnapshot = buildHomeWidgetSnapshot(
    plans: plans,
    settings: settings,
    now: now,
  );

  final today = DateTime(now.year, now.month, now.day);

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

  // 고정 D-Day 선택: 설정된 pinnedItemId/planId → 다가오는 첫 일정 → 전체 첫 항목
  final preferredId = settings.planId ?? settings.themeConfig.pinnedItemId;
  WidgetDdayItem? pinnedItem;
  if (preferredId != null) {
    for (final item in allDdays) {
      if (item.id == preferredId) {
        pinnedItem = item;
        break;
      }
    }
  }
  if (pinnedItem == null && settings.themeConfig.pinnedCategoryId != null) {
    final targetCat = settings.themeConfig.pinnedCategoryId;
    for (final item in allDdays) {
      if (item.categoryId == targetCat || item.categoryKey == targetCat) {
        pinnedItem = item;
        break;
      }
    }
  }
  pinnedItem ??= upcomingItems.isNotEmpty
      ? upcomingItems.first
      : (allDdays.isNotEmpty ? allDdays.first : null);

  final safePhotoKey =
      (settings.photoKey?.startsWith(HaruChipIconRegistry.filePrefix) ?? false)
          ? settings.photoKey
          : null;

  final normalizedTheme = settings.themeConfig.copyWith(
    pinnedItemId: pinnedItem?.id,
    clearPinnedItemId: pinnedItem == null,
    pinnedCategoryId: pinnedItem?.categoryId ?? settings.themeConfig.pinnedCategoryId,
    backgroundImagePath: safePhotoKey ?? settings.themeConfig.backgroundImagePath,
    clearBackgroundImagePath:
        safePhotoKey == null && settings.themeConfig.backgroundImagePath == null,
    backgroundType: safePhotoKey != null
        ? WidgetBackgroundTypes.photo
        : (settings.themeConfig.backgroundType == WidgetBackgroundTypes.photo &&
                settings.themeConfig.backgroundImagePath == null
            ? WidgetBackgroundTypes.solid
            : settings.themeConfig.backgroundType),
  );

  final updatedIso = now.toIso8601String();
  final pinnedPayload = WidgetPinnedPayload(
    item: pinnedItem,
    theme: normalizedTheme,
    updatedAtIso: updatedIso,
  );
  final upcomingPayload = WidgetUpcomingListPayload(
    todayLabel: formatWidgetTodayLabel(now),
    items: upcomingItems.take(kHomeWidgetUpcomingPayloadMax).toList(),
    theme: normalizedTheme.copyWith(widgetType: WidgetTypes.upcomingList),
    updatedAtIso: updatedIso,
  );

  return HomeWidgetSyncPayload(
    pinnedPayload: pinnedPayload,
    upcomingPayload: upcomingPayload,
    allDdays: allDdays,
    legacySnapshot: legacySnapshot,
    themeConfig: normalizedTheme,
  );
}

/// 위젯에 올릴 수 있는 D-Day: 오늘 이후(오늘 포함) 날짜순. 미리보기 화면과 같은 기준으로
/// "N일째"(카운트업) 항목은 뺀다.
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
/// [now] 를 주면 그 날짜 기준(테스트용), 없으면 오늘 기준.
String homeWidgetLabel(HomeWidgetEntry? e, {DateTime? now}) {
  if (e == null) return '';
  if (now == null) return dDayLabel(e.date);
  final diff = e.date.difference(DateTime(now.year, now.month, now.day)).inDays;
  return diff == 0 ? 'D-day' : (diff > 0 ? 'D-$diff' : 'D+${diff.abs()}');
}
