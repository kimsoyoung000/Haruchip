import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../models/appointment_model.dart';
import 'add_appointment_modal.dart';

/// 일정 / 약속 슬림 리스트 칩 카테고리 뷰
class AppointmentCategoryView extends ConsumerStatefulWidget {
  const AppointmentCategoryView({
    super.key,
    this.categoryId,
    required this.appointments,
    required this.onAppointmentsChanged,
    required this.onOpenAddModal,
  });

  final String? categoryId;
  final List<AppointmentItem> appointments;
  final ValueChanged<List<AppointmentItem>> onAppointmentsChanged;
  final VoidCallback onOpenAddModal;

  @override
  ConsumerState<AppointmentCategoryView> createState() =>
      _AppointmentCategoryViewState();
}

class _AppointmentCategoryViewState
    extends ConsumerState<AppointmentCategoryView> {
  final Set<String> _expandedSubTaskIds = {};
  bool _isSelectionMode = false;
  final Set<String> _selectedIds = {};

  List<AppointmentItem> _getSortedAppointments() {
    final list = widget.appointments.where((a) => !a.isArchived).toList();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    list.sort((a, b) {
      final targetA = DateTime(a.date.year, a.date.month, a.date.day);
      final targetB = DateTime(b.date.year, b.date.month, b.date.day);
      final isPastA = targetA.isBefore(today);
      final isPastB = targetB.isBefore(today);

      if (isPastA != isPastB) {
        return isPastA ? 1 : -1;
      }

      final dateComp = a.date.compareTo(b.date);
      if (dateComp != 0) return dateComp;

      if (a.time != null && b.time != null) {
        final aMinutes = a.time!.hour * 60 + a.time!.minute;
        final bMinutes = b.time!.hour * 60 + b.time!.minute;
        return aMinutes.compareTo(bMinutes);
      }
      return 0;
    });

    return list;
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
    final newList = widget.appointments
        .map((a) => _selectedIds.contains(a.id) ? a.copyWith(isArchived: true) : a)
        .toList();
    widget.onAppointmentsChanged(newList);
    setState(() {
      _isSelectionMode = false;
      _selectedIds.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$count개 일정을 일정 / 약속 보관함으로 숨겼습니다.')),
    );
  }

  void _bulkDeleteSelected() {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;
    final newList = widget.appointments
        .where((a) => !_selectedIds.contains(a.id))
        .toList();
    widget.onAppointmentsChanged(newList);
    setState(() {
      _isSelectionMode = false;
      _selectedIds.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$count개 일정이 휴지통으로 이동되었습니다. (설정 > 휴지통에서 15일 이내 복원 가능)'),
      ),
    );
  }

  void _toggleSubTask(AppointmentItem appointment, int index) {
    final updatedSubTasks = List<SubTaskItem>.from(appointment.subTasks);
    final current = updatedSubTasks[index];
    updatedSubTasks[index] = current.copyWith(isDone: !current.isDone);

    final updated = appointment.copyWith(subTasks: updatedSubTasks);
    final newList = widget.appointments
        .map((a) => a.id == appointment.id ? updated : a)
        .toList();
    widget.onAppointmentsChanged(newList);
  }

  Future<void> _editAppointment(AppointmentItem appointment) async {
    final updated = await showAddAppointmentModal(
      context,
      existingAppointment: appointment,
      allowDelete: true,
      onDelete: () {
        final newList =
            widget.appointments.where((a) => a.id != appointment.id).toList();
        widget.onAppointmentsChanged(newList);
      },
    );
    if (updated != null) {
      final newList = widget.appointments
          .map((a) => a.id == appointment.id ? updated : a)
          .toList();
      widget.onAppointmentsChanged(newList);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ref.watch(
      categoryThemeTokensByIdProvider((
        categoryId: widget.categoryId,
        categoryKey: 'plan',
      )),
    );
    final sortedList = _getSortedAppointments();

    if (sortedList.isEmpty) {
      return Container(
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
            Icon(Icons.event_note_outlined,
                size: 32, color: tokens.accentTextColor),
            const SizedBox(height: 8),
            const Text(
              '예정된 일정 및 약속이 없습니다',
              style: TextStyle(color: AppColors.protoSubtitle, fontSize: 12.5),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: widget.onOpenAddModal,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text(
                '새 일정 등록하기',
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
      );
    }

    final allSelected =
        sortedList.isNotEmpty && sortedList.every((a) => _selectedIds.contains(a.id));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '예정 및 진행 일정 ${sortedList.length}개',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF475569),
              ),
            ),
            const Spacer(),
            if (_isSelectionMode) ...[
              InkWell(
                onTap: () {
                  setState(() {
                    if (allSelected) {
                      _selectedIds.clear();
                    } else {
                      _selectedIds.addAll(sortedList.map((a) => a.id));
                    }
                  });
                },
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Text(
                    allSelected ? '전체 해제' : '전체 선택',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            InkWell(
              key: const Key('appointment_selection_mode_btn'),
              onTap: _toggleSelectionMode,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
        const SizedBox(height: 10),
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: sortedList.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (context, index) =>
              _buildAppointmentCard(sortedList[index], tokens),
        ),
        if (_isSelectionMode) ...[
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
                    key: const Key('appointment_bulk_archive_btn'),
                    onPressed: _selectedIds.isNotEmpty ? _bulkArchiveSelected : null,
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
                    key: const Key('appointment_bulk_delete_btn'),
                    onPressed: _selectedIds.isNotEmpty ? _bulkDeleteSelected : null,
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
      ],
    );
  }

  Widget _buildAppointmentCard(
    AppointmentItem appointment,
    CategoryThemeTokens tokens,
  ) {
    final isSelected = _selectedIds.contains(appointment.id);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(
      appointment.date.year,
      appointment.date.month,
      appointment.date.day,
    );
    final countdownLabel = appointment.realtimeCountdownLabel;
    final isEnded = target.isBefore(today) ||
        countdownLabel == '종료' ||
        countdownLabel.startsWith('D+');

    final isExpanded = _expandedSubTaskIds.contains(appointment.id);
    final doneSubTaskCount = appointment.subTasks.where((s) => s.isDone).length;
    final totalSubTaskCount = appointment.subTasks.length;

    final badgeBg =
        isEnded ? const Color(0xFFE2E8F0) : tokens.borderAndBadgeColor;
    final badgeFg =
        isEnded ? const Color(0xFF475569) : tokens.accentTextColor;

    final metaParts = <String>[
      '${appointment.formattedDate} · ${appointment.formattedTime}',
      if (appointment.location != null && appointment.location!.isNotEmpty)
        appointment.location!,
    ];

    return Container(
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
      child: Column(
        children: [
          // 슬림 리스트 칩 본문
          InkWell(
            onTap: _isSelectionMode
                ? () => _toggleSelectItem(appointment.id)
                : () => _editAppointment(appointment),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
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
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              appointment.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: isEnded
                                    ? const Color(0xFF94A3B8)
                                    : AppColors.protoHeading,
                              ),
                            ),
                            const SizedBox(height: 2.5),
                            Text(
                              metaParts.join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.protoSubtitle,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          countdownLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: badgeFg,
                          ),
                        ),
                      ),
                    ],
                  ),

                  // 함께하는 사람 칩 (있을 때만 1줄 컴팩트)
                  if (appointment.withPeople.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: appointment.withPeople.map((person) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6.5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.cleanCanvasBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            person,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF475569),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // 하위 할 일 아코디언 바 (슬림)
          if (appointment.subTasks.isNotEmpty) ...[
            const Divider(height: 1, color: Color(0xFFF3F4F6)),
            InkWell(
              onTap: () {
                setState(() {
                  if (isExpanded) {
                    _expandedSubTaskIds.remove(appointment.id);
                  } else {
                    _expandedSubTaskIds.add(appointment.id);
                  }
                });
              },
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.checklist_rounded,
                          size: 14,
                          color: AppColors.protoSubtitle,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '할 일 ($doneSubTaskCount/$totalSubTaskCount)',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.protoCardText,
                          ),
                        ),
                      ],
                    ),
                    Icon(
                      isExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 16,
                      color: AppColors.protoSubtitle,
                    ),
                  ],
                ),
              ),
            ),
            if (isExpanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Column(
                  children: List.generate(appointment.subTasks.length, (sIdx) {
                    final sub = appointment.subTasks[sIdx];
                    return GestureDetector(
                      onTap: () => _toggleSubTask(appointment, sIdx),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Container(
                              width: 16,
                              height: 16,
                              decoration: BoxDecoration(
                                color: sub.isDone
                                    ? tokens.accentColor
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: sub.isDone
                                      ? tokens.accentColor
                                      : const Color(0xFFCBD5E1),
                                  width: 1.4,
                                ),
                              ),
                              child: sub.isDone
                                  ? Icon(Icons.check,
                                      size: 11, color: tokens.onAccentColor)
                                  : null,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                sub.title,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: sub.isDone
                                      ? const Color(0xFF94A3B8)
                                      : AppColors.protoHeading,
                                  decoration: sub.isDone
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
