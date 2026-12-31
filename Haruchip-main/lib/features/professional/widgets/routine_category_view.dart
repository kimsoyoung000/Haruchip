import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../models/routine_model.dart';
import 'add_routine_modal.dart';

/// 루틴 / 주간 계획표 카테고리 뷰 (1시간 단위 + 24시간 동적 확장 타임테이블 & 요일별 리스트)
class RoutineCategoryView extends ConsumerStatefulWidget {
  const RoutineCategoryView({
    super.key,
    this.categoryId,
    required this.routines,
    required this.onRoutinesChanged,
    required this.onOpenAddModal,
  });

  final String? categoryId;
  final List<RoutineItem> routines;
  final ValueChanged<List<RoutineItem>> onRoutinesChanged;
  final VoidCallback onOpenAddModal;

  @override
  ConsumerState<RoutineCategoryView> createState() => _RoutineCategoryViewState();
}

class _RoutineCategoryViewState extends ConsumerState<RoutineCategoryView> {
  bool _isTimetableView = true;
  int _selectedDayFilter = DateTime.now().weekday;
  bool _isSelectionMode = false;
  final Set<String> _selectedIds = {};

  static const List<String> _dayNames = ['월', '화', '수', '목', '금', '토', '일'];
  static const int _defaultStartHour = 8;
  static const int _defaultEndHour = 22;
  static const double _hourRowHeight = 28.0;

  List<RoutineItem> get _activeRoutines =>
      widget.routines.where((r) => !r.isArchived).toList();

  RoutineItem? _getClosestUpcomingRoutine() {
    final active = _activeRoutines;
    if (active.isEmpty) return null;
    final list = List<RoutineItem>.from(active);
    list.sort((a, b) => a.nextUpcomingDate().compareTo(b.nextUpcomingDate()));
    return list.first;
  }

  /// 기본 뷰(08:00~22:00)를 유지하되, 새벽(00~07시) 또는 심야(22~24시) 루틴이
  /// 등록되어 있으면 해당 시간대까지 동적으로 자동 확장한다.
  ({int startHour, int endHour}) _computeDynamicHourBounds() {
    int startHour = _defaultStartHour;
    int endHour = _defaultEndHour;

    for (final r in _activeRoutines) {
      if (r.startTime.hour < startHour) {
        startHour = r.startTime.hour;
      }
      final endMinuteTotal = r.endTime.hour * 60 + r.endTime.minute;
      final effectiveEndHour = (endMinuteTotal + 59) ~/ 60;
      if (effectiveEndHour > endHour) {
        endHour = effectiveEndHour.clamp(0, 24);
      }
    }

    startHour = startHour.clamp(0, 23);
    if (endHour <= startHour) {
      endHour = (startHour + 1).clamp(1, 24);
    }
    return (startHour: startHour, endHour: endHour);
  }

  void _toggleSelectionMode() {
    setState(() {
      _isSelectionMode = !_isSelectionMode;
      _selectedIds.clear();
    });
  }

