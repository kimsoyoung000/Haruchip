import 'package:flutter/material.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../design_system/colors.dart';
import '../models/appointment_model.dart';
import '../models/goal_model.dart';
import '../models/routine_model.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 카테고리별 맞춤형 보관함 모달 (목표 보관함 · 일정 / 약속 보관함 · 루틴 보관함)
///
/// - 보관함은 사용자가 목록에서 숨김(보관) 처리하거나 완료/종료된 항목을 모아두는 공간
/// - 삭제된 항목은 설정 > 휴지통으로 이동하여 15일 이내 복원/영구 삭제 가능
/// - 단일/일괄 숨김 해제(목록으로 되돌리기) 및 단일/일괄 삭제(휴지통 이동) 지원
Future<void> showProfessionalArchiveModal(
  BuildContext context, {
  String categoryKey = 'goal',
  List<GoalItem> goals = const [],
  List<AppointmentItem> appointments = const [],
  List<RoutineItem> routines = const [],
  ValueChanged<List<GoalItem>>? onGoalsChanged,
  ValueChanged<List<AppointmentItem>>? onAppointmentsChanged,
  ValueChanged<List<RoutineItem>>? onRoutinesChanged,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _ProfessionalArchiveModal(
      categoryKey: categoryKey,
      goals: goals,
      appointments: appointments,
      routines: routines,
      onGoalsChanged: onGoalsChanged,
      onAppointmentsChanged: onAppointmentsChanged,
      onRoutinesChanged: onRoutinesChanged,
    ),
  );
}

class _ProfessionalArchiveModal extends StatefulWidget {
  const _ProfessionalArchiveModal({
    required this.categoryKey,
    required this.goals,
    required this.appointments,
    required this.routines,
    this.onGoalsChanged,
    this.onAppointmentsChanged,
    this.onRoutinesChanged,
  });

  final String categoryKey;
  final List<GoalItem> goals;
  final List<AppointmentItem> appointments;
  final List<RoutineItem> routines;
  final ValueChanged<List<GoalItem>>? onGoalsChanged;
  final ValueChanged<List<AppointmentItem>>? onAppointmentsChanged;
  final ValueChanged<List<RoutineItem>>? onRoutinesChanged;

  @override
  State<_ProfessionalArchiveModal> createState() =>
      _ProfessionalArchiveModalState();
}

class _ProfessionalArchiveModalState extends State<_ProfessionalArchiveModal> {
  final TextEditingController _searchController = TextEditingController();
  int _tabIndex = 0; // 0 = 숨긴 항목, 1 = 달성/지난/종료 항목
  bool _isSelectionMode = false;
  final Set<String> _selectedIds = {};

  late List<GoalItem> _goals;
  late List<AppointmentItem> _appointments;
  late List<RoutineItem> _routines;

  bool get _isGoal => widget.categoryKey == 'goal';
  bool get _isRoutine => widget.categoryKey == 'routine';
  bool get _isAppointment =>
      widget.categoryKey == 'plan' || widget.categoryKey == 'appointment';

  String get _modalTitle {
    if (_isGoal) return '목표 보관함';
    if (_isRoutine) return '루틴 보관함';
    if (_isAppointment) return '일정 / 약속 보관함';
    return '보관함';
  }

  String get _searchHint {
    if (_isGoal) return '보관된 목표 검색...';
    if (_isRoutine) return '보관된 루틴 검색...';
    return '보관된 일정 및 약속 검색...';
  }

  String get _firstTabName {
    if (_isGoal) return '숨긴 목표';
    if (_isRoutine) return '숨긴 루틴';
    return '숨긴 일정';
  }

  String get _secondTabName {
    if (_isGoal) return '달성 목표';
    if (_isRoutine) return '종료된 루틴';
    return '지난 일정';
  }

