import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/wedding/models/wedding_extras_models.dart';
import 'package:haruchip/features/wedding/providers/wedding_budget_provider.dart';
import 'package:haruchip/features/wedding/providers/wedding_extras_provider.dart';
import 'package:haruchip/features/wedding/widgets/wedding_after_wedding_section.dart';
import 'package:haruchip/features/wedding/widgets/wedding_budget_section_widget.dart';
import 'package:haruchip/features/wedding/widgets/wedding_invitation_meeting_section.dart';
import 'package:haruchip/services/storage/local_store.dart';

void main() {
  ProviderContainer createContainer() {
    final store = InMemoryLocalStore();
    return ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store)],
    );
  }

  group('결혼 준비 바텀시트 TextEditingController 조기 dispose 크래시 회귀 방지', () {
    testWidgets(
      '청첩장 모임 수정 시트에서 장소 수정 후 [수정 저장] 및 [삭제] 시 controller dispose 크래시 없이 반영된다',
      (tester) async {
        const catId = 'cat-wedding-dispose-test';
        final container = createContainer();
        addTearDown(container.dispose);

        final meeting = WeddingInvitationMeeting(
          id: 'meeting-edit-1',
          title: '대학 동기 청모',
          location: '홍대',
          meetingDate: DateTime(2026, 9, 10),
          attendeeCount: 6,
          mealCostPerPerson: 50000,
        );
        container
            .read(weddingExtrasByCategoryProvider(catId).notifier)
            .addMeeting(meeting);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: WeddingInvitationMeetingSection(categoryId: catId),
                ),
              ),
            ),
          ),
        );

        // 1) 수정 시트 열기 → 장소 입력(한글 IME 포커스 상태) → [수정 저장]
        await tester.tap(find.byKey(const Key('wedding_meeting_card_meeting-edit-1')));
        await tester.pumpAndSettle();

        expect(find.text('청첩장 모임 수정'), findsOneWidget);
        await tester.enterText(
          find.byKey(const Key('wedding_meeting_location_input')),
          '강남역 모임 식당',
        );
        await tester.pump();

        await tester.ensureVisible(
          find.byKey(const Key('wedding_meeting_save_btn')),
        );
        await tester.tap(find.byKey(const Key('wedding_meeting_save_btn')));
        // 닫힘 애니메이션 중간 프레임과 완료 프레임 모두 예외 없어야 함
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();

        final updated = container
            .read(weddingExtrasByCategoryProvider(catId))
            .meetings
            .firstWhere((m) => m.id == 'meeting-edit-1');
        expect(updated.location, '강남역 모임 식당');

        // 2) 다시 열어 [삭제] 탭 → 스마트 삭제 확인 시트 확정 → 닫힘 애니메이션 중 크래시 없어야 함
        await tester.tap(find.byKey(const Key('wedding_meeting_card_meeting-edit-1')));
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const Key('wedding_meeting_delete_btn')),
        );
        await tester.tap(find.byKey(const Key('wedding_meeting_delete_btn')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('smart_delete_confirmation_sheet')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('smart_delete_confirm_button')));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();

        expect(
          container
              .read(weddingExtrasByCategoryProvider(catId))
              .meetings
              .any((m) => m.id == 'meeting-edit-1'),
          isFalse,
        );
      },
    );

    testWidgets(
      '보증인원 설정·사후 정산·목표 예산 바텀시트 저장 시 controller dispose 크래시가 발생하지 않는다',
      (tester) async {
        const catId = 'cat-wedding-all-sheets-test';
        final container = createContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      WeddingInvitationMeetingSection(categoryId: catId),
                      SizedBox(height: 16),
                      WeddingAfterWeddingSection(categoryId: catId),
                      SizedBox(height: 16),
                      WeddingBudgetSectionWidget(categoryId: catId),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        // 1) 보증인원 설정 시트
        await tester.tap(find.byKey(const Key('wedding_guest_counter_card')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('wedding_guaranteed_guests_input')),
          '250',
        );
        await tester.tap(find.byKey(const Key('wedding_guest_count_save_btn')));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.pumpAndSettle();
        expect(
          container
              .read(weddingExtrasByCategoryProvider(catId))
              .guaranteedGuests,
          250,
        );

        // 2) 사후 정산 시트
        final addAfterBtn = find.byKey(const Key('wedding_add_after_task_btn'));
        if (addAfterBtn.evaluate().isNotEmpty) {
          await tester.ensureVisible(addAfterBtn);
          await tester.tap(addAfterBtn);
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const Key('wedding_after_task_cost_input')),
            '150000',
          );
          await tester.tap(find.byKey(const Key('wedding_after_task_save_btn')));
          await tester.pump(const Duration(milliseconds: 50));
          await tester.pumpAndSettle();
        }

        // 3) 목표 예산 시트 (WeddingTargetBudget 저장 확인)
        final targetBtn = find.byKey(const Key('wedding_edit_target_budget_btn'));
        if (targetBtn.evaluate().isNotEmpty) {
          await tester.ensureVisible(targetBtn);
          await tester.tap(targetBtn);
          await tester.pumpAndSettle();
          await tester.enterText(
            find.byKey(const Key('wedding_target_budget_input')),
            '5500',
          );
          await tester.tap(
            find.byKey(const Key('wedding_target_budget_save_btn')),
          );
          await tester.pump(const Duration(milliseconds: 50));
          await tester.pumpAndSettle();
          expect(
            container.read(weddingTargetBudgetByCategoryProvider(catId)),
            55000000,
          );
        }
      },
    );
  });
}
