import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/storage/local_store.dart';

/// 온보딩 "대시보드 뷰모드" 단계 상태 및 사용자 보기 모드 영속 저장.
///
/// 값은 [DashboardViewModeOption.key] 단일 선택(라디오형) —
/// [CalendarIntegrationNotifier]와 달리 Set이 아니라 nullable 단일 값이다.
/// 아직 아무것도 고르지 않은 초기 상태는 null이며, 선택 시 `localStoreProvider`에
/// JSON으로 영속 저장되어 앱 재실행 후에도 그대로 복원된다.
class DashboardViewModeNotifier extends Notifier<String?> {
  @override
  String? build() {
    final store = ref.watch(localStoreProvider);
    listenSelf((_, next) {
      try {
        if (next == null || next.trim().isEmpty) {
          store.remove(LocalStoreKeys.dashboardViewMode);
        } else {
          store.writeString(
            LocalStoreKeys.dashboardViewMode,
            jsonEncode({'mode': next}),
          );
        }
      } catch (e) {
        developer.log(
          'failed to persist dashboard view mode: $e',
          name: 'Haruchip.DashboardStore',
        );
      }
    });

    final raw = store.readString(LocalStoreKeys.dashboardViewMode);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final mode = decoded['mode'];
        if (mode is String && mode.trim().isNotEmpty) {
          return mode.trim();
        }
      } else if (decoded is String && decoded.trim().isNotEmpty) {
        return decoded.trim();
      }
    } catch (e) {
      developer.log(
        'corrupt dashboard view mode json: $e',
        name: 'Haruchip.DashboardStore',
      );
    }
    return null;
  }

  void select(String key) {
    state = key;
  }

  bool isSelected(String key) => state == key;
}

final dashboardViewModeProvider =
    NotifierProvider<DashboardViewModeNotifier, String?>(
  DashboardViewModeNotifier.new,
);

/// 뷰모드를 하나 골라야 다음 단계(위젯 안내)로 진행할 수 있다.
final canProceedFromDashboardViewModeProvider = Provider<bool>((ref) {
  return ref.watch(dashboardViewModeProvider) != null;
});

/// 대시보드(온보딩 밖)에서 안전하게 쓰기 위한 null-safe 파생 provider.
///
/// 온보딩은 계속 null 강제 선택을 유지해야 하므로 [dashboardViewModeProvider]
/// 자체는 건드리지 않는다 — 여기서는 null일 때 haruchip_app.html 기본값인
/// 'vertical'로만 대체해서 노출한다.
final resolvedDashboardViewModeProvider = Provider<String>((ref) {
  return ref.watch(dashboardViewModeProvider) ?? 'vertical';
});
