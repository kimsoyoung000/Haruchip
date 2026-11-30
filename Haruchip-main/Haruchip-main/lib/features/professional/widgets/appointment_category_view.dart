import 'package:flutter/material.dart';

import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../models/appointment_model.dart';
import 'add_appointment_modal.dart';

/// 일정 / 약속 슬림 리스트 칩 카테고리 뷰
///
/// - 빈 여백을 대폭 줄인 슬림 리스트 칩 카드
/// - 종료 뱃지: 소프트 슬레이트 그레이 (#E2E8F0 / 텍스트 #475569)
/// - D-Day 뱃지: 파스텔 블루 (#E0E7FF / 텍스트 #4338CA)
class AppointmentCategoryView extends StatefulWidget {
  const AppointmentCategoryView({
    super.key,
    required this.appointments,
    required this.onAppointmentsChanged,
    required this.onOpenAddModal,
  });

  final List<AppointmentItem> appointments;
  final ValueChanged<List<AppointmentItem>> onAppointmentsChanged;
  final VoidCallback onOpenAddModal;

  @override
  State<AppointmentCategoryView> createState() => _AppointmentCategoryViewState();
}

class _AppointmentCategoryViewState extends State<AppointmentCategoryView> {
  final Set<String> _expandedSubTaskIds = {};

  List<AppointmentItem> _getSortedAppointments() {
    final list = List<AppointmentItem>.from(widget.appointments);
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
    final sortedList = _getSortedAppointments();

    if (sortedList.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.cleanWhiteBg,
          borderRadius: BorderRadius.circular(16),
          boxShadow: AppLayoutTokens.luxuryCardShadow,
        ),
        child: Column(
          children: [
            const Icon(Icons.event_note_outlined,
                size: 32, color: AppColors.protoSubtitle),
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
                backgroundColor: const Color(0xFFE0E7FF),
                foregroundColor: const Color(0xFF4338CA),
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

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: sortedList.length,
      separatorBuilder: (_, __) => const SizedBox(height: 7),
      itemBuilder: (context, index) => _buildAppointmentCard(sortedList[index]),
    );
  }

  Widget _buildAppointmentCard(AppointmentItem appointment) {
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

    // 뱃지 컬러: 종료(#E2E8F0 / #475569), 다가오는 D-Day(#E0E7FF / #4338CA)
    final badgeBg =
        isEnded ? const Color(0xFFE2E8F0) : const Color(0xFFE0E7FF);
    final badgeFg =
        isEnded ? const Color(0xFF475569) : const Color(0xFF4338CA);

    final metaParts = <String>[
      '${appointment.formattedDate} · ${appointment.formattedTime}',
      if (appointment.location != null && appointment.location!.isNotEmpty)
        appointment.location!,
    ];

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(14),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        children: [
          // 슬림 리스트 칩 본문
          InkWell(
            onTap: () => _editAppointment(appointment),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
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
                                    ? const Color(0xFF4338CA)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: sub.isDone
                                      ? const Color(0xFF4338CA)
                                      : const Color(0xFFCBD5E1),
                                  width: 1.4,
                                ),
                              ),
                              child: sub.isDone
                                  ? const Icon(Icons.check,
                                      size: 11, color: Colors.white)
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
