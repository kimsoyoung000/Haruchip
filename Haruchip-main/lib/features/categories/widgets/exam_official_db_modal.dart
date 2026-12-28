import 'package:flutter/material.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../data/official_exam_database.dart';
import '../models/exam_model.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

CategoryThemeTokens get _examTokens =>
    CategoryThemeRegistry.instance.activeTokensForKey('exam');
Color get _examBg => _examTokens.borderAndBadgeColor;
Color get _examBorder => _examTokens.borderColor;
Color get _examAccent => _examTokens.accentColor;
Color get _examText => _examTokens.accentTextColor;
Color get _examRegBg => _examTokens.subTones.statusWarning.background;
Color get _examRegText => _examTokens.subTones.statusWarning.foreground;

/// 공식 시험일정 데이터베이스 검색 및 원클릭 등록 모달
///
/// 추후 MariaDB 백엔드 1:1 매핑을 위해 [OfficialExamScheduleEntity]
/// `{ examName, round, registrationStartDate, registrationEndDate, examDate, resultDate }`
/// 구조를 기준으로 핵심 일정(접수 마감 D-Day / 본 시험일 D-Day)을 표시한다.
Future<ExamProfile?> showExamOfficialDbModal(BuildContext context) {
  return showAppModalBottomSheet<ExamProfile>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => const _ExamOfficialDbModalContent(),
  );
}

class _ExamOfficialDbModalContent extends StatefulWidget {
  const _ExamOfficialDbModalContent();

  @override
  State<_ExamOfficialDbModalContent> createState() =>
      _ExamOfficialDbModalContentState();
}

