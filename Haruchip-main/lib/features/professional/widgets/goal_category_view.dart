import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/typography.dart';
import '../models/goal_model.dart';
import 'add_goal_modal.dart';

/// 목표 / 버킷리스트 노션 스타일 카테고리 뷰
class GoalCategoryView extends ConsumerStatefulWidget {
  const GoalCategoryView({
    super.key,
    this.categoryId,
    required this.goals,
    required this.onGoalsChanged,
    required this.onOpenAddModal,
  });

  final String? categoryId;
  final List<GoalItem> goals;
  final ValueChanged<List<GoalItem>> onGoalsChanged;
  final VoidCallback onOpenAddModal;

  @override
  ConsumerState<GoalCategoryView> createState() => _GoalCategoryViewState();
}

class _GoalCategoryViewState extends ConsumerState<GoalCategoryView> {
  int _selectedFilterIndex = 0; // 0=전체, 1=올해 목표, 2=매달 목표, 3=버킷리스트
  int _selectedMonth = DateTime.now().month;
  bool _isSelectionMode = false;
  final Set<String> _selectedIds = {};

  final List<String> _filters = ['전체', '올해 목표', '매달 목표', '버킷리스트'];

  List<GoalItem> _getVisibleGoals() {
    return widget.goals.where((g) => !g.isArchived).toList();
  }

  List<GoalItem> _getFilteredGoals() {
    final activeGoals = _getVisibleGoals();
    List<GoalItem> list;

    switch (_selectedFilterIndex) {
      case 1:
        list = activeGoals.where((g) => g.goalType == GoalType.yearly).toList();
        break;
      case 2:
        list = activeGoals
            .where((g) => g.goalType == GoalType.monthly && (g.targetMonth == null || g.targetMonth == _selectedMonth))
            .toList();
        break;
      case 3:
        list = activeGoals.where((g) => g.goalType == GoalType.bucket).toList();
        break;
      case 0:
      default:
        list = List.from(activeGoals);
        break;
    }

    // 미완료 항목 우선, 완료 항목은 하단으로 자동 정렬
    list.sort((a, b) {
      if (a.isCompleted != b.isCompleted) {
        return a.isCompleted ? 1 : -1;
      }
      if (a.deadline != null && b.deadline != null) {
        return a.deadline!.compareTo(b.deadline!);
      }
      if (a.deadline != null) return -1;
      if (b.deadline != null) return 1;
      return 0;
    });

    return list;
  }

  void _toggleGoal(GoalItem goal) {
    final newCompleted = !goal.isCompleted;
    final updated = goal.copyWith(
      isCompleted: newCompleted,
      status: newCompleted ? GoalStatus.completed : GoalStatus.inProgress,
      completedAt: newCompleted ? DateTime.now() : null,
      clearCompletedAt: !newCompleted,
    );
    final newList = widget.goals.map((g) => g.id == goal.id ? updated : g).toList();
    widget.onGoalsChanged(newList);
  }

