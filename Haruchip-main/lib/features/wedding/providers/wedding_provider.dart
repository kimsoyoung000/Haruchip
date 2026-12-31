import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/storage/local_store.dart';
import '../../categories/providers/category_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../data/wedding_standard_items.dart';
import '../logic/wedding_scheduler_engine.dart';
import '../models/wedding_item.dart';

/// 저장된 결혼 준비 JSON 페이로드(`{ weddingDate, items }`) 안전 복원.
///
/// - 저장 키가 아예 없으면 `null` 반환 (최초 실행 판별용)
/// - JSON이 손상되었거나 형식이 다르면 크래시 없이 빈 항목 리스트로 폴백
({DateTime? weddingDate, List<WeddingItem> items})? _readWeddingPayload(
  LocalStore store,
  String key,
) {
  final raw = store.readString(key);
  if (raw == null) return null;
  if (raw.trim().isEmpty) {
    return (weddingDate: null, items: const <WeddingItem>[]);
  }
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      final rawDate = decoded['weddingDate'];
      final parsedDate =
          rawDate is String && rawDate.isNotEmpty ? DateTime.tryParse(rawDate) : null;
      final rawItems = decoded['items'];
      final items = <WeddingItem>[];
      if (rawItems is List) {
        for (final entry in rawItems) {
          if (entry is! Map) continue;
          try {
            items.add(WeddingItem.fromJson(Map<String, dynamic>.from(entry)));
          } catch (e) {
            developer.log(
              'skip corrupt wedding item in $key: $e',
              name: 'Haruchip.WeddingStore',
            );
          }
        }
      }
      items.sort(compareWeddingItemsByCloseness);
      return (weddingDate: parsedDate, items: items);
    }
    if (decoded is List) {
      final items = <WeddingItem>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        try {
          items.add(WeddingItem.fromJson(Map<String, dynamic>.from(entry)));
        } catch (_) {}
      }
      items.sort(compareWeddingItemsByCloseness);
      return (weddingDate: null, items: items);
    }
  } catch (e) {
    developer.log(
      'corrupt wedding payload in $key: $e',
      name: 'Haruchip.WeddingStore',
    );
  }
  return (weddingDate: null, items: const <WeddingItem>[]);
}

void _writeWeddingPayload(
  LocalStore store,
  String key, {
  required DateTime? weddingDate,
  required List<WeddingItem> items,
}) {
  try {
    final encoded = jsonEncode({
      if (weddingDate != null) 'weddingDate': weddingDate.toIso8601String(),
      'items': items.map((i) => i.toJson()).toList(),
    });
    store.writeString(key, encoded);
  } catch (e) {
    developer.log(
      'failed to persist wedding payload in $key: $e',
      name: 'Haruchip.WeddingStore',
    );
  }
}

/// 초기에 메인 화면에 간결하게 노출할 스타터 핵심 마일스톤 5개
List<WeddingItem> createStarterWeddingItems() {
  final all = createDefaultWeddingMasterItems();
  const starterIds = {
    'wedding-std-1', // 양가 부모님 인사드리기 (신부 쪽)
    'wedding-std-5', // 본식 웨딩홀 계약
    'wedding-std-10', // 드레스샵 계약
    'wedding-std-27', // 스튜디오 촬영 진행
    'wedding-std-57', // 본식(결혼식) 당일
  };
  return all.where((i) => starterIds.contains(i.id)).toList();
}

/// 결혼 준비 전용 상태 및 개별 항목 관리 Notifier (`localStoreProvider` 영속화)
class WeddingNotifier extends Notifier<List<WeddingItem>> {
  DateTime? _weddingDate;

  DateTime? get weddingDate => _weddingDate;

  @override
  List<WeddingItem> build() {
    final store = ref.watch(localStoreProvider);
    listenSelf((_, next) {
      _writeWeddingPayload(
        store,
        LocalStoreKeys.weddingItems,
        weddingDate: _weddingDate,
        items: next,
      );
    });

    final restored = _readWeddingPayload(store, LocalStoreKeys.weddingItems);
    if (restored != null) {
      _weddingDate = restored.weddingDate;
      return restored.items;
    }

    // 57개 항목이 한꺼번에 펼쳐지지 않도록 스타터 5개 핵심 일정으로 시작
    _weddingDate = null;
    final list = createStarterWeddingItems();
    list.sort(compareWeddingItemsByCloseness);
    return list;
  }

