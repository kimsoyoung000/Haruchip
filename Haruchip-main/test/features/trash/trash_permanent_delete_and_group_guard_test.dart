import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/core/models/widget_config_model.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/friends/models/battle_tag_user.dart';
import 'package:haruchip/features/friends/providers/friend_system_provider.dart';
import 'package:haruchip/features/group/providers/group_category_provider.dart';
import 'package:haruchip/features/plan/models/plan_item.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/trash/logic/trash_service.dart';
import 'package:haruchip/features/trash/providers/trash_provider.dart';
import 'package:haruchip/features/widgets/providers/home_widget_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  group('selectedGroupProvider 빈 리스트 StateError 크래시 방어', () {
    test('groups가 비어 있고 selectedId != null이어도 StateError 없이 null을 반환한다', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      // 초기 그룹 전체 삭제 후 선택 ID를 강제로 남긴 극단 상황 재현
      final initialGroups = List.of(container.read(groupListProvider));
      for (final g in initialGroups) {
        container.read(groupListProvider.notifier).deleteGroup(g.id);
      }
      container.read(selectedGroupIdProvider.notifier).state = 'deleted-group-id';

      expect(container.read(groupListProvider), isEmpty);
      expect(container.read(selectedGroupIdProvider), 'deleted-group-id');
      expect(() => container.read(selectedGroupProvider), returnsNormally);
      expect(container.read(selectedGroupProvider), isNull);
    });
  });

  group('TrashService 영구 삭제 / 휴지통 비우기 5종 연관 아티팩트 완전 정리', () {
    test('permanentlyDelete() 시 카테고리·일정·로컬 버킷·파트너 링크·위젯 참조가 모두 정리되고 형제 카테고리는 보존된다', () async {
      final store = InMemoryLocalStore();
      final container = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final catNotifier = container.read(categoryListProvider.notifier);
      final targetCat = catNotifier.addCategory(
        categoryKey: 'couple',
        name: '삭제 대상 커플',
        emoji: 'simple_heart',
        colorHex: '#FF8DA1',
      );
      final siblingCat = catNotifier.addCategory(
        categoryKey: 'couple',
        name: '유지할 커플',
        emoji: 'simple_heart',
        colorHex: '#98F5E1',
      );

      // ② 카테고리 소속 일정 등록
      final planNotifier = container.read(planListProvider.notifier);
      planNotifier.addItem(
        PlanItem(
          id: 'plan-target-1',
          categoryKey: 'couple',
          categoryInstanceId: targetCat.id,
          title: '삭제될 일정',
          date: DateTime(2026, 12, 31),
        ),
      );
      planNotifier.addItem(
        PlanItem(
          id: 'plan-sibling-1',
          categoryKey: 'couple',
          categoryInstanceId: siblingCat.id,
          title: '유지될 일정',
          date: DateTime(2026, 12, 31),
        ),
      );

      // ③ 도메인별 로컬 버킷 시드
      await store.writeString(
        LocalStoreKeys.travelTripsIndex,
        jsonEncode([targetCat.id, siblingCat.id]),
      );
      await store.writeString(
        LocalStoreKeys.hobbyItemsIndex,
        jsonEncode([targetCat.id]),
      );
      await store.writeString(
        LocalStoreKeys.hobbyItemsForCategory(targetCat.id),
        jsonEncode([{'id': 'hobby-orphan-1', 'name': '사진'}]),
      );
      await store.writeString(
        LocalStoreKeys.hobbySchedulesIndex,
        jsonEncode(['hobby-orphan-1', 'hobby-keep-1']),
      );
      await store.writeString(
        LocalStoreKeys.hobbySchedulesForHobby('hobby-orphan-1'),
        jsonEncode([{'id': 'hsched-1'}]),
      );
      for (final key in LocalStoreKeys.allCategoryScopedKeys(targetCat.id)) {
        if (key != LocalStoreKeys.hobbyItemsForCategory(targetCat.id)) {
          await store.writeString(key, '{"seed": true}');
        }
      }
      await store.writeString(
        LocalStoreKeys.coupleForCategory(siblingCat.id),
        '{"keep": true}',
      );

      // ④ 파트너 링크 연결 (target + sibling)
      const partner = AppUser(id: 'user_soyoung_7f2k', nickname: '소영', tag: '7F2K');
      final friendNotifier = container.read(friendSystemProvider.notifier);
      await friendNotifier.connectCategoryPartner(
        categoryKey: 'couple',
        categoryId: targetCat.id,
        partner: partner,
      );
      await friendNotifier.connectCategoryPartner(
        categoryKey: 'couple',
        categoryId: siblingCat.id,
        partner: partner,
      );

      // ⑤ 홈 위젯을 targetCat으로 고정
      final widgetNotifier = container.read(homeWidgetSettingsProvider.notifier);
      final currentWidget = container.read(homeWidgetSettingsProvider);
      await widgetNotifier.applySettings(
        currentWidget.copyWith(
          planId: 'plan-target-1',
          styleConfig: currentWidget.effectiveStyle.copyWith(
            displayMode: WidgetDisplayModes.category,
            selectedCategoryId: targetCat.id,
            themePreset: WidgetThemePresetKeys.categoryColor,
            categoryBackgroundColorHex: '#FF8DA1',
          ),
          themeConfig: currentWidget.themeConfig.copyWith(
            pinnedItemId: 'plan-target-1',
            pinnedCategoryId: targetCat.id,
          ),
        ),
      );

      // Soft delete -> 휴지통 이동 -> 영구 삭제
      final trashService = container.read(trashServiceProvider);
      final trashed = trashService.trashCategory(targetCat);
      expect(
        container.read(categoryListProvider).any((c) => c.id == targetCat.id && c.isDeleted),
        isTrue,
      );

      trashService.permanentlyDelete(trashed);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // 검증 ①: categoryListProvider 실삭제 + 형제 유지
      expect(
        container.read(categoryListProvider).any((c) => c.id == targetCat.id),
        isFalse,
      );
      expect(
        container.read(categoryListProvider).any((c) => c.id == siblingCat.id),
        isTrue,
      );

      // 검증 ②: 소속 일정 삭제 + 형제 일정 유지
      expect(
        container.read(planListProvider).any((p) => p.id == 'plan-target-1'),
        isFalse,
      );
      expect(
        container.read(planListProvider).any((p) => p.id == 'plan-sibling-1'),
        isTrue,
      );

      // 검증 ③: localStoreProvider 도메인 버킷 + 인덱스 정리 + 형제 버킷 유지
      for (final key in LocalStoreKeys.allCategoryScopedKeys(targetCat.id)) {
        expect(store.readString(key), isNull, reason: 'bucket $key should be deleted');
      }
      expect(
        store.readString(LocalStoreKeys.hobbySchedulesForHobby('hobby-orphan-1')),
        isNull,
      );
      expect(
        jsonDecode(store.readString(LocalStoreKeys.travelTripsIndex)!),
        [siblingCat.id],
      );
      expect(
        jsonDecode(store.readString(LocalStoreKeys.hobbySchedulesIndex)!),
        ['hobby-keep-1'],
      );
      expect(
        store.readString(LocalStoreKeys.coupleForCategory(siblingCat.id)),
        '{"keep": true}',
      );

      // 검증 ④: 파트너 링크 정리 + 형제 링크 유지
      expect(
        container.read(friendSystemProvider).partnerLinks.containsKey(targetCat.id),
        isFalse,
      );
      expect(
        container.read(friendSystemProvider).partnerLinks.containsKey(siblingCat.id),
        isTrue,
      );

      // 검증 ⑤: 홈 위젯 selectedCategoryId / pinnedCategoryId / displayMode 안전 초기화
      final afterWidget = container.read(homeWidgetSettingsProvider);
      expect(afterWidget.effectiveStyle.selectedCategoryId, isNull);
      expect(afterWidget.effectiveStyle.displayMode, WidgetDisplayModes.allDday);
      expect(afterWidget.effectiveStyle.themePreset, WidgetThemePresetKeys.white);
      expect(afterWidget.themeConfig.pinnedCategoryId, isNull);
      expect(afterWidget.planId, isNull);
    });

    test('emptyTrash() 시 휴지통 내 카테고리들의 연관 아티팩트까지 모두 정리된다', () async {
      final store = InMemoryLocalStore();
      final container = ProviderContainer(
        overrides: [localStoreProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);

      final cat = container.read(categoryListProvider.notifier).addCategory(
            categoryKey: 'military',
            name: '삭제할 군대',
            emoji: 'simple_medal',
            colorHex: '#A3E635',
          );
      await store.writeString(
        LocalStoreKeys.militaryServiceForCategory(cat.id),
        '{"soldierName":"테스트"}',
      );
      container.read(planListProvider.notifier).addItem(
            PlanItem(
              id: 'plan-mil-empty',
              categoryKey: 'military',
              categoryInstanceId: cat.id,
              title: '전역일',
              date: DateTime(2027, 6, 1),
            ),
          );

      final trashService = container.read(trashServiceProvider);
      trashService.trashCategory(cat);
      trashService.emptyTrash();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(container.read(trashBinProvider), isEmpty);
      expect(
        container.read(categoryListProvider).any((c) => c.id == cat.id),
        isFalse,
      );
      expect(
        container.read(planListProvider).any((p) => p.id == 'plan-mil-empty'),
        isFalse,
      );
      expect(
        store.readString(LocalStoreKeys.militaryServiceForCategory(cat.id)),
        isNull,
      );
    });
  });
}