class _ExamOfficialDbModalContentState
    extends State<_ExamOfficialDbModalContent> {
  final _searchController = TextEditingController();
  String _selectedTab = '전체';
  String _searchQuery = '';

  // 각 프리셋별 선택된 회차 인덱스 맵 (presetId -> roundIndex)
  final Map<String, int> _selectedRoundMap = {};

  static const List<String> _tabs = [
    '전체',
    '어학/상시',
    '국가기술자격',
    '공무원/공기업',
    '입시/수능',
    '학교시험',
  ];

  @override
  void initState() {
    super.initState();
    for (final preset in getActiveOfficialExamPresets()) {
      _selectedRoundMap[preset.id] = 0;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<OfficialExamPreset> get _filteredPresets {
    final activePresets = getActiveOfficialExamPresets();
    return activePresets.where((preset) {
      final matchesTab =
          _selectedTab == '전체' || preset.groupCategory == _selectedTab;
      final query = _searchQuery.trim().toLowerCase();
      final matchesSearch = query.isEmpty ||
          preset.title.toLowerCase().contains(query) ||
          preset.description.toLowerCase().contains(query) ||
          preset.groupCategory.toLowerCase().contains(query);
      return matchesTab && matchesSearch;
    }).toList();
  }

  void _selectAndReturnPreset(OfficialExamPreset preset) {
    final roundIndex = _selectedRoundMap[preset.id] ?? 0;
    final selectedRound =
        preset.rounds[roundIndex.clamp(0, preset.rounds.length - 1)];

    final id = 'exam-${DateTime.now().microsecondsSinceEpoch}';
    final examTitle = '${preset.title} (${selectedRound.roundName})';

    if (preset.type == ExamType.midterm || preset.type == ExamType.finalExam) {
      final baseDate = selectedRound.stages.isNotEmpty
          ? selectedRound.stages.first.startDate
          : DateTime.now().add(const Duration(days: 14));

      final templateSubjects = [
        ExamSubjectItem(
          id: '$id-sub1',
          subjectName: '국어',
          examDate: baseDate,
          period: 1,
          startTime: '09:00',
          endTime: '10:00',
          classroom: '지정 고사장',
          checklist: const ['컴퓨터용 사인펜', '수정테이프', '필기도구'],
        ),
        ExamSubjectItem(
          id: '$id-sub2',
          subjectName: '수학',
          examDate: baseDate,
          period: 2,
          startTime: '10:30',
          endTime: '11:40',
          classroom: '지정 고사장',
          checklist: const ['컴퓨터용 사인펜', '수정테이프', '자/계산기'],
        ),
        ExamSubjectItem(
          id: '$id-sub3',
          subjectName: '영어',
          examDate: baseDate.add(const Duration(days: 1)),
          period: 1,
          startTime: '09:00',
          endTime: '10:00',
          classroom: '지정 고사장',
          checklist: const ['컴퓨터용 사인펜', '수정테이프'],
        ),
      ];

      final profile = ExamProfile(
        id: id,
        title: examTitle,
        type: preset.type,
        categoryName: preset.groupCategory,
        colorHex: '#6366F1',
        stages: selectedRound.stages,
        subjects: templateSubjects,
        showInMainCalendar: true,
        createdAt: DateTime.now(),
      );
      Navigator.of(context).pop(profile);
    } else {
      final profile = ExamProfile(
        id: id,
        title: examTitle,
        type: preset.type,
        categoryName: preset.groupCategory,
        colorHex: '#6366F1',
        stages: selectedRound.stages,
        showInMainCalendar: true,
        createdAt: DateTime.now(),
      );
      Navigator.of(context).pop(profile);
    }
  }

  String _formatShortDate(DateTime d) =>
      '${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  String _formatDDay(int days) {
    if (days == 0) return 'D-Day';
    if (days > 0) return 'D-$days';
    return '마감';
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredPresets;

    return DraggableScrollableSheet(
      initialChildSize: 0.86,
      minChildSize: 0.5,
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
              // 슬림 헤더 (이모지 제거)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppLayoutTokens.screenHorizontalMargin,
                  vertical: 4,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '공식 시험일정 불러오기',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.heading2.copyWith(
                              color: AppColors.protoHeading,
                              fontWeight: FontWeight.w700,
                              fontSize: 16.5,
                            ),
                          ),
                          const SizedBox(height: 1),
                          const Text(
                            '회차를 선택하면 접수 마감과 본 시험일이 바로 등록됩니다',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.protoSubtitle,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: AppColors.protoSubtitle,
                      ),
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 32, minHeight: 32),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),

              // 검색 바
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppLayoutTokens.screenHorizontalMargin,
                  4,
                  AppLayoutTokens.screenHorizontalMargin,
                  6,
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val),
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: '시험명 또는 자격증 검색 (토익, 정보처리기사, 수능...)',
                    hintStyle:
                        const TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)),
                    isDense: true,
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: AppColors.protoSubtitle,
                    ),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(
                              Icons.clear_rounded,
                              size: 16,
                              color: AppColors.protoSubtitle,
                            ),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: AppColors.cleanWhiteBg,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: _examAccent,
                        width: 1.3,
                      ),
                    ),
                  ),
                ),
              ),

              // 카테고리 탭 리스트 (파스텔 인디고)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppLayoutTokens.screenHorizontalMargin,
                  vertical: 2,
                ),
                child: Row(
                  children: _tabs.map((tab) {
                    final isSelected = _selectedTab == tab;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: () => setState(() => _selectedTab = tab),
                        borderRadius: BorderRadius.circular(9),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5.5,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? _examBg
                                : AppColors.cleanWhiteBg,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: isSelected
                                  ? _examAccent
                                  : AppColors.border,
                            ),
                          ),
                          child: Text(
                            tab,
                            style: TextStyle(
                              color: isSelected
                                  ? _examText
                                  : AppColors.protoCardText,
                              fontWeight:
                                  isSelected ? FontWeight.w700 : FontWeight.w500,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 6),

              // 시험 프리셋 목록 (컴팩트 카드 + 한 줄 핵심 D-Day)
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.search_off_rounded,
                              size: 32,
                              color: Color(0xFF9CA3AF),
                            ),
                            SizedBox(height: 8),
                            Text(
                              '검색된 공식 시험 일정이 없습니다.',
                              style: TextStyle(
                                fontSize: 13.5,
                                color: AppColors.protoCardText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '직접 시험 일정을 등록할 수 있습니다.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.protoSubtitle,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(
                          AppLayoutTokens.screenHorizontalMargin,
                          4,
                          AppLayoutTokens.screenHorizontalMargin,
                          24,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final preset = filtered[index];
                          final selectedRoundIdx =
                              _selectedRoundMap[preset.id] ?? 0;
                          final activeRound = preset.rounds[
                              selectedRoundIdx.clamp(
                                  0, preset.rounds.length - 1)];
                          final entity =
                              activeRound.toScheduleEntity(preset.title);

                          final regDays = entity.registrationDaysRemaining();
                          final regTargetDate = entity.registrationEndDate ??
                              entity.registrationStartDate;
                          final examDays = entity.examDaysRemaining();

                          return Container(
                            margin: const EdgeInsets.only(bottom: 9),
                            padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
                            decoration: BoxDecoration(
                              color: AppColors.cleanWhiteBg,
                              borderRadius: BorderRadius.circular(15),
                              boxShadow: AppLayoutTokens.luxuryCardShadow,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // 1줄: 분류 배지 + 시험명 + 등록 버튼
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.surfaceMuted,
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                            child: Text(
                                              preset.groupCategory,
                                              style: const TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.protoSubtitle,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            preset.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.protoHeading,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    InkWell(
                                      onTap: () =>
                                          _selectAndReturnPreset(preset),
                                      borderRadius: BorderRadius.circular(9),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                          vertical: 6.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _examBg,
                                          borderRadius:
                                              BorderRadius.circular(9),
                                          border: Border.all(
                                            color: _examBorder,
                                          ),
                                        ),
                                        child: Text(
                                          '등록',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: _examText,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),

                                // 회차 선택 칩 (여러 회차가 있을 때만)
                                if (preset.rounds.length > 1) ...[
                                  const SizedBox(height: 7),
                                  SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: preset.rounds
                                          .asMap()
                                          .entries
                                          .map((entry) {
                                        final rIdx = entry.key;
                                        final rItem = entry.value;
                                        final isRoundSelected =
                                            rIdx == selectedRoundIdx;

                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(right: 5),
                                          child: InkWell(
                                            onTap: () {
                                              setState(() {
                                                _selectedRoundMap[preset.id] =
                                                    rIdx;
                                              });
                                            },
                                            borderRadius:
                                                BorderRadius.circular(7),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: isRoundSelected
                                                    ? _examBg
                                                    : AppColors.cleanCanvasBg,
                                                borderRadius:
                                                    BorderRadius.circular(7),
                                                border: Border.all(
                                                  color: isRoundSelected
                                                      ? _examAccent
                                                      : AppColors.border,
                                                ),
                                              ),
                                              child: Text(
                                                rItem.roundName,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: isRoundSelected
                                                      ? FontWeight.w700
                                                      : FontWeight.w500,
                                                  color: isRoundSelected
                                                      ? _examText
                                                      : AppColors.protoCardText,
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ],

                                const SizedBox(height: 8),

                                // 핵심 2가지: [접수 마감 D-Day] + [본 시험일 D-Day] 한 줄 컴팩트 배치
                                Row(
                                  children: [
                                    if (regTargetDate != null &&
                                        regDays != null) ...[
                                      Expanded(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 5.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: regDays < 0
                                                ? AppColors.surfaceMuted
                                                : _examRegBg,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Row(
                                            children: [
                                              Text(
                                                '접수',
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: regDays < 0
                                                      ? AppColors.protoSubtitle
                                                      : _examRegText,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              Expanded(
                                                child: Text(
                                                  _formatShortDate(
                                                      regTargetDate),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color:
                                                        AppColors.protoSubtitle,
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                _formatDDay(regDays),
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                  color: regDays < 0
                                                      ? AppColors.protoSubtitle
                                                      : _examRegText,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 5.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: examDays < 0
                                              ? AppColors.surfaceMuted
                                              : _examBg,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Row(
                                          children: [
                                            Text(
                                              '시험',
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: examDays < 0
                                                    ? AppColors.protoSubtitle
                                                    : _examText,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: Text(
                                                _formatShortDate(
                                                    entity.examDate),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color:
                                                      AppColors.protoSubtitle,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              _formatDDay(examDays),
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w800,
                                                color: examDays < 0
                                                    ? AppColors.protoSubtitle
                                                    : _examText,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
