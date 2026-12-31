import 'package:flutter/material.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../../calendar/services/external_calendar_connector.dart';
import '../../shared/widgets/common_date_time_picker.dart';
import '../../shared/widgets/event_sync_options_section.dart';
import '../models/category.dart';
import '../models/exam_model.dart';
import 'exam_official_db_modal.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

CategoryThemeTokens get _examTokens =>
    CategoryThemeRegistry.instance.activeTokensForKey('exam');
Color get _examBg => _examTokens.borderAndBadgeColor;
Color get _examBorder => _examTokens.borderColor;
Color get _examAccent => _examTokens.accentColor;
Color get _examText => _examTokens.accentTextColor;
Color get _examRegBg => _examTokens.subTones.statusWarning.background;
Color get _examRegAccent => _examTokens.subTones.statusWarning.border;
Color get _examRegText => _examTokens.subTones.statusWarning.foreground;

/// 시험 등록 / 편집 모달 (슬림 파스텔 리팩토링)
Future<ExamProfile?> showAddExamModal(
  BuildContext context, {
  ExamProfile? existingExam,
  bool allowDelete = false,
  VoidCallback? onDelete,
}) {
  return showAppModalBottomSheet<ExamProfile>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _AddExamModalContent(
      existingExam: existingExam,
      allowDelete: allowDelete,
      onDelete: onDelete,
    ),
  );
}

class _AddExamModalContent extends StatefulWidget {
  const _AddExamModalContent({
    this.existingExam,
    this.allowDelete = false,
    this.onDelete,
  });

  final ExamProfile? existingExam;
  final bool allowDelete;
  final VoidCallback? onDelete;

  @override
  State<_AddExamModalContent> createState() => _AddExamModalContentState();
}

class _AddExamModalContentState extends State<_AddExamModalContent> {
  late ExamType _selectedType;
  late TextEditingController _titleController;
  late TextEditingController _categoryNameController;
  late String _selectedColorHex;
  late bool _showInMainCalendar;
  bool _syncGoogle = false;
  bool _syncNaver = false;
  bool _syncRoom = false;
  final List<String> _selectedRoomIds = [];

  late List<ExamStageItem> _stages;
  late List<ExamSubjectItem> _subjects;

  static const List<String> _colorPalette = [
    '#6366F1', // Soft Indigo (Default)
    '#3B82F6', // Soft Blue
    '#0EA5E9', // Sky Blue
    '#10B981', // Mint Emerald
    '#F59E0B', // Soft Amber
    '#F97316', // Soft Orange
    '#EC4899', // Soft Rose
  ];

