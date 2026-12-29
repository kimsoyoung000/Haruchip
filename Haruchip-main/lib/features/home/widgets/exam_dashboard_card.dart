import 'package:flutter/material.dart';

import '../../../core/theme/category_theme_repository.dart';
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
    final tokens = CategoryThemeRegistry.instance.activeTokensForKey('exam');
    final displayItems = _prepareTopUpcoming();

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
                child: Icon(
                  Icons.school_outlined,
                  size: 16,
                  color: tokens.accentTextColor,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  '시험 / 자격증 디데이',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.cardLabel.copyWith(
                    color: const Color(0xFF191F28),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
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
                    color: tokens.borderAndBadgeColor,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '+ 추가',
                    style: TextStyle(
                      fontSize: 11,
                      color: tokens.accentTextColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, thickness: 1, color: Color(0xFFF2F4F6)),
          if (displayItems.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 16, bottom: 4),
              child: Center(
                child: Text(
                  '아직 등록된 시험 일정이 없어요',
                  style: TextStyle(
                    fontSize: 13,
                    color: Color(0xFF8B95A1),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            )
          else ...[
            for (int i = 0; i < displayItems.length; i++) ...[
              Padding(
                padding: EdgeInsets.only(
                  top: 9,
                  bottom: i == displayItems.length - 1 ? 2 : 9,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        displayItems[i].cleanTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          color: Color(0xFF191F28),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      dDayLabel(displayItems[i].item.date),
                      style: TextStyle(
                        fontSize: 13.5,
                        color: displayItems[i].daysLeft < 0
                            ? const Color(0xFF8B95A1)
                            : tokens.accentTextColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              if (i < displayItems.length - 1)
                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFF2F4F6),
                ),
            ],
          ],
        ],
      ),
    );
  }
}
