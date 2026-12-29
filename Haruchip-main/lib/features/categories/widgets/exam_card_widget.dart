import 'package:flutter/material.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../controllers/exam_category_controller.dart';
import '../models/exam_model.dart';

/// 등록된 시험 슬림 칩 카드 위젯
///
/// - 위아래 빈 공간을 대폭 축소한 슬림 화이트 카드
/// - 접수 기간(파스텔 오렌지) vs 본 시험일(파스텔 인디고) 명확 구분
/// - 다가오는 가장 가까운 D-Day 1~2개만 전면에 굵고 선명하게 노출
/// - 완료/지나간 일정은 [지난 일정 보기] 토글 뒤로 접어 One-View 가독성 확보
/// - 모던 화이트 라운드(16dp) 더보기('...') 팝업 메뉴
class ExamCardWidget extends StatefulWidget {
  const ExamCardWidget({
    super.key,
    required this.exam,
    required this.onEdit,
    required this.onDelete,
    required this.onExamChanged,
    this.initiallyExpanded = true,
    this.isEditMode = false,
    this.onToggleHidden,
    this.index,
  });

  final ExamProfile exam;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<ExamProfile> onExamChanged;
  final bool initiallyExpanded;
  final bool isEditMode;
  final VoidCallback? onToggleHidden;
  final int? index;

  @override
  State<ExamCardWidget> createState() => _ExamCardWidgetState();
}

class _ExamCardWidgetState extends State<ExamCardWidget> {
  late bool _isExpanded;
  bool _showPastStages = false;
  bool _showAllUpcoming = false;

