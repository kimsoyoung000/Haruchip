import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/design_system/app_spacing.dart';
import 'package:haruchip/design_system/layout_tokens.dart';
import 'package:haruchip/features/categories/models/exam_model.dart';
import 'package:haruchip/features/categories/providers/category_provider.dart';
import 'package:haruchip/features/categories/screens/category_detail_screen.dart';
import 'package:haruchip/features/home/screens/dashboard_screen.dart';
import 'package:haruchip/features/home/screens/main_shell_screen.dart';
import 'package:haruchip/features/home/screens/trash_bin_screen.dart';

/// 반응형 수정(줄바꿈 허용)이 "보통 폰에서는 원래 배치 그대로"인지 확인.
/// 줄바꿈은 자리가 모자랄 때만 일어나야 한다.
Future<ProviderContainer> _pump(WidgetTester tester, Widget Function(ProviderContainer) build,
    {double width = 430, void Function(ProviderContainer)? setup}) async {
  await tester.binding.setSurfaceSize(Size(width, 2000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final c = ProviderContainer();
  addTearDown(c.dispose);
  setup?.call(c);
  await tester.pumpWidget(UncontrolledProviderScope(container: c, child: MaterialApp(home: build(c))));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return c;
}

void main() {
  testWidgets('대시보드: 보통 폰(430)에서 상단 [+]/[필터]/[알림] 액션이 한 줄 우측 정렬 + 16dp 외곽 기준선 유지', (tester) async {
    await _pump(tester, (_) => const MainShellScreen());

    final addRect = tester.getRect(find.byKey(const Key('dashboard_add_category_button')));
    final filterRect = tester.getRect(find.byKey(const Key('dashboard_category_filter_button')));
    final notifRect = tester.getRect(find.byIcon(Icons.notifications_rounded));

    expect((addRect.center.dy - filterRect.center.dy).abs(), lessThan(4), reason: '같은 줄');
    expect((filterRect.center.dy - notifRect.center.dy).abs(), lessThan(4), reason: '같은 줄');
    expect(addRect.center.dx, lessThan(filterRect.center.dx), reason: '[+]가 [필터] 좌측');
    expect(filterRect.center.dx, lessThan(notifRect.center.dx), reason: '[필터]가 [알림] 좌측');
    expect(notifRect.right, greaterThan(430 - 60), reason: '오른쪽 끝 정렬');
    expect(addRect.width, greaterThanOrEqualTo(AppSpacing.minTouchTarget));
    expect(addRect.height, greaterThanOrEqualTo(AppSpacing.minTouchTarget));

    final dashScroll = tester.widget<SingleChildScrollView>(
      find.descendant(
        of: find.byType(DashboardScreen),
        matching: find.byType(SingleChildScrollView),
      ).first,
    );
    final pad = dashScroll.padding! as EdgeInsets;
    expect(pad.left, AppLayoutTokens.screenHorizontalMargin);
    expect(pad.right, AppLayoutTokens.screenHorizontalMargin);
  });

  testWidgets('시험 요약 바: 보통 폰(430)에서는 등록된 시험 제목과 [편집]이 한 줄, 오른쪽 끝', (tester) async {
    late dynamic category;
    await _pump(
      tester,
      (_) => CategoryDetailScreen(category: category),
      setup: (c) {
        final n = c.read(categoryListProvider.notifier);
        final cat = n.addCategory(categoryKey: 'exam', name: '자격증', emoji: '📚', colorHex: '#4F46E5');
        // 요약 바('등록된 시험' + [편집]) 는 시험이 1개 이상 있을 때만 나온다
        final exam = ExamProfile(
          id: 'exam-layout-1',
          title: '정보처리기사',
          type: ExamType.qualification,
          stages: [
            ExamStageItem(
              id: 'st-layout-1',
              stageType: ExamStageType.writtenTest,
              name: '필기시험',
              startDate: DateTime.now().add(const Duration(days: 20)),
            ),
          ],
        );
        category = cat.copyWith(metadata: {
          'isInitialized': true,
          'exams': [exam.toJson()],
        });
        n.updateCategory(category);
      },
    );

    final title = tester.getRect(find.textContaining('등록된 시험'));
    final edit = tester.getRect(find.text('편집').first);
    expect((edit.center.dy - title.center.dy).abs(), lessThan(10), reason: '같은 줄');
    expect(edit.right, greaterThan(430 - 80), reason: '오른쪽 끝 쪽');
  });

  testWidgets('휴지통 카드: 남은 기간 배지는 오른쪽 끝', (tester) async {
    await _pump(tester, (_) => const TrashBinScreen());

    final badge = tester.getRect(find.textContaining('일 남음').first);
    expect(badge.right, greaterThan(430 - 80));
  });
}
