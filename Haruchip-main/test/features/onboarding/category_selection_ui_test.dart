import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/onboarding/data/onboarding_categories.dart';
import 'package:haruchip/features/onboarding/screens/category_selection_screen.dart';
import 'package:haruchip/features/onboarding/widgets/category_selection_card.dart';

void main() {
  group('CategorySelectionScreen 2열 담백 UI 및 반응형 검증', () {
    testWidgets('순백색 배경, 2열 그리드, 14개 라벨 말줄임 없음, 동일 단일 선택 톤 검증', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: CategorySelectionScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // 1) 순백색(#FFFFFF) 배경 확인
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, Colors.white);

      // 2) 2열 그리드 확인
      final gridView = tester.widget<GridView>(find.byType(GridView));
      final delegate =
          gridView.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
      expect(delegate.crossAxisCount, 2);
      expect(kOnboardingCategories.length, 14);

      // 3) 긴 라벨 포함 전체 노출 및 말줄임(ellipsis) 미사용 확인
      for (final label in ['목표 / 버킷리스트', '루틴 / 주간 계획표', '시험 / 자격증']) {
        final textFinder = find.text(label);
        expect(textFinder, findsOneWidget);
        final textWidget = tester.widget<Text>(textFinder);
        expect(textWidget.overflow, isNot(TextOverflow.ellipsis));
      }

      // 4) 서로 다른 카테고리 선택 시 동일한 단일 톤(#F2F5F9 / #1E293B) 적용 확인
      await tester.tap(find.text('커플'));
      await tester.tap(find.text('목표 / 버킷리스트'));
      await tester.pumpAndSettle();

      BoxDecoration decorationOf(String label) {
        final cardFinder = find.ancestor(
          of: find.text(label),
          matching: find.byType(CategorySelectionCard),
        );
        final animContainer = tester.widget<AnimatedContainer>(
          find.descendant(
            of: cardFinder,
            matching: find.byType(AnimatedContainer),
          ),
        );
        return animContainer.decoration! as BoxDecoration;
      }

      final coupleDec = decorationOf('커플');
      final goalDec = decorationOf('목표 / 버킷리스트');
      final unselectedDec = decorationOf('여행');

      expect(coupleDec.color, const Color(0xFFF2F5F9));
      expect(goalDec.color, const Color(0xFFF2F5F9));
      expect((coupleDec.border! as Border).top.color, const Color(0xFF1E293B));
      expect((goalDec.border! as Border).top.color, const Color(0xFF1E293B));

      expect(unselectedDec.color, const Color(0xFFFFFFFF));
      expect(
        (unselectedDec.border! as Border).top.color,
        const Color(0xFFE5E8EB),
      );
    });

    testWidgets('소형(320/iPhone SE)~대화면/폴드 및 큰 글씨(1.3x)에서 오버플로우 0건', (
      tester,
    ) async {
      final cases = <(String, Size, double)>[
        ('Small Android 320', const Size(320, 640), 1.0),
        ('iPhone SE 375', const Size(375, 667), 1.0),
        ('iPhone 15 390', const Size(390, 844), 1.0),
        ('Pro Max 430', const Size(430, 932), 1.0),
        ('Fold Unfolded 674', const Size(674, 841), 1.0),
        ('Galaxy 360 + 1.3x Text', const Size(360, 780), 1.3),
      ];

      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final (name, size, scale) in cases) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: size,
                  textScaler: TextScaler.linear(scale),
                ),
                child: const CategorySelectionScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 선택 상태 전환 후에도 오버플로우 없음 검증
        await tester.tap(find.text('루틴 / 주간 계획표'));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: '$name 에서 레이아웃 예외 발생',
        );
      }
    });
  });
}
