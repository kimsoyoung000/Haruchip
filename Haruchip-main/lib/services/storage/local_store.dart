import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 앱 재시작 후에도 남아야 하는 로컬 데이터 저장소.
///
/// 카테고리/일정/휴지통 상태를
/// 기기 로컬에 JSON 문자열로 보관한다. 읽기는 동기(앱 시작 시 한 번 로드한
/// 캐시), 쓰기는 비동기 fire-and-forget이다 — Riverpod Notifier의 `build()`
/// 가 동기라서 이 형태가 가장 단순하다.
///
/// 토큰·시크릿은 여기 저장하지 않는다(§9-7 — flutter_secure_storage 대상).
abstract class LocalStore {
  String? readString(String key);
  Future<void> writeString(String key, String value);
  Future<void> remove(String key);
}

/// 테스트 및 [localStoreProvider] 기본값 — 프로세스 메모리에만 보관한다.
class InMemoryLocalStore implements LocalStore {
  InMemoryLocalStore([Map<String, String>? initial]) : _data = {...?initial};

  final Map<String, String> _data;

  @override
  String? readString(String key) => _data[key];

  @override
  Future<void> writeString(String key, String value) async {
    _data[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _data.remove(key);
  }
}

/// 실제 앱에서 쓰는 `shared_preferences` 기반 구현. `main()`에서
/// [SharedPreferences.getInstance]로 미리 로드한 인스턴스를 받는다.
class SharedPrefsLocalStore implements LocalStore {
  SharedPrefsLocalStore(this._prefs);

  final SharedPreferences _prefs;

  @override
  String? readString(String key) => _prefs.getString(key);

  @override
  Future<void> writeString(String key, String value) =>
      _prefs.setString(key, value);

  @override
  Future<void> remove(String key) => _prefs.remove(key);
}

/// 기본값은 메모리 저장소 — 기존 테스트처럼 override 없이 만든
/// `ProviderScope`에서도 그대로 동작한다. 앱은 `main()`에서
/// [SharedPrefsLocalStore]로 override 한다.
final localStoreProvider = Provider<LocalStore>((ref) => InMemoryLocalStore());

/// 저장 키 — 스키마가 바뀌면 버전 접미사를 올린다.
abstract final class LocalStoreKeys {
  static const categories = 'haruchip.categories.v1';
  static const plans = 'haruchip.plans.v1';
  static const trash = 'haruchip.trash.v1';
  static const couple = 'haruchip.couple.v1';
  static const calendarDisplaySettings = 'haruchip.calendarDisplaySettings.v1';
  static const appFontSettings = 'haruchip.appFontSettings.v1';

  // 기기 로컬 전용 확장 키 (서버 API 스키마 변경 없이 category_id / roomId 단위 영속화)
  static const travelTripsIndex = 'haruchip.travel.trips.index.v1';
  static const travelTripsPrefix = 'haruchip.travel.trips.v1';
  static const travelInterPlans = 'haruchip.travel.interPlans.v1';

  static const hobbyItemsIndex = 'haruchip.hobby.items.index.v1';
  static const hobbyItemsPrefix = 'haruchip.hobby.items.v1';
  static const hobbySchedulesIndex = 'haruchip.hobby.schedules.index.v1';
  static const hobbySchedulesPrefix = 'haruchip.hobby.schedules.v1';

  static const weddingItems = 'haruchip.wedding.items.v1';
  static const weddingBudgetItems = 'haruchip.wedding.budgetItems.v1';
  static const weddingTargetBudget = 'haruchip.wedding.target_budget.v1';
  static const weddingExtras = 'haruchip.wedding.extras.v1';
  static const militaryService = 'haruchip.military.service.v2';
  static const y2kDiaryPrefix = 'haruchip.couple.y2kDiary.v1';

  static const groupItemsIndex = 'haruchip.group.items.index.v1';
  static const groupItemsPrefix = 'haruchip.group.items.v1';
  static const groupSchedulesIndex = 'haruchip.group.schedules.index.v1';
  static const groupSchedulesPrefix = 'haruchip.group.schedules.v1';

  static const customTagsIndex = 'haruchip.categories.customTags.index.v1';
  static const customTagsPrefix = 'haruchip.categories.customTags.v1';
  static const dashboardViewMode = 'haruchip.dashboard.viewMode.v1';
  static const calendarIntegration = 'haruchip.calendar.integration.v1';
  static const notifications = 'haruchip.notifications.v1';

  static const roomExtrasPrefix = 'haruchip.room.extras.v1';
  static const localScheduleRooms = 'haruchip.scheduleRooms.local.v1';
  static const planRoomMirrorIds = 'haruchip.room.planMirrorIds.v1';
  static const partnerSharedQueue = 'haruchip.partner.sharedSyncQueue.v1';