  void _cycleStatus(GoalItem goal) {
    final nextStatus = switch (goal.status) {
      GoalStatus.notStarted => GoalStatus.inProgress,
      GoalStatus.inProgress => GoalStatus.completed,
      GoalStatus.completed => GoalStatus.notStarted,
    };
    final isCompleted = nextStatus == GoalStatus.completed;
    final updated = goal.copyWith(
      status: nextStatus,
      isCompleted: isCompleted,
      completedAt: isCompleted ? DateTime.now() : null,
      clearCompletedAt: !isCompleted,
    );
    final newList = widget.goals.map((g) => g.id == goal.id ? updated : g).toList();
    widget.onGoalsChanged(newList);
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
    final newList = widget.goals
        .map((g) => _selectedIds.contains(g.id) ? g.copyWith(isArchived: true) : g)
        .toList();
    widget.onGoalsChanged(newList);
    setState(() {
      _isSelectionMode = false;
      _selectedIds.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$count개 목표를 목표 보관함으로 숨겼습니다.')),
    );
  }

  void _bulkDeleteSelected() {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;
    final newList =
        widget.goals.where((g) => !_selectedIds.contains(g.id)).toList();
    widget.onGoalsChanged(newList);
    setState(() {
      _isSelectionMode = false;
      _selectedIds.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$count개 목표가 휴지통으로 이동되었습니다. (설정 > 휴지통에서 30일 이내 복원 가능)'),
      ),
    );
  }

  String _formatCompletedDate(GoalItem goal) {
    final dt = goal.completedAt ?? goal.deadline;
    if (dt == null) return '완료';
    final y = dt.year;
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y.$m.$d';
  }

  Future<void> _editGoal(GoalItem goal) async {
    final updated = await showAddGoalModal(
      context,
      existingGoal: goal,
      allowDelete: true,
      onDelete: () {
        final newList = widget.goals.where((g) => g.id != goal.id).toList();
        widget.onGoalsChanged(newList);
      },
    );
    if (updated != null) {
      final newList = widget.goals.map((g) => g.id == goal.id ? updated : g).toList();
      widget.onGoalsChanged(newList);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ref.watch(
      categoryThemeTokensByIdProvider((
        categoryId: widget.categoryId,
        categoryKey: 'goal',
      )),
    );
    final visibleGoals = _getVisibleGoals();
    final filteredGoals = _getFilteredGoals();
    final completedCount = visibleGoals.where((g) => g.isCompleted).length;
    final totalCount = visibleGoals.length;
    final allFilteredSelected = filteredGoals.isNotEmpty &&
        filteredGoals.every((g) => _selectedIds.contains(g.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 달성률 헤더 요약 + 일괄 선택 토글
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: tokens.cardTintColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: tokens.borderColor),
          ),
          child: Row(
            children: [
              const Text('🎯', style: TextStyle(fontSize: 16)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '전체 목표 달성률',
                      style: AppTypography.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.protoHeading,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      '$completedCount / $totalCount 달성 (${totalCount > 0 ? ((completedCount / totalCount) * 100).toInt() : 0}%)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: tokens.accentTextColor,
                      ),
                    ),
                  ],
                ),
              ),
              if (visibleGoals.isNotEmpty)
                InkWell(
                  key: const Key('goal_selection_mode_btn'),
                  onTap: _toggleSelectionMode,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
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
          ),
        ),
        const SizedBox(height: 12),

