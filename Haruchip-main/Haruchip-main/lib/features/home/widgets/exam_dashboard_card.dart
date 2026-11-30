import 'package:flutter/material.dart';

import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../../categories/logic/exam_title_formatter.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';

/// 메인 대시보드 시험/자격증 슬림 미니 카드
///
/// - 가장 임박한 다가오는 D-Day 상위 3개만 노출
/// - 동일 ID 및 동일 (정리된 제목 + 날짜) 중복 렌더링 원천 차단
/// - Clean Title Formatter 적용으로 괄호 중첩 및 조기 말줄임(`...`) 방지
class ExamDashboardCard extends StatelessWidget {
  const ExamDashboardCard({
    super.key,
    required this.items,
    required this.onAdd,
    required this.onSyncItem,
  });

  final List<PlanItem> items;
  final VoidCallback onAdd;
  final ValueChanged<PlanItem> onSyncItem;

  List<({PlanItem item, String cleanTitle, DateTime dayOnly, int daysLeft})>
      _prepareTopUpcoming() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final seenIds = <String>{};
    final seenTitleDateKeys = <String>{};
    final upcoming =
        <({PlanItem item, String cleanTitle, DateTime dayOnly, int daysLeft})>[];
    final past =
        <({PlanItem item, String cleanTitle, DateTime dayOnly, int daysLeft})>[];

    for (final item in items) {
      if (!seenIds.add(item.id)) continue;

      final dayOnly = DateTime(item.date.year, item.date.month, item.date.day);
      final cleanTitle = ExamTitleFormatter.cleanPlanItemTitle(item.title);
      final dedupeKey =
          '${cleanTitle.toLowerCase()}|${dayOnly.year}-${dayOnly.month}-${dayOnly.day}';
      if (!seenTitleDateKeys.add(dedupeKey)) continue;

      final daysLeft = dayOnly.difference(today).inDays;
      final entry = (
        item: item,
        cleanTitle: cleanTitle.isEmpty ? item.title : cleanTitle,
        dayOnly: dayOnly,
        daysLeft: daysLeft,
      );

      if (daysLeft >= 0) {
        upcoming.add(entry);
      } else {
        past.add(entry);
      }
    }

    upcoming.sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    if (upcoming.isNotEmpty) {
      return upcoming.take(3).toList();
    }
    past.sort((a, b) => b.daysLeft.compareTo(a.daysLeft));
    return past.take(2).toList();
  }

  @override
  Widget build(BuildContext context) {
    final displayItems = _prepareTopUpcoming();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.examBg,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(
                  Icons.school_outlined,
                  size: 16,
                  color: AppColors.examText,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '시험 / 자격증 디데이',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardLabel.copyWith(
                    color: AppColors.protoHeading,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              InkWell(
                onTap: onAdd,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.examBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    '+ 추가',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.examText,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (displayItems.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                '아직 등록된 시험 일정이 없어요',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.protoSubtitle,
                ),
              ),
            )
          else
            for (final entry in displayItems)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7.5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.cleanCanvasBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.cleanTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.protoHeading,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7.5,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: entry.daysLeft < 0
                            ? AppColors.surfaceMuted
                            : const Color(0xFFE0E7FF),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        dDayLabel(entry.item.date),
                        style: TextStyle(
                          fontSize: 11,
                          color: entry.daysLeft < 0
                              ? AppColors.protoSubtitle
                              : const Color(0xFF4338CA),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