  void setWeddingDate(DateTime date) {
    _weddingDate = date;
    final store = ref.read(localStoreProvider);
    _writeWeddingPayload(
      store,
      LocalStoreKeys.weddingItems,
      weddingDate: _weddingDate,
      items: state,
    );
  }

  /// 템플릿 매니저로부터 선택된 템플릿 ID 목록과 신규 추가 항목들을 일괄 동기화
  void syncSelectedTemplates(
    Set<String> selectedTemplateIds,
    List<WeddingItem> newCustomItems,
  ) {
    final allMasters = createDefaultWeddingMasterItems();
    final existingMap = {for (final item in state) item.id: item};
    final planNotifier = ref.read(planListProvider.notifier);

    // 1. 기존 항목 중 선택 해제된 항목 삭제 (캘린더 동기화 연쇄 해제)
    for (final existing in state) {
      if (!selectedTemplateIds.contains(existing.id) &&
          !existing.id.startsWith('wedding-custom-')) {
        if (existing.syncedPlanId != null) {
          planNotifier.removeItem(existing.syncedPlanId!);
        }
      }
    }

    final newList = <WeddingItem>[];

    // 2. 선택된 마스터 템플릿 추가 또는 기존 수정 내역 보존
    for (final master in allMasters) {
      if (selectedTemplateIds.contains(master.id)) {
        if (existingMap.containsKey(master.id)) {
          newList.add(existingMap[master.id]!);
        } else {
          newList.add(master);
        }
      }
    }

    // 3. 기존 커스텀 항목 유지
    for (final existing in state) {
      if (existing.id.startsWith('wedding-custom-')) {
        newList.add(existing);
      }
    }

    // 4. 새 커스텀 항목 추가
    for (final custom in newCustomItems) {
      newList.add(custom);
    }

    newList.sort(compareWeddingItemsByCloseness);
    state = newList;
  }

  /// 스마트 역산 스케줄러 실행 및 메인 캘린더 연쇄 동기화
  String? _resolvePrimaryWeddingCategoryId() {
    final cats = ref.read(categoryListProvider);
    final active = cats
        .where((c) => !c.isDeleted && c.categoryKey == 'wedding')
        .firstOrNull;
    if (active != null) return active.id;
    return cats.where((c) => c.categoryKey == 'wedding').firstOrNull?.id;
  }

  void applySmartSchedule({
    required DateTime weddingDate,
    required Set<AvailableTimeSlot> availableSlots,
  }) {
    _weddingDate = weddingDate;

    final itemsToSchedule =
        state.isEmpty ? createDefaultWeddingMasterItems() : state;

    const engine = WeddingSchedulerEngine();
    final scheduled = engine.scheduleItems(
      weddingDate: weddingDate,
      items: itemsToSchedule,
      availableSlots: availableSlots,
    );

    final planNotifier = ref.read(planListProvider.notifier);
    final weddingCatId = _resolvePrimaryWeddingCategoryId();
    final updatedList = <WeddingItem>[];

    for (final item in scheduled) {
      if (item.targetDate != null) {
        final planId = item.syncedPlanId ?? 'plan-wedding-${item.id}';
        final planItem = PlanItem(
          id: planId,
          title: '💍 ${item.title}',
          date: item.targetDate!,
          categoryKey: 'wedding',
          categoryInstanceId: weddingCatId,
          deadlineTime: item.deadlineTime,
        );

        if (item.syncedPlanId != null) {
          planNotifier.updateItem(planItem);
        } else {
          planNotifier.addItem(planItem);
        }

        updatedList.add(item.copyWith(syncedPlanId: planId));
      } else {
        updatedList.add(item);
      }
    }

    updatedList.sort(compareWeddingItemsByCloseness);
    state = updatedList;
  }

  /// 체크리스트 완료 상태 토글
  void toggleItemCompletion(String id) {
    state = state.map((item) {
      if (item.id == id) {
        final nextCompleted = !item.isCompleted;
        return item.copyWith(
          isCompleted: nextCompleted,
          completedAt: nextCompleted ? DateTime.now() : null,
        );
      }
      return item;
    }).toList();
  }