        // 2. 상단 미니멀 탭 필터: [전체] | [올해 목표] | [매달 목표] | [버킷리스트]
        Container(
          height: 38,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: List.generate(_filters.length, (index) {
              final isSelected = _selectedFilterIndex == index;
              return Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _selectedFilterIndex = index),
                  child: Container(
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _filters[index],
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected
                            ? const Color(0xFF191F28)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ),

        // 매달 목표 선택 시 월별 서브 필터 칩
        if (_selectedFilterIndex == 2) ...[
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: List.generate(12, (index) {
                final month = index + 1;
                final isSelected = _selectedMonth == month;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('$month월', style: const TextStyle(fontSize: 11)),
                    selected: isSelected,
                    onSelected: (val) => setState(() => _selectedMonth = month),
                    selectedColor: tokens.accentColor,
                    labelStyle: TextStyle(
                      color: isSelected
                          ? tokens.onAccentColor
                          : const Color(0xFF475569),
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                    backgroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                  ),
                );
              }),
            ),
          ),
        ],

        if (_isSelectionMode && filteredGoals.isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              InkWell(
                onTap: () {
                  setState(() {
                    if (allFilteredSelected) {
                      for (final g in filteredGoals) {
                        _selectedIds.remove(g.id);
                      }
                    } else {
                      for (final g in filteredGoals) {
                        _selectedIds.add(g.id);
                      }
                    }
                  });
                },
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        allFilteredSelected
                            ? Icons.check_box_rounded
                            : Icons.check_box_outline_blank_rounded,
                        size: 18,
                        color: const Color(0xFF1E293B),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        allFilteredSelected ? '전체 해제' : '전체 선택',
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
        ],
        const SizedBox(height: 12),

        // 3. 담백한 순백색 목표 리스트 (형광펜 제거 · 완료 스타일 단정화)
        if (filteredGoals.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE5E8EB)),
            ),
            child: Column(
              children: [
                const Icon(Icons.flag_outlined, size: 34, color: Colors.grey),
                const SizedBox(height: 10),
                const Text(
                  '등록된 목표가 없습니다',
                  style: TextStyle(color: Colors.grey, fontSize: 13),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: widget.onOpenAddModal,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('새 목표 등록하기'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1E293B),
                    side: const BorderSide(color: Color(0xFFE5E8EB)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filteredGoals.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final goal = filteredGoals[index];
              return _buildGoalRow(goal, tokens);
            },
          ),

        // 4. 일괄 선택 하단 액션 바 (숨김/보관 · 삭제)
        if (_isSelectionMode) ...[
          const SizedBox(height: 14),
          _buildBulkActionBar(
            tokens: tokens,
            selectedCount: _selectedIds.length,
            archiveButtonKey: const Key('goal_bulk_archive_btn'),
            deleteButtonKey: const Key('goal_bulk_delete_btn'),
            onArchive: _bulkArchiveSelected,
            onDelete: _bulkDeleteSelected,
          ),
        ],
      ],
    );
  }

  Widget _buildBulkActionBar({
    required CategoryThemeTokens tokens,
    required int selectedCount,
    required Key archiveButtonKey,
    required Key deleteButtonKey,
    required VoidCallback onArchive,
    required VoidCallback onDelete,
  }) {
    final enabled = selectedCount > 0;
    return Container(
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
              key: archiveButtonKey,
              onPressed: enabled ? onArchive : null,
              icon: const Icon(Icons.visibility_off_outlined, size: 16),
              label: Text(
                enabled ? '숨김 (보관) $selectedCount' : '숨김 (보관)',
                style:
                    const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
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
              key: deleteButtonKey,
              onPressed: enabled ? onDelete : null,
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: Text(
                enabled ? '삭제 $selectedCount' : '삭제',
                style:
                    const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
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
    );
  }

  Widget _buildGoalRow(GoalItem goal, CategoryThemeTokens tokens) {
    final isSelected = _selectedIds.contains(goal.id);

    return InkWell(
      onTap: _isSelectionMode
          ? () => _toggleSelectItem(goal.id)
          : () => _editGoal(goal),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: _isSelectionMode && isSelected
              ? tokens.cardTintStrongColor
              : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _isSelectionMode && isSelected
                ? tokens.accentColor
                : tokens.borderColor,
            width: _isSelectionMode && isSelected ? 1.4 : 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (_isSelectionMode) ...[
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
            ] else ...[
              // 1. 담백한 완료 체크박스
              GestureDetector(
                onTap: () => _toggleGoal(goal),
                child: Container(
                  width: 21,
                  height: 21,
                  decoration: BoxDecoration(
                    color: goal.isCompleted
                        ? const Color(0xFF64748B)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: goal.isCompleted
                          ? const Color(0xFF64748B)
                          : const Color(0xFFCBD5E1),
                      width: 1.6,
                    ),
                  ),
                  child: goal.isCompleted
                      ? const Icon(Icons.check_rounded,
                          size: 14, color: Colors.white)
                      : null,
                ),
              ),
              const SizedBox(width: 12),
            ],

            // 2. 순백 바탕 위 깔끔한 제목 (형광펜 배경 제거)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    goal.title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight:
                          goal.isCompleted ? FontWeight.w500 : FontWeight.w600,
                      color: goal.isCompleted
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF191F28),
                      decoration: goal.isCompleted
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                      decorationColor: const Color(0xFF94A3B8),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (!goal.isCompleted && goal.showInCalendar) ...[
                    const SizedBox(height: 3),
                    const Row(
                      children: [
                        Icon(
                          Icons.calendar_today,
                          size: 10,
                          color: Color(0xFF8B95A1),
                        ),
                        SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            '캘린더 연동됨',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Color(0xFF8B95A1),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),

            // 3. 완료 항목은 중복 배지 없이 날짜 1개만 담백하게 표시
            if (goal.isCompleted)
              Text(
                _formatCompletedDate(goal),
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF94A3B8),
                ),
              )
            else ...[
              // 진행 전/중 상태 태그 (미완료 항목만)
              GestureDetector(
                onTap: _isSelectionMode ? null : () => _cycleStatus(goal),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7.5,
                    vertical: 3.5,
                  ),
                  decoration: BoxDecoration(
                    color: goal.status == GoalStatus.inProgress
                        ? tokens.borderAndBadgeColor
                        : const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    goal.status.labelKo,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: goal.status == GoalStatus.inProgress
                          ? tokens.accentTextColor
                          : const Color(0xFF64748B),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                goal.dDayLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: goal.deadline == null
                      ? const Color(0xFF94A3B8)
                      : tokens.accentTextColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