  void _toggleSelectItem(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  void _bulkArchiveSelected() {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;
    final newList = widget.routines
        .map((r) => _selectedIds.contains(r.id) ? r.copyWith(isArchived: true) : r)
        .toList();
    widget.onRoutinesChanged(newList);
    setState(() {
      _isSelectionMode = false;
      _selectedIds.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$count개 루틴을 루틴 보관함으로 숨겼습니다.')),
    );
  }

  void _bulkDeleteSelected() {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;
    final newList = widget.routines
        .where((r) => !_selectedIds.contains(r.id))
        .toList();
    widget.onRoutinesChanged(newList);
    setState(() {
      _isSelectionMode = false;
      _selectedIds.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$count개 루틴이 휴지통으로 이동되었습니다. (설정 > 휴지통에서 15일 이내 복원 가능)'),
      ),
    );
  }

  Future<void> _editRoutine(RoutineItem routine) async {
    final updated = await showAddRoutineModal(
      context,
      existingRoutine: routine,
      allowDelete: true,
      onDelete: () {
        final newList =
            widget.routines.where((r) => r.id != routine.id).toList();
        widget.onRoutinesChanged(newList);
      },
    );
    if (updated != null) {
      final newList = widget.routines
          .map((r) => r.id == routine.id ? updated : r)
          .toList();
      widget.onRoutinesChanged(newList);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ref.watch(
      categoryThemeTokensByIdProvider(
        (categoryId: widget.categoryId, categoryKey: 'routine'),
      ),
    );
    final closest = _getClosestUpcomingRoutine();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 다가오는 다음 루틴 슬림 파스텔 배너
        if (closest != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: tokens.cardTintColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: tokens.borderColor),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 16,
                  color: tokens.accentTextColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '다음 루틴 · ${closest.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: tokens.accentTextColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7.5, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: AppColors.cleanWhiteBg,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    closest.nextDDayLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: tokens.accentTextColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],

        // 2. 뷰 모드 토글 바: [주간 시간표] <-> [요일별 리스트]
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              flex: 3,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Container(
                  height: 33,
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _isTimetableView = true),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          decoration: BoxDecoration(
                            color: _isTimetableView
                                ? Colors.white
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '주간 시간표',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: _isTimetableView
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: _isTimetableView
                                  ? AppColors.protoHeading
                                  : AppColors.protoSubtitle,
                            ),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => setState(() => _isTimetableView = false),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          decoration: BoxDecoration(
                            color: !_isTimetableView
                                ? Colors.white
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(7),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '요일별 리스트',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: !_isTimetableView
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: !_isTimetableView
                                  ? AppColors.protoHeading
                                  : AppColors.protoSubtitle,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '총 ${_activeRoutines.length}개',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.protoSubtitle,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (_activeRoutines.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  InkWell(
                    key: const Key('routine_selection_mode_btn'),
                    onTap: _toggleSelectionMode,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4.5,
                      ),
                      decoration: BoxDecoration(
                        color: _isSelectionMode
                            ? tokens.accentColor
                            : tokens.iconBadgeBgColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _isSelectionMode ? '취소' : '선택',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: _isSelectionMode
                              ? tokens.onAccentColor
                              : tokens.accentTextColor,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),

        // 3. 메인 뷰 컨텐츠
        if (_activeRoutines.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: tokens.cardTintColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: tokens.borderColor),
              boxShadow: AppLayoutTokens.luxuryCardShadow,
            ),
            child: Column(
              children: [
                Icon(
                  Icons.alarm_outlined,
                  size: 32,
                  color: tokens.accentTextColor,
                ),
                const SizedBox(height: 8),
                const Text(
                  '등록된 루틴 및 시간표가 없습니다',
                  style: TextStyle(color: AppColors.protoSubtitle, fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: widget.onOpenAddModal,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text(
                    '새 루틴 등록하기',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tokens.accentColor,
                    foregroundColor: tokens.onAccentColor,
                    elevation: 0,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (_isSelectionMode)
          _buildSelectionChecklistView(tokens)
        else if (_isTimetableView)
          _buildWeeklyTimetableGrid(tokens)
        else
          _buildDailyListView(tokens),
      ],
    );
  }

  /// 일괄 선택 모드: 전체 활성 루틴을 체크박스로 선택해 일괄 숨김(보관) / 일괄 삭제
  Widget _buildSelectionChecklistView(CategoryThemeTokens tokens) {
    final active = _activeRoutines;
    final allSelected =
        active.isNotEmpty && active.every((r) => _selectedIds.contains(r.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            InkWell(
              onTap: () {
                setState(() {
                  if (allSelected) {
                    _selectedIds.clear();
                  } else {
                    _selectedIds.addAll(active.map((r) => r.id));
                  }
                });
              },
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      allSelected
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      size: 18,
                      color: const Color(0xFF1E293B),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      allSelected ? '전체 해제' : '전체 선택',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            Text(
              '${_selectedIds.length}개 선택됨',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1E293B),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: active.length,
          separatorBuilder: (_, __) => const SizedBox(height: 7),
          itemBuilder: (context, index) {
            final routine = active[index];
            final isSelected = _selectedIds.contains(routine.id);
            return InkWell(
              onTap: () => _toggleSelectItem(routine.id),
              borderRadius: BorderRadius.circular(13),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFFF2F5F9) : Colors.white,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF1E293B)
                        : const Color(0xFFE5E8EB),
                    width: isSelected ? 1.4 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20,
                      color: isSelected
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFCBD5E1),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            routine.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF191F28),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${routine.formattedDays} · ${routine.formattedTimeRange}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF6B7280),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE5E8EB)),
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const Key('routine_bulk_archive_btn'),
                  onPressed:
                      _selectedIds.isNotEmpty ? _bulkArchiveSelected : null,
                  icon: const Icon(Icons.visibility_off_outlined, size: 16),
                  label: Text(
                    _selectedIds.isNotEmpty
                        ? '숨김 (보관) ${_selectedIds.length}'
                        : '숨김 (보관)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1E293B),
                    side: const BorderSide(color: Color(0xFFE5E8EB)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  key: const Key('routine_bulk_delete_btn'),
                  onPressed:
                      _selectedIds.isNotEmpty ? _bulkDeleteSelected : null,
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: Text(
                    _selectedIds.isNotEmpty
                        ? '삭제 ${_selectedIds.length}'
                        : '삭제',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tokens.subTones.statusDanger.foreground,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFFF1F5F9),
                    disabledForegroundColor: const Color(0xFF94A3B8),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 주간 타임테이블 그리드 (1시간 단위, 기본 08:00~22:00 + 새벽/심야 동적 24시간 확장)
  Widget _buildWeeklyTimetableGrid(CategoryThemeTokens tokens) {
    final bounds = _computeDynamicHourBounds();
    final startHour = bounds.startHour;
    final endHour = bounds.endHour;
    final hourSpan = endHour - startHour;
    final hours = List<int>.generate(hourSpan + 1, (i) => startHour + i);
    final gridHeight = hourSpan * _hourRowHeight;
    final viewportHeight = (gridHeight + _hourRowHeight).clamp(240.0, 440.0);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        children: [
          // 요일 헤더 행
          Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: const BoxDecoration(
              color: AppColors.cleanCanvasBg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              border: Border(bottom: BorderSide(color: AppColors.border)),
            ),
            child: Row(
              children: [
                const SizedBox(width: 38),
                for (int i = 0; i < 7; i++)
                  Expanded(
                    child: Center(
                      child: Text(
                        _dayNames[i],
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: (i + 1) == DateTime.now().weekday
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: (i + 1) == DateTime.now().weekday
                              ? tokens.accentTextColor
                              : (i >= 5
                                  ? tokens.subTones.statusDanger.foreground
                                  : AppColors.protoCardText),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // 1시간 단위 동적 그리드 바디
          LayoutBuilder(
            builder: (context, constraints) {
              const labelWidth = 38.0;
              final totalWidth = constraints.maxWidth - labelWidth;
              final colWidth = totalWidth / 7;
              const pxPerMinute = _hourRowHeight / 60.0;

              return SizedBox(
                height: viewportHeight,
                child: SingleChildScrollView(
                  child: SizedBox(
                    height: gridHeight + _hourRowHeight,
                    child: Stack(
                      children: [
                        // 1시간 단위 배경 가이드 라인
                        Column(
                          children: hours.map((hour) {
                            return Container(
                              height: _hourRowHeight,
                              decoration: const BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(color: Color(0xFFF3F4F6)),
                                ),
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: labelWidth,
                                    child: Text(
                                      '${hour.toString().padLeft(2, '0')}:00',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 9.5,
                                        color: Color(0xFF94A3B8),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Container(
                                      decoration: const BoxDecoration(
                                        border: Border(
                                          left: BorderSide(
                                              color: Color(0xFFF3F4F6)),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),

                        // 루틴 컬러 블록들 (00:00~24:00 전 시간대 지원, 숨김 제외)
                        ..._activeRoutines.expand((routine) {
                          return routine.daysOfWeek.map((day) {
                            final colIndex = day - 1;
                            final left = labelWidth + (colIndex * colWidth);

                            final startMin =
                                (routine.startTime.hour * 60 +
                                        routine.startTime.minute) -
                                    (startHour * 60);
                            final endMin =
                                (routine.endTime.hour * 60 +
                                        routine.endTime.minute) -
                                    (startHour * 60);
                            final maxMin = hourSpan * 60;
                            final safeMaxMin = maxMin > 0 ? maxMin : 0;
                            final clampedStart = startMin.clamp(0, safeMaxMin);
                            final minEnd = (clampedStart + 30)
                                .clamp(clampedStart, safeMaxMin);
                            final rawEnd =
                                endMin < clampedStart ? clampedStart : endMin;
                            final clampedEnd = rawEnd.clamp(minEnd, safeMaxMin);

                            final height =
                                ((clampedEnd - clampedStart) * pxPerMinute)
                                    .clamp(22.0, gridHeight);
                            final maxTop =
                                (gridHeight - height).clamp(0.0, gridHeight);
                            final top =
                                (clampedStart * pxPerMinute).clamp(0.0, maxTop);

                            final color = Color(
                              int.parse(
                                  '0xFF${routine.colorHex.replaceAll('#', '')}'),
                            );

                            return Positioned(
                              top: top,
                              left: left + 1.5,
                              width: colWidth - 3,
                              height: height,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _editRoutine(routine),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.85),
                                    borderRadius: BorderRadius.circular(5),
                                    border: Border.all(
                                      color: Colors.black.withValues(alpha: 0.08),
                                    ),
                                  ),
                                  child: Text(
                                    routine.title,
                                    style: const TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.protoHeading,
                                      height: 1.1,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            );
                          });
                        }),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  /// 요일별 슬림 리스트 뷰
  Widget _buildDailyListView(CategoryThemeTokens tokens) {
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: List.generate(7, (index) {
              final day = index + 1;
              final isSelected = _selectedDayFilter == day;
              final count = _activeRoutines
                  .where((r) => r.daysOfWeek.contains(day))
                  .length;

              return Padding(
                padding: const EdgeInsets.only(right: 5),
                child: InkWell(
                  onTap: () => setState(() => _selectedDayFilter = day),
                  borderRadius: BorderRadius.circular(9),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? tokens.borderAndBadgeColor
                          : AppColors.cleanWhiteBg,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: isSelected
                            ? tokens.accentColor
                            : AppColors.border,
                      ),
                    ),
                    child: Text(
                      '${_dayNames[index]} ($count)',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isSelected
                            ? tokens.accentTextColor
                            : AppColors.protoCardText,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 10),
        () {
          final routinesForDay = _activeRoutines
              .where((r) => r.daysOfWeek.contains(_selectedDayFilter))
              .toList()
            ..sort((a, b) {
              final aMin = a.startTime.hour * 60 + a.startTime.minute;
              final bMin = b.startTime.hour * 60 + b.startTime.minute;
              return aMin.compareTo(bMin);
            });

          if (routinesForDay.isEmpty) {
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 24),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.cleanWhiteBg,
                borderRadius: BorderRadius.circular(14),
                boxShadow: AppLayoutTokens.luxuryCardShadow,
              ),
              child: Text(
                '${_dayNames[_selectedDayFilter - 1]}요일에 예정된 루틴이 없습니다',
                style:
                    const TextStyle(color: AppColors.protoSubtitle, fontSize: 12),
              ),
            );
          }

          return ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: routinesForDay.length,
            separatorBuilder: (_, __) => const SizedBox(height: 6),
            itemBuilder: (context, index) {
              final routine = routinesForDay[index];
              final color = Color(
                int.parse('0xFF${routine.colorHex.replaceAll('#', '')}'),
              );

              return InkWell(
                onTap: () => _editRoutine(routine),
                borderRadius: BorderRadius.circular(13),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppColors.cleanWhiteBg,
                    borderRadius: BorderRadius.circular(13),
                    boxShadow: AppLayoutTokens.luxuryCardShadow,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 32,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              routine.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.heading2.copyWith(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.protoHeading,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${routine.formattedTimeRange}${routine.location != null && routine.location!.isNotEmpty ? ' · ${routine.location}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.protoSubtitle,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceMuted,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          routine.formattedDays,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.protoCardText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        }(),
      ],
    );
  }
}