  /// 개별 항목 수정 및 캘린더 동기화 반영
  void updateItem(WeddingItem updated) {
    final planNotifier = ref.read(planListProvider.notifier);
    final weddingCatId = _resolvePrimaryWeddingCategoryId();

    WeddingItem finalItem = updated;

    if (updated.targetDate != null) {
      final planId = updated.syncedPlanId ?? 'plan-wedding-${updated.id}';
      final planItem = PlanItem(
        id: planId,
        title: '💍 ${updated.title}',
        date: updated.targetDate!,
        categoryKey: 'wedding',
        categoryInstanceId: weddingCatId,
        deadlineTime: updated.deadlineTime,
      );

      if (updated.syncedPlanId != null) {
        planNotifier.updateItem(planItem);
      } else {
        planNotifier.addItem(planItem);
      }
      finalItem = updated.copyWith(syncedPlanId: planId);
    } else if (updated.syncedPlanId != null) {
      // 날짜가 해제된 경우 캘린더에서 제거
      planNotifier.removeItem(updated.syncedPlanId!);
      finalItem = updated.copyWith(
          clearDate: true, clearTime: true, syncedPlanId: null);
    }

    final nextList = state
        .map((item) => item.id == updated.id ? finalItem : item)
        .toList();
    nextList.sort(compareWeddingItemsByCloseness);
    state = nextList;
  }

  /// 신규 맞춤 일정 항목 추가
  void addItem(WeddingItem newItem) {
    WeddingItem finalItem = newItem;
    if (newItem.targetDate != null) {
      final planId = 'plan-wedding-${newItem.id}';
      final weddingCatId = _resolvePrimaryWeddingCategoryId();
      final planItem = PlanItem(
        id: planId,
        title: '💍 ${newItem.title}',
        date: newItem.targetDate!,
        categoryKey: 'wedding',
        categoryInstanceId: weddingCatId,
        deadlineTime: newItem.deadlineTime,
      );
      ref.read(planListProvider.notifier).addItem(planItem);
      finalItem = newItem.copyWith(syncedPlanId: planId);
    }

    final nextList = [...state, finalItem];
    nextList.sort(compareWeddingItemsByCloseness);
    state = nextList;
  }

  /// 항목 삭제 및 캘린더 연쇄 제거
  void removeItem(String id) {
    final target = state.where((item) => item.id == id).firstOrNull;
    if (target == null) return;
    if (target.syncedPlanId != null) {
      ref.read(planListProvider.notifier).removeItem(target.syncedPlanId!);
    }
    state = state.where((item) => item.id != id).toList();
  }
}

final weddingListProvider =
    NotifierProvider<WeddingNotifier, List<WeddingItem>>(WeddingNotifier.new);

/// 본식일 Provider
final weddingDateProvider = Provider<DateTime?>((ref) {
  final notifier = ref.watch(weddingListProvider.notifier);
  return notifier.weddingDate;
});

/// 결혼 준비 완료 통계
final weddingStatsProvider =
    Provider<({int completed, int total, double ratio})>((ref) {
  final items = ref.watch(weddingListProvider);
  if (items.isEmpty) return (completed: 0, total: 0, ratio: 0.0);
  final completed = items.where((i) => i.isCompleted).length;
  return (
    completed: completed,
    total: items.length,
    ratio: completed / items.length,
  );
});

/// 다가오는 결혼 준비 일정 (날짜가 정해진 미완료 항목)
final upcomingWeddingItemsProvider = Provider<List<WeddingItem>>((ref) {
  final items = ref.watch(weddingListProvider);

  final scheduled = items
      .where((i) => !i.isCompleted && i.targetDate != null)
      .toList()
    ..sort((a, b) => a.targetDate!.compareTo(b.targetDate!));

  return scheduled;
});

/// 고유 `categoryId`별 독립 결혼 준비 체크리스트 상태 Notifier (`.family(categoryId)`)
///
/// - 1번째 레거시 인스턴스는 기존 `weddingListProvider`와 호환 유지
/// - 2번째 이상 신규 결혼 준비 카테고리는 기존 항목/본식일을 복사하지 않는 빈 인스턴스로 시작
class ScopedWeddingNotifier extends FamilyNotifier<List<WeddingItem>, String> {
  DateTime? _weddingDate;