  final _controller = const ExamCategoryController();
  final Map<String, Set<String>> _checkedItems = {};

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initiallyExpanded;
  }

  String _formatShortDate(DateTime d) =>
      '${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  String _weekdayKo(DateTime d) {
    const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
    return weekdays[d.weekday - 1];
  }

  void _toggleStageCompletion(ExamStageItem stage) {
    final updatedStages = widget.exam.stages.map((s) {
      if (s.id == stage.id) {
        return s.copyWith(isCompleted: !s.isCompleted);
      }
      return s;
    }).toList();

    widget.onExamChanged(widget.exam.copyWith(stages: updatedStages));
  }

  void _toggleSubjectCompletion(ExamSubjectItem subject) {
    final updatedSubjects = widget.exam.subjects.map((s) {
      if (s.id == subject.id) {
        return s.copyWith(isCompleted: !s.isCompleted);
      }
      return s;
    }).toList();

    widget.onExamChanged(widget.exam.copyWith(subjects: updatedSubjects));
  }

  void _toggleChecklistItem(String parentId, String item) {
    setState(() {
      final current = _checkedItems[parentId] ?? {};
      if (current.contains(item)) {
        current.remove(item);
      } else {
        current.add(item);
      }
      _checkedItems[parentId] = current;
    });
  }

  ({Color bg, Color fg, Color border}) _stagePalette(ExamStageType type) {
    final tokens = CategoryThemeRegistry.instance.activeTokensForKey('exam');
    if (type == ExamStageType.application) {
      return (
        bg: tokens.subTones.milkPeach.background,
        fg: tokens.subTones.milkPeach.foreground,
        border: tokens.subTones.milkPeach.border,
      );
    }
    if (type.isExamDay) {
      return (
        bg: tokens.borderAndBadgeColor,
        fg: tokens.accentTextColor,
        border: tokens.borderColor,
      );
    }
    return (
      bg: const Color(0xFFF3F4F6),
      fg: const Color(0xFF4B5563),
      border: AppColors.border,
    );
  }

  String _compactDDay(int days) {
    if (days == 0) return 'D-Day';
    if (days > 0) return 'D-$days';
    return 'D+${-days}';
  }

  @override
  Widget build(BuildContext context) {
    final exam = widget.exam;
    final isSchool =
        exam.type == ExamType.midterm || exam.type == ExamType.finalExam;
    final rollingStatus = _controller.getRollingStatus(exam);
    final isActiveReg =
        rollingStatus.activeStage?.stageType == ExamStageType.application;

    final tokens = CategoryThemeRegistry.instance.activeTokensForKey('exam');
    final headerBadgeBg = rollingStatus.isAllFinished
        ? AppColors.surfaceMuted
        : (isActiveReg
            ? tokens.subTones.milkPeach.background
            : tokens.borderAndBadgeColor);
    final headerBadgeFg = rollingStatus.isAllFinished
        ? AppColors.protoSubtitle
        : (isActiveReg
            ? tokens.subTones.milkPeach.foreground
            : tokens.accentTextColor);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: exam.isHidden ? AppColors.cleanCanvasBg : AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(15),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. 초슬림 헤더 행
          InkWell(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            borderRadius: BorderRadius.circular(15),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // 왼쪽: 분류 태그 + 시험 제목
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5.5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceMuted,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                exam.categoryName,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.protoSubtitle,
                                ),
                              ),
                            ),
                            if (exam.isTemporary) ...[
                              const SizedBox(width: 5),
                              Container(
                                key: Key('exam_temp_badge_${exam.id}'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.subTones.statusWarning.background,
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: tokens.subTones.statusWarning.border,
                                    width: 0.8,
                                  ),
                                ),
                                child: Text(
                                  '임시',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.subTones.statusWarning.foreground,
                                  ),
                                ),
                              ),
                            ],
                            if (exam.isHidden) ...[
                              const SizedBox(width: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5.5,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.subTones.statusDanger.background,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  '숨김',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.subTones.statusDanger.foreground,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          exam.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.protoHeading,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // 대표 파스텔 D-Day 배지
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: headerBadgeBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      rollingStatus.isAllFinished
                          ? '완료'
                          : _compactDDay(rollingStatus.daysLeft),
                      style: TextStyle(
                        color: headerBadgeFg,
                        fontWeight: FontWeight.w800,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),

                  // 편집 모드 vs 일반 모드 액션
                  if (widget.isEditMode) ...[
                    IconButton(
                      onPressed: widget.onToggleHidden ??
                          () => widget.onExamChanged(
                                exam.copyWith(isHidden: !exam.isHidden),
                              ),
                      icon: Icon(
                        exam.isHidden
                            ? Icons.visibility_off_rounded
                            : Icons.visibility_rounded,
                        size: 18,
                        color: exam.isHidden
                            ? AppColors.danger
                            : AppColors.examAccent,
                      ),
                      tooltip: exam.isHidden ? '숨김 해제' : '목록에서 숨기기',
                      padding: const EdgeInsets.all(4),
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                    ),
                    if (widget.index != null)
                      ReorderableDragStartListener(
                        index: widget.index!,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(
                            Icons.drag_handle_rounded,
                            size: 20,
                            color: AppColors.protoSubtitle,
                          ),
                        ),
                      ),
                  ] else ...[
                    Icon(
                      _isExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: const Color(0xFF9CA3AF),
                      size: 18,
                    ),
                    // 모던 라운드 화이트 더보기('...') 팝업 메뉴
                    PopupMenuButton<String>(
                      icon: const Icon(
                        Icons.more_horiz_rounded,
                        color: Color(0xFF9CA3AF),
                        size: 18,
                      ),
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      color: AppColors.cleanWhiteBg,
                      surfaceTintColor: Colors.transparent,
                      elevation: 6,
                      shadowColor: Colors.black.withValues(alpha: 0.08),
                      offset: const Offset(0, 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(
                          color: Color(0xFFF1F5F9),
                          width: 1,
                        ),
                      ),
                      onSelected: (val) {
                        if (val == 'edit') {
                          widget.onEdit();
                        } else if (val == 'delete') {
                          widget.onDelete();
                        } else if (val == 'toggle_hide') {
                          if (widget.onToggleHidden != null) {
                            widget.onToggleHidden!();
                          } else {
                            widget.onExamChanged(
                              exam.copyWith(isHidden: !exam.isHidden),
                            );
                          }
                        }
                      },
                      itemBuilder: (ctx) => [
                        const PopupMenuItem<String>(
                          value: 'edit',
                          height: 38,
                          padding: EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.edit_outlined,
                                size: 15,
                                color: AppColors.protoHeading,
                              ),
                              SizedBox(width: 8),
                              Text(
                                '수정',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.protoHeading,
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'toggle_hide',
                          height: 38,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                exam.isHidden
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 15,
                                color: AppColors.protoCardText,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                exam.isHidden ? '숨김 해제' : '숨기기',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.protoCardText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuItem<String>(
                          value: 'delete',
                          height: 38,
                          padding: EdgeInsets.symmetric(horizontal: 14),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.delete_outline_rounded,
                                size: 15,
                                color: AppColors.danger,
                              ),
                              SizedBox(width: 8),
                              Text(
                                '삭제',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.danger,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),

          // 2. 펼쳐졌을 때의 슬림 세부 일정 영역
          if (_isExpanded) ...[
            const Divider(height: 1, color: Color(0xFFF3F4F6)),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: isSchool
                  ? _buildSlimSchoolTimetable()
                  : _buildSlimQualificationStages(),
            ),
          ],
        ],
      ),
    );
  }

  // --- 자격증 / 공인시험 슬림 일정 리스트 ---
  Widget _buildSlimQualificationStages() {
    final stages = widget.exam.stages;
    if (stages.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: Text(
          '등록된 시험 일정이 없습니다.',
          style: TextStyle(fontSize: 11.5, color: AppColors.protoSubtitle),
        ),
      );
    }

    final sortedStages = List<ExamStageItem>.from(stages)
      ..sort((a, b) => a.startDate.compareTo(b.startDate));

    final pastStages = <ExamStageItem>[];
    final upcomingStages = <ExamStageItem>[];
    for (final s in sortedStages) {
      if (s.isEnded() || s.isCompleted) {
        pastStages.add(s);
      } else {
        upcomingStages.add(s);
      }
    }

    // 전면에 다가오는 가장 가까운 1~2개만 선명하게 노출
    final visibleUpcoming = _showAllUpcoming
        ? upcomingStages
        : upcomingStages.take(2).toList();
    final hiddenUpcomingCount = upcomingStages.length - visibleUpcoming.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 다가오는 핵심 일정 (1~2개)
        if (visibleUpcoming.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text(
              '예정된 시험 일정이 모두 완료되었습니다.',
              style: TextStyle(fontSize: 12, color: AppColors.protoSubtitle),
            ),
          )
        else
          ...visibleUpcoming.asMap().entries.map((entry) {
            final idx = entry.key;
            final stage = entry.value;
            return _buildUpcomingStageRow(stage, isPrimary: idx == 0);
          }),

        // 하단 슬림 토글 바 (더보기 / 지난 일정 보기)
        if (hiddenUpcomingCount > 0 ||
            _showAllUpcoming && upcomingStages.length > 2 ||
            pastStages.isNotEmpty) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (hiddenUpcomingCount > 0 ||
                  (_showAllUpcoming && upcomingStages.length > 2))
                InkWell(
                  onTap: () =>
                      setState(() => _showAllUpcoming = !_showAllUpcoming),
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Text(
                      _showAllUpcoming
                          ? '일정 접기'
                          : '예정 일정 +$hiddenUpcomingCount개 보기',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.examAccent,
                      ),
                    ),
                  ),
                ),
              if (pastStages.isNotEmpty)
                InkWell(
                  onTap: () =>
                      setState(() => _showPastStages = !_showPastStages),
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _showPastStages
                              ? '지난 일정 숨기기'
                              : '지난 일정 보기 (${pastStages.length})',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: AppColors.protoSubtitle,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          _showPastStages
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 14,
                          color: AppColors.protoSubtitle,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],

        // 지난 일정 (토글 시 1줄 초슬림으로 표시)
        if (_showPastStages && pastStages.isNotEmpty) ...[
          const SizedBox(height: 6),
          ...pastStages.map(_buildPastStageCompactRow),
        ],
      ],
    );
  }

  Widget _buildUpcomingStageRow(
    ExamStageItem stage, {
    required bool isPrimary,
  }) {
    final palette = _stagePalette(stage.stageType);
    final days = stage.daysRemaining();
    final dDayText = _compactDDay(days);

    String dateText =
        '${_formatShortDate(stage.startDate)}(${_weekdayKo(stage.startDate)})';
    if (stage.endDate != null) {
      dateText +=
          '~${_formatShortDate(stage.endDate!)}(${_weekdayKo(stage.endDate!)})';
    }

    final checkedItems = _checkedItems[stage.id] ?? {};

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: EdgeInsets.symmetric(
        horizontal: 10,
        vertical: isPrimary ? 8 : 6.5,
      ),
      decoration: BoxDecoration(
        color: isPrimary
            ? palette.bg.withValues(alpha: 0.55)
            : AppColors.cleanCanvasBg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: isPrimary ? palette.border : Colors.transparent,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // 완료 체크 버튼
              InkWell(
                onTap: () => _toggleStageCompletion(stage),
                borderRadius: BorderRadius.circular(999),
                child: Icon(
                  stage.isCompleted
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 16,
                  color: stage.isCompleted ? AppColors.examAccent : palette.fg.withValues(alpha: 0.5),
                ),
              ),
              const SizedBox(width: 7),
              // 구분 배지 (접수: 파스텔 오렌지, 시험: 파스텔 인디고)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.bg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  stage.stageType.shortLabel,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: palette.fg,
                  ),
                ),
              ),
              const SizedBox(width: 7),
              // 일정명 + 날짜
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stage.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: isPrimary ? 13 : 12.5,
                        fontWeight:
                            isPrimary ? FontWeight.w700 : FontWeight.w600,
                        color: AppColors.protoHeading,
                      ),
                    ),
                    Text(
                      '$dateText${stage.testTime != null ? ' · ${stage.testTime}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.protoSubtitle,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              // 선명한 D-Day 칩
              Text(
                dDayText,
                style: TextStyle(
                  fontSize: isPrimary ? 13 : 12,
                  fontWeight: FontWeight.w800,
                  color: palette.fg,
                ),
              ),
            ],
          ),

          // 고사장 / 준비물 (있는 경우만 컴팩트 1줄)
          if (stage.location != null || stage.checklist.isNotEmpty) ...[
            const SizedBox(height: 5),
            Wrap(
              spacing: 5,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (stage.location != null)
                  Text(
                    stage.location!,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.protoCardText,
                    ),
                  ),
                ...stage.checklist.map((item) {
                  final isChecked = checkedItems.contains(item);
                  return InkWell(
                    onTap: () => _toggleChecklistItem(stage.id, item),
                    borderRadius: BorderRadius.circular(5),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5.5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: isChecked
                            ? CategoryThemeRegistry.instance
                                .activeTokensForKey('exam')
                                .subTones
                                .statusDone
                                .background
                            : AppColors.cleanWhiteBg,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: isChecked
                              ? CategoryThemeRegistry.instance
                                  .activeTokensForKey('exam')
                                  .subTones
                                  .statusDone
                                  .border
                              : AppColors.border,
                        ),
                      ),
                      child: Text(
                        item,
                        style: TextStyle(
                          fontSize: 10,
                          color: isChecked
                              ? CategoryThemeRegistry.instance
                                  .activeTokensForKey('exam')
                                  .subTones
                                  .statusDone
                                  .foreground
                              : AppColors.protoCardText,
                          decoration:
                              isChecked ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPastStageCompactRow(ExamStageItem stage) {
    final targetDate = stage.endDate ?? stage.startDate;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          InkWell(
            onTap: () => _toggleStageCompletion(stage),
            child: const Icon(
              Icons.check_circle_rounded,
              size: 14,
              color: Color(0xFFCBD5E1),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            stage.stageType.shortLabel,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Color(0xFF9CA3AF),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              stage.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFF9CA3AF),
                decoration: TextDecoration.lineThrough,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _formatShortDate(targetDate),
            style: const TextStyle(fontSize: 10.5, color: Color(0xFF9CA3AF)),
          ),
        ],
      ),
    );
  }

  // --- 학교 시험 (중간고사 / 기말고사) 슬림 과목 리스트 ---
  Widget _buildSlimSchoolTimetable() {
    final subjects = widget.exam.subjects;
    if (subjects.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: Text(
          '등록된 시험 과목이 없습니다.',
          style: TextStyle(fontSize: 11.5, color: AppColors.protoSubtitle),
        ),
      );
    }

    final sorted = List<ExamSubjectItem>.from(subjects)
      ..sort((a, b) {
        final cmp = a.examDate.compareTo(b.examDate);
        if (cmp != 0) return cmp;
        return a.period.compareTo(b.period);
      });

    final past = sorted.where((s) => s.isCompleted || s.isEnded()).toList();
    final upcoming =
        sorted.where((s) => !s.isCompleted && !s.isEnded()).toList();
    final visibleUpcoming =
        _showAllUpcoming ? upcoming : upcoming.take(2).toList();
    final hiddenCount = upcoming.length - visibleUpcoming.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (visibleUpcoming.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text(
              '모든 과목 시험이 종료되었습니다.',
              style: TextStyle(fontSize: 12, color: AppColors.protoSubtitle),
            ),
          )
        else
          ...visibleUpcoming.map((sub) {
            final days = sub.daysRemaining();
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.examBg.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.examBorder),
              ),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => _toggleSubjectCompletion(sub),
                    child: Icon(
                      sub.isCompleted
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 16,
                      color: AppColors.examAccent,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.examBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${sub.period}교시',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.examText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '${sub.subjectName} · ${_formatShortDate(sub.examDate)}${sub.startTime != null ? ' ${sub.startTime}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.protoHeading,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _compactDDay(days),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.examText,
                    ),
                  ),
                ],
              ),
            );
          }),
        if (hiddenCount > 0 ||
            (_showAllUpcoming && upcoming.length > 2) ||
            past.isNotEmpty)
          Wrap(
            spacing: 8,
            children: [
              if (hiddenCount > 0 || (_showAllUpcoming && upcoming.length > 2))
                InkWell(
                  onTap: () =>
                      setState(() => _showAllUpcoming = !_showAllUpcoming),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      _showAllUpcoming ? '과목 접기' : '나머지 +$hiddenCount과목 보기',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.examAccent,
                      ),
                    ),
                  ),
                ),
              if (past.isNotEmpty)
                InkWell(
                  onTap: () =>
                      setState(() => _showPastStages = !_showPastStages),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      _showPastStages
                          ? '지난 과목 숨기기'
                          : '지난 과목 보기 (${past.length})',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.protoSubtitle,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        if (_showPastStages && past.isNotEmpty) ...[
          const SizedBox(height: 4),
          ...past.map(
            (sub) => Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 13,
                    color: Color(0xFFCBD5E1),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${sub.period}교시 ${sub.subjectName}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF9CA3AF),
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                  ),
                  Text(
                    _formatShortDate(sub.examDate),
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
