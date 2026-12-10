import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/home/screens/dashboard_screen.dart';
import 'package:haruchip/features/home/screens/trash_bin_screen.dart';
import 'package:haruchip/features/trash/models/trash_item.dart';
import 'package:haruchip/features/trash/providers/trash_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  testWidgets(
    '대시보드 카테고리 삭제 트리거 → 확인 다이얼로그 → Soft Delete & LocalStore 저장 → 휴지통 카테고리(1) 탭 → 복구하기 원상복귀',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = InMemoryLocalStore();
      final container = ProviderContainer(
        overrides: [
          localStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);

      container.read(trashBinProvider.notifier).emptyTrash();
      final created = container.read(categoryListProvider.notifier).addCategory(
            categoryKey: 'exam',
            name: '자격증 시험',
            emoji: '📚',
            colorHex: '#4F46E5',
          );

      // 1. 메인 대시보드에서 카테고리 카드 및 삭제 버튼 확인
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: DashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('자격증 시험'), findsOneWidget);
      final deleteBtn = find.byKey(Key('category_delete_btn_${created.id}'));
      expect(deleteBtn, findsOneWidget);

      // 2. 삭제 아이콘 탭 → 확인 다이얼로그 문구 및 버튼 검증
      await tester.tap(deleteBtn);
      await tester.pumpAndSettle();

      expect(find.text('카테고리를 삭제할까요?'), findsOneWidget);
      expect(
        find.text(
          "'자격증 시험' 및 하위 일정이 휴지통으로 이동합니다. 30일 동안 보관되며 언제든 복원할 수 있습니다.",
        ),
        findsOneWidget,
      );
      expect(find.text('취소'), findsOneWidget);
      expect(find.text('휴지통으로 이동'), findsOneWidget);

      // 3. [휴지통으로 이동] 확인 → Soft Delete + LocalStore 저장 + 대시보드 즉시 제거 + 스낵바
      await tester.tap(find.byKey(const Key('confirm_move_category_to_trash_btn')));
      await tester.pumpAndSettle();

      expect(find.text('카테고리가 휴지통으로 이동되었습니다.'), findsOneWidget);
      expect(container.read(visibleCategoriesProvider), isEmpty);

      final softDeleted = container
          .read(categoryListProvider)
          .firstWhere((c) => c.id == created.id);
      expect(softDeleted.isDeleted, isTrue);
      expect(softDeleted.deletedAt, isNotNull);

      // LocalStore 즉시 영속화 검증
      final savedCategoriesJson = store.readString(LocalStoreKeys.categories);
      expect(savedCategoriesJson, isNotNull);
      expect(savedCategoriesJson, contains('"isDeleted":true'));

      final trashList = container.read(trashBinProvider);
      expect(trashList.length, 1);
      expect(trashList.single.id, created.id);
      expect(trashList.single.entityType, TrashEntityType.category);
      expect(trashList.single.originalTitle, '자격증 시험');

      // 4. 휴지통 화면(TrashBinScreen) '🏷️ 카테고리 (1)' 탭 확인 및 [복구하기] 검증
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: TrashBinScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final categoryTab = find.text('🏷️ 카테고리 (1)');
      await tester.scrollUntilVisible(
        categoryTab,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(categoryTab, findsOneWidget);

      await tester.tap(categoryTab);
      await tester.pumpAndSettle();
      expect(find.text('자격증 시험'), findsOneWidget);

      await tester.tap(find.text('복구하기'));
      await tester.pumpAndSettle();

      // 5. 휴지통에서 제거되고 isDeleted=false로 대시보드 원상 복구 확인
      expect(container.read(trashBinProvider), isEmpty);
      final restored = container
          .read(categoryListProvider)
          .firstWhere((c) => c.id == created.id);
      expect(restored.isDeleted, isFalse);
      expect(restored.deletedAt, isNull);
      expect(
        container.read(visibleCategoriesProvider).any((c) => c.id == created.id),
        isTrue,
      );
    },
  );
}