  DateTime? get weddingDate => _weddingDate;

  String get _scopedKey => LocalStoreKeys.weddingItemsForCategory(arg);

  bool get _isPrimaryLegacy => ref.read(
        isPrimaryLegacyCategoryProvider((
          categoryId: arg,
          categoryKey: 'wedding',
        )),
      );

  @override
  List<WeddingItem> build(String arg) {
    final store = ref.watch(localStoreProvider);
    final isPrimary = ref.watch(
      isPrimaryLegacyCategoryProvider((
        categoryId: arg,
        categoryKey: 'wedding',
      )),
    );
    if (isPrimary) {
      final list = ref.watch(weddingListProvider);
      _weddingDate = ref.read(weddingDateProvider);
      return list;
    }

    listenSelf((_, next) {
      _writeWeddingPayload(
        store,
        _scopedKey,
        weddingDate: _weddingDate,
        items: next,
      );
    });

    final restored = _readWeddingPayload(store, _scopedKey);
    if (restored != null) {
      _weddingDate = restored.weddingDate;
      return restored.items;
    }

    _weddingDate = null;
    return const <WeddingItem>[];
  }

  void setWeddingDate(DateTime date) {
    _weddingDate = date;
    if (_isPrimaryLegacy) {
      ref.read(weddingListProvider.notifier).setWeddingDate(date);
      return;
    }
    final store = ref.read(localStoreProvider);
    _writeWeddingPayload(
      store,
      _scopedKey,
      weddingDate: _weddingDate,
      items: state,
    );
  }

  void toggleItemCompletion(String id) {
    if (_isPrimaryLegacy) {
      ref.read(weddingListProvider.notifier).toggleItemCompletion(id);
      return;
    }
    state = state.map((item) {
      if (item.id == id) {
        final nextCompleted = !item.isCompleted;
        return item.copyWith(
          isCompleted: nextCompleted,
          completedAt: nextCompleted ? DateTime.now() : null,
        );
      }
      return item;
    }).toList();
  }

  void addItem(WeddingItem newItem) {
    if (_isPrimaryLegacy) {
      ref.read(weddingListProvider.notifier).addItem(newItem);
      return;
    }
    WeddingItem finalItem = newItem;
    if (newItem.targetDate != null) {
      final planId = 'plan-wedding-$arg-${newItem.id}';
      final planItem = PlanItem(
        id: planId,
        title: '💍 ${newItem.title}',
        date: newItem.targetDate!,
        categoryKey: 'wedding',
        categoryInstanceId: arg,
        deadlineTime: newItem.deadlineTime,
      );
      ref.read(planListProvider.notifier).addItem(planItem);
      finalItem = newItem.copyWith(syncedPlanId: planId);
    }
    final nextList = [...state, finalItem]..sort(compareWeddingItemsByCloseness);
    state = nextList;
  }

  void updateItem(WeddingItem updated) {
    if (_isPrimaryLegacy) {
      ref.read(weddingListProvider.notifier).updateItem(updated);
      return;
    }
    final planNotifier = ref.read(planListProvider.notifier);
    WeddingItem finalItem = updated;
    if (updated.targetDate != null) {
      final planId = updated.syncedPlanId ?? 'plan-wedding-$arg-${updated.id}';
      final planItem = PlanItem(
        id: planId,
        title: '💍 ${updated.title}',
        date: updated.targetDate!,
        categoryKey: 'wedding',
        categoryInstanceId: arg,
        deadlineTime: updated.deadlineTime,
      );
      if (updated.syncedPlanId != null) {
        planNotifier.updateItem(planItem);
      } else {
        planNotifier.addItem(planItem);
      }
      finalItem = updated.copyWith(syncedPlanId: planId);
    } else if (updated.syncedPlanId != null) {
      planNotifier.removeItem(updated.syncedPlanId!);
      finalItem = updated.copyWith(
        clearDate: true,
        clearTime: true,
        syncedPlanId: null,
      );
    }
    final nextList = state
        .map((item) => item.id == updated.id ? finalItem : item)
        .toList()
      ..sort(compareWeddingItemsByCloseness);
    state = nextList;
  }

