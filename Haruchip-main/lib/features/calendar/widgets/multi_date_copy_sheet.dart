import 'package:flutter/material.dart';

import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_touch_target.dart';
import '../../../design_system/app_typography.dart';
import '../../../design_system/colors.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 다중 날짜 선택(복사) 또는 단일 날짜 선택(이동)용 하루칩 공용 달력 바텀시트.
///
/// - 순백색 배경 + 1px 얇은 테두리 + 하루칩 옐로우 선택 하이라이트(#FFE699 / #F2B84B)
/// - [isMultiSelect] == true: 여러 날짜를 동시에 체크/해제 후 [완료] 시 날짜 목록 반환
/// - [isMultiSelect] == false: 날짜 1개 선택 후 [이동] 시 1개짜리 목록 반환
Future<List<DateTime>?> showMultiDateCalendarPickerSheet(
  BuildContext context, {
  required DateTime initialMonth,
  required String eventTitle,
  DateTime? sourceDate,
  Set<DateTime> existingDates = const {},
  bool isMultiSelect = true,
  String? headerTitle,
  String? subtitle,
  String? confirmLabel,
}) {
  return showAppModalBottomSheet<List<DateTime>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _MultiDateCalendarPickerSheet(
      initialMonth: initialMonth,
      eventTitle: eventTitle,
      sourceDate: sourceDate,
      existingDates: existingDates,
      isMultiSelect: isMultiSelect,
      headerTitle: headerTitle,
      subtitle: subtitle,
      confirmLabel: confirmLabel,
    ),
  );
}

class _MultiDateCalendarPickerSheet extends StatefulWidget {
  const _MultiDateCalendarPickerSheet({
    required this.initialMonth,
    required this.eventTitle,
    required this.sourceDate,
    required this.existingDates,
    required this.isMultiSelect,
    this.headerTitle,
    this.subtitle,
    this.confirmLabel,
  });

  final DateTime initialMonth;
  final String eventTitle;
  final DateTime? sourceDate;
  final Set<DateTime> existingDates;
  final bool isMultiSelect;
  final String? headerTitle;
  final String? subtitle;
  final String? confirmLabel;

  @override
  State<_MultiDateCalendarPickerSheet> createState() =>
      _MultiDateCalendarPickerSheetState();
}

