import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../calendar/providers/schedule_room_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../shared/widgets/add_event_bottom_sheet.dart';

/// 캘린더에서 특정 `categoryId`로 직접 추가한 `PlanItem`이
/// 도메인 특화 상세 화면(여행·취미·결혼·시험·생일·루틴·모임 등)에서도
/// 누락 없이 즉시 표시·수정되도록 연결하는 공통 연동 섹션.
///
/// - `planItemsForCategoryProvider((categoryId, categoryKey))`를 단일 원본으로 구독한다.
/// - 이미 도메인 화면에서 표시 중인 미러 ID(`excludePlanIds`, `excludeIdPrefix`)는 중복 제외한다.
/// - 시간/메모/장소가 비어 있는 단순 캘린더 일정도 기본값으로 안전하게 렌더링하며,
///   탭 시 `showAddEventBottomSheet` 수정 시트가 즉시 열린다.
class CategoryCalendarPlansSection extends ConsumerWidget {
  const CategoryCalendarPlansSection({
    super.key,
    required this.categoryId,
    required this.categoryKey,
    this.excludePlanIds = const <String>{},
    this.excludeIdPrefix,
    this.sectionTitle = '캘린더 연동 일정',
  });

  final String categoryId;
  final String categoryKey;
  final Set<String> excludePlanIds;
  final String? excludeIdPrefix;
  final String sectionTitle;

  String _formatDateAndTime(PlanItem item) {
    final m = item.date.month.toString().padLeft(2, '0');
    final d = item.date.day.toString().padLeft(2, '0');
    final datePart = '${item.date.year}.$m.$d';
    if (item.isAllDay || item.deadlineTime == null) {
      return '$datePart · 하루 종일';
    }
    final h = item.deadlineTime!.hour.toString().padLeft(2, '0');
    final min = item.deadlineTime!.minute.toString().padLeft(2, '0');
    return '$datePart · $h:$min';
  }

  String _formatDDay(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = target.difference(today).inDays;
    if (diff == 0) return 'D-Day';
    if (diff > 0) return 'D-$diff';
    return 'D+${-diff}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (categoryId.trim().isEmpty) return const SizedBox.shrink();

    final rawItems = ref.watch(
      planItemsForCategoryProvider((
        categoryId: categoryId,
        categoryKey: categoryKey,
      )),
    );

    final visibleItems = rawItems.where((item) {
      if (excludePlanIds.contains(item.id)) return false;
      if (excludeIdPrefix != null &&
          excludeIdPrefix!.isNotEmpty &&
          item.id.startsWith(excludeIdPrefix!)) {
        return false;
      }
      return true;
    }).toList();

    if (visibleItems.isEmpty) return const SizedBox.shrink();

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    visibleItems.sort((a, b) {
      final da = DateTime(a.date.year, a.date.month, a.date.day);
      final db = DateTime(b.date.year, b.date.month, b.date.day);
      final pastA = da.isBefore(today);
      final pastB = db.isBefore(today);
      if (pastA != pastB) return pastA ? 1 : -1;
      return da.compareTo(db);
    });

    final tokens = ref.watch(
      categoryThemeTokensByIdProvider((
        categoryId: categoryId,
        categoryKey: categoryKey,
      )),
    );

    return Container(
      key: Key('calendar_linked_plans_section_$categoryId'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.borderColor, width: 1),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.calendar_today_rounded,
                size: 14,
                color: tokens.accentTextColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  sectionTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.protoHeading,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: tokens.borderAndBadgeColor,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${visibleItems.length}건',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: tokens.accentTextColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (int i = 0; i < visibleItems.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            _buildPlanRow(context, ref, visibleItems[i], tokens),
          ],
        ],
      ),
    );
  }

  Widget _buildPlanRow(
    BuildContext context,
    WidgetRef ref,
    PlanItem item,
    CategoryThemeTokens tokens,
  ) {
    final rooms = ref.watch(scheduleRoomsProvider);
    final linkedRoomNames = [
      for (final rid in item.roomLinks)
        if (rooms.any((r) => r.id == rid))
          rooms.firstWhere((r) => r.id == rid).name,
    ];
    final linkedRoomLabel = linkedRoomNames.isEmpty
        ? null
        : (linkedRoomNames.length == 1
            ? linkedRoomNames.first
            : '${linkedRoomNames.first} 외 ${linkedRoomNames.length - 1}');

    return InkWell(
      key: Key('calendar_linked_plan_item_${item.id}'),
      onTap: () => showAddEventBottomSheet(
        context,
        categoryKey: categoryKey,
        categoryInstanceId: categoryId,
        existingItem: item,
      ),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: tokens.cardTintColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: tokens.borderColor.withValues(alpha: 0.7),
            width: 0.8,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.protoHeading,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    linkedRoomLabel != null
                        ? '${_formatDateAndTime(item)} · 모임($linkedRoomLabel)'
                        : _formatDateAndTime(item),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: AppColors.protoSubtitle,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.cleanWhiteBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: tokens.borderColor, width: 0.8),
              ),
              child: Text(
                _formatDDay(item.date),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: tokens.accentTextColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