  void removeItem(String id) {
    if (_isPrimaryLegacy) {
      ref.read(weddingListProvider.notifier).removeItem(id);
      return;
    }
    final matches = state.where((item) => item.id == id);
    if (matches.isNotEmpty && matches.first.syncedPlanId != null) {
      ref.read(planListProvider.notifier).removeItem(matches.first.syncedPlanId!);
    }
    state = state.where((item) => item.id != id).toList();
  }

  /// 템플릿 매니저 선택 항목을 현재 `categoryId` 인스턴스에만 독립 동기화
  void syncSelectedTemplates(
    Set<String> selectedTemplateIds,
    List<WeddingItem> newCustomItems,
  ) {
    if (_isPrimaryLegacy) {
      ref
          .read(weddingListProvider.notifier)
          .syncSelectedTemplates(selectedTemplateIds, newCustomItems);
      return;
    }
    final allMasters = createDefaultWeddingMasterItems();
    final existingMap = {for (final item in state) item.id: item};
    final planNotifier = ref.read(planListProvider.notifier);

    for (final existing in state) {
      if (!selectedTemplateIds.contains(existing.id) &&
          !existing.id.startsWith('wedding-custom-')) {
        if (existing.syncedPlanId != null) {
          planNotifier.removeItem(existing.syncedPlanId!);
        }
      }
    }

    final newList = <WeddingItem>[];
    for (final master in allMasters) {
      if (selectedTemplateIds.contains(master.id)) {
        newList.add(existingMap[master.id] ?? master);
      }
    }
    for (final existing in state) {
      if (existing.id.startsWith('wedding-custom-')) {
        newList.add(existing);
      }
    }
    for (final custom in newCustomItems) {
      newList.add(custom);
    }

    newList.sort(compareWeddingItemsByCloseness);
    state = newList;
  }

  /// 스마트 역산 스케줄러를 현재 `categoryId` 인스턴스에만 독립 적용
  void applySmartSchedule({
    required DateTime weddingDate,
    required Set<AvailableTimeSlot> availableSlots,
  }) {
    _weddingDate = weddingDate;
    if (_isPrimaryLegacy) {
      ref.read(weddingListProvider.notifier).applySmartSchedule(
            weddingDate: weddingDate,
            availableSlots: availableSlots,
          );
      return;
    }

    final itemsToSchedule =
        state.isEmpty ? createDefaultWeddingMasterItems() : state;
    const engine = WeddingSchedulerEngine();
    final scheduled = engine.scheduleItems(
      weddingDate: weddingDate,
      items: itemsToSchedule,
      availableSlots: availableSlots,
    );

    final planNotifier = ref.read(planListProvider.notifier);
    final updatedList = <WeddingItem>[];

    for (final item in scheduled) {
      if (item.targetDate != null) {
        final planId = item.syncedPlanId ?? 'plan-wedding-$arg-${item.id}';
        final planItem = PlanItem(
          id: planId,
          title: '💍 ${item.title}',
          date: item.targetDate!,
          categoryKey: 'wedding',
          categoryInstanceId: arg,
          deadlineTime: item.deadlineTime,
        );
        if (item.syncedPlanId != null) {
          planNotifier.updateItem(planItem);
        } else {
          planNotifier.addItem(planItem);
        }
        updatedList.add(item.copyWith(syncedPlanId: planId));
      } else {
        updatedList.add(item);
      }
    }

    updatedList.sort(compareWeddingItemsByCloseness);
    state = updatedList;
  }
}

final weddingListByCategoryProvider =
    NotifierProvider.family<ScopedWeddingNotifier, List<WeddingItem>, String>(
  ScopedWeddingNotifier.new,
);

final weddingDateByCategoryProvider =
    Provider.family<DateTime?, String>((ref, categoryId) {
  ref.watch(weddingListByCategoryProvider(categoryId));
  return ref.watch(weddingListByCategoryProvider(categoryId).notifier).weddingDate;
});

final weddingStatsByCategoryProvider =
    Provider.family<({int completed, int total, double ratio}), String>(
        (ref, categoryId) {
  final items = ref.watch(weddingListByCategoryProvider(categoryId));
  if (items.isEmpty) return (completed: 0, total: 0, ratio: 0.0);
  final completed = items.where((i) => i.isCompleted).length;
  return (
    completed: completed,
    total: items.length,
    ratio: completed / items.length,
  );
});