  @override
  void initState() {
    super.initState();
    _goals = List<GoalItem>.from(widget.goals);
    _appointments = List<AppointmentItem>.from(widget.appointments);
    _routines = List<RoutineItem>.from(widget.routines);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // --- Goal filters & mutations ---
  List<GoalItem> _hiddenGoals(String query) {
    return _goals.where((g) {
      if (!g.isArchived) return false;
      return query.isEmpty || g.title.toLowerCase().contains(query);
    }).toList();
  }

  List<GoalItem> _completedGoals(String query) {
    final list = _goals.where((g) {
      if (g.isArchived) return false;
      final done = g.isCompleted || g.status == GoalStatus.completed;
      if (!done) return false;
      return query.isEmpty || g.title.toLowerCase().contains(query);
    }).toList();
    list.sort((a, b) {
      final dateA = a.completedAt ?? a.deadline ?? DateTime(2000);
      final dateB = b.completedAt ?? b.deadline ?? DateTime(2000);
      return dateB.compareTo(dateA);
    });
    return list;
  }

  void _unhideGoal(GoalItem goal) {
    final updated = goal.isArchived
        ? goal.copyWith(isArchived: false)
        : goal.copyWith(
            isArchived: false,
            isCompleted: false,
            status: GoalStatus.inProgress,
            clearCompletedAt: true,
          );
    setState(() {
      _goals = _goals.map((g) => g.id == goal.id ? updated : g).toList();
      _selectedIds.remove(goal.id);
    });
    widget.onGoalsChanged?.call(_goals);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("'${goal.title}' 항목을 목표 목록으로 되돌렸습니다.")),
    );
  }

  void _deleteGoal(GoalItem goal) {
    setState(() {
      _goals = _goals.where((g) => g.id != goal.id).toList();
      _selectedIds.remove(goal.id);
    });
    widget.onGoalsChanged?.call(_goals);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("'${goal.title}' 항목을 휴지통으로 이동했습니다.")),
    );
  }

  // --- Appointment filters & mutations ---
  List<AppointmentItem> _hiddenAppointments(String query) {
    return _appointments.where((a) {
      if (!a.isArchived) return false;
      return query.isEmpty ||
          a.title.toLowerCase().contains(query) ||
          (a.location != null && a.location!.toLowerCase().contains(query));
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  List<AppointmentItem> _pastAppointments(String query) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return _appointments.where((a) {
      if (a.isArchived) return false;
      final aDate = DateTime(a.date.year, a.date.month, a.date.day);
      if (!aDate.isBefore(today)) return false;
      return query.isEmpty ||
          a.title.toLowerCase().contains(query) ||
          (a.location != null && a.location!.toLowerCase().contains(query));
    }).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
  }

  void _unhideAppointment(AppointmentItem appt) {
    final updated = appt.copyWith(isArchived: false);
    setState(() {
      _appointments =
          _appointments.map((a) => a.id == appt.id ? updated : a).toList();
      _selectedIds.remove(appt.id);
    });
    widget.onAppointmentsChanged?.call(_appointments);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("'${appt.title}' 항목을 일정 목록으로 되돌렸습니다.")),
    );
  }

  void _deleteAppointment(AppointmentItem appt) {
    setState(() {
      _appointments = _appointments.where((a) => a.id != appt.id).toList();
      _selectedIds.remove(appt.id);
    });
    widget.onAppointmentsChanged?.call(_appointments);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("'${appt.title}' 항목을 휴지통으로 이동했습니다.")),
    );
  }

  // --- Routine filters & mutations ---
  List<RoutineItem> _hiddenRoutines(String query) {
    return _routines.where((r) {
      if (!r.isArchived) return false;
      return query.isEmpty ||
          r.title.toLowerCase().contains(query) ||
          (r.location != null && r.location!.toLowerCase().contains(query));
    }).toList();
  }

  List<RoutineItem> _endedRoutines(String query) {
    return _routines.where((r) {
      if (r.isArchived) return false;
      if (r.daysOfWeek.isNotEmpty) return false;
      return query.isEmpty ||
          r.title.toLowerCase().contains(query) ||
          (r.location != null && r.location!.toLowerCase().contains(query));
    }).toList();
  }

  void _unhideRoutine(RoutineItem routine) {
    final updated = routine.copyWith(isArchived: false);
    setState(() {
      _routines =
          _routines.map((r) => r.id == routine.id ? updated : r).toList();
      _selectedIds.remove(routine.id);
    });
    widget.onRoutinesChanged?.call(_routines);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("'${routine.title}' 루틴을 목록으로 되돌렸습니다.")),
    );
  }

  void _deleteRoutine(RoutineItem routine) {
    setState(() {
      _routines = _routines.where((r) => r.id != routine.id).toList();
      _selectedIds.remove(routine.id);
    });
    widget.onRoutinesChanged?.call(_routines);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("'${routine.title}' 루틴을 휴지통으로 이동했습니다.")),
    );
  }

  // --- Bulk actions ---
  List<String> _currentVisibleIds(String query) {
    if (_isGoal) {
      final list = _tabIndex == 0 ? _hiddenGoals(query) : _completedGoals(query);
      return list.map((g) => g.id).toList();
    }
    if (_isRoutine) {
      final list =
          _tabIndex == 0 ? _hiddenRoutines(query) : _endedRoutines(query);
      return list.map((r) => r.id).toList();
    }
    final list =
        _tabIndex == 0 ? _hiddenAppointments(query) : _pastAppointments(query);
    return list.map((a) => a.id).toList();
  }

  void _bulkUnhideSelected() {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;

    if (_isGoal) {
      setState(() {
        _goals = _goals.map((g) {
          if (!_selectedIds.contains(g.id)) return g;
          return g.isArchived
              ? g.copyWith(isArchived: false)
              : g.copyWith(
                  isArchived: false,
                  isCompleted: false,
                  status: GoalStatus.inProgress,
                  clearCompletedAt: true,
                );
        }).toList();
        _isSelectionMode = false;
        _selectedIds.clear();
      });
      widget.onGoalsChanged?.call(_goals);
    } else if (_isRoutine) {
      setState(() {
        _routines = _routines
            .map((r) =>
                _selectedIds.contains(r.id) ? r.copyWith(isArchived: false) : r)
            .toList();
        _isSelectionMode = false;
        _selectedIds.clear();
      });
      widget.onRoutinesChanged?.call(_routines);
    } else {
      setState(() {
        _appointments = _appointments
            .map((a) =>
                _selectedIds.contains(a.id) ? a.copyWith(isArchived: false) : a)
            .toList();
        _isSelectionMode = false;
        _selectedIds.clear();
      });
      widget.onAppointmentsChanged?.call(_appointments);
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$count개 항목을 목록으로 되돌렸습니다.')),
    );
  }

  void _bulkDeleteSelected() {
    if (_selectedIds.isEmpty) return;
    final count = _selectedIds.length;

    if (_isGoal) {
      setState(() {
        _goals = _goals.where((g) => !_selectedIds.contains(g.id)).toList();
        _isSelectionMode = false;
        _selectedIds.clear();
      });
      widget.onGoalsChanged?.call(_goals);
    } else if (_isRoutine) {
      setState(() {
        _routines =
            _routines.where((r) => !_selectedIds.contains(r.id)).toList();
        _isSelectionMode = false;
        _selectedIds.clear();
      });
      widget.onRoutinesChanged?.call(_routines);
    } else {
      setState(() {
        _appointments =
            _appointments.where((a) => !_selectedIds.contains(a.id)).toList();
        _isSelectionMode = false;
        _selectedIds.clear();
      });
      widget.onAppointmentsChanged?.call(_appointments);
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$count개 항목이 휴지통으로 이동되었습니다. (설정 > 휴지통에서 15일 이내 복원 가능)'),
      ),
    );
  }

  void _toggleSelect(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CategoryThemeRegistry.instance.activeTokensForKey(
      widget.categoryKey,
    );
    final query = _searchController.text.trim().toLowerCase();

    final int firstCount;
    final int secondCount;
    if (_isGoal) {
      firstCount = _hiddenGoals(query).length;
      secondCount = _completedGoals(query).length;
    } else if (_isRoutine) {
      firstCount = _hiddenRoutines(query).length;
      secondCount = _endedRoutines(query).length;
    } else {
      firstCount = _hiddenAppointments(query).length;
      secondCount = _pastAppointments(query).length;
    }

    final visibleIds = _currentVisibleIds(query);
    final allSelected = visibleIds.isNotEmpty &&
        visibleIds.every((id) => _selectedIds.contains(id));

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            // 상단 바 (카테고리별 맞춤형 타이틀 + 선택 모드 토글 + 닫기)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Column(
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD1D5DB),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.inventory_2_outlined,
                        size: 19,
                        color: Color(0xFF1E293B),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _modalTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF191F28),
                          ),
                        ),
                      ),
                      if (visibleIds.isNotEmpty || _isSelectionMode)
                        InkWell(
                          key: const Key('archive_selection_mode_btn'),
                          onTap: () {
                            setState(() {
                              _isSelectionMode = !_isSelectionMode;
                              _selectedIds.clear();
                            });
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _isSelectionMode
                                  ? const Color(0xFF1E293B)
                                  : const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              _isSelectionMode ? '취소' : '선택',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _isSelectionMode
                                    ? Colors.white
                                    : const Color(0xFF334155),
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(width: 4),
                      IconButton(
                        onPressed: () => dismissBottomSheetSafely(context),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.protoSubtitle,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 보관함 vs 휴지통 역할 구분 안내 배너
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: const Color(0xFFF7F8FA),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE5E8EB)),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.info_outline_rounded,
                      size: 15,
                      color: Color(0xFF64748B),
                    ),
                    SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        '삭제된 항목은 설정 > 휴지통에서 15일 이내 복원할 수 있습니다',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF475569),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 검색창
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: _searchHint,
                  hintStyle: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF94A3B8),
                  ),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    size: 18,
                    color: Color(0xFF64748B),
                  ),
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFFF7F8FA),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE5E8EB)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE5E8EB)),
                  ),
                ),
              ),
            ),

            // 카테고리별 2탭 바 (숨긴 항목 | 달성·지난·종료 항목)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20),
              padding: const EdgeInsets.all(3),
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  _buildTabButton(0, '$_firstTabName ($firstCount)'),
                  _buildTabButton(1, '$_secondTabName ($secondCount)'),
                ],
              ),
            ),

            if (_isSelectionMode && visibleIds.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Row(
                  children: [
                    InkWell(
                      onTap: () {
                        setState(() {
                          if (allSelected) {
                            _selectedIds.removeAll(visibleIds);
                          } else {
                            _selectedIds.addAll(visibleIds);
                          }
                        });
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 4,
                        ),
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
              ),
            ],
            const SizedBox(height: 10),

            // 리스트 영역
            Expanded(
              child: _buildBodyList(query),
            ),

            // 일괄 선택 하단 액션 바 (숨김 해제 · 삭제)
            if (_isSelectionMode)
              Container(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: Color(0xFFF2F4F6))),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('archive_bulk_unhide_btn'),
                        onPressed: _selectedIds.isNotEmpty
                            ? _bulkUnhideSelected
                            : null,
                        icon: const Icon(Icons.unarchive_outlined, size: 16),
                        label: Text(
                          _selectedIds.isNotEmpty
                              ? '목록으로 되돌리기 (${_selectedIds.length})'
                              : '목록으로 되돌리기',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF1E293B),
                          side: const BorderSide(color: Color(0xFFE5E8EB)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        key: const Key('archive_bulk_delete_btn'),
                        onPressed: _selectedIds.isNotEmpty
                            ? _bulkDeleteSelected
                            : null,
                        icon: const Icon(Icons.delete_outline_rounded, size: 16),
                        label: Text(
                          _selectedIds.isNotEmpty
                              ? '삭제 (${_selectedIds.length})'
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
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton(int index, String label) {
    final isSelected = _tabIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _tabIndex = index;
            _selectedIds.clear();
          });
        },
        child: Container(
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected
                  ? const Color(0xFF191F28)
                  : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyArchive(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.inventory_2_outlined,
            size: 36,
            color: Color(0xFFCBD5E1),
          ),
          const SizedBox(height: 10),
          Text(
            message,
            style: const TextStyle(
              color: Color(0xFF8B95A1),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBodyList(String query) {
    if (_isGoal) {
      final list = _tabIndex == 0 ? _hiddenGoals(query) : _completedGoals(query);
      if (list.isEmpty) {
        return _buildEmptyArchive(
          _tabIndex == 0 ? '숨긴 목표가 없습니다' : '달성한 목표가 없습니다',
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 2, 20, 20),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, idx) => _buildGoalTile(list[idx]),
      );
    }

    if (_isRoutine) {
      final list =
          _tabIndex == 0 ? _hiddenRoutines(query) : _endedRoutines(query);
      if (list.isEmpty) {
        return _buildEmptyArchive(
          _tabIndex == 0 ? '숨긴 루틴이 없습니다' : '종료된 루틴이 없습니다',
        );
      }
      return ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 2, 20, 20),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, idx) => _buildRoutineTile(list[idx]),
      );
    }

    final list =
        _tabIndex == 0 ? _hiddenAppointments(query) : _pastAppointments(query);
    if (list.isEmpty) {
      return _buildEmptyArchive(
        _tabIndex == 0 ? '숨긴 일정이 없습니다' : '지난 일정이 없습니다',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 20),
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, idx) => _buildAppointmentTile(list[idx]),
    );
  }

  Widget _buildArchiveTileShell({
    required String id,
    required String title,
    required String subtitle,
    required bool showUnhideAction,
    required VoidCallback onUnhide,
    required VoidCallback onDelete,
  }) {
    final isSelected = _selectedIds.contains(id);

    return InkWell(
      onTap: _isSelectionMode ? () => _toggleSelect(id) : null,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: _isSelectionMode && isSelected
              ? const Color(0xFFF2F5F9)
              : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _isSelectionMode && isSelected
                ? const Color(0xFF1E293B)
                : const Color(0xFFE5E8EB),
            width: _isSelectionMode && isSelected ? 1.4 : 1,
          ),
        ),
        child: Row(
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
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF191F28),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF8B95A1),
                    ),
                  ),
                ],
              ),
            ),
            if (!_isSelectionMode) ...[
              const SizedBox(width: 8),
              if (showUnhideAction)
                InkWell(
                  key: Key('archive_unhide_$id'),
                  onTap: onUnhide,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      '목록으로',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ),
                ),
              const SizedBox(width: 4),
              IconButton(
                key: Key('archive_delete_$id'),
                tooltip: '휴지통으로 이동',
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: Color(0xFFB0B8C1),
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                onPressed: onDelete,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGoalTile(GoalItem goal) {
    final dt = goal.completedAt ?? goal.deadline;
    final subtitle = goal.isArchived
        ? (dt != null
            ? '숨긴 목표 · ${dt.year}.${dt.month.toString().padLeft(2, '0')}.${dt.day.toString().padLeft(2, '0')}'
            : '숨긴 목표')
        : (dt != null
            ? '${dt.year}.${dt.month.toString().padLeft(2, '0')}.${dt.day.toString().padLeft(2, '0')} 달성'
            : '달성 완료');

    return _buildArchiveTileShell(
      id: goal.id,
      title: goal.title,
      subtitle: subtitle,
      showUnhideAction: true,
      onUnhide: () => _unhideGoal(goal),
      onDelete: () => _deleteGoal(goal),
    );
  }

  Widget _buildAppointmentTile(AppointmentItem appt) {
    final subtitle =
        '${appt.formattedDate} · ${appt.formattedTime}${appt.location != null && appt.location!.isNotEmpty ? ' · ${appt.location}' : ''}';
    return _buildArchiveTileShell(
      id: appt.id,
      title: appt.title,
      subtitle: subtitle,
      showUnhideAction: appt.isArchived,
      onUnhide: () => _unhideAppointment(appt),
      onDelete: () => _deleteAppointment(appt),
    );
  }

  Widget _buildRoutineTile(RoutineItem routine) {
    final subtitle = routine.daysOfWeek.isEmpty
        ? '종료된 루틴 · ${routine.formattedTimeRange}'
        : '${routine.formattedDays} · ${routine.formattedTimeRange}';
    return _buildArchiveTileShell(
      id: routine.id,
      title: routine.title,
      subtitle: subtitle,
      showUnhideAction: routine.isArchived,
      onUnhide: () => _unhideRoutine(routine),
      onDelete: () => _deleteRoutine(routine),
    );
  }
}