  static String travelTripsForCategory(String bucket) =>
      '$travelTripsPrefix.$bucket';
  static String hobbyItemsForCategory(String bucket) =>
      '$hobbyItemsPrefix.$bucket';
  static String hobbySchedulesForHobby(String hobbyId) =>
      '$hobbySchedulesPrefix.$hobbyId';
  static String weddingItemsForCategory(String categoryId) =>
      '$weddingItems.$categoryId';
  static String weddingBudgetItemsForCategory(String categoryId) =>
      '$weddingBudgetItems.$categoryId';
  static String weddingTargetBudgetForCategory(String categoryId) =>
      '$weddingTargetBudget.$categoryId';
  static String weddingExtrasForCategory(String categoryId) =>
      '$weddingExtras.$categoryId';
  static String coupleForCategory(String categoryId) => '$couple.$categoryId';
  static String y2kDiaryForCategory(String bucket) =>
      '$y2kDiaryPrefix.$bucket';
  static String militaryServiceForCategory(String categoryId) =>
      '$militaryService.$categoryId';
  static String groupItemsForCategory(String bucket) =>
      '$groupItemsPrefix.$bucket';
  static String groupSchedulesForGroup(String groupId) =>
      '$groupSchedulesPrefix.$groupId';
  static String customTagsForCategory(String bucket) =>
      '$customTagsPrefix.$bucket';
  static String roomExtrasForRoom(String roomId) => '$roomExtrasPrefix.$roomId';

  /// 특정 `categoryId`에 귀속된 도메인별 로컬 저장 버킷 키 전체 목록
  static List<String> allCategoryScopedKeys(String categoryId) => [
        travelTripsForCategory(categoryId),
        hobbyItemsForCategory(categoryId),
        weddingItemsForCategory(categoryId),
        weddingBudgetItemsForCategory(categoryId),
        weddingTargetBudgetForCategory(categoryId),
        weddingExtrasForCategory(categoryId),
        coupleForCategory(categoryId),
        y2kDiaryForCategory(categoryId),
        militaryServiceForCategory(categoryId),
        groupItemsForCategory(categoryId),
        customTagsForCategory(categoryId),
      ];

  /// 계정에 붙여 보관(동기화)하는 모든 키.
  static const all = [
    categories,
    plans,
    trash,
    couple,
    calendarDisplaySettings,
    appFontSettings,
  ];
}

/// [key]에 저장된 JSON 배열을 [fromJson]으로 복원한다. 저장된 값이 없으면
/// null(= 첫 실행, 호출부가 기본값을 쓴다). 손상된 항목은 건너뛰고, 배열
/// 자체가 깨졌으면 null을 돌려 기본값으로 시작한다 — 앱이 죽는 것보다 낫다.
List<T>? readJsonList<T>(
  LocalStore store,
  String key,
  T Function(Map<String, dynamic>) fromJson,
) {
  final raw = store.readString(key);
  if (raw == null) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return null;
    final result = <T>[];
    for (final e in decoded) {
      if (e is! Map) continue;
      try {
        result.add(fromJson(Map<String, dynamic>.from(e)));
      } catch (err) {
        developer.log('skip corrupt entry in $key: $err', name: 'Haruchip.LocalStore');
      }
    }
    return result;
  } catch (err) {
    developer.log('corrupt list in $key: $err', name: 'Haruchip.LocalStore');
    return null;
  }
}

Object? _sanitizeJsonValue(Object? value) {
  if (value == null || value is bool || value is String || value is int) {
    return value;
  }
  if (value is double) {
    return value.isFinite ? value : null;
  }
  if (value is DateTime) {
    return value.toIso8601String();
  }
  if (value is Map) {
    return <String, Object?>{
      for (final entry in value.entries)
        entry.key.toString(): _sanitizeJsonValue(entry.value),
    };
  }
  if (value is Iterable) {
    return value.map(_sanitizeJsonValue).toList();
  }
  try {
    return _sanitizeJsonValue((value as dynamic).toJson());
  } catch (_) {
    return value.toString();
  }
}

/// [items]를 JSON 배열로 [key]에 저장한다. metadata 안에 DateTime·비유한 수(Infinity/NaN) 등
/// JSON 비호환 값이 섞여 있어도 안전하게 변환해 저장이 실패하지 않게 한다.
Future<void> writeJsonList<T>(
  LocalStore store,
  String key,
  List<T> items,
  Map<String, dynamic> Function(T) toJson,
) async {
  try {
    final sanitized = [
      for (final item in items) _sanitizeJsonValue(toJson(item)),
    ];
    final encoded = jsonEncode(sanitized);
    await store.writeString(key, encoded);
  } catch (err) {
    developer.log('writeJsonList failed for $key: $err', name: 'Haruchip.LocalStore');
  }
}
