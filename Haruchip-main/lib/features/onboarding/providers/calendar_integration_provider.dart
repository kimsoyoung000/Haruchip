import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/storage/local_store.dart';

/// 온보딩 "캘린더 연동 선택" 및 설정 외부 캘린더 연동 토글 상태.
///
/// 값은 [CalendarIntegrationOption.key] 집합. 하루칩 자체 캘린더는 항상
/// 켜져 있어(CLAUDE.md §7-4) 여기 포함하지 않으며, 0개를 선택해도(=연동
/// 없이 계속하기) 다음 단계로 진행할 수 있다.
/// 선택 결과는 `localStoreProvider`에 JSON 배열로 영속 저장·복원된다.
class CalendarIntegrationNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    final store = ref.watch(localStoreProvider);
    listenSelf((_, next) {
      try {
        final sorted = next.toList()..sort();
        store.writeString(
          LocalStoreKeys.calendarIntegration,
          jsonEncode(sorted),
        );
      } catch (e) {
        developer.log(
          'failed to persist calendar integration: $e',
          name: 'Haruchip.CalendarStore',
        );
      }
    });

    final raw = store.readString(LocalStoreKeys.calendarIntegration);
    if (raw == null || raw.trim().isEmpty) return const <String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<String>()
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toSet();
      }
    } catch (e) {
      developer.log(
        'corrupt calendar integration json: $e',
        name: 'Haruchip.CalendarStore',
      );
    }
    return const <String>{};
  }

  void toggle(String providerKey) {
    final next = {...state};
    if (!next.remove(providerKey)) {
      next.add(providerKey);
    }
    state = next;
  }

  bool isSelected(String providerKey) => state.contains(providerKey);
}

final calendarIntegrationProvider =
    NotifierProvider<CalendarIntegrationNotifier, Set<String>>(
  CalendarIntegrationNotifier.new,
);
