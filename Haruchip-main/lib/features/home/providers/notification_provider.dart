import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/storage/local_store.dart';
import '../data/notification_mock_data.dart';
import '../models/notification_item.dart';

/// 알림 센터 목록 Notifier (`localStoreProvider` JSON 영속화 + 손상 시 기본값 폴백)
class NotificationListNotifier extends Notifier<List<NotificationItem>> {
  @override
  List<NotificationItem> build() {
    final store = ref.watch(localStoreProvider);
    listenSelf((_, next) {
      writeJsonList(
        store,
        LocalStoreKeys.notifications,
        next,
        (item) => item.toJson(),
      );
    });
    final saved = readJsonList(
      store,
      LocalStoreKeys.notifications,
      NotificationItem.fromJson,
    );
    return saved ?? List<NotificationItem>.from(mockNotifications);
  }

  void addNotification(NotificationItem item) {
    state = [item, ...state.where((e) => e.id != item.id)];
  }

  void removeNotification(String id) {
    state = state.where((e) => e.id != id).toList();
  }

  void clearAll() {
    state = const <NotificationItem>[];
  }

  void replaceAll(List<NotificationItem> items) {
    state = List<NotificationItem>.from(items);
  }
}

/// 알림 센터 목록 provider (앱 재실행 후에도 로컬 저장소에서 자동 복원)
final notificationListProvider =
    NotifierProvider<NotificationListNotifier, List<NotificationItem>>(
  NotificationListNotifier.new,
);