class _MultiDateCalendarPickerSheetState
    extends State<_MultiDateCalendarPickerSheet> {
  static const List<String> _weekdays = ['일', '월', '화', '수', '목', '금', '토'];

  late DateTime _focusedMonth;
  final Set<DateTime> _selectedDates = {};
  late Set<DateTime> _normalizedExisting;
  DateTime? _normalizedSource;

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  @override
  void initState() {
    super.initState();
    _focusedMonth =
        DateTime(widget.initialMonth.year, widget.initialMonth.month, 1);
    _normalizedSource =
        widget.sourceDate == null ? null : _dateOnly(widget.sourceDate!);
    _normalizedExisting = widget.existingDates.map(_dateOnly).toSet();
  }

  void _toggleDate(DateTime date) {
    final normalized = _dateOnly(date);
    setState(() {
      if (widget.isMultiSelect) {
        if (_selectedDates.contains(normalized)) {
          _selectedDates.remove(normalized);
        } else {
          _selectedDates.add(normalized);
        }
      } else {
        _selectedDates
          ..clear()
          ..add(normalized);
      }
    });
  }

  void _previousMonth() {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1, 1);
    });
  }

  void _nextMonth() {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = _dateOnly(DateTime.now());
    final firstOfMonth = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final firstWeekdayIndex = firstOfMonth.weekday % 7; // 일=0 .. 토=6
    final gridStart = firstOfMonth.subtract(Duration(days: firstWeekdayIndex));
    final daysInMonth =
        DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
    final rowCount = ((firstWeekdayIndex + daysInMonth) / 7).ceil().clamp(5, 6);

    final sortedSelected = _selectedDates.toList()..sort();
    final titleText = widget.headerTitle ??
        (widget.isMultiSelect ? '복사할 날짜 선택' : '이동할 날짜 선택');
    final subtitleText = widget.subtitle ??
        (widget.isMultiSelect
            ? "'${widget.eventTitle}' 일정을 복사할 날짜를 여러 개 선택하세요."
            : "'${widget.eventTitle}' 일정을 옮길 날짜를 선택하세요.");

    final buttonLabel = widget.confirmLabel ??
        (widget.isMultiSelect
            ? (sortedSelected.isEmpty
                ? '완료'
                : '완료 (${sortedSelected.length}개 날짜에 복사)')
            : (sortedSelected.isEmpty
                ? '이동할 날짜 선택'
                : '${sortedSelected.first.month}월 ${sortedSelected.first.day}일로 이동'));

    final maxSheetHeight = MediaQuery.sizeOf(context).height * 0.88;

    return Container(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      decoration: const BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 드래그 핸들
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: AppSpacing.xs),
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // 헤더 (닫기 48dp + 제목 + 선택 개수 배지)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  AppTouchTarget(
                    key: const Key('multi_date_picker_close_btn'),
                    tooltip: '닫기',
                    alignment: Alignment.centerLeft,
                    onTap: () => dismissBottomSheetSafely(context),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 22,
                      color: AppColors.protoHeading,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      titleText,
                      style: AppTypography.sectionTitle.copyWith(
                        color: AppColors.protoHeading,
                      ),
                    ),
                  ),
                  if (widget.isMultiSelect && sortedSelected.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm,
                        vertical: AppSpacing.xs,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.chipYellowBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${sortedSelected.length}일 선택',
                        style: AppTypography.label.copyWith(
                          color: AppColors.chipYellowText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                subtitleText,
                style: AppTypography.label.copyWith(
                  color: AppColors.protoSubtitle,
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // 연/월 이동 바 (48dp 터치 영역)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: AppColors.cleanCanvasBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border, width: 1),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    AppTouchTarget(
                      key: const Key('multi_date_prev_month_btn'),
                      tooltip: '이전 달',
                      onTap: _previousMonth,
                      child: const Icon(
                        Icons.chevron_left_rounded,
                        size: 22,
                        color: AppColors.protoHeading,
                      ),
                    ),
                    Text(
                      '${_focusedMonth.year}년 ${_focusedMonth.month}월',
                      style: AppTypography.cardTitle.copyWith(
                        color: AppColors.protoHeading,
                      ),
                    ),
                    AppTouchTarget(
                      key: const Key('multi_date_next_month_btn'),
                      tooltip: '다음 달',
                      onTap: _nextMonth,
                      child: const Icon(
                        Icons.chevron_right_rounded,
                        size: 22,
                        color: AppColors.protoHeading,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // 요일 헤더
              Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Center(
                        child: Text(
                          _weekdays[i],
                          style: AppTypography.label.copyWith(
                            color: i == 0
                                ? AppColors.danger
                                : (i == 6
                                    ? AppColors.practicalAccent
                                    : AppColors.protoSubtitle),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),

              // 달력 그리드 (셀당 최소 48dp 터치 높이 확보)
              for (var week = 0; week < rowCount; week++) ...[
                Row(
                  children: [
                    for (var col = 0; col < 7; col++)
                      Expanded(
                        child: _buildDayCell(
                          date: gridStart.add(Duration(days: week * 7 + col)),
                          today: today,
                          isCurrentMonth: gridStart
                                      .add(Duration(days: week * 7 + col))
                                      .month ==
                                  _focusedMonth.month &&
                              gridStart
                                      .add(Duration(days: week * 7 + col))
                                      .year ==
                                  _focusedMonth.year,
                          col: col,
                        ),
                      ),
                  ],
                ),
                if (week < rowCount - 1) const SizedBox(height: 2),
              ],

              const SizedBox(height: AppSpacing.md),

              // 범례 (원본 날짜 / 기존 동일 일정 안내)
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.xs,
                children: [
                  if (_normalizedSource != null)
                    _LegendItem(
                      dotColor: AppColors.chipGoldOutline,
                      label: '원본 (${_normalizedSource!.month}.${_normalizedSource!.day})',
                    ),
                  const _LegendItem(
                    dotColor: AppColors.chipYellowBg,
                    borderColor: AppColors.chipGoldOutline,
                    label: '선택한 날짜',
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              // 하단 완료 CTA 버튼 (48dp 높이)
              SizedBox(
                width: double.infinity,
                height: AppSpacing.minTouchTarget,
                child: ElevatedButton(
                  key: const Key('multi_date_picker_confirm_btn'),
                  onPressed: sortedSelected.isEmpty
                      ? null
                      : () => Navigator.of(context).pop(sortedSelected),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.chipYellowBg,
                    foregroundColor: AppColors.chipYellowText,
                    disabledBackgroundColor: AppColors.surfaceMuted,
                    disabledForegroundColor: AppColors.textDisabled,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    buttonLabel,
                    style: AppTypography.body.copyWith(
                      fontWeight: FontWeight.w700,
                      color: sortedSelected.isEmpty
                          ? AppColors.textDisabled
                          : AppColors.chipYellowText,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDayCell({
    required DateTime date,
    required DateTime today,
    required bool isCurrentMonth,
    required int col,
  }) {
    final normalized = _dateOnly(date);
    final isSelected = _selectedDates.contains(normalized);
    final isSource = _normalizedSource == normalized;
    final isToday = normalized == today;
    final hasExisting = _normalizedExisting.contains(normalized);

    Color textColor;
    if (isSelected) {
      textColor = AppColors.chipYellowText;
    } else if (!isCurrentMonth) {
      textColor = AppColors.textDisabled;
    } else if (col == 0) {
      textColor = AppColors.danger;
    } else if (col == 6) {
      textColor = AppColors.practicalAccent;
    } else {
      textColor = AppColors.protoHeading;
    }

    final keyStr =
        'multi_date_cell_${normalized.year}-${normalized.month.toString().padLeft(2, '0')}-${normalized.day.toString().padLeft(2, '0')}';

    return InkWell(
      key: Key(keyStr),
      onTap: () => _toggleDate(normalized),
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouchTarget),
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.chipYellowBg
                : (isSource ? AppColors.cleanCanvasBg : Colors.transparent),
            borderRadius: BorderRadius.circular(10),
            border: isSelected
                ? Border.all(color: AppColors.chipGoldOutline, width: 1.5)
                : (isSource || isToday
                    ? Border.all(
                        color: isSource
                            ? AppColors.chipGoldOutline
                            : AppColors.border,
                        width: 1,
                      )
                    : null),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${date.day}',
                style: AppTypography.body.copyWith(
                  fontSize: 13.5,
                  fontWeight:
                      (isSelected || isToday) ? FontWeight.w700 : FontWeight.w500,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 2),
              if (isSelected)
                const Icon(
                  Icons.check_rounded,
                  size: 11,
                  color: AppColors.chipYellowText,
                )
              else if (isSource)
                Text(
                  '원본',
                  style: AppTypography.micro.copyWith(
                    fontSize: 8.5,
                    color: AppColors.protoStepLabel,
                    fontWeight: FontWeight.w700,
                  ),
                )
              else if (hasExisting)
                Container(
                  width: 4,
                  height: 4,
                  decoration: const BoxDecoration(
                    color: AppColors.protoRadioUnselected,
                    shape: BoxShape.circle,
                  ),
                )
              else
                const SizedBox(height: 11),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.dotColor,
    required this.label,
    this.borderColor,
  });

  final Color dotColor;
  final Color? borderColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: dotColor,
            borderRadius: BorderRadius.circular(3),
            border: borderColor != null
                ? Border.all(color: borderColor!, width: 1)
                : null,
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          label,
          style: AppTypography.micro.copyWith(color: AppColors.protoSubtitle),
        ),
      ],
    );
  }
}
