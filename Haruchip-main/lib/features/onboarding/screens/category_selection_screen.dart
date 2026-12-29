import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../categories/providers/category_provider.dart';
import '../data/onboarding_categories.dart';
import '../providers/category_selection_provider.dart';
import '../widgets/category_selection_card.dart';
import '../widgets/toss_funnel_components.dart';
import 'onboarding_complete_screen.dart';

/// 온보딩 3/3 단계: 관심 카테고리 다중 선택 (2열 × 7행 대칭 균형 그리드)
///
/// - 순백색(#FFFFFF) 캔버스 위 담백한 단일 선택 톤으로 시각적 피로 최소화
/// - iPhone SE 등 소형 기기부터 대화면·큰 텍스트 스케일까지 오버플로우 없이 반응형 대응
class CategorySelectionScreen extends ConsumerWidget {
  const CategorySelectionScreen({super.key, this.onNext});

  final VoidCallback? onNext;

  static const int _columnCount = 2;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedKeys = ref.watch(categorySelectionProvider);
    final canProceed = ref.watch(canProceedFromCategorySelectionProvider);

    void handleToggle(String key) {
      ref.read(categorySelectionProvider.notifier).toggle(key);
    }

    void handleNext() {
      if (!canProceed) return;

      final notifier = ref.read(categoryListProvider.notifier);
      final types = kOnboardingCategories
          .where((c) => selectedKeys.contains(c.key))
          .map((c) => (key: c.key, labelKo: c.labelKo, emoji: c.emoji));
      notifier.seedFromKeys(types);

      if (onNext != null) {
        onNext!();
        return;
      }
      // 온보딩 3단계(대시보드 스타일 선택) 영구 삭제 -> 즉시 완료 화면 및 메인 대시보드 진입
      Navigator.of(context).push(
        SlideFadePageRoute(page: const OnboardingCompleteScreen()),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            TossStepIndicator(
              currentStep: 3,
              totalSteps: 3,
              onBack: () => Navigator.maybePop(context),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final maxWidth = constraints.maxWidth;
                  final maxHeight = constraints.maxHeight;
                  final isNarrow = maxWidth < 360;
                  final isCompactHeight = maxHeight < 560;
                  final isTallHeight = maxHeight >= 660;
                  final textScale = MediaQuery.textScalerOf(context).scale(1.0);

                  final horizontalPadding = isNarrow ? 16.0 : 20.0;
                  final crossAxisSpacing = isNarrow ? 8.0 : 10.0;

                  // 2열 × 7행 기준 카드 높이(54~60dp)와 행 간격을 화면 높이에 맞춰 조율
                  final double baseCardHeight = isCompactHeight
                      ? 54.0
                      : (isTallHeight ? 60.0 : 57.0);
                  final double cardHeight = textScale > 1.15
                      ? (baseCardHeight + 4.0).clamp(54.0, 64.0)
                      : baseCardHeight;
                  final double mainAxisSpacing = isCompactHeight
                      ? 9.0
                      : (isTallHeight ? 13.0 : 11.0);

                  final int rowCount =
                      (kOnboardingCategories.length / _columnCount).ceil();
                  final double headerTopPadding = isCompactHeight ? 8.0 : 16.0;
                  final double headerBottomGap = isCompactHeight ? 14.0 : 20.0;
                  final double estimatedHeaderHeight =
                      headerTopPadding + (isCompactHeight ? 52.0 : 60.0) + headerBottomGap;
                  final double availableGridHeight =
                      (maxHeight - estimatedHeaderHeight).clamp(0.0, maxHeight);
                  final double totalGridHeight =
                      rowCount * cardHeight + (rowCount - 1) * mainAxisSpacing;
                  // 세로 여유 공간이 있으면 위쪽 쏠림 없이 고르게 분포되도록 상하 여백 자동 배분
                  final double gridTopBalance = availableGridHeight > totalGridHeight
                      ? ((availableGridHeight - totalGridHeight) * 0.35)
                          .clamp(0.0, 28.0)
                      : 0.0;

                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: horizontalPadding),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(height: headerTopPadding),
                            Text(
                              '관심 있는 카테고리를 골라주세요',
                              style: TextStyle(
                                color: const Color(0xFF191F28),
                                fontSize: isCompactHeight ? 19 : 21,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                                height: 1.25,
                              ),
                            ),
                            SizedBox(height: isCompactHeight ? 4 : 6),
                            Text(
                              '나에게 필요한 카테고리를 선택하세요 (중복 선택 가능)',
                              style: TextStyle(
                                color: const Color(0xFF8B95A1),
                                fontSize: isCompactHeight ? 12.5 : 13.5,
                                height: 1.35,
                              ),
                            ),
                            SizedBox(height: headerBottomGap),
                            Expanded(
                              child: GridView.builder(
                                physics: const ClampingScrollPhysics(),
                                padding: EdgeInsets.only(
                                  top: gridTopBalance,
                                  bottom: 12,
                                ),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: _columnCount,
                                  mainAxisSpacing: mainAxisSpacing,
                                  crossAxisSpacing: crossAxisSpacing,
                                  mainAxisExtent: cardHeight,
                                ),
                                itemCount: kOnboardingCategories.length,
                                itemBuilder: (context, index) {
                                  final category = kOnboardingCategories[index];
                                  return CategorySelectionCard(
                                    category: category,
                                    selected: selectedKeys.contains(category.key),
                                    onTap: () => handleToggle(category.key),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            GlassFloatingButton(
              label: canProceed ? '하루칩 시작하기' : '관심 카테고리를 1개 이상 골라주세요',
              enabled: canProceed,
              onPressed: handleNext,
            ),
          ],
        ),
      ),
    );
  }
}
