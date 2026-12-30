import 'dart:convert';

import '../../../core/sample_data.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/storage/local_store.dart';
import '../../categories/providers/category_provider.dart';
import '../../plan/providers/plan_provider.dart';
import '../models/wedding_extras_models.dart';

const String _kWeddingExtrasStoreKey = 'haruchip.wedding.extras.v1';

WeddingExtrasState _buildDefaultLegacyWeddingExtras() => !showSampleData
    ? _buildEmptyWeddingExtras()
    : WeddingExtrasState(
      guaranteedGuests: 250,
      extraConfirmedGuests: 220,
      meetings: [
        WeddingInvitationMeeting(
          id: 'meeting-sample-1',
          title: '대학 동기 청첩장 모임',
          meetingDate: DateTime.now().add(const Duration(days: 14)),
          location: '강남역 모임 식당',
          affiliation: GuestAffiliation.joint,
          attendeeCount: 6,
          mealCostPerPerson: 55000,
        ),
        WeddingInvitationMeeting(
          id: 'meeting-sample-2',
          title: '회사 팀 청첩장 모임',
          meetingDate: DateTime.now().add(const Duration(days: 21)),
          location: '여의도 한정식',
          affiliation: GuestAffiliation.groom,
          attendeeCount: 4,
          mealCostPerPerson: 60000,
        ),
      ],
      afterWeddingTasks: createDefaultAfterWeddingTasks(),
    );

WeddingExtrasState _buildEmptyWeddingExtras() => WeddingExtrasState(
      guaranteedGuests: 0,
      extraConfirmedGuests: 0,
      meetings: const [],
      afterWeddingTasks: createDefaultAfterWeddingTasks(),
    );

WeddingExtrasState? _parseWeddingExtras(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  try {
    return WeddingExtrasState.fromJson(
      Map<String, dynamic>.from(jsonDecode(raw) as Map),
    );
  } catch (_) {
    return null;
  }
}

/// 청첩장 모임 · 하객 보증인원 · 본식 후 사후 정산 · 섹션 순서/숨김 상태 Notifier (레거시 공용)
class WeddingExtrasNotifier extends Notifier<WeddingExtrasState> {
  @override
  WeddingExtrasState build() {
    final store = ref.watch(localStoreProvider);
    listenSelf((_, next) {
      store.writeString(_kWeddingExtrasStoreKey, jsonEncode(next.toJson()));
    });

    return _parseWeddingExtras(store.readString(_kWeddingExtrasStoreKey)) ??
        _buildDefaultLegacyWeddingExtras();
  }

  void setGuestCounts({
    required int guaranteedGuests,
    required int extraConfirmedGuests,
  }) {
    state = state.copyWith(
      guaranteedGuests: guaranteedGuests.clamp(0, 99999),
      extraConfirmedGuests: extraConfirmedGuests.clamp(0, 99999),
    );
  }

  void addMeeting(WeddingInvitationMeeting meeting) {
    state = state.copyWith(meetings: [...state.meetings, meeting]);
  }

  void updateMeeting(WeddingInvitationMeeting updated) {
    state = state.copyWith(
      meetings: state.meetings
          .map((m) => m.id == updated.id ? updated : m)
          .toList(),
    );
    _syncMeetingCalendarMirror(ref, updated);
  }

  void toggleMeetingCompleted(String id) {
    state = state.copyWith(
      meetings: state.meetings
          .map((m) => m.id == id ? m.copyWith(isCompleted: !m.isCompleted) : m)
          .toList(),
    );
  }

  void deleteMeeting(String id) {
    state = state.copyWith(
      meetings: state.meetings.where((m) => m.id != id).toList(),
    );
    _removeMeetingCalendarMirror(ref, id);
  }

  void addAfterTask(AfterWeddingTask task) {
    state = state.copyWith(
      afterWeddingTasks: [...state.afterWeddingTasks, task],
    );
  }

  void updateAfterTask(AfterWeddingTask updated) {
    state = state.copyWith(
      afterWeddingTasks: state.afterWeddingTasks
          .map((t) => t.id == updated.id ? updated : t)
          .toList(),
    );
  }

  void toggleAfterTask(String id) {
    state = state.copyWith(
      afterWeddingTasks: state.afterWeddingTasks
          .map((t) => t.id == id ? t.copyWith(isCompleted: !t.isCompleted) : t)
          .toList(),
    );
  }

  void deleteAfterTask(String id) {
    state = state.copyWith(
      afterWeddingTasks:
          state.afterWeddingTasks.where((t) => t.id != id).toList(),
    );
  }

  void updateSectionConfig({
    required List<String> order,
    required Set<String> hidden,
  }) {
    final normalized = <String>[
      for (final key in order)
        if (kDefaultWeddingSectionOrder.contains(key)) key,
      for (final key in kDefaultWeddingSectionOrder)
        if (!order.contains(key)) key,
    ];
    state = state.copyWith(
      sectionOrder: normalized,
      hiddenSections: hidden,
    );
  }
}

final weddingExtrasProvider =
    NotifierProvider<WeddingExtrasNotifier, WeddingExtrasState>(
  WeddingExtrasNotifier.new,
);

