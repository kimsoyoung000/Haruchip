import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/categories/providers/custom_tags_provider.dart';
import 'package:haruchip/features/couple/models/y2k_diary_models.dart';
import 'package:haruchip/features/couple/providers/y2k_diary_provider.dart';
import 'package:haruchip/features/group/models/group_category_item.dart';
import 'package:haruchip/features/group/providers/group_category_provider.dart';
import 'package:haruchip/features/home/data/notification_mock_data.dart';
import 'package:haruchip/features/home/models/notification_item.dart';
import 'package:haruchip/features/home/providers/notification_provider.dart';
import 'package:haruchip/features/onboarding/providers/calendar_integration_provider.dart';
import 'package:haruchip/features/onboarding/providers/dashboard_view_mode_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  group('작업 요청 2: 메모리 전용 Provider 6곳 로컬 영속화 + 손상 JSON 안전 폴백', () {
    test('1. y2kDiaryProvider & y2kDiaryByCategoryProvider: 투두·일기·스티커 저장/복원 및 손상 JSON 폴백', () {
      final store = InMemoryLocalStore();
      final day = DateTime(2026, 12, 28);

      final c1 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      final notifier = c1.read(y2kDiaryProvider.notifier);
      notifier.addTodo(day, '영속 투두');
      notifier.updateDiaryText(day, '재실행 후에도 남는 일기');
      notifier.addSticker(day, kDefaultStickerPacks.first);
      c1.read(y2kDiaryByCategoryProvider('cat-couple-2').notifier).updateDiaryText(
            day,
            '두 번째 커플 전용 일기',
          );
      c1.dispose();

      // 재실행 시뮬레이션
      final c2 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c2.dispose);
      final restored = c2.read(y2kDiaryProvider)[formatDateKey(day)]!;
      expect(restored.todos.any((t) => t.title == '영속 투두'), isTrue);
      expect(restored.diaryText, '재실행 후에도 남는 일기');
      expect(restored.stickers.any((s) => s.stickerId == kDefaultStickerPacks.first.id), isTrue);
      expect(
        c2.read(y2kDiaryByCategoryProvider('cat-couple-2'))[formatDateKey(day)]?.diaryText,
        '두 번째 커플 전용 일기',
      );
      expect(
        store.readString(LocalStoreKeys.y2kDiaryForCategory('cat-couple-2')),
        isNotNull,
      );

      // 손상 JSON 폴백
      final brokenStore = InMemoryLocalStore({
        LocalStoreKeys.y2kDiaryForCategory('default'): '{broken_json',
      });
      final c3 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(brokenStore)],
      );
      addTearDown(c3.dispose);
      expect(c3.read(y2kDiaryProvider), isNotEmpty);
    });

    test('2. groupListProvider & groupScheduleListProvider: category_id / groupId 버킷 독립 저장·복원 및 폴백', () {
      final store = InMemoryLocalStore();
      final c1 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      c1.read(groupListProvider.notifier).addGroup(
            GroupCategoryItem(
              id: 'grp-persisted-1',
              categoryId: 'cat-group-a',
              name: '독서 모임',
              foundationDate: DateTime(2026, 1, 10),
              createdAt: DateTime(2026, 1, 10),
            ),
          );
      c1.read(groupScheduleListProvider.notifier).addSchedule(
            GroupMeetingScheduleItem(
              id: 'gsched-persisted-1',
              groupId: 'grp-persisted-1',
              title: '1월 정기 독서',
              dateTime: DateTime(2027, 1, 15, 19, 0),
              isAttending: true,
              createdAt: DateTime(2026, 12, 28),
            ),
          );
      c1.dispose();

      expect(store.readString(LocalStoreKeys.groupItemsForCategory('cat-group-a')), isNotNull);
      expect(store.readString(LocalStoreKeys.groupSchedulesForGroup('grp-persisted-1')), isNotNull);

      final c2 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c2.dispose);
      expect(
        c2.read(groupListProvider).any((g) => g.id == 'grp-persisted-1' && g.name == '독서 모임'),
        isTrue,
      );
      final sched = c2
          .read(groupScheduleListProvider)
          .firstWhere((s) => s.id == 'gsched-persisted-1');
      expect(sched.title, '1월 정기 독서');
      expect(sched.isAttending, isTrue);

      // 손상 JSON 폴백
      final brokenStore = InMemoryLocalStore({
        LocalStoreKeys.groupItemsIndex: 'not-a-json',
        LocalStoreKeys.groupSchedulesIndex: '{invalid',
      });
      final c3 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(brokenStore)],
      );
      addTearDown(c3.dispose);
      expect(c3.read(groupListProvider), isNotEmpty);
      expect(c3.read(groupScheduleListProvider), isNotEmpty);
    });

    test('3. dashboardViewModeProvider: 보기 모드 저장/복원 및 손상 JSON null 폴백', () {
      final store = InMemoryLocalStore();
      final c1 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      expect(c1.read(dashboardViewModeProvider), isNull);
      c1.read(dashboardViewModeProvider.notifier).select('box');
      c1.dispose();

      final c2 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c2.dispose);
      expect(c2.read(dashboardViewModeProvider), 'box');
      expect(c2.read(resolvedDashboardViewModeProvider), 'box');

      final brokenStore = InMemoryLocalStore({
        LocalStoreKeys.dashboardViewMode: '{{{corrupt',
      });
      final c3 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(brokenStore)],
      );
      addTearDown(c3.dispose);
      expect(c3.read(dashboardViewModeProvider), isNull);
    });

    test('4. categoryCustomTagsProvider: category_id 버킷 독립 저장/복원 및 손상 JSON 폴백', () {
      final store = InMemoryLocalStore();
      final c1 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      final notifier = c1.read(categoryCustomTagsProvider.notifier);
      notifier.addCustomTag('cat-plan-1', '회의');
      notifier.addCustomTag('cat-plan-1', '중요');
      notifier.addCustomTag('cat-plan-2', '운동');
      c1.dispose();

      expect(store.readString(LocalStoreKeys.customTagsForCategory('cat-plan-1')), isNotNull);
      expect(store.readString(LocalStoreKeys.customTagsForCategory('cat-plan-2')), isNotNull);

      final c2 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c2.dispose);
      expect(c2.read(categoryCustomTagsProvider)['cat-plan-1'], ['회의', '중요']);
      expect(c2.read(categoryCustomTagsProvider)['cat-plan-2'], ['운동']);

      final brokenStore = InMemoryLocalStore({
        LocalStoreKeys.customTagsIndex: '[corrupt',
      });
      final c3 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(brokenStore)],
      );
      addTearDown(c3.dispose);
      expect(c3.read(categoryCustomTagsProvider), isEmpty);
    });

    test('5. calendarIntegrationProvider: 외부 캘린더 연동 토글 저장/복원 및 손상 JSON 폴백', () {
      final store = InMemoryLocalStore();
      final c1 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      c1.read(calendarIntegrationProvider.notifier).toggle('google');
      c1.read(calendarIntegrationProvider.notifier).toggle('device_local');
      c1.dispose();

      final c2 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c2.dispose);
      expect(c2.read(calendarIntegrationProvider), {'google', 'device_local'});

      final brokenStore = InMemoryLocalStore({
        LocalStoreKeys.calendarIntegration: 'invalid-json',
      });
      final c3 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(brokenStore)],
      );
      addTearDown(c3.dispose);
      expect(c3.read(calendarIntegrationProvider), isEmpty);
    });

    test('6. notificationListProvider: 알림 추가/삭제/비우기 저장·복원 및 손상 JSON 기본값 폴백', () {
      final store = InMemoryLocalStore();
      final c1 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      c1.read(notificationListProvider.notifier).addNotification(
            const NotificationItem(
              id: 'notif-persisted-1',
              title: '🔔 테스트 알림',
              body: '앱 재실행 후에도 유지되어야 합니다.',
            ),
          );
      c1.dispose();

      final c2 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c2.dispose);
      expect(
        c2.read(notificationListProvider).any((n) => n.id == 'notif-persisted-1'),
        isTrue,
      );

      // 전체 비우기 영속 확인
      c2.read(notificationListProvider.notifier).clearAll();
      final c3 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c3.dispose);
      expect(c3.read(notificationListProvider), isEmpty);

      // 손상 JSON 시 기본 목업 알림으로 안전 폴백
      final brokenStore = InMemoryLocalStore({
        LocalStoreKeys.notifications: '<<<not json>>>',
      });
      final c4 = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(brokenStore)],
      );
      addTearDown(c4.dispose);
      expect(c4.read(notificationListProvider).length, mockNotifications.length);
    });
  });
}
