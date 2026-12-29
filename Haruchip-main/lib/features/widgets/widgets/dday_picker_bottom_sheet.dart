import 'package:flutter/material.dart';

import '../../../core/models/widget_config_model.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';
import 'widget_preview_cards.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 카테고리 필터 칩 + 컴팩트 선택 리스트를 제공하는 고정 D-Day 선택 바텀시트.
///
/// 기존 긴 평면 라디오 리스트를 대체해, 카테고리별로 빠르게 D-Day를 고를 수 있다.
/// 반환값:
/// - `null` (시트를 닫아 취소한 경우)
/// - `(selected: true, item: null)` → '가장 가까운 D-Day (자동)' 선택
/// - `(selected: true, item: WidgetDdayItem)` → 특정 D-Day 항목 선택
Future<({bool selected, WidgetDdayItem? item})?> showWidgetDdayPickerSheet(
  BuildContext context, {
  required List<WidgetDdayItem> allDdays,
  required String? currentPlanId,
  required String? autoPreviewDdayText,
}) {
  return showAppModalBottomSheet<({bool selected, WidgetDdayItem? item})>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => _WidgetDdayPickerSheetBody(
      allDdays: allDdays,
      currentPlanId: currentPlanId,
      autoPreviewDdayText: autoPreviewDdayText,
    ),
  );
}

class _WidgetDdayPickerSheetBody extends StatefulWidget {
  const _WidgetDdayPickerSheetBody({
    required this.allDdays,
    required this.currentPlanId,
    required this.autoPreviewDdayText,
  });

  final List<WidgetDdayItem> allDdays;
  final String? currentPlanId;
  final String? autoPreviewDdayText;

  @override
  State<_WidgetDdayPickerSheetBody> createState() =>
      _WidgetDdayPickerSheetBodyState();
}

class _WidgetDdayPickerSheetBodyState
    extends State<_WidgetDdayPickerSheetBody> {
  String _selectedCategoryKey = 'all';

  List<({String key, String label})> _buildCategories() {
    final map = <String, String>{};
    for (final item in widget.allDdays) {
      map.putIfAbsent(item.categoryKey, () => item.categoryName);
    }
    return [
      const (key: 'all', label: '전체'),
      for (final entry in map.entries) (key: entry.key, label: entry.value),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final categories = _buildCategories();
    final filtered = _selectedCategoryKey == 'all'
        ? widget.allDdays
        : widget.allDdays
            .where((e) => e.categoryKey == _selectedCategoryKey)
            .toList();

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 상단 핸들
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D5DB),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '고정할 D-Day 선택',
                      style: AppTypography.sectionTitle,
                    ),
                  ),
                  SizedBox(
                    width: AppSpacing.minTouchTarget,
                    height: AppSpacing.minTouchTarget,
                    child: IconButton(
                      onPressed: () => dismissBottomSheetSafely(context),
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: Color(0xFF6B7684),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                '카테고리별로 필터링해 홈·잠금화면 위젯 기본 D-Day를 고를 수 있어요.',
                style: AppTypography.caption.copyWith(
                  color: const Color(0xFF6B7684),
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // 카테고리 필터 칩
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final cat in categories) ...[
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.sm),
                        child: ChoiceChip(
                          key: Key('widget-dday-filter-${cat.key}'),
                          label: Text(cat.label),
                          selected: _selectedCategoryKey == cat.key,
                          onSelected: (_) =>
                              setState(() => _selectedCategoryKey = cat.key),
                          labelStyle: AppTypography.caption.copyWith(
                            fontWeight: _selectedCategoryKey == cat.key
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: _selectedCategoryKey == cat.key
                                ? Colors.white
                                : const Color(0xFF333D4B),
                          ),
                          selectedColor: const Color(0xFF1E293B),
                          backgroundColor: const Color(0xFFF3F4F6),
                          side: BorderSide.none,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),

              // 선택 리스트
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    if (_selectedCategoryKey == 'all')
                      _PickerItemTile(
                        key: const Key('widget-plan-auto'),
                        categoryLabel: '자동',
                        title: '가장 가까운 D-Day (자동)',
                        dateLabel: '다가오는 일정을 자동으로 표시',
                        ddayText: widget.autoPreviewDdayText ?? '자동',
                        accentColor: const Color(0xFF1E293B),
                        selected: widget.currentPlanId == null,
                        onTap: () => Navigator.of(context)
                            .pop((selected: true, item: null)),
                      ),
                    for (final item in filtered)
                      _PickerItemTile(
                        key: Key('widget-plan-${item.id}'),
                        categoryLabel: item.categoryName,
                        title: item.title,
                        dateLabel: item.formattedDate,
                        ddayText: item.ddayText,
                        accentColor: WidgetPreviewPalette.parseHex(
                          item.accentColorHex,
                          const Color(0xFF1E293B),
                        ),
                        selected: widget.currentPlanId == item.id,
                        onTap: () => Navigator.of(context)
                            .pop((selected: true, item: item)),
                      ),
                    if (filtered.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.xl,
                        ),
                        child: Text(
                          '이 카테고리에 표시할 D-Day가 없어요.',
                          textAlign: TextAlign.center,
                          style: AppTypography.caption.copyWith(
                            color: const Color(0xFF8B95A1),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickerItemTile extends StatelessWidget {
  const _PickerItemTile({
    super.key,
    required this.categoryLabel,
    required this.title,
    required this.dateLabel,
    required this.ddayText,
    required this.accentColor,
    required this.selected,
    required this.onTap,
  });

  final String categoryLabel;
  final String title;
  final String dateLabel;
  final String ddayText;
  final Color accentColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
        margin: const EdgeInsets.only(bottom: AppSpacing.xs),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF8FAFC) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? const Color(0xFF1E293B)
                : const Color(0xFFE5E8EB),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 20,
              color: selected
                  ? const Color(0xFF1E293B)
                  : const Color(0xFFCBD5E1),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF2F4F6),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          categoryLabel,
                          style: AppTypography.micro.copyWith(
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF4E5968),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.body.copyWith(
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF191F28),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.micro.copyWith(
                      color: const Color(0xFF8B95A1),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              ddayText,
              style: AppTypography.body.copyWith(
                fontWeight: FontWeight.w800,
                color: accentColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