  @override
  void initState() {
    super.initState();
    final existing = widget.existingExam;

    _selectedType = existing?.type ?? ExamType.qualification;
    _titleController = TextEditingController(text: existing?.title ?? '');
    _categoryNameController = TextEditingController(
      text: existing?.categoryName ?? '국가기술자격',
    );
    _selectedColorHex = existing?.colorHex ?? '#6366F1';
    _showInMainCalendar = existing?.showInMainCalendar ?? true;
    _syncGoogle = existing?.syncGoogle ?? false;
    _syncNaver = existing?.syncNaver ?? false;
    _selectedRoomIds.addAll(existing?.roomLinks ?? const []);
    _syncRoom = _selectedRoomIds.isNotEmpty;
    if (existing == null) {
      final defaults = readDefaultExternalCalendarSync(context);
      _syncGoogle = defaults.google;
      _syncNaver = defaults.naver;
    }

    if (existing != null) {
      _stages = List.from(existing.stages);
      _subjects = List.from(existing.subjects);
    } else {
      final now = DateTime.now();
      final seed = now.microsecondsSinceEpoch;
      _stages = [
        ExamStageItem(
          id: 'stage-$seed-1',
          stageType: ExamStageType.application,
          name: '원서 접수 마감',
          startDate: now.add(const Duration(days: 7)),
          endDate: now.add(const Duration(days: 12)),
          testTime: '마감일 18:00까지',
        ),
        ExamStageItem(
          id: 'stage-$seed-2',
          stageType: ExamStageType.writtenTest,
          name: '본 시험일',
          startDate: now.add(const Duration(days: 30)),
          testTime: '09:20 입실완료',
          checklist: const ['신분증', '수험표', '필기도구'],
        ),
        ExamStageItem(
          id: 'stage-$seed-3',
          stageType: ExamStageType.finalResult,
          name: '합격 발표',
          startDate: now.add(const Duration(days: 50)),
          testTime: '오전 09:00',
        ),
      ];

      _subjects = [
        ExamSubjectItem(
          id: 'sub-$seed-1',
          subjectName: '국어',
          examDate: now.add(const Duration(days: 14)),
          period: 1,
          startTime: '09:00',
          endTime: '10:00',
          classroom: '지정 고사장',
          checklist: const ['컴퓨터용 사인펜', '수정테이프'],
        ),
        ExamSubjectItem(
          id: 'sub-$seed-2',
          subjectName: '수학',
          examDate: now.add(const Duration(days: 14)),
          period: 2,
          startTime: '10:30',
          endTime: '11:40',
          classroom: '지정 고사장',
          checklist: const ['컴퓨터용 사인펜', '수정테이프', '계산기'],
        ),
      ];
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _categoryNameController.dispose();
    super.dispose();
  }

  Future<void> _openOfficialDb() async {
    final loaded = await showExamOfficialDbModal(context);
    if (loaded != null && mounted) {
      setState(() {
        _selectedType = loaded.type;
        _titleController.text = loaded.title;
        _categoryNameController.text = loaded.categoryName;
        _selectedColorHex = loaded.colorHex;
        _stages = List.from(loaded.stages);
        if (loaded.subjects.isNotEmpty) {
          _subjects = List.from(loaded.subjects);
        }
        _showInMainCalendar = loaded.showInMainCalendar;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('[${loaded.title}] 공식 일정을 불러왔습니다.'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Future<DateTime?> _pickDate(DateTime initialDate) {
    return showCommonDatePickerModal(
      context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      title: '날짜 선택',
    );
  }

  String _formatDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  InputDecoration _compactInputDecoration(String hint, {String? suffixText}) {
    return InputDecoration(
      hintText: hint,
      suffixText: suffixText,
      hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)),
      isDense: true,
      filled: true,
      fillColor: AppColors.cleanCanvasBg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: _examAccent, width: 1.3),
      ),
    );
  }

  // --- Stage Management ---
  void _addStage() {
    final now = DateTime.now();
    final newStage = ExamStageItem(
      id: 'stage-${DateTime.now().microsecondsSinceEpoch}',
      stageType: ExamStageType.writtenTest,
      name: '새 시험 일정',
      startDate: now.add(const Duration(days: 14)),
    );
    setState(() {
      _stages.add(newStage);
    });
  }

  void _removeStage(int index) {
    setState(() {
      _stages.removeAt(index);
    });
  }

  void _editStage(int index) {
    final stage = _stages[index];
    final nameCtrl = TextEditingController(text: stage.name);
    final timeCtrl = TextEditingController(text: stage.testTime ?? '');
    final locCtrl = TextEditingController(text: stage.location ?? '');
    final seatCtrl = TextEditingController(text: stage.seatNumber ?? '');
    final regCtrl = TextEditingController(text: stage.registrationNumber ?? '');
    final checklistCtrl = TextEditingController();

    DateTime sDate = stage.startDate;
    DateTime? eDate = stage.endDate;
    ExamStageType sType = stage.stageType;
    List<String> curChecklist = List.from(stage.checklist);

    showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cleanWhiteBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                AppLayoutTokens.screenHorizontalMargin,
                14,
                AppLayoutTokens.screenHorizontalMargin,
                MediaQuery.viewInsetsOf(ctx).bottom + 16,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${sType.shortLabel} 일정 편집',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: AppColors.protoHeading,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.protoSubtitle),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          onPressed: () => dismissBottomSheetSafely(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '일정 구분',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.protoSubtitle),
                    ),
                    const SizedBox(height: 6),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: ExamStageType.values.map((t) {
                          final isSel = sType == t;
                          final isReg = t == ExamStageType.application;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(t.shortLabel),
                              selected: isSel,
                              onSelected: (val) {
                                if (val) {
                                  setModalState(() {
                                    sType = t;
                                    if (nameCtrl.text.isEmpty || nameCtrl.text == stage.name) {
                                      nameCtrl.text = t.labelKo;
                                    }
                                  });
                                }
                              },
                              selectedColor: isReg ? _examRegBg : _examBg,
                              backgroundColor: AppColors.cleanCanvasBg,
                              side: BorderSide(
                                color: isSel
                                    ? (isReg ? _examRegAccent : _examAccent)
                                    : AppColors.border,
                              ),
                              labelStyle: TextStyle(
                                color: isSel
                                    ? (isReg ? _examRegText : _examText)
                                    : AppColors.protoCardText,
                                fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                                fontSize: 11.5,
                              ),
                              visualDensity: VisualDensity.compact,
                              showCheckmark: false,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '일정 이름',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.protoSubtitle),
                    ),
                    const SizedBox(height: 4),
                    TextField(
                      controller: nameCtrl,
                      style: const TextStyle(fontSize: 13),
                      decoration: _compactInputDecoration('예: 필기시험, 원서접수 마감'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sType == ExamStageType.application ? '접수 시작일' : '날짜',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.protoSubtitle,
                                ),
                              ),
                              const SizedBox(height: 4),
                              InkWell(
                                onTap: () async {
                                  final picked = await _pickDate(sDate);
                                  if (picked != null && ctx.mounted) {
                                    setModalState(() => sDate = picked);
                                  }
                                },
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: AppColors.cleanCanvasBg,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        _formatDate(sDate),
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                      ),
                                      const Icon(Icons.calendar_today_rounded, size: 14, color: AppColors.protoSubtitle),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (sType == ExamStageType.application) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '접수 마감일',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.protoSubtitle,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                InkWell(
                                  onTap: () async {
                                    final picked = await _pickDate(
                                      eDate ?? sDate.add(const Duration(days: 4)),
                                    );
                                    if (picked != null && ctx.mounted) {
                                      setModalState(() => eDate = picked);
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                                    decoration: BoxDecoration(
                                      color: AppColors.cleanCanvasBg,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: AppColors.border),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          eDate != null ? _formatDate(eDate!) : '선택 안함',
                                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                        ),
                                        const Icon(Icons.calendar_today_rounded, size: 14, color: AppColors.protoSubtitle),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '시간 / 고사장 / 수험정보 (선택)',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.protoSubtitle),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: timeCtrl,
                            style: const TextStyle(fontSize: 12.5),
                            decoration: _compactInputDecoration('예: 09:20 입실'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: locCtrl,
                            style: const TextStyle(fontSize: 12.5),
                            decoration: _compactInputDecoration('고사장 위치'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: seatCtrl,
                            style: const TextStyle(fontSize: 12.5),
                            decoration: _compactInputDecoration('좌석번호'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: regCtrl,
                            style: const TextStyle(fontSize: 12.5),
                            decoration: _compactInputDecoration('수험번호'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '준비물 (선택)',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.protoSubtitle),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: checklistCtrl,
                            style: const TextStyle(fontSize: 12.5),
                            decoration: _compactInputDecoration('예: 신분증, 수험표'),
                            onSubmitted: (val) {
                              if (val.trim().isNotEmpty) {
                                setModalState(() {
                                  curChecklist.add(val.trim());
                                  checklistCtrl.clear();
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () {
                            final val = checklistCtrl.text.trim();
                            if (val.isNotEmpty) {
                              setModalState(() {
                                curChecklist.add(val);
                                checklistCtrl.clear();
                              });
                            }
                          },
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: _examBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: _examBorder),
                            ),
                            child: Icon(Icons.add_rounded, size: 18, color: _examText),
                          ),
                        ),
                      ],
                    ),
                    if (curChecklist.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: curChecklist.map((c) {
                          return Chip(
                            label: Text(c, style: TextStyle(fontSize: 11, color: _examText)),
                            deleteIcon: Icon(Icons.close, size: 13, color: _examAccent),
                            onDeleted: () => setModalState(() => curChecklist.remove(c)),
                            backgroundColor: _examBg,
                            side: BorderSide(color: _examBorder),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          );
                        }).toList(),
                      ),
                    ],
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          setState(() {
                            if (index < 0 || index >= _stages.length) return;
                            final trimmedTime = timeCtrl.text.trim();
                            final trimmedLoc = locCtrl.text.trim();
                            final trimmedSeat = seatCtrl.text.trim();
                            final trimmedReg = regCtrl.text.trim();
                            _stages[index] = stage.copyWith(
                              stageType: sType,
                              name: nameCtrl.text.trim().isEmpty ? sType.labelKo : nameCtrl.text.trim(),
                              startDate: sDate,
                              endDate: eDate,
                              clearEndDate: eDate == null,
                              testTime: trimmedTime.isEmpty ? null : trimmedTime,
                              clearTestTime: trimmedTime.isEmpty,
                              location: trimmedLoc.isEmpty ? null : trimmedLoc,
                              clearLocation: trimmedLoc.isEmpty,
                              seatNumber: trimmedSeat.isEmpty ? null : trimmedSeat,
                              clearSeatNumber: trimmedSeat.isEmpty,
                              registrationNumber: trimmedReg.isEmpty ? null : trimmedReg,
                              clearRegistrationNumber: trimmedReg.isEmpty,
                              checklist: curChecklist,
                            );
                          });
                          Navigator.pop(ctx);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _examBg,
                          foregroundColor: _examText,
                          elevation: 0,
                          side: BorderSide(color: _examBorder),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('일정 저장', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        nameCtrl.dispose();
        timeCtrl.dispose();
        locCtrl.dispose();
        seatCtrl.dispose();
        regCtrl.dispose();
        checklistCtrl.dispose();
      });
    });
  }

  // --- Subject Management (for School Exams) ---
  void _addSubject() {
    final now = DateTime.now();
    final newSub = ExamSubjectItem(
      id: 'sub-${DateTime.now().microsecondsSinceEpoch}',
      subjectName: '새 과목',
      examDate: now.add(const Duration(days: 14)),
      period: _subjects.length + 1,
      startTime: '09:00',
      endTime: '10:00',
    );
    setState(() {
      _subjects.add(newSub);
    });
  }

  void _removeSubject(int index) {
    setState(() {
      _subjects.removeAt(index);
    });
  }

  void _editSubject(int index) {
    final sub = _subjects[index];
    final nameCtrl = TextEditingController(text: sub.subjectName);
    final periodCtrl = TextEditingController(text: sub.period.toString());
    final startCtrl = TextEditingController(text: sub.startTime ?? '09:00');
    final endCtrl = TextEditingController(text: sub.endTime ?? '10:00');
    final roomCtrl = TextEditingController(text: sub.classroom ?? '');
    final memoCtrl = TextEditingController(text: sub.memo ?? '');

    DateTime eDate = sub.examDate;

    showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cleanWhiteBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                AppLayoutTokens.screenHorizontalMargin,
                14,
                AppLayoutTokens.screenHorizontalMargin,
                MediaQuery.viewInsetsOf(ctx).bottom + 16,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '과목 일정 편집',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.protoHeading),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.protoSubtitle),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          onPressed: () => dismissBottomSheetSafely(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: nameCtrl,
                      style: const TextStyle(fontSize: 13),
                      decoration: _compactInputDecoration('과목명 (예: 국어, 수학 I)'),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: InkWell(
                            onTap: () async {
                              final picked = await _pickDate(eDate);
                              if (picked != null && ctx.mounted) {
                                setModalState(() => eDate = picked);
                              }
                            },
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                              decoration: BoxDecoration(
                                color: AppColors.cleanCanvasBg,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(_formatDate(eDate), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                                  const Icon(Icons.calendar_today_rounded, size: 14, color: AppColors.protoSubtitle),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: periodCtrl,
                            keyboardType: TextInputType.number,
                            style: const TextStyle(fontSize: 12.5),
                            decoration: _compactInputDecoration('1', suffixText: '교시'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: startCtrl,
                            style: const TextStyle(fontSize: 12.5),
                            decoration: _compactInputDecoration('09:00'),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Text('~', style: TextStyle(color: AppColors.protoSubtitle)),
                        ),
                        Expanded(
                          child: TextField(
                            controller: endCtrl,
                            style: const TextStyle(fontSize: 12.5),
                            decoration: _compactInputDecoration('10:00'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: roomCtrl,
                            style: const TextStyle(fontSize: 12.5),
                            decoration: _compactInputDecoration('고사장/교실'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: memoCtrl,
                            style: const TextStyle(fontSize: 12.5),
                            decoration: _compactInputDecoration('시험 범위 메모'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {
                          final pNum = int.tryParse(periodCtrl.text.trim()) ?? 1;
                          setState(() {
                            if (index < 0 || index >= _subjects.length) return;
                            final trimmedStart = startCtrl.text.trim();
                            final trimmedEnd = endCtrl.text.trim();
                            final trimmedRoom = roomCtrl.text.trim();
                            final trimmedMemo = memoCtrl.text.trim();
                            _subjects[index] = sub.copyWith(
                              subjectName: nameCtrl.text.trim().isEmpty ? '과목' : nameCtrl.text.trim(),
                              examDate: eDate,
                              period: pNum < 1 ? 1 : pNum,
                              startTime: trimmedStart.isEmpty ? null : trimmedStart,
                              clearStartTime: trimmedStart.isEmpty,
                              endTime: trimmedEnd.isEmpty ? null : trimmedEnd,
                              clearEndTime: trimmedEnd.isEmpty,
                              classroom: trimmedRoom.isEmpty ? null : trimmedRoom,
                              clearClassroom: trimmedRoom.isEmpty,
                              memo: trimmedMemo.isEmpty ? null : trimmedMemo,
                              clearMemo: trimmedMemo.isEmpty,
                            );
                          });
                          Navigator.pop(ctx);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _examBg,
                          foregroundColor: _examText,
                          elevation: 0,
                          side: BorderSide(color: _examBorder),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('과목 저장', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        nameCtrl.dispose();
        periodCtrl.dispose();
        startCtrl.dispose();
        endCtrl.dispose();
        roomCtrl.dispose();
        memoCtrl.dispose();
      });
    });
  }

  String? _validationError;

  void _saveExam() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _validationError = '내용을 입력해주세요.');
      return;
    }
    if (_validationError != null) {
      setState(() => _validationError = null);
    }

    final id = widget.existingExam?.id ?? 'exam-${DateTime.now().microsecondsSinceEpoch}';
    final catName = _categoryNameController.text.trim().isEmpty ? '자격증' : _categoryNameController.text.trim();
    final isSchoolExam =
        _selectedType == ExamType.midterm || _selectedType == ExamType.finalExam;

    final profile = ExamProfile(
      id: id,
      title: title,
      type: _selectedType,
      categoryName: catName,
      colorHex: _selectedColorHex,
      stages: isSchoolExam ? const <ExamStageItem>[] : _stages,
      subjects: isSchoolExam ? _subjects : const <ExamSubjectItem>[],
      showInMainCalendar: _showInMainCalendar,
      isHidden: widget.existingExam?.isHidden ?? false,
      isTemporary: false, // 수정 저장 시 정식 시험으로 전환
      sortOrder: widget.existingExam?.sortOrder ?? 0,
      createdAt: widget.existingExam?.createdAt ?? DateTime.now(),
      syncGoogle: _syncGoogle,
      syncNaver: _syncNaver,
      roomLinks: _syncRoom ? List<String>.from(_selectedRoomIds) : const [],
    );

    Navigator.of(context).pop(profile);
  }

  @override
  Widget build(BuildContext context) {
    final isSchoolExam = _selectedType == ExamType.midterm || _selectedType == ExamType.finalExam;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.86,
      minChildSize: 0.55,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: AppColors.cleanCanvasBg,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // 드래그 핸들
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 8, bottom: 4),
                  width: 36,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D5DB),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              // 슬림 헤더
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppLayoutTokens.screenHorizontalMargin,
                  vertical: 4,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      widget.existingExam != null ? '시험 일정 수정' : '시험 / 자격증 추가',
                      style: AppTypography.heading2.copyWith(
                        color: AppColors.protoHeading,
                        fontWeight: FontWeight.w700,
                        fontSize: 16.5,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (widget.allowDelete && widget.onDelete != null)
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.danger),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            onPressed: () {
                              widget.onDelete!();
                              Navigator.of(context).pop();
                            },
                          ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.protoSubtitle),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                          onPressed: () => dismissBottomSheetSafely(context),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // 슬림 바디 (스크롤 최소화)
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: EdgeInsets.fromLTRB(
                    AppLayoutTokens.screenHorizontalMargin,
                    4,
                    AppLayoutTokens.screenHorizontalMargin,
                    bottomInset + 16,
                  ),
                  children: [
                    // 1. 공식 시험일정 불러오기 배너 (파스텔 인디고 슬림 바)
                    InkWell(
                      onTap: _openOfficialDb,
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        decoration: BoxDecoration(
                          color: _examBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _examBorder),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.auto_awesome_outlined, size: 16, color: _examAccent),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '공식 시험일정 불러오기 (토익·기사·수능 등)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: _examText,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                              decoration: BoxDecoration(
                                color: AppColors.cleanWhiteBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: _examBorder),
                              ),
                              child: Text(
                                '불러오기',
                                style: TextStyle(
                                  color: _examText,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 2. 시험 유형 선택 (컴팩트 1줄 칩)
                    Row(
                      children: ExamType.values.map((type) {
                        final isSel = _selectedType == type;
                        final shortName = switch (type) {
                          ExamType.qualification => '자격증/공인',
                          ExamType.midterm => '중간고사',
                          ExamType.finalExam => '기말고사',
                          ExamType.custom => '직접 입력',
                        };
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2.5),
                            child: InkWell(
                              onTap: () {
                                setState(() {
                                  _selectedType = type;
                                  if (type == ExamType.midterm && _titleController.text.isEmpty) {
                                    _titleController.text = '2학기 중간고사';
                                    _categoryNameController.text = '학교시험';
                                  } else if (type == ExamType.finalExam && _titleController.text.isEmpty) {
                                    _titleController.text = '2학기 기말고사';
                                    _categoryNameController.text = '학교시험';
                                  }
                                });
                              },
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 7),
                                decoration: BoxDecoration(
                                  color: isSel ? _examBg : AppColors.cleanWhiteBg,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: isSel ? _examAccent : AppColors.border,
                                    width: isSel ? 1.2 : 1,
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  shortName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                                    color: isSel ? _examText : AppColors.protoCardText,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),

                    // 3. 기본 정보 (시험명 + 분류 + 포인트 컬러 — 목표 점수 필드 제거)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.cleanWhiteBg,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: AppLayoutTokens.luxuryCardShadow,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      '시험명',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.protoSubtitle,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    TextField(
                                      controller: _titleController,
                                      style: const TextStyle(fontSize: 13),
                                      decoration: _compactInputDecoration(
                                        isSchoolExam ? '예: 2학기 중간고사' : '예: 정보처리기사 2회차',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      '분류',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.protoSubtitle,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    TextField(
                                      controller: _categoryNameController,
                                      style: const TextStyle(fontSize: 13),
                                      decoration: _compactInputDecoration('예: 어학, 자격증'),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 9),
                          Row(
                            children: [
                              const Text(
                                '색상',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.protoSubtitle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: _colorPalette.map((hex) {
                                    final isSel = _selectedColorHex.toUpperCase() == hex.toUpperCase();
                                    final c = colorFromHex(hex);
                                    return InkWell(
                                      onTap: () => setState(() => _selectedColorHex = hex),
                                      borderRadius: BorderRadius.circular(999),
                                      child: Container(
                                        width: 24,
                                        height: 24,
                                        decoration: BoxDecoration(
                                          color: c.withValues(alpha: 0.85),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: isSel ? AppColors.protoHeading : Colors.white,
                                            width: isSel ? 2 : 1,
                                          ),
                                        ),
                                        child: isSel
                                            ? const Icon(Icons.check, size: 13, color: Colors.white)
                                            : null,
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 4. 시험 세부 일정 (개발자 용어 완전 제거)
                    Container(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                      decoration: BoxDecoration(
                        color: AppColors.cleanWhiteBg,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: AppLayoutTokens.luxuryCardShadow,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                isSchoolExam ? '과목별 시험 일정' : '시험 세부 일정',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.protoHeading,
                                ),
                              ),
                              InkWell(
                                onTap: isSchoolExam ? _addSubject : _addStage,
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                  decoration: BoxDecoration(
                                    color: _examBg,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.add_rounded, size: 14, color: _examText),
                                      const SizedBox(width: 2),
                                      Text(
                                        isSchoolExam ? '과목 추가' : '일정 추가',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 11,
                                          color: _examText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          if (isSchoolExam) ...[
                            if (_subjects.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 14),
                                child: Center(
                                  child: Text(
                                    '등록된 과목이 없습니다.',
                                    style: TextStyle(fontSize: 12, color: AppColors.protoSubtitle),
                                  ),
                                ),
                              )
                            else
                              ..._subjects.asMap().entries.map((entry) {
                                final idx = entry.key;
                                final sub = entry.value;
                                final timeStr = sub.startTime != null ? ' ${sub.startTime}' : '';
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: AppColors.cleanCanvasBg,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: _examBg,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          '${sub.period}교시',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: _examText,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${sub.subjectName}  ·  ${_formatDate(sub.examDate)}$timeStr',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.protoHeading,
                                          ),
                                        ),
                                      ),
                                      InkWell(
                                        onTap: () => _editSubject(idx),
                                        child: const Padding(
                                          padding: EdgeInsets.all(4),
                                          child: Icon(Icons.edit_outlined, size: 15, color: AppColors.protoSubtitle),
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      InkWell(
                                        onTap: () => _removeSubject(idx),
                                        child: const Padding(
                                          padding: EdgeInsets.all(4),
                                          child: Icon(Icons.close_rounded, size: 15, color: AppColors.danger),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                          ] else ...[
                            if (_stages.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 14),
                                child: Center(
                                  child: Text(
                                    '등록된 일정이 없습니다.',
                                    style: TextStyle(fontSize: 12, color: AppColors.protoSubtitle),
                                  ),
                                ),
                              )
                            else
                              ..._stages.asMap().entries.map((entry) {
                                final idx = entry.key;
                                final stage = entry.value;
                                final isReg = stage.stageType == ExamStageType.application;
                                final isExam = stage.stageType.isExamDay;

                                String dateStr = _formatDate(stage.startDate);
                                if (stage.endDate != null) {
                                  dateStr += ' ~ ${_formatDate(stage.endDate!)}';
                                }

                                final badgeBg = isReg
                                    ? _examRegBg
                                    : (isExam ? _examBg : AppColors.surfaceMuted);
                                final badgeFg = isReg
                                    ? _examRegText
                                    : (isExam ? _examText : AppColors.protoCardText);

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: AppColors.cleanCanvasBg,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: badgeBg,
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          stage.stageType.shortLabel,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: badgeFg,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              stage.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 12.5,
                                                color: AppColors.protoHeading,
                                              ),
                                            ),
                                            Text(
                                              dateStr,
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                color: AppColors.protoSubtitle,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      InkWell(
                                        onTap: () => _editStage(idx),
                                        child: const Padding(
                                          padding: EdgeInsets.all(4),
                                          child: Icon(Icons.edit_outlined, size: 15, color: AppColors.protoSubtitle),
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      InkWell(
                                        onTap: () => _removeStage(idx),
                                        child: const Padding(
                                          padding: EdgeInsets.all(4),
                                          child: Icon(Icons.close_rounded, size: 15, color: AppColors.danger),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 5. 캘린더 & 모임 연동 설정
                    EventSyncOptionsSection(
                      showInCalendar: _showInMainCalendar,
                      onShowInCalendarChanged: (val) =>
                          setState(() => _showInMainCalendar = val),
                      showInCalendarLabel: '메인 캘린더에 시험 일정 표시',
                      showInCalendarSubLabel: '시험 단계 및 과목 일정을 하루칩 캘린더에 표시합니다',
                      syncGoogle: _syncGoogle,
                      onSyncGoogleChanged: (v) => setState(() => _syncGoogle = v),
                      syncNaver: _syncNaver,
                      onSyncNaverChanged: (v) => setState(() => _syncNaver = v),
                      syncRoom: _syncRoom,
                      onSyncRoomChanged: (v) => setState(() => _syncRoom = v),
                      selectedRoomIds: _selectedRoomIds,
                      onToggleRoomId: (id) {
                        setState(() {
                          if (_selectedRoomIds.contains(id)) {
                            _selectedRoomIds.remove(id);
                          } else {
                            _selectedRoomIds.add(id);
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 12),

                    if (_validationError != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Text(
                          _validationError!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFDC2626),
                          ),
                        ),
                      ),
                    ],
                    // 6. 파스텔 인디고 저장 버튼
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _saveExam,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _examAccent,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        child: Text(
                          widget.existingExam != null ? '수정 완료' : '시험 등록하기',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
