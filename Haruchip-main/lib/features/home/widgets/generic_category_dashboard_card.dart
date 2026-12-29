import '../../../services/api/protected_image.dart';
import 'package:flutter/material.dart';

import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/typography.dart';
import '../../categories/models/category.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import 'package:haruchip/features/shared/widgets/add_event_bottom_sheet.dart';

/// 대시보드 "범용 카테고리" 카드 — CLAUDE.md §8(대시보드 카테고리 카드).
///
/// haruchip_app.html 411~434줄 `renderGenericCategoryCard()`를 그대로
/// 포팅한다(§5/§6): 카테고리 이모지 + 제목 + 항목별 D-day 행. 커플/시험/
/// 생일/반려동물처럼 전용 카드가 없는 카테고리(솔로/군대/계획 등)가
/// 이 카드로 대체된다.
///
/// 카테고리 & 디데이 커스텀 4단계: 다중 인스턴스 지원을 위해 [category]가
/// 온보딩 타입([OnboardingCategory])이 아니라 사용자가 만든 [Category]
/// 인스턴스를 직접 받는다 — 같은 categoryKey라도 인스턴스별로 다른 이름/
/// 아이콘/색과 서로 다른 항목 목록을 보여줄 수 있다
/// (`planItemsByCategoryInstanceProvider(category.id)`가 [items]를 채운다).
///
/// 헤더 우측에 "+ 추가" 아이콘 버튼을 추가해 [showAddEventBottomSheet]를
/// 이 인스턴스([category.id])에 귀속해서 연다(exam/birthday 카드와 같은
/// 패턴).
class GenericCategoryDashboardCard extends StatelessWidget {
  const GenericCategoryDashboardCard({
    super.key,
    required this.category,
    required this.items,
  });

  final Category category;
  final List<PlanItem> items;

  @override
  Widget build(BuildContext context) {
    final tokens = CategoryThemeTokens.fromCategory(category);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: tokens.cardTintColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tokens.borderColor, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 배경 사진(§6 사진 업로드, §5 감성형 자유도) — 설정된 인스턴스만
          // 헤더 위에 배너로 보여준다. 실용형 카테고리는 애초에 이 필드를
          // 만들 UI가 없어 항상 null이라 자연히 노출되지 않는다.
          if (category.backgroundImageUrl != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image(
                image: protectedNetworkImage(category.backgroundImageUrl!),
                height: 80,
                width: double.infinity,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tokens.iconBadgeBgColor,
                  shape: BoxShape.circle,
                ),
                child: HaruChipIconViewer(
                  iconKey: category.emoji,
                  size: 16,
                  circular: true,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  category.name,
                  style: AppTypography.cardLabel.copyWith(
                    color: const Color(0xFF191F28),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              InkWell(
                onTap: () => showAddEventBottomSheet(
                  context,
                  categoryKey: category.categoryKey,
                  categoryInstanceId: category.id,
                ),
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(
                    Icons.add_circle_outline,
                    size: 19,
                    color: tokens.accentTextColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            thickness: 1,
            color: tokens.borderColor.withValues(alpha: 0.6),
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 4),
              child: Center(
                child: Text(
                  '아직 등록된 항목이 없어요',
                  style: AppTypography.caption.copyWith(
                    fontSize: 13,
                    color: const Color(0xFF8B95A1),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            )
          else ...[
            for (int i = 0; i < items.length; i++) ...[
              Padding(
                padding: EdgeInsets.only(
                  top: 9,
                  bottom: i == items.length - 1 ? 2 : 9,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        items[i].title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.caption.copyWith(
                          fontSize: 13.5,
                          color: const Color(0xFF191F28),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      displayLabel(items[i]),
                      style: AppTypography.caption.copyWith(
                        fontSize: 13.5,
                        color: tokens.accentTextColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              if (i < items.length - 1)
                Divider(
                  height: 1,
                  thickness: 1,
                  color: tokens.borderColor.withValues(alpha: 0.6),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
