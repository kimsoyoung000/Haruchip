import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/storage/user_session.dart';
import '../../plan/providers/plan_provider.dart';
import '../logic/home_widget_data.dart';

/// 기기 전용 저장 키 — `LocalStoreKeys.all` 에 넣지 않고 계정 범위 저장소도 쓰지 않는다
/// (사진 파일 경로는 이 기기에서만 의미가 있으므로 서버에 올리지 않는다).
const kHomeWidgetSettingsKey = 'haruchip.device.homeWidget.v1';

final homeWidgetSettingsProvider =
    NotifierProvider<HomeWidgetSettingsNotifier, HomeWidgetSettings>(HomeWidgetSettingsNotifier.new);

class HomeWidgetSettingsNotifier extends Notifier<HomeWidgetSettings> {
  @override
  HomeWidgetSettings build() =>
      HomeWidgetSettings.fromJsonString(ref.watch(baseLocalStoreProvider).readString(kHomeWidgetSettingsKey));

  Future<void> _save(HomeWidgetSettings next) async {
    state = next;
    final store = ref.read(baseLocalStoreProvider);
    final json = next.toJson();
    if (json.isEmpty) {
      await store.remove(kHomeWidgetSettingsKey);
    } else {
      await store.writeString(kHomeWidgetSettingsKey, jsonEncode(json));
    }
  }

  /// null = 가장 가까운 D-Day 자동
  Future<void> selectPlan(String? planId) =>
      _save(planId == null ? state.copyWith(clearPlan: true) : state.copyWith(planId: planId));

  Future<void> setIcon(String? iconKey) =>
      _save(iconKey == null ? state.copyWith(clearIcon: true) : state.copyWith(iconKey: iconKey));

  Future<void> setPhoto(String? photoKey) =>
      _save(photoKey == null ? state.copyWith(clearPhoto: true) : state.copyWith(photoKey: photoKey));
}

/// 지금 위젯에 보여야 할 내용 — 일정·설정이 바뀌면 다시 계산된다.
final homeWidgetSnapshotProvider = Provider<HomeWidgetSnapshot>((ref) {
  return buildHomeWidgetSnapshot(
    plans: ref.watch(planListProvider),
    settings: ref.watch(homeWidgetSettingsProvider),
    now: DateTime.now(),
  );
});