/// 고유 `categoryId`별 독립 청첩장 모임 · 하객 수 · 사후 정산 Notifier (`.family(categoryId)`)
///
/// 각 결혼 카테고리 인스턴스는 `haruchip.wedding.extras.v1.<categoryId>` 독립 버킷에 저장된다.
class ScopedWeddingExtrasNotifier
    extends FamilyNotifier<WeddingExtrasState, String> {
  String get _storeKey => LocalStoreKeys.weddingExtrasForCategory(arg);

  @override
  WeddingExtrasState build(String arg) {
    final store = ref.watch(localStoreProvider);
    final isPrimaryLegacy = ref.watch(
      isPrimaryLegacyCategoryProvider((
        categoryId: arg,
        categoryKey: 'wedding',
      )),
    );

    listenSelf((_, next) {
      store.writeString(_storeKey, jsonEncode(next.toJson()));
    });

    final scoped = _parseWeddingExtras(store.readString(_storeKey));
    if (scoped != null) return scoped;

    if (isPrimaryLegacy) {
      final legacy =
          _parseWeddingExtras(store.readString(_kWeddingExtrasStoreKey));
      if (legacy != null) return legacy;
      return _buildDefaultLegacyWeddingExtras();
    }
    return _buildEmptyWeddingExtras();
  }

  void setGuestCounts({
    required int guaranteedGuests,
    required int extraConfirmedGuests,
  }) {
    state = state.copyWith(
      guaranteedGuests: guaranteedGuests.clamp(0, 99999),
      extraConfirmedGuests: extraConfirmedGuests.clamp(0, 99999),
    );
  }

  void addMeeting(WeddingInvitationMeeting meeting) {
    state = state.copyWith(meetings: [...state.meetings, meeting]);
  }

  void updateMeeting(WeddingInvitationMeeting updated) {
    state = state.copyWith(
      meetings: state.meetings
          .map((m) => m.id == updated.id ? updated : m)
          .toList(),
    );
    _syncMeetingCalendarMirror(ref, updated);
  }

  void toggleMeetingCompleted(String id) {
    state = state.copyWith(
      meetings: state.meetings
          .map((m) => m.id == id ? m.copyWith(isCompleted: !m.isCompleted) : m)
          .toList(),
    );
  }

  void deleteMeeting(String id) {
    state = state.copyWith(
      meetings: state.meetings.where((m) => m.id != id).toList(),
    );
    _removeMeetingCalendarMirror(ref, id);
  }

  void addAfterTask(AfterWeddingTask task) {
    state = state.copyWith(
      afterWeddingTasks: [...state.afterWeddingTasks, task],
    );
  }

  void updateAfterTask(AfterWeddingTask updated) {
    state = state.copyWith(
      afterWeddingTasks: state.afterWeddingTasks
          .map((t) => t.id == updated.id ? updated : t)
          .toList(),
    );
  }

  void toggleAfterTask(String id) {
    state = state.copyWith(
      afterWeddingTasks: state.afterWeddingTasks
          .map((t) => t.id == id ? t.copyWith(isCompleted: !t.isCompleted) : t)
          .toList(),
    );
  }

  void deleteAfterTask(String id) {
    state = state.copyWith(
      afterWeddingTasks:
          state.afterWeddingTasks.where((t) => t.id != id).toList(),
    );
  }

  void updateSectionConfig({
    required List<String> order,
    required Set<String> hidden,
  }) {
    final normalized = <String>[
      for (final key in order)
        if (kDefaultWeddingSectionOrder.contains(key)) key,
      for (final key in kDefaultWeddingSectionOrder)
        if (!order.contains(key)) key,
    ];
    state = state.copyWith(
      sectionOrder: normalized,
      hiddenSections: hidden,
    );
  }
}

final weddingExtrasByCategoryProvider = NotifierProvider.family<
    ScopedWeddingExtrasNotifier, WeddingExtrasState, String>(
  ScopedWeddingExtrasNotifier.new,
);

/// 청첩장 모임 수정 시 캘린더에 미러링된 `plan-wedding-meet-*` 일정을 함께 동기화한다.
void _syncMeetingCalendarMirror(
  Ref ref,
  WeddingInvitationMeeting updated,
) {
  final suffix = '-${updated.id}';
  final planNotifier = ref.read(planListProvider.notifier);
  final linkedPlans = ref
      .read(planListProvider)
      .where(
        (p) => p.id.startsWith('plan-wedding-meet-') && p.id.endsWith(suffix),
      )
      .toList();
  for (final plan in linkedPlans) {
    if (updated.meetingDate == null) {
      planNotifier.removeItem(plan.id);
    } else {
      final d = updated.meetingDate!;
      planNotifier.updateItem(
        plan.copyWith(
          title: '💌 ${updated.title}',
          date: DateTime(d.year, d.month, d.day),
        ),
      );
    }
  }
}

/// 청첩장 모임 삭제 시 캘린더에 미러링된 `plan-wedding-meet-*` 고아 일정을 함께 제거한다.
void _removeMeetingCalendarMirror(Ref ref, String meetingId) {
  final suffix = '-$meetingId';
  final planNotifier = ref.read(planListProvider.notifier);
  final linkedPlans = ref
      .read(planListProvider)
      .where(
        (p) => p.id.startsWith('plan-wedding-meet-') && p.id.endsWith(suffix),
      )
      .toList();
  for (final plan in linkedPlans) {
    planNotifier.removeItem(plan.id);
  }
}
