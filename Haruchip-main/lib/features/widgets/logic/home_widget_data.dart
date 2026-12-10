import 'dart:convert';

import '../../../core/icons/haruchip_icon_registry.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';

/// 홈 화면 위젯 꾸미기 설정 (이 기기에만 저장 — 사진 경로는 기기마다 다르므로 서버 동기화 안 함).
class HomeWidgetSettings {
  const HomeWidgetSettings({this.planId, this.iconKey, this.photoKey});

  /// 위젯에 보여줄 D-Day 일정 ID. null 이면 "가장 가까운 다가오는 D-Day" 자동.
  final String? planId;

  /// 아이콘: 하루칩 아이콘 레지스트리 키(`simple_heart` 등) 또는 사진(`file:<샌드박스 경로>`). null 이면 기본 칩.
  final String? iconKey;

  /// 2x2 위젯 배경 사진 (`file:<샌드박스 경로>`). null 이면 파스텔 배경.
  final String? photoKey;

  HomeWidgetSettings copyWith({
    String? planId,
    String? iconKey,
    String? photoKey,
    bool clearPlan = false,
    bool clearIcon = false,
    bool clearPhoto = false,
  }) =>
      HomeWidgetSettings(
        planId: clearPlan ? null : (planId ?? this.planId),
        iconKey: clearIcon ? null : (iconKey ?? this.iconKey),
        photoKey: clearPhoto ? null : (photoKey ?? this.photoKey),
      );

  Map<String, dynamic> toJson() => {
        if (planId != null) 'planId': planId,
        if (iconKey != null) 'iconKey': iconKey,
        if (photoKey != null) 'photoKey': photoKey,
      };

  static HomeWidgetSettings fromJsonString(String? raw) {
    if (raw == null) return const HomeWidgetSettings();
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return const HomeWidgetSettings();
      String? s(Object? v) => v is String && v.isNotEmpty ? v : null;
      return HomeWidgetSettings(planId: s(m['planId']), iconKey: s(m['iconKey']), photoKey: s(m['photoKey']));
    } catch (_) {
      return const HomeWidgetSettings();
    }
  }

  @override
  bool operator ==(Object other) =>
      other is HomeWidgetSettings && other.planId == planId && other.iconKey == iconKey && other.photoKey == photoKey;

  @override
  int get hashCode => Object.hash(planId, iconKey, photoKey);
}

/// 위젯 한 줄 (4x2 목록용)
class HomeWidgetEntry {
  const HomeWidgetEntry({required this.title, required this.date});
  final String title;
  final DateTime date;

  /// 네이티브 위젯이 날짜가 바뀌면 직접 D-Day 를 다시 계산하도록 날짜만 넘긴다.
  String get isoDate =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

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

  String get upcomingJson => jsonEncode(upcoming.map((e) => e.toJson()).toList());

  @override
  bool operator ==(Object other) =>
      other is HomeWidgetSnapshot &&
      other.main?.title == main?.title &&
      other.main?.isoDate == main?.isoDate &&
      other.upcomingJson == upcomingJson &&
      other.iconKey == iconKey &&
      other.photoKey == photoKey;

  @override
  int get hashCode => Object.hash(main?.title, main?.isoDate, upcomingJson, iconKey, photoKey);
}

const int kHomeWidgetListSize = 4;

/// 일정 목록 + 설정 → 위젯 내용.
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
  HomeWidgetEntry entry(PlanItem p) =>
      HomeWidgetEntry(title: p.title.trim().isEmpty ? '이름 없는 일정' : p.title.trim(), date: dayOf(p.date));

  return HomeWidgetSnapshot(
    main: chosen == null ? null : entry(chosen),
    upcoming: upcomingPlans.take(kHomeWidgetListSize).map(entry).toList(),
    iconKey: safeWidgetIconKey(settings.iconKey),
    photoKey: (settings.photoKey?.startsWith(HaruChipIconRegistry.filePrefix) ?? false) ? settings.photoKey : null,
  );
}

/// 위젯에 올릴 수 있는 D-Day: 오늘 이후(오늘 포함) 날짜순. 미리보기 화면과 같은 기준으로
/// "N일째"(카운트업) 항목은 뺀다.
List<PlanItem> upcomingDdayPlans(List<PlanItem> plans, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
  return plans
      .where((p) => p.displayMode != DdayDisplayMode.daysCount && !dayOf(p.date).isBefore(today))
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
  return HaruChipIconRegistry.isSafeRegistryKey(raw) ? raw : HaruChipIconRegistry.defaultIconKey;
}

/// 미리보기·대체 표시용 라벨 (네이티브 위젯은 날짜로 직접 계산)
/// [now] 를 주면 그 날짜 기준(테스트용), 없으면 오늘 기준.
String homeWidgetLabel(HomeWidgetEntry? e, {DateTime? now}) {
  if (e == null) return '';
  if (now == null) return dDayLabel(e.date);
  final diff = e.date.difference(DateTime(now.year, now.month, now.day)).inDays;
  return diff == 0 ? 'D-day' : (diff > 0 ? 'D-$diff' : 'D+${diff.abs()}');
}
