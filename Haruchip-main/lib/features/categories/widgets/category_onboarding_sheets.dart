import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/icons/haruchip_icon_picker.dart';
import '../../../core/icons/haruchip_icon_registry.dart';
import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../core/utils/compact_id.dart';
import '../../../core/utils/safe_image_widget.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_touch_target.dart';
import '../../../design_system/app_typography.dart';
import '../../../design_system/colors.dart';
import '../../military/models/military_rank.dart';
import '../../military/providers/military_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../shared/widgets/haru_calendar_picker.dart';
import '../controllers/baby_category_controller.dart';
import '../data/baby_health_database.dart';
import '../data/fandom_catalog_repository.dart';
import '../logic/repeat_rule.dart';
import '../models/baby_profile.dart';
import '../models/category.dart';
import '../models/fandom_catalog_spec.dart';
import '../models/fandom_profile.dart';
import '../models/pet_profile.dart';
import '../models/solo_profile.dart';
import '../providers/category_provider.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 1. 군대 (Military) 온보딩 설정 바텀시트
Future<bool?> showMilitaryOnboardingSheet(
  BuildContext context, {
  required CategoryModel category,
  required WidgetRef ref,
}) {
  return showAppModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _MilitaryOnboardingSheet(category: category),
  );
}

class _MilitaryOnboardingSheet extends ConsumerStatefulWidget {
  const _MilitaryOnboardingSheet({required this.category});

  final CategoryModel category;

  @override
  ConsumerState<_MilitaryOnboardingSheet> createState() => _MilitaryOnboardingSheetState();
}

class _MilitaryOnboardingSheetState extends ConsumerState<_MilitaryOnboardingSheet> {
  late MilitaryBranch _branch;
  late DateTime _enlistDate;
  late DateTime _dischargeDate;
  DateTime? _nextLeaveDate;
  late int _totalVacationDays;
  late int _usedVacationDays;

  @override
  void initState() {
    super.initState();
    final meta = widget.category.metadata;
    final service = ref.read(militaryServiceByCategoryProvider(widget.category.id));

    if (meta != null && meta['enlistDate'] is String) {
      _branch = MilitaryBranch.values.firstWhere(
        (b) => b.name == meta['branch'],
        orElse: () => MilitaryBranch.army,
      );
      _enlistDate =
          DateTime.tryParse(meta['enlistDate'] as String) ?? service.enlistDate;
      _dischargeDate = meta['dischargeDate'] is String
          ? (DateTime.tryParse(meta['dischargeDate'] as String) ??
              defaultDischargeDate(_enlistDate, _branch))
          : defaultDischargeDate(_enlistDate, _branch);
      _totalVacationDays = meta['totalVacationDays'] as int? ?? service.totalVacationDays;
      _usedVacationDays = meta['usedVacationDays'] as int? ?? service.usedVacationDays;
      if (meta['nextLeaveDate'] is String) {
        _nextLeaveDate = DateTime.tryParse(meta['nextLeaveDate'] as String);
      }
    } else {
      _branch = service.branch;
      _enlistDate = service.enlistDate;
      _dischargeDate = service.dischargeDate;
      _nextLeaveDate = service.nextLeaveDate;
      _totalVacationDays = service.totalVacationDays;
      _usedVacationDays = service.usedVacationDays;
    }
  }

  void _onBranchSelected(MilitaryBranch branch) {
    setState(() {
      _branch = branch;
      _dischargeDate = defaultDischargeDate(_enlistDate, branch);
    });
  }

  DateTime _addMonths(DateTime date, int months) {
    final totalMonths = date.month - 1 + months;
    final year = date.year + totalMonths ~/ 12;
    final month = totalMonths % 12 + 1;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final day = date.day > daysInMonth ? daysInMonth : date.day;
    return DateTime(year, month, day);
  }

  String _formatDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  void _save() {
    final categoryId = widget.category.id;
    // 1. 카테고리 메타데이터 갱신 (기존 paletteKey/isolatedInstance 보존)
    final updated = widget.category.copyWith(
      metadata: {
        ...?widget.category.metadata,
        'isInitialized': true,
        'branch': _branch.name,
        'enlistDate': _enlistDate.toIso8601String(),
        'dischargeDate': _dischargeDate.toIso8601String(),
        'totalVacationDays': _totalVacationDays,
        'usedVacationDays': _usedVacationDays,
        if (_nextLeaveDate != null) 'nextLeaveDate': _nextLeaveDate!.toIso8601String(),
      },
    );
    ref.read(categoryListProvider.notifier).upsertCategory(updated);

    // 2. 고유 categoryId 기준 군대 서비스 프로바이더 갱신
    final scopedMilitary =
        ref.read(militaryServiceByCategoryProvider(categoryId).notifier);
    scopedMilitary.setService(
      enlistDate: _enlistDate,
      dischargeDate: _dischargeDate,
      branch: _branch,
      totalVacationDays: _totalVacationDays,
      usedVacationDays: _usedVacationDays,
    );
    if (_nextLeaveDate != null) {
      scopedMilitary.setNextLeave(_nextLeaveDate);
    }

    // 3. 플랜 아이템 자동 추가/보정 (categoryId 격리)
    final existingItems = ref.read(
      planItemsForCategoryProvider((
        categoryId: categoryId,
        categoryKey: widget.category.categoryKey,
      )),
    );

    // [A] 입대일 (N일째 카운트업)
    final hasEnlist = existingItems.any((i) => i.title.contains('입대'));
    if (!hasEnlist) {
      ref.read(planListProvider.notifier).addItem(
            PlanItem(
              id: 'mil-$categoryId-enlist-${DateTime.now().microsecondsSinceEpoch}',
              title: '입대일',
              date: _enlistDate,
              categoryKey: widget.category.categoryKey,
              categoryInstanceId: categoryId,
              isAllDay: true,
              displayMode: DdayDisplayMode.daysCount,
            ),
          );
    }

    // [B] 진급일 자동 산정 (일병: 2개월차, 상병: 8개월차, 병장: 14개월차)
    final pfcDate = _addMonths(_enlistDate, monthsToPrivateFirstClass);
    final corpDate = _addMonths(_enlistDate, monthsToCorporal);
    final sgtDate = _addMonths(_enlistDate, monthsToSergeant);

    if (!existingItems.any((i) => i.title.contains('일병 진급'))) {
      ref.read(planListProvider.notifier).addItem(
            PlanItem(
              id: 'mil-$categoryId-pfc-${DateTime.now().microsecondsSinceEpoch}',
              title: '일병 진급',
              date: pfcDate,
              categoryKey: widget.category.categoryKey,
              categoryInstanceId: categoryId,
              isAllDay: true,
              displayMode: DdayDisplayMode.dday,
            ),
          );
    }

    if (!existingItems.any((i) => i.title.contains('상병 진급'))) {
      ref.read(planListProvider.notifier).addItem(
            PlanItem(
              id: 'mil-$categoryId-corp-${DateTime.now().microsecondsSinceEpoch}',
              title: '상병 진급',
              date: corpDate,
              categoryKey: widget.category.categoryKey,
              categoryInstanceId: categoryId,
              isAllDay: true,
              displayMode: DdayDisplayMode.dday,
            ),
          );
    }

    if (!existingItems.any((i) => i.title.contains('병장 진급'))) {
      ref.read(planListProvider.notifier).addItem(
            PlanItem(
              id: 'mil-$categoryId-sgt-${DateTime.now().microsecondsSinceEpoch}',
              title: '병장 진급',
              date: sgtDate,
              categoryKey: widget.category.categoryKey,
              categoryInstanceId: categoryId,
              isAllDay: true,
              displayMode: DdayDisplayMode.dday,
            ),
          );
    }

    // [C] 전역일 아이템 추가
    final hasDischarge = existingItems.any((i) => i.title.contains('전역'));
    if (!hasDischarge) {
      ref.read(planListProvider.notifier).addItem(
            PlanItem(
              id: 'mil-$categoryId-discharge-${DateTime.now().microsecondsSinceEpoch}',
              title: '전역일 (만기제대)',
              date: _dischargeDate,
              categoryKey: widget.category.categoryKey,
              categoryInstanceId: categoryId,
              isAllDay: true,
              displayMode: DdayDisplayMode.dday,
            ),
          );
    }

    // [D] 휴가 등록
    if (_nextLeaveDate != null && !existingItems.any((i) => i.title.contains('휴가') && i.date == _nextLeaveDate)) {
      ref.read(planListProvider.notifier).addItem(
            PlanItem(
              id: 'mil-$categoryId-leave-${DateTime.now().microsecondsSinceEpoch}',
              title: '휴가 (정기/포상)',
              date: _nextLeaveDate!,
              categoryKey: widget.category.categoryKey,
              categoryInstanceId: categoryId,
              isAllDay: true,
              displayMode: DdayDisplayMode.dday,
            ),
          );
    }

    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CategoryThemeTokens.fromCategory(widget.category);
    final mediaQuery = MediaQuery.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final enlist = DateTime(_enlistDate.year, _enlistDate.month, _enlistDate.day);
    final discharge = DateTime(_dischargeDate.year, _dischargeDate.month, _dischargeDate.day);

    final totalDays = discharge.difference(enlist).inDays;
    final elapsedDays = today.difference(enlist).inDays;
    final progress = totalDays > 0 ? (elapsedDays / totalDays).clamp(0.0, 1.0) : 0.0;
    final daysLeft = discharge.difference(today).inDays;
    final remainingVacation = (_totalVacationDays - _usedVacationDays).clamp(0, 999);

    return Padding(
      padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mediaQuery.size.height * 0.85),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D1D6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          '🎖️ 복무 & 휴가 정보 설정',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppColors.protoHeading),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.grey, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () => dismissBottomSheetSafely(context),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                // 복무율 & 휴가 요약 미리보기 카드
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: tokens.cardTintColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: tokens.borderColor),
                  ),
                  child: Column(
                    // 폭을 꽉 채워야 Wrap의 양끝 정렬이 원래 Row처럼 보인다
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            '${_branch.labelKo} 복무율 ${(progress * 100).toStringAsFixed(1)}%',
                            style: TextStyle(fontWeight: FontWeight.bold, color: tokens.accentTextColor, fontSize: 15),
                          ),
                          Text(
                            daysLeft > 0 ? '전역 D-$daysLeft' : (daysLeft == 0 ? '전역 D-Day' : 'D+${-daysLeft}'),
                            style: TextStyle(fontWeight: FontWeight.w800, color: tokens.accentTextColor, fontSize: 15),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          backgroundColor: tokens.progressTrackColor,
                          valueColor: AlwaysStoppedAnimation<Color>(tokens.accentColor),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            '남은 휴가: $remainingVacation일 (총 $_totalVacationDays일 중)',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tokens.accentTextColor),
                          ),
                          if (_nextLeaveDate != null)
                            Text(
                              '휴가 ${_formatDate(_nextLeaveDate!)}',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tokens.accentTextColor),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // 1. 군종 선택
                const Text('군종 선택', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final branch in MilitaryBranch.values)
                      ChoiceChip(
                        label: Text('${branch.labelKo} (${totalServiceMonths[branch]}개월)'),
                        selected: _branch == branch,
                        selectedColor: tokens.accentColor,
                        backgroundColor: const Color(0xFFF2F2F7),
                        labelStyle: TextStyle(
                          color: _branch == branch ? tokens.onAccentColor : AppColors.protoHeading,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                        onSelected: (_) => _onBranchSelected(branch),
                      ),
                  ],
                ),
                const SizedBox(height: 24),

                // 2. 입대일
                const Text('입대일 (시작일)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () async {
                    final picked = await showHaruDatePicker(
                      context,
                      initialDate: _enlistDate,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null && mounted) {
                      setState(() {
                        _enlistDate = picked;
                        _dischargeDate = defaultDischargeDate(picked, _branch);
                      });
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F2F7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _formatDate(_enlistDate),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: tokens.accentTextColor),
                        ),
                        Icon(Icons.calendar_today_rounded, size: 18, color: tokens.accentTextColor),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // 3. 전역일 (수동 보정 가능)
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    const Text('전역일 (예정일)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                    Text(
                      '자동 계산 (${totalServiceMonths[_branch]}개월 기준)',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () async {
                    final picked = await showHaruDatePicker(
                      context,
                      initialDate: _dischargeDate,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null && mounted) {
                      setState(() => _dischargeDate = picked);
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F2F7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _formatDate(_dischargeDate),
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: tokens.accentTextColor),
                        ),
                        Icon(Icons.edit_calendar_rounded, size: 18, color: tokens.accentTextColor),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // 4. 휴가 관리 시스템 (총 휴가 일수 & 사용 휴가 일수)
                const Text('휴가 관리 시스템', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('총 부여 휴가 (일)', style: TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          TextFormField(
                            initialValue: _totalVacationDays.toString(),
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              hintText: '예: 24',
                              filled: true,
                              fillColor: const Color(0xFFF2F2F7),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            ),
                            onChanged: (val) {
                              final parsed = int.tryParse(val.trim());
                              if (parsed != null) {
                                setState(() => _totalVacationDays = parsed);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('사용한 휴가 (일)', style: TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          TextFormField(
                            initialValue: _usedVacationDays.toString(),
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              hintText: '예: 6',
                              filled: true,
                              fillColor: const Color(0xFFF2F2F7),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            ),
                            onChanged: (val) {
                              final parsed = int.tryParse(val.trim());
                              if (parsed != null) {
                                setState(() => _usedVacationDays = parsed);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // 5. 다음 휴가일 (선택)
                const Text('다음 휴가일 (선택)', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () async {
                    final picked = await showHaruDatePicker(
                      context,
                      initialDate: _nextLeaveDate ?? DateTime.now(),
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null && mounted) {
                      setState(() => _nextLeaveDate = picked);
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF2F2F7),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            _nextLeaveDate != null ? _formatDate(_nextLeaveDate!) : '휴가일 설정 안 됨 (선택 사항)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: _nextLeaveDate != null ? tokens.accentTextColor : Colors.grey,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(Icons.beach_access_rounded, size: 18, color: tokens.accentTextColor),
                      ],
                    ),
                  ),
                ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tokens.accentColor,
                      foregroundColor: tokens.onAccentColor,
                      elevation: 0,
                      minimumSize: const Size(double.infinity, 46),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _save,
                    child: const Text('설정 완료', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 2. 아기 (Baby) 온보딩 설정 바텀시트
Future<bool?> showBabyOnboardingSheet(
  BuildContext context, {
  required CategoryModel category,
  required WidgetRef ref,
  BabyProfile? editProfile,
}) {
  return showAppModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _BabyOnboardingSheet(category: category, editProfile: editProfile),
  );
}

class _BabyOnboardingSheet extends ConsumerStatefulWidget {
  const _BabyOnboardingSheet({required this.category, this.editProfile});

  final CategoryModel category;
  final BabyProfile? editProfile;

  @override
  ConsumerState<_BabyOnboardingSheet> createState() => _BabyOnboardingSheetState();
}

class _BabyOnboardingSheetState extends ConsumerState<_BabyOnboardingSheet> {
  late TextEditingController _nameController;
  late DateTime _birthDate;
  late String? _birthTime;
  late BabyGender _gender;
  late String? _bloodType;
  late int _feedingIntervalMinutes; // 0 = 수유 텀 없음, 120 = 2시간, 150 = 2.5시간 ...
  String? _photoUrl;

  final ImagePicker _picker = ImagePicker();
  static const _controller = BabyCategoryController();

  static const List<({int minutes, String label})> _kFeedingIntervals = [
    (minutes: 0, label: '수유 텀 없음'),
    (minutes: 120, label: '2시간'),
    (minutes: 150, label: '2.5시간'),
    (minutes: 180, label: '3시간'),
    (minutes: 210, label: '3.5시간'),
    (minutes: 240, label: '4시간'),
  ];

  @override
  void initState() {
    super.initState();
    final meta = widget.category.metadata;
    BabyProfile? initialProfile = widget.editProfile;

    if (initialProfile == null && meta?['babyProfile'] is Map) {
      try {
        final profileMap = Map<String, dynamic>.from(meta!['babyProfile'] as Map);
        initialProfile = BabyProfile.fromJson(profileMap);
      } catch (_) {}
    }

    if (initialProfile != null) {
      _nameController = TextEditingController(text: initialProfile.name);
      _birthDate = initialProfile.birthDate;
      _birthTime = initialProfile.birthTime;
      _gender = initialProfile.gender;
      _bloodType = initialProfile.bloodType;
      _feedingIntervalMinutes = initialProfile.effectiveFeedingIntervalMinutes;
      _photoUrl = initialProfile.photoUrl;
    } else {
      _nameController = TextEditingController(text: meta?['babyName'] as String? ?? '우리 아기 👶');
      final rawBirthDate = meta?['birthDate']?.toString();
      _birthDate = (rawBirthDate != null ? DateTime.tryParse(rawBirthDate) : null) ??
          DateTime.now().subtract(const Duration(days: 100));
      _birthTime = meta?['birthTime'] as String?;
      _gender = BabyGender.fromJson(meta?['gender'] as String?);
      _bloodType = meta?['bloodType'] as String?;
      final savedMins = meta?['feedingIntervalMinutes'] as int?;
      final savedHours = meta?['feedingIntervalHours'] as int? ?? 3;
      _feedingIntervalMinutes = savedMins ?? (savedHours * 60);
      _photoUrl = meta?['photoUrl'] as String?;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (image != null) {
        final safeSource = await uploadOrSafeImageSource(
          image,
          folder: 'baby',
        );
        if (mounted) {
          if (safeSource == null || safeSource.isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('사진 업로드에 실패했습니다. 잠시 후 다시 시도해주세요.')),
            );
            return;
          }
          setState(() {
            _photoUrl = safeSource;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('사진을 가져오지 못했습니다: $e')),
        );
      }
    }
  }

  /// 출생시간: 중간 팝업 없이 CupertinoDatePicker (Time 모드) 인라인 휠 피커로 직행
  Future<void> _showBirthTimeWheelPicker() async {
    final now = DateTime.now();
    DateTime initialTime = now;
    if (_birthTime != null && _birthTime!.contains(':')) {
      final parts = _birthTime!.split(':');
      final h = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (h != null && m != null) {
        initialTime = DateTime(now.year, now.month, now.day, h, m);
      }
    }
    DateTime tempTime = initialTime;

    final picked = await showAppModalBottomSheet<DateTime>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFE5E7EB),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '출생 시간 선택',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.protoHeading,
                    ),
                  ),
                  TextButton(
                    key: const Key('baby_birth_time_done_button'),
                    onPressed: () => Navigator.pop(ctx, tempTime),
                    style: TextButton.styleFrom(
                      backgroundColor: CategoryThemeTokens.fromCategory(widget.category).accentColor,
                      foregroundColor: CategoryThemeTokens.fromCategory(widget.category).onAccentColor,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      '완료',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 180,
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.time,
                  initialDateTime: initialTime,
                  use24hFormat: false,
                  onDateTimeChanged: (dt) => tempTime = dt,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (picked != null && mounted) {
      final h = picked.hour.toString().padLeft(2, '0');
      final m = picked.minute.toString().padLeft(2, '0');
      setState(() => _birthTime = '$h:$m');
    }
  }

  /// 혈액형 선택 부드러운 라운드(18dp) 화이트 바텀시트 (전역 테마 토큰 연동)
  Future<void> _showBloodTypeBottomSheet() async {
    final tokens = CategoryThemeTokens.fromCategory(widget.category);
    String? tempBlood = _bloodType;
    const options = <({String? value, String label})>[
      (value: 'A', label: 'A형'),
      (value: 'B', label: 'B형'),
      (value: 'O', label: 'O형'),
      (value: 'AB', label: 'AB형'),
      (value: null, label: '미정'),
    ];

    final result = await showAppModalBottomSheet<({bool confirmed, String? value})>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5E7EB),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  '혈액형 선택',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.protoHeading,
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final opt in options)
                      ChoiceChip(
                        label: Text(opt.label),
                        selected: tempBlood == opt.value,
                        showCheckmark: false,
                        backgroundColor: const Color(0xFFF8F9FA),
                        selectedColor: tokens.borderAndBadgeColor,
                        side: BorderSide(
                          color: tempBlood == opt.value
                              ? tokens.accentColor
                              : Colors.transparent,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        labelStyle: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: tempBlood == opt.value
                              ? tokens.accentTextColor
                              : const Color(0xFF4B5563),
                        ),
                        onSelected: (_) {
                          setSheetState(() => tempBlood = opt.value);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tokens.accentColor,
                    foregroundColor: tokens.onAccentColor,
                    elevation: 0,
                    minimumSize: const Size(double.infinity, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () =>
                      Navigator.pop(ctx, (confirmed: true, value: tempBlood)),
                  child: const Text(
                    '설정 완료',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (result != null && result.confirmed && mounted) {
      setState(() => _bloodType = result.value);
    }
  }

  void _showImagePickerActionSheet() {
    final tokens = CategoryThemeTokens.fromCategory(widget.category);
    showAppModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Text(
                '아기 프로필 사진 설정',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.protoHeading),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: tokens.iconBadgeBgColor,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.photo_library_rounded, color: tokens.accentTextColor, size: 20),
                ),
                title: const Text('사진 보관함에서 선택', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickImage(ImageSource.gallery);
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: tokens.iconBadgeBgColor,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.camera_alt_rounded, color: tokens.accentTextColor, size: 20),
                ),
                title: const Text('카메라로 촬영하기', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickImage(ImageSource.camera);
                },
              ),
              if (_photoUrl != null)
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: tokens.subTones.statusDanger.background,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.delete_outline_rounded, color: tokens.subTones.statusDanger.foreground, size: 20),
                  ),
                  title: Text('기본 이모티콘으로 변경 (사진 삭제)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: tokens.subTones.statusDanger.foreground)),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    setState(() {
                      _photoUrl = null;
                    });
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _save() {
    final name = _nameController.text.trim().isEmpty ? '우리 아기 👶' : _nameController.text.trim();

    // Preserve existing logs & history if present
    final meta = widget.category.metadata;
    List<BabyCareLogItem> existingCareLogs = [];
    List<VaccineDose> existingVaccines = kDefaultVaccineDoses;
    List<HealthCheckupDose> existingCheckups = kDefaultHealthCheckupDoses;
    List<GrowthRecord> existingGrowthRecords = [];

    if (widget.editProfile != null) {
      existingCareLogs = widget.editProfile!.careLogs;
      existingVaccines = widget.editProfile!.vaccineDoses.isNotEmpty
          ? widget.editProfile!.vaccineDoses
          : kDefaultVaccineDoses;
      existingCheckups = widget.editProfile!.checkupDoses.isNotEmpty
          ? widget.editProfile!.checkupDoses
          : kDefaultHealthCheckupDoses;
      existingGrowthRecords = widget.editProfile!.growthRecords;
    } else if (meta?['babyProfile'] is Map) {
      try {
        final prof = BabyProfile.fromJson(
          Map<String, dynamic>.from(meta!['babyProfile'] as Map),
        );
        existingCareLogs = prof.careLogs;
        existingVaccines = prof.vaccineDoses.isNotEmpty ? prof.vaccineDoses : kDefaultVaccineDoses;
        existingCheckups = prof.checkupDoses.isNotEmpty ? prof.checkupDoses : kDefaultHealthCheckupDoses;
        existingGrowthRecords = prof.growthRecords;
      } catch (_) {}
    }

    final normalizedHours = _feedingIntervalMinutes <= 0
        ? 0
        : (_feedingIntervalMinutes / 60).round();

    final newProfile = BabyProfile(
      name: name,
      birthDate: _birthDate,
      birthTime: _birthTime,
      gender: _gender,
      bloodType: _bloodType,
      photoUrl: _photoUrl,
      feedingIntervalHours: normalizedHours,
      feedingIntervalMinutes: _feedingIntervalMinutes,
      careLogs: existingCareLogs,
      vaccineDoses: existingVaccines,
      checkupDoses: existingCheckups,
      growthRecords: existingGrowthRecords,
    );

    final mergedMeta = Map<String, dynamic>.from(meta ?? {});
    mergedMeta.addAll({
      'isInitialized': true,
      'babyProfile': newProfile.toJson(),
      'babyName': name,
      'birthDate': _birthDate.toIso8601String(),
      'birthTime': _birthTime,
      'photoUrl': _photoUrl,
      'gender': _gender.toJson(),
      'bloodType': _bloodType,
      'feedingIntervalHours': normalizedHours,
      'feedingIntervalMinutes': _feedingIntervalMinutes,
    });

    final updated = widget.category.copyWith(metadata: mergedMeta);
    ref.read(categoryListProvider.notifier).upsertCategory(updated);

    // D-Day & Milestone Auto Generation (categoryId 격리)
    final categoryId = widget.category.id;
    final existingItems = ref.read(
      planItemsForCategoryProvider((
        categoryId: categoryId,
        categoryKey: widget.category.categoryKey,
      )),
    );

    // [1] 태어난 날 (Days Count)
    final hasBirth = existingItems.any((i) => i.title.contains('탄생') || i.title.contains('태어난'));
    if (!hasBirth) {
      ref.read(planListProvider.notifier).addItem(
            PlanItem(
              id: 'baby-$categoryId-birth-${DateTime.now().microsecondsSinceEpoch}',
              title: '$name 태어난 날',
              date: _birthDate,
              categoryKey: widget.category.categoryKey,
              categoryInstanceId: categoryId,
              isAllDay: true,
              displayMode: DdayDisplayMode.daysCount,
            ),
          );
    }

    // [2] 100일 (백일) D-Day
    final has100 = existingItems.any((i) => i.title.contains('100일') || i.title.contains('백일'));
    if (!has100) {
      final date100 = _birthDate.add(const Duration(days: 99));
      ref.read(planListProvider.notifier).addItem(
            PlanItem(
              id: 'baby-$categoryId-100-${DateTime.now().microsecondsSinceEpoch}',
              title: '100일 (백일)',
              date: date100,
              categoryKey: widget.category.categoryKey,
              categoryInstanceId: categoryId,
              isAllDay: true,
              displayMode: DdayDisplayMode.dday,
            ),
          );
    }

    // [3] 첫돌 D-Day
    final hasDol = existingItems.any((i) => i.title.contains('첫돌') || i.title.contains('돌잔치'));
    if (!hasDol) {
      final dateDol = DateTime(_birthDate.year + 1, _birthDate.month, _birthDate.day);
      ref.read(planListProvider.notifier).addItem(
            PlanItem(
              id: 'baby-$categoryId-dol-${DateTime.now().microsecondsSinceEpoch}',
              title: '첫돌 (1년)',
              date: dateDol,
              categoryKey: widget.category.categoryKey,
              categoryInstanceId: categoryId,
              isAllDay: true,
              displayMode: DdayDisplayMode.dday,
            ),
          );
    }

    // [4] 2차 영유아 건강검진 D-Day (생후 4개월)
    final hasCheckup2 = existingItems.any((i) => i.title.contains('2차 영유아'));
    if (!hasCheckup2) {
      final dateCheckup2 = _birthDate.add(const Duration(days: 120));
      ref.read(planListProvider.notifier).addItem(
            PlanItem(
              id: 'baby-$categoryId-chk2-${DateTime.now().microsecondsSinceEpoch}',
              title: '2차 영유아 건강검진 시작',
              date: dateCheckup2,
              categoryKey: widget.category.categoryKey,
              categoryInstanceId: categoryId,
              isAllDay: true,
              displayMode: DdayDisplayMode.dday,
            ),
          );
    }

    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CategoryThemeTokens.fromCategory(widget.category);
    final mediaQuery = MediaQuery.of(context);
    final daysCountText = _controller.formatBabyDaysCount(_birthDate);
    final detailedAgeText = _controller.formatBabyAgeDetailed(_birthDate);

    final ImageProvider? avatarImage = resolveSafeImageProvider(_photoUrl);

    return Padding(
      padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mediaQuery.size.height * 0.85),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D1D6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          '👶 아기 성장 & 프로필 설정',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppColors.protoHeading),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.grey, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () => dismissBottomSheetSafely(context),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                // 1. 성장 프리뷰 카드 (메인 카테고리 테마 연동)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: tokens.cardTintColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: tokens.borderColor,
                      width: 1.5,
                    ),
                  ),
                  child: Row(
                    children: [
                      // 사진 업로드 클릭 아바타
                      GestureDetector(
                        onTap: _showImagePickerActionSheet,
                        child: Stack(
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: tokens.iconBadgeBgColor,
                                border: Border.all(
                                  color: tokens.accentColor,
                                  width: 2,
                                ),
                              ),
                              child: ClipOval(
                                child: avatarImage != null
                                    ? Image(
                                        image: avatarImage,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => const Center(
                                          child: Text('👶', style: TextStyle(fontSize: 30)),
                                        ),
                                      )
                                    : const Center(
                                        child: Text('👶', style: TextStyle(fontSize: 30)),
                                      ),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.camera_alt_rounded, size: 12, color: Colors.black87),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  _nameController.text.trim().isEmpty ? '우리 아기' : _nameController.text.trim(),
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.protoHeading),
                                ),
                                if (_gender != BabyGender.none) ...[
                                  const SizedBox(width: 6),
                                  Text(
                                    _gender.label,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              daysCountText,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w900,
                                color: tokens.accentTextColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              detailedAgeText,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // 2. 아기 이름 / 태명
                const Text('아기 이름 / 태명', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
                const SizedBox(height: 6),
                TextField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    hintText: '예: 우리 아기, 튼튼이, 지우',
                    filled: true,
                    fillColor: const Color(0xFFF9FAFB),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 18),

                // 3. 성별 선택 (저채도 밀크 파스텔 톤)
                const Text('성별 선택', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _buildGenderChip(BabyGender.boy, '남아 🩵', tokens.subTones.milkSky.foreground, tokens.subTones.milkSky.background),
                    const SizedBox(width: 8),
                    _buildGenderChip(BabyGender.girl, '여아 🩷', tokens.subTones.milkRose.foreground, tokens.subTones.milkRose.background),
                    const SizedBox(width: 8),
                    _buildGenderChip(BabyGender.none, '미지정', tokens.subTones.neutral.foreground, tokens.subTones.neutral.background),
                  ],
                ),
                const SizedBox(height: 18),

                // 4. 출생일 (생년월일)
                const Text('출생일 (생년월일)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
                const SizedBox(height: 6),
                InkWell(
                  onTap: () async {
                    final picked = await showHaruDatePicker(
                      context,
                      initialDate: _birthDate,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null && mounted) {
                      setState(() => _birthDate = picked);
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _formatDate(_birthDate),
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: tokens.accentTextColor),
                        ),
                        Icon(Icons.calendar_today_rounded, size: 18, color: tokens.accentTextColor),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // 5. 출생 시간 & 혈액형 (선택)
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('출생 시간 (선택)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
                          const SizedBox(height: 6),
                          InkWell(
                            key: const Key('baby_birth_time_field'),
                            onTap: _showBirthTimeWheelPicker,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8F9FA),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _birthTime ?? '시간 선택',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: _birthTime != null ? AppColors.protoHeading : Colors.grey,
                                    ),
                                  ),
                                  Icon(Icons.access_time_rounded, size: 18, color: tokens.accentTextColor),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('혈액형 (선택)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
                          const SizedBox(height: 6),
                          InkWell(
                            key: const Key('baby_blood_type_field'),
                            onTap: _showBloodTypeBottomSheet,
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF8F9FA),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    _bloodType != null ? '$_bloodType형' : '미정',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: _bloodType != null ? AppColors.protoHeading : Colors.grey,
                                    ),
                                  ),
                                  Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: tokens.accentTextColor),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // 6. 기본 수유 텀 설정 (전역 테마 토큰 연동)
                const Text('기본 수유 텀 (시간)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final opt in _kFeedingIntervals)
                      ChoiceChip(
                        label: Text(opt.label),
                        selected: _feedingIntervalMinutes == opt.minutes,
                        showCheckmark: false,
                        backgroundColor: const Color(0xFFF8F9FA),
                        selectedColor: tokens.borderAndBadgeColor,
                        side: BorderSide(
                          color: _feedingIntervalMinutes == opt.minutes
                              ? tokens.accentColor
                              : Colors.transparent,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => _feedingIntervalMinutes = opt.minutes);
                          }
                        },
                        labelStyle: TextStyle(
                          fontSize: 13,
                          color: _feedingIntervalMinutes == opt.minutes
                              ? tokens.accentTextColor
                              : const Color(0xFF4B5563),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: ElevatedButton(
                    key: const Key('baby_onboarding_submit_button'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tokens.accentColor,
                      foregroundColor: tokens.onAccentColor,
                      elevation: 0,
                      minimumSize: const Size(double.infinity, 46),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _save,
                    child: const Text('설정 완료', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGenderChip(BabyGender gender, String label, Color activeColor, Color activeBg) {
    final isSelected = _gender == gender;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _gender = gender),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? activeBg : const Color(0xFFF9FAFB),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? activeColor : const Color(0xFFE5E7EB),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
              color: isSelected ? activeColor : const Color(0xFF475569),
            ),
          ),
        ),
      ),
    );
  }
}


/// 3. 솔로 (Solo) 온보딩 설정 바텀시트
Future<bool?> showSoloOnboardingSheet(
  BuildContext context, {
  required CategoryModel category,
  required WidgetRef ref,
}) {
  return showAppModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _SoloOnboardingSheet(category: category),
  );
}

class _SoloOnboardingSheet extends ConsumerStatefulWidget {
  const _SoloOnboardingSheet({required this.category});

  final CategoryModel category;

  @override
  ConsumerState<_SoloOnboardingSheet> createState() => _SoloOnboardingSheetState();
}

class _SoloOnboardingSheetState extends ConsumerState<_SoloOnboardingSheet> {
  late SoloMode _mode;
  late DateTime _selfCareStartDate;
  late DateTime _crushStartDate;

  @override
  void initState() {
    super.initState();
    final meta = widget.category.metadata;
    final now = DateTime.now();

    SoloProfile? profile;
    if (meta?['soloProfile'] is Map) {
      try {
        profile = SoloProfile.fromJson(
          Map<String, dynamic>.from(meta!['soloProfile'] as Map),
        );
      } catch (_) {}
    }

    final rawSoloStart = meta?['soloStartDate']?.toString();
    final legacySoloStart =
        rawSoloStart != null ? DateTime.tryParse(rawSoloStart) : null;

    _mode = profile?.mode ?? SoloMode.selfCare;
    _selfCareStartDate = profile?.selfCareStartDate ?? (legacySoloStart ?? now.subtract(const Duration(days: 30)));
    _crushStartDate = profile?.crushStartDate ?? now.subtract(const Duration(days: 7));
  }

  String _formatDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  void _save() {
    final profile = SoloProfile(
      mode: _mode,
      selfCareStartDate: _selfCareStartDate,
      crushStartDate: _crushStartDate,
      showTopCard: true,
    );

    final currentMeta = Map<String, dynamic>.from(widget.category.metadata ?? {});
    currentMeta['isInitialized'] = true;
    currentMeta['soloProfile'] = profile.toJson();
    currentMeta['soloStartDate'] = profile.activeStartDate.toIso8601String();

    final updated = widget.category.copyWith(metadata: currentMeta);
    ref.read(categoryListProvider.notifier).upsertCategory(updated);

    final categoryId = widget.category.id;
    final existingItems = ref.read(
      planItemsForCategoryProvider((
        categoryId: categoryId,
        categoryKey: widget.category.categoryKey,
      )),
    );
    final hasSolo = existingItems.any((i) => i.title.contains('집중') || i.title.contains('설레') || i.title.contains('솔로'));
    if (!hasSolo) {
      final initialTitle = _mode == SoloMode.selfCare ? '나에게 집중하기 시작한 날' : '마음이 설레기 시작한 날';
      ref.read(planListProvider.notifier).addItem(
            PlanItem(
              id: 'solo-$categoryId-${DateTime.now().microsecondsSinceEpoch}',
              title: initialTitle,
              date: profile.activeStartDate,
              categoryKey: widget.category.categoryKey,
              categoryInstanceId: categoryId,
              isAllDay: true,
              displayMode: DdayDisplayMode.daysCount,
            ),
          );
    }

    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final isSelfCare = _mode == SoloMode.selfCare;
    final activeDate = isSelfCare ? _selfCareStartDate : _crushStartDate;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(activeDate.year, activeDate.month, activeDate.day);
    final days = today.difference(start).inDays + 1;

    final tokens = CategoryThemeTokens.fromCategory(widget.category);
    final themeColor = isSelfCare ? tokens.accentColor : tokens.subTones.milkRose.foreground;
    final cardBgColor = isSelfCare ? tokens.cardTintColor : tokens.subTones.milkRose.background;
    final borderColor = isSelfCare ? tokens.borderColor : tokens.subTones.milkRose.border;

    return Padding(
      padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mediaQuery.size.height * 0.85),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D1D6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          '🌱 나 중심 디데이 플래너',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppColors.protoHeading),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.grey, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () => dismissBottomSheetSafely(context),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                // 1. 모드 선택 세그먼트
                const Text(
                  '현재 나에게 맞는 상태를 선택해주세요',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _mode = SoloMode.selfCare),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: isSelfCare ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: isSelfCare
                                  ? [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.04),
                                        blurRadius: 4,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                            alignment: Alignment.center,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Text('🌱', style: TextStyle(fontSize: 14)),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    '나를 위한 시간',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: isSelfCare ? FontWeight.bold : FontWeight.w500,
                                    color: isSelfCare ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _mode = SoloMode.crush),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: !isSelfCare ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: !isSelfCare
                                  ? [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.04),
                                        blurRadius: 4,
                                        offset: const Offset(0, 2),
                                      ),
                                    ]
                                  : null,
                            ),
                            alignment: Alignment.center,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Text('💌', style: TextStyle(fontSize: 14)),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    '마음 진행 중',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: !isSelfCare ? FontWeight.bold : FontWeight.w500,
                                    color: !isSelfCare ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 2. 단정하고 눈이 편안한 파스텔 프리뷰 카드
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: cardBgColor,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    children: [
                      Text(isSelfCare ? '🌱' : '💌', style: const TextStyle(fontSize: 32)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              isSelfCare ? '싱글/이별/새출발 나에게 온전히 집중하는 시간' : '설레는 짝사랑/썸/연락이 시작된 날',
                              style: TextStyle(fontSize: 11, color: themeColor, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${_mode.cardTitlePrefix} ${days > 0 ? days : 1}일째',
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // 3. 시작일 선택 필드
                Text(
                  isSelfCare ? '나를 위한 시간 시작일 (싱글/새출발/자유 시작일)' : '마음이 설레기 시작한 날 (짝사랑/썸/연락일)',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: () async {
                    final picked = await showHaruDatePicker(
                      context,
                      initialDate: activeDate,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null && mounted) {
                      setState(() {
                        if (isSelfCare) {
                          _selfCareStartDate = picked;
                        } else {
                          _crushStartDate = picked;
                        }
                      });
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _formatDate(activeDate),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                        ),
                        Icon(Icons.calendar_today_rounded, size: 18, color: themeColor),
                      ],
                    ),
                  ),
                ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F172A),
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 46),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _save,
                    child: const Text('설정 완료', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 4. 덕질 (Fandom) 온보딩 설정 바텀시트
Future<bool?> showFandomOnboardingSheet(
  BuildContext context, {
  required CategoryModel category,
  required WidgetRef ref,
}) {
  return showAppModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _FandomOnboardingSheet(category: category),
  );
}

class _FandomOnboardingSheet extends ConsumerStatefulWidget {
  const _FandomOnboardingSheet({required this.category});

  final CategoryModel category;

  @override
  ConsumerState<_FandomOnboardingSheet> createState() => _FandomOnboardingSheetState();
}

class _FandomOnboardingSheetState extends ConsumerState<_FandomOnboardingSheet> {
  late TextEditingController _starNameController;
  late TextEditingController _fandomNameController;
  late TextEditingController _searchController;
  late DateTime _fandomStartDate;
  DateTime? _debutDate;
  FandomGroupSpec? _selectedGroup;
  String? _initialGroupId;
  bool _isManualMode = false;
  List<FandomGroupSpec> _filteredGroups = const <FandomGroupSpec>[];

  FandomCatalogRepository get _catalogRepo =>
      ref.read(fandomCatalogRepositoryProvider);

  @override
  void initState() {
    super.initState();
    final meta = widget.category.metadata;
    _starNameController = TextEditingController(text: meta?['starName'] as String? ?? '');
    _fandomNameController = TextEditingController(text: meta?['fandomName'] as String? ?? '');
    _searchController = TextEditingController();
    final rawFandomStart = meta?['fandomStartDate']?.toString();
    _fandomStartDate =
        (rawFandomStart != null ? DateTime.tryParse(rawFandomStart) : null) ??
            DateTime.now().subtract(const Duration(days: 100));
    final rawDebut = meta?['debutDate']?.toString();
    if (rawDebut != null && rawDebut.isNotEmpty) {
      _debutDate = DateTime.tryParse(rawDebut);
    }
    _initialGroupId = meta?['groupId'] as String?;
    _filteredGroups = _catalogRepo.getSyncGroups();
    if (_initialGroupId != null && _initialGroupId!.isNotEmpty) {
      _selectedGroup = _catalogRepo.findGroupById(_initialGroupId!);
    }
  }

  @override
  void dispose() {
    _starNameController.dispose();
    _fandomNameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  void _onSelectGroup(FandomGroupSpec group) {
    setState(() {
      _selectedGroup = group;
      _starNameController.text = group.displayName;
      _fandomNameController.text = group.fandomName;
      _debutDate = group.debutDate;
    });
  }

  Future<void> _openDirectAddGroupSheet(String initialQuery) async {
    final tokens = CategoryThemeTokens.fromCategory(widget.category);
    final created = await showAppModalBottomSheet<FandomGroupSpec>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _DirectAddFandomGroupSheet(
        initialQuery: initialQuery,
        tokens: tokens,
      ),
    );
    if (created != null && mounted) {
      _catalogRepo.registerCustomGroup(created);
      setState(() {
        _searchController.clear();
        _filteredGroups = _catalogRepo.getSyncGroups();
      });
      _onSelectGroup(created);
    }
  }

  void _save() {
    final starName = _starNameController.text.trim().isEmpty
        ? (_selectedGroup?.displayName ?? '최애 ⭐')
        : _starNameController.text.trim();
    final fandomName = _fandomNameController.text.trim().isEmpty
        ? (_selectedGroup?.fandomName.isNotEmpty == true
            ? _selectedGroup!.fandomName
            : '팬덤')
        : _fandomNameController.text.trim();

    final prevMeta = widget.category.metadata;
    final existingMembersRaw = prevMeta?['members'];
    final existingMembers = existingMembersRaw is List
        ? existingMembersRaw
            .whereType<Map>()
            .map((m) => FandomMember.fromJson(Map<String, dynamic>.from(m)))
            .toList()
        : <FandomMember>[];

    List<FandomMember> memberList;
    final switchedToDifferentPreset = _selectedGroup != null &&
        (_selectedGroup!.id != _initialGroupId || existingMembers.isEmpty);
    if (switchedToDifferentPreset && _selectedGroup!.members.isNotEmpty) {
      memberList = _selectedGroup!.members.asMap().entries.map((e) {
        final idx = e.key;
        final m = e.value;
        return m.toFandomMember(
          idOverride: generateCompactId('mem'),
          biasRank: idx == 0
              ? BiasRank.first
              : (idx == 1
                  ? BiasRank.second
                  : (idx == 2 ? BiasRank.third : BiasRank.member)),
        );
      }).toList();
    } else {
      memberList = existingMembers;
    }

    final topkku = prevMeta?['topkku'] is Map
        ? Map<String, dynamic>.from(prevMeta!['topkku'] as Map)
        : FandomTopkkuCard(
            customOverlayText: '$starName 입덕 1일째 ✨',
            musicTrack: FandomMusicTrack(
              title: '$starName의 대표곡',
              artist: starName,
            ),
          ).toJson();

    final nextMeta = Map<String, dynamic>.from(prevMeta ?? {});
    nextMeta['isInitialized'] = true;
    nextMeta['starName'] = starName;
    nextMeta['fandomName'] = fandomName;
    nextMeta['fandomStartDate'] = _fandomStartDate.toIso8601String();
    if (_selectedGroup != null) {
      nextMeta['groupId'] = _selectedGroup!.id;
    }
    if (_debutDate != null) {
      nextMeta['debutDate'] = _debutDate!.toIso8601String();
    } else {
      nextMeta.remove('debutDate');
    }
    nextMeta['members'] = memberList.map((m) => m.toJson()).toList();
    nextMeta['topkku'] = topkku;

    final categoryId = widget.category.id;
    final updated = widget.category.copyWith(metadata: nextMeta);
    ref.read(categoryListProvider.notifier).upsertCategory(updated);

    final existingItems = ref.read(
      planItemsForCategoryProvider((
        categoryId: categoryId,
        categoryKey: widget.category.categoryKey,
      )),
    );

    // 1. 입덕일 (N일째 카운트업) — 고유 categoryId로 완전 격리
    final hasFandom = existingItems.any((i) => i.title.contains('입덕'));
    if (!hasFandom) {
      ref.read(planListProvider.notifier).addItem(
            PlanItem(
              id: generateCompactId('fn-st'),
              title: '$starName 입덕일',
              date: _fandomStartDate,
              categoryKey: widget.category.categoryKey,
              categoryInstanceId: categoryId,
              isAllDay: true,
              displayMode: DdayDisplayMode.daysCount,
            ),
          );
    }

    // 2. 데뷔일 (매년 반복 D-Day) — 고유 categoryId로 완전 격리
    if (_debutDate != null && !existingItems.any((i) => i.title.contains('데뷔'))) {
      ref.read(planListProvider.notifier).addItem(
            PlanItem(
              id: generateCompactId('fn-db'),
              title: '$starName 데뷔 기념일',
              date: _debutDate!,
              categoryKey: widget.category.categoryKey,
              categoryInstanceId: categoryId,
              isAllDay: true,
              repeatConfig: RepeatConfig.yearlyDefault,
              displayMode: DdayDisplayMode.dday,
            ),
          );
    }

    // 3. 멤버 생일 자동 등록 — 고유 categoryId로 완전 격리
    for (final member in memberList) {
      final title = '${member.name} 생일';
      if (!existingItems.any((i) => i.title == title)) {
        ref.read(planListProvider.notifier).addItem(
              PlanItem(
                id: generateCompactId('fn-bd'),
                title: title,
                date: member.birthDate,
                categoryKey: widget.category.categoryKey,
                categoryInstanceId: categoryId,
                isAllDay: true,
                repeatConfig: RepeatConfig.yearlyDefault,
                displayMode: DdayDisplayMode.dday,
              ),
            );
      }
    }

    Navigator.of(context).pop(true);
  }

  String presetMemberId(String name) {
    final ascii = name.replaceAll(RegExp(r'[^a-zA-Z0-9-]'), '');
    return ascii.isNotEmpty ? ascii : generateCompactSuffix(6);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CategoryThemeTokens.fromCategory(widget.category);
    final mediaQuery = MediaQuery.of(context);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(_fandomStartDate.year, _fandomStartDate.month, _fandomStartDate.day);
    final days = today.difference(start).inDays + 1;
    final trimmedQuery = _searchController.text.trim();

    return Padding(
      padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mediaQuery.size.height * 0.85),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D1D6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Row(
                          children: [
                            Text('💜', style: TextStyle(fontSize: 18)),
                            SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '덕질 / 아티스트 온보딩',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppColors.protoHeading),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.grey, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () => dismissBottomSheetSafely(context),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),

                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                // 프리셋 vs 직접 입력 모드 탭
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _isManualMode = false),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: !_isManualMode ? tokens.cardTintColor : const Color(0xFFF9FAFB),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: !_isManualMode ? tokens.accentColor : const Color(0xFFE5E7EB),
                              width: !_isManualMode ? 1.5 : 1.0,
                            ),
                          ),
                          child: Text(
                            '✨ K-POP 그룹 프리셋',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: !_isManualMode ? FontWeight.bold : FontWeight.normal,
                              color: !_isManualMode ? tokens.accentTextColor : AppColors.protoSubtitle,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _isManualMode = true),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: _isManualMode ? tokens.cardTintColor : const Color(0xFFF9FAFB),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _isManualMode ? tokens.accentColor : const Color(0xFFE5E7EB),
                              width: _isManualMode ? 1.5 : 1.0,
                            ),
                          ),
                          child: Text(
                            '✏️ 직접 입력 (배우/인디/버추얼)',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: _isManualMode ? FontWeight.bold : FontWeight.normal,
                              color: _isManualMode ? tokens.accentTextColor : AppColors.protoSubtitle,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                if (!_isManualMode) ...[
                  // K-POP 아티스트 검색창 (한글/영문/약칭/멤버명 통합 검색)
                  TextField(
                    key: const Key('fandom_group_search_input'),
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: '그룹명(한/영)·약칭·멤버 검색 (예: 투바투, TXT, GIDLE)',
                      prefixIcon: Icon(Icons.search_rounded, size: 20, color: tokens.accentTextColor),
                      suffixIcon: trimmedQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.protoSubtitle),
                              onPressed: () {
                                setState(() {
                                  _searchController.clear();
                                  _filteredGroups = _catalogRepo.getSyncGroups();
                                });
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: const Color(0xFFF9FAFB),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: tokens.accentColor, width: 1.5),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    ),
                    onChanged: (q) {
                      setState(() {
                        _filteredGroups = _catalogRepo.searchGroups(q);
                      });
                    },
                  ),
                  const SizedBox(height: 12),

                  if (_filteredGroups.isEmpty && trimmedQuery.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: tokens.cardTintColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: tokens.borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '찾는 그룹/멤버가 없나요?',
                            style: AppTypography.label.copyWith(
                              color: AppColors.protoSubtitle,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          AppTouchTarget(
                            minHeight: 42,
                            onTap: () => _openDirectAddGroupSheet(trimmedQuery),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              key: const Key('fandom_group_direct_add_btn'),
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: AppSpacing.sm,
                              ),
                              decoration: BoxDecoration(
                                color: tokens.accentColor,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                "+ '$trimmedQuery' 직접 추가",
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTypography.label.copyWith(
                                  color: tokens.onAccentColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ] else ...[
                    // K-POP 아티스트 리스트 (가로 스크롤 칩 및 카드)
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            '주요 K-POP 아티스트 원터치 선택',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.protoSubtitle),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          '${_filteredGroups.length}팀',
                          style: AppTypography.micro.copyWith(
                            color: tokens.accentTextColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(100),
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _filteredGroups.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (ctx, idx) {
                          final g = _filteredGroups[idx];
                          final isSel = _selectedGroup?.id == g.id;
                          return InkWell(
                            onTap: () => _onSelectGroup(g),
                            borderRadius: BorderRadius.circular(16),
                            child: Container(
                              width: 130,
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: isSel ? tokens.cardTintColor : const Color(0xFFF9FAFB),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: isSel ? tokens.accentColor : const Color(0xFFF3F4F6),
                                  width: isSel ? 1.5 : 1.0,
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(g.emoji, style: const TextStyle(fontSize: 22)),
                                  const SizedBox(height: 4),
                                  Text(
                                    g.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isSel ? FontWeight.bold : FontWeight.w600,
                                      color: isSel ? tokens.accentTextColor : AppColors.protoHeading,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    g.fandomName.isNotEmpty ? g.fandomName : '팬덤명 직접 입력',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 10, color: AppColors.protoSubtitle),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ],

                // 선택/입력 요약 프리뷰 카드
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: tokens.cardTintColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: tokens.borderColor),
                  ),
                  child: Row(
                    children: [
                      Text(_selectedGroup?.emoji ?? '💜', style: const TextStyle(fontSize: 32)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _starNameController.text.trim().isEmpty ? '최애 아티스트' : _starNameController.text.trim(),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.protoHeading),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '팬덤: ${_fandomNameController.text.trim().isEmpty ? "팬덤" : _fandomNameController.text.trim()} · 함께한 지 ${days > 0 ? days : 1}일째',
                              style: TextStyle(fontSize: 12, color: tokens.accentTextColor, fontWeight: FontWeight.bold),
                            ),
                            if (_selectedGroup != null && _selectedGroup!.members.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                '멤버 ${_selectedGroup!.members.length}명 자동 등록 예정',
                                style: const TextStyle(fontSize: 11, color: AppColors.protoSubtitle),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // 최애 이름 / 그룹명
                const Text('최애 이름 / 그룹명', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
                const SizedBox(height: 6),
                TextField(
                  controller: _starNameController,
                  decoration: InputDecoration(
                    hintText: '예: 아이유, BTS, 뉴진스',
                    filled: true,
                    fillColor: const Color(0xFFF9FAFB),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 14),

                // 팬덤명
                const Text('팬덤 이름 (선택)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
                const SizedBox(height: 6),
                TextField(
                  controller: _fandomNameController,
                  decoration: InputDecoration(
                    hintText: '예: 아미, 버니즈, 다이브',
                    filled: true,
                    fillColor: const Color(0xFFF9FAFB),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 14),

                // 입덕 날짜
                const Text('입덕 날짜 (처음 반한 날)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
                const SizedBox(height: 6),
                InkWell(
                  onTap: () async {
                    final picked = await showHaruDatePicker(
                      context,
                      initialDate: _fandomStartDate,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null && mounted) {
                      setState(() => _fandomStartDate = picked);
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _formatDate(_fandomStartDate),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: tokens.accentTextColor),
                        ),
                        Icon(Icons.favorite_rounded, size: 18, color: tokens.accentTextColor),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // 데뷔일 (선택)
                const Text('데뷔일 (선택)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
                const SizedBox(height: 6),
                InkWell(
                  onTap: () async {
                    final picked = await showHaruDatePicker(
                      context,
                      initialDate: _debutDate ?? DateTime(2020, 1, 1),
                      firstDate: DateTime(1950),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null && mounted) {
                      setState(() => _debutDate = picked);
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _debutDate != null ? _formatDate(_debutDate!) : '데뷔일 설정 안 됨 (선택)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: _debutDate != null ? tokens.accentTextColor : Colors.grey,
                          ),
                        ),
                        Icon(Icons.cake_outlined, size: 18, color: tokens.accentTextColor),
                      ],
                    ),
                  ),
                ),
                      ],
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tokens.accentColor,
                      foregroundColor: tokens.onAccentColor,
                      elevation: 0,
                      minimumSize: const Size(double.infinity, 46),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _save,
                    child: const Text('설정 완료', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 검색 결과 없음 → '[+ (검색어) 직접 추가]' 즉시 그룹 입력 바텀시트
class _DirectAddFandomGroupSheet extends StatefulWidget {
  const _DirectAddFandomGroupSheet({
    required this.initialQuery,
    required this.tokens,
  });

  final String initialQuery;
  final CategoryThemeTokens tokens;

  @override
  State<_DirectAddFandomGroupSheet> createState() =>
      _DirectAddFandomGroupSheetState();
}

class _DirectAddFandomGroupSheetState extends State<_DirectAddFandomGroupSheet> {
  late TextEditingController _nameKoController;
  late TextEditingController _nameEnController;
  late TextEditingController _fandomNameController;
  DateTime? _debutDate;
  String _emoji = '✨';

  static const List<String> _emojiPresets = <String>[
    '✨',
    '💜',
    '⭐',
    '🎤',
    '👑',
    '🎀',
    '🔥',
    '🍀',
  ];

  @override
  void initState() {
    super.initState();
    final trimmed = widget.initialQuery.trim();
    final hasHangul = RegExp(r'[가-힣ㄱ-ㅎㅏ-ㅣ]').hasMatch(trimmed);
    _nameKoController = TextEditingController(text: hasHangul ? trimmed : '');
    _nameEnController = TextEditingController(text: hasHangul ? '' : trimmed);
    _fandomNameController = TextEditingController();
  }

  @override
  void dispose() {
    _nameKoController.dispose();
    _nameEnController.dispose();
    _fandomNameController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  void _submit() {
    final nameKo = _nameKoController.text.trim();
    final nameEn = _nameEnController.text.trim();
    if (nameKo.isEmpty && nameEn.isEmpty) return;

    final resolvedKo = nameKo.isNotEmpty ? nameKo : nameEn;
    final fandomName = _fandomNameController.text.trim();
    final aliases = <String>[
      if (nameKo.isNotEmpty) nameKo,
      if (nameEn.isNotEmpty) nameEn,
      if (fandomName.isNotEmpty) fandomName,
    ];
    final slug = normalizeFandomSearchToken(
      nameEn.isNotEmpty ? nameEn : resolvedKo,
    );
    final spec = FandomGroupSpec(
      id: 'custom_${slug.isNotEmpty ? slug : DateTime.now().microsecondsSinceEpoch}',
      nameKo: resolvedKo,
      nameEn: nameEn,
      groupType: 'other',
      fandomName: fandomName,
      debutDate: _debutDate,
      officialColorHex: widget.tokens.seedHex,
      emoji: _emoji,
      searchAliases: aliases,
      members: const <FandomMemberSpec>[],
      isCustom: true,
    );
    Navigator.of(context).pop(spec);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: AppSpacing.sheetPadding,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '그룹 직접 추가',
                    style: AppTypography.cardTitle.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  AppTouchTarget(
                    minWidth: 40,
                    minHeight: 40,
                    onTap: () => dismissBottomSheetSafely(context),
                    child: const Icon(Icons.close, color: Colors.grey, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '대표 이모지',
                style: AppTypography.label.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.protoSubtitle,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                children: _emojiPresets.map((e) {
                  final selected = _emoji == e;
                  return InkWell(
                    onTap: () => setState(() => _emoji = e),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: selected
                            ? tokens.borderAndBadgeColor
                            : const Color(0xFFF9FAFB),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected
                              ? tokens.accentColor
                              : const Color(0xFFE5E7EB),
                        ),
                      ),
                      child: Text(e, style: const TextStyle(fontSize: 16)),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                '그룹명 (한글)',
                style: AppTypography.label.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.protoHeading,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                key: const Key('fandom_direct_group_ko_input'),
                controller: _nameKoController,
                decoration: InputDecoration(
                  hintText: '예: 클로즈유어아이즈',
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFFF9FAFB),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '그룹명 (영문, 선택)',
                style: AppTypography.label.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.protoHeading,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                key: const Key('fandom_direct_group_en_input'),
                controller: _nameEnController,
                decoration: InputDecoration(
                  hintText: '예: CLOSE YOUR EYES',
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFFF9FAFB),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '팬덤명 (선택)',
                style: AppTypography.label.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.protoHeading,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                key: const Key('fandom_direct_group_fandom_input'),
                controller: _fandomNameController,
                decoration: InputDecoration(
                  hintText: '예: 클로저 (CLOSER)',
                  isDense: true,
                  filled: true,
                  fillColor: const Color(0xFFF9FAFB),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                '데뷔일 (선택)',
                style: AppTypography.label.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.protoHeading,
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              InkWell(
                key: const Key('fandom_direct_group_debut_btn'),
                onTap: () async {
                  final picked = await showHaruDatePicker(
                    context,
                    initialDate: _debutDate ?? DateTime.now(),
                    firstDate: DateTime(1950),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null && mounted) {
                    setState(() => _debutDate = picked);
                  }
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _debutDate != null
                            ? _formatDate(_debutDate!)
                            : '데뷔일 선택 (선택)',
                        style: AppTypography.body.copyWith(
                          fontWeight: FontWeight.w600,
                          color: _debutDate != null
                              ? tokens.accentTextColor
                              : AppColors.protoSubtitle,
                        ),
                      ),
                      Icon(
                        Icons.cake_outlined,
                        size: 18,
                        color: tokens.accentTextColor,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  key: const Key('fandom_direct_group_save_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tokens.accentColor,
                    foregroundColor: tokens.onAccentColor,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _submit,
                  child: const Text(
                    '그룹 저장 및 적용',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 4.5 직접 설정하기 (Custom) 온보딩 설정 바텀시트
Future<bool?> showCustomOnboardingSheet(
  BuildContext context, {
  required CategoryModel category,
  required WidgetRef ref,
}) {
  return showAppModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _CustomOnboardingSheet(category: category),
  );
}

class _CustomOnboardingSheet extends ConsumerStatefulWidget {
  const _CustomOnboardingSheet({required this.category});

  final CategoryModel category;

  @override
  ConsumerState<_CustomOnboardingSheet> createState() => _CustomOnboardingSheetState();
}

class _CustomOnboardingSheetState extends ConsumerState<_CustomOnboardingSheet> {
  late TextEditingController _nameController;
  late String _selectedEmoji;
  late bool _showVisualCard;
  late DateTime _startDate;

  @override
  void initState() {
    super.initState();
    final meta = widget.category.metadata;
    _nameController = TextEditingController(text: widget.category.name == '직접 설정하기' ? '' : widget.category.name);
    _selectedEmoji = widget.category.icon.isNotEmpty ? widget.category.icon : '✨';
    _showVisualCard = meta?['showVisualCard'] as bool? ?? true;
    final rawStart = meta?['startDate']?.toString();
    _startDate = (rawStart != null ? DateTime.tryParse(rawStart) : null) ??
        DateTime.now();
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  void _save() {
    final name = _nameController.text.trim().isEmpty ? '나만의 카테고리 ✨' : _nameController.text.trim();
    final updated = widget.category.copyWith(
      name: name,
      icon: _selectedEmoji,
      metadata: {
        ...?widget.category.metadata,
        'isInitialized': true,
        'showVisualCard': _showVisualCard,
        'startDate': _startDate.toIso8601String(),
      },
    );
    ref.read(categoryListProvider.notifier).upsertCategory(updated);
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = CategoryThemeTokens.fromCategory(widget.category);
    final mediaQuery = MediaQuery.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mediaQuery.size.height * 0.85),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D1D6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Row(
                          children: [
                            Text('✨', style: TextStyle(fontSize: 18)),
                            SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '나만의 카테고리 직접 설정',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: AppColors.protoHeading),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.grey, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () => dismissBottomSheetSafely(context),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),

                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                // 대표 아이콘 선택 (신규 HaruChipIconPicker 연동)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('대표 아이콘', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
                    TextButton.icon(
                      onPressed: () async {
                        final picked = await showHaruChipIconPicker(
                          context,
                          initialIconKey: _selectedEmoji,
                          title: '카테고리 아이콘 선택',
                        );
                        if (picked != null && mounted) {
                          setState(() => _selectedEmoji = picked);
                        }
                      },
                      icon: const Icon(Icons.grid_view_rounded, size: 15),
                      label: const Text('전체 아이콘 · 사진', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      style: TextButton.styleFrom(
                        foregroundColor: tokens.accentTextColor,
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: <String>{
                    _selectedEmoji,
                    ...HaruChipIconRegistry.quickPresetKeys,
                  }.map((iconKey) {
                    final isSel = _selectedEmoji == iconKey;
                    return InkWell(
                      onTap: () => setState(() => _selectedEmoji = iconKey),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSel ? tokens.borderAndBadgeColor : const Color(0xFFF9FAFB),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSel ? tokens.accentColor : const Color(0xFFE5E7EB),
                            width: isSel ? 1.5 : 1.0,
                          ),
                        ),
                        child: HaruChipIconViewer(iconKey: iconKey, size: 22),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),

                // 카테고리 이름
                const Text('카테고리 이름', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
                const SizedBox(height: 6),
                TextField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    hintText: '예: 우리 가족 기념일, 유럽 여행, 취미 생활',
                    filled: true,
                    fillColor: const Color(0xFFF9FAFB),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  ),
                ),
                const SizedBox(height: 20),

                // 상단 비주얼 카드(꾸미기 박스) ON / OFF 토글
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: tokens.cardTintColor,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: tokens.borderColor),
                  ),
                  child: Row(
                    children: [
                      Checkbox(
                        value: _showVisualCard,
                        activeColor: tokens.accentColor,
                        onChanged: (val) {
                          setState(() => _showVisualCard = val ?? true);
                        },
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '상단 꾸미기 박스 (비주얼 카드) 사용하기',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tokens.accentTextColor),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '해제 시 190px 상단 박스 없이 심플한 노션 스타일 D-Day 리스트로 바로 표시됩니다.',
                              style: TextStyle(fontSize: 11, color: tokens.mutedTextColor),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 기준 시작일
                const Text('기본 시작일 / 기준일 (선택)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.protoHeading)),
                const SizedBox(height: 6),
                InkWell(
                  onTap: () async {
                    final picked = await showHaruDatePicker(
                      context,
                      initialDate: _startDate,
                      firstDate: DateTime(1900),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null && mounted) {
                      setState(() => _startDate = picked);
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF9FAFB),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _formatDate(_startDate),
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: tokens.accentTextColor),
                        ),
                        Icon(Icons.calendar_today_rounded, size: 18, color: tokens.accentTextColor),
                      ],
                    ),
                  ),
                ),
                      ],
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tokens.accentColor,
                      foregroundColor: tokens.onAccentColor,
                      elevation: 0,
                      minimumSize: const Size(double.infinity, 46),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _save,
                    child: const Text('설정 완료', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


/// 5. 반려동물 (Pet) 온보딩 설정 바텀시트 (다중 등록 및 세부 프로필 지원)
Future<bool?> showPetOnboardingSheet(
  BuildContext context, {
  required CategoryModel category,
  required WidgetRef ref,
  PetProfile? editPet,
  bool isAddingNewPet = false,
  String? targetPetId,
}) {
  return showAppModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _PetOnboardingSheet(
      category: category,
      editPet: editPet,
      isAddingNewPet: isAddingNewPet,
      targetPetId: targetPetId,
    ),
  );
}

class _PetOnboardingSheet extends ConsumerStatefulWidget {
  const _PetOnboardingSheet({
    required this.category,
    this.editPet,
    this.isAddingNewPet = false,
    this.targetPetId,
  });

  final CategoryModel category;
  final PetProfile? editPet;
  final bool isAddingNewPet;
  final String? targetPetId;

  @override
  ConsumerState<_PetOnboardingSheet> createState() => _PetOnboardingSheetState();
}

class _PetOnboardingSheetState extends ConsumerState<_PetOnboardingSheet> {
  final List<PetProfile> _pets = [];
  final Map<String, String> _selectedCategoryByPetId = {};

  @override
  void initState() {
    super.initState();
    final meta = widget.category.metadata;
    final petListRaw = meta?['pets'];
    final petListJson = petListRaw is List ? petListRaw : null;

    if (petListJson != null && petListJson.isNotEmpty) {
      for (final item in petListJson) {
        if (item is! Map) continue;
        try {
          final m = Map<String, dynamic>.from(item);
          final p = PetProfile.fromJson(m);
          _pets.add(p);
          _selectedCategoryByPetId[p.id] = _findCategoryNameForPet(p);
        } catch (_) {}
      }
    }
    if (_pets.isEmpty) {
      final initialPet = PetProfile(
        id: 'pet_${DateTime.now().microsecondsSinceEpoch}',
        name: '댕댕이',
        species: '말티즈',
        icon: '🐶',
        personality: '간식 좋아하고 호기심 많은 친구 🐾',
        adoptionDate: DateTime.now().subtract(const Duration(days: 200)),
        birthDate: DateTime.now().subtract(const Duration(days: 365)),
      );
      _pets.add(initialPet);
      _selectedCategoryByPetId[initialPet.id] = '강아지';
    }

    if (widget.isAddingNewPet) {
      final newPet = PetProfile(
        id: 'pet_${DateTime.now().microsecondsSinceEpoch}',
        name: '새로운 친구',
        species: '말티즈',
        icon: '🐶',
        personality: '',
        adoptionDate: DateTime.now(),
      );
      _pets.add(newPet);
      _selectedCategoryByPetId[newPet.id] = '강아지';
    }
  }

  String _findCategoryNameForPet(PetProfile pet) {
    for (final cat in kPetCategories) {
      if (cat.breeds.contains(pet.species) || cat.icon == pet.icon) {
        return cat.categoryName;
      }
    }
    return kPetCategories.first.categoryName;
  }

  String _formatDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickImage(int index, ImageSource source) async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (pickedFile != null) {
        final bytes = await pickedFile.readAsBytes();
        if (!mounted || index < 0 || index >= _pets.length) return;
        final base64String = base64Encode(bytes);
        final dataUrl = 'data:image/jpeg;base64,$base64String';
        setState(() {
          _pets[index] = _pets[index].copyWith(photoUrl: dataUrl);
        });
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
    }
  }

  void _showImagePickerActionSheet(int index) {
    showAppModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFD1D1D6),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Text(
                  '반려동물 프로필 사진 설정',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.protoHeading),
                ),
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: CategoryThemeTokens.fromCategory(widget.category).iconBadgeBgColor,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.photo_library_rounded, color: CategoryThemeTokens.fromCategory(widget.category).accentTextColor, size: 20),
                ),
                title: const Text('사진 보관함에서 선택', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickImage(index, ImageSource.gallery);
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: CategoryThemeTokens.fromCategory(widget.category).iconBadgeBgColor,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.camera_alt_rounded, color: CategoryThemeTokens.fromCategory(widget.category).accentTextColor, size: 20),
                ),
                title: const Text('카메라로 촬영하기', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _pickImage(index, ImageSource.camera);
                },
              ),
              if (_pets[index].photoUrl != null)
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: CategoryThemeTokens.fromCategory(widget.category).subTones.statusDanger.background,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.delete_outline_rounded, color: CategoryThemeTokens.fromCategory(widget.category).subTones.statusDanger.foreground, size: 20),
                  ),
                  title: Text('기본 이모티콘으로 변경 (사진 삭제)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: CategoryThemeTokens.fromCategory(widget.category).subTones.statusDanger.foreground)),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    setState(() {
                      _pets[index] = _pets[index].copyWith(clearPhotoUrl: true);
                    });
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _save() {
    final categoryId = widget.category.id;
    final updated = widget.category.copyWith(
      metadata: {
        ...?widget.category.metadata,
        'isInitialized': true,
        'pets': _pets.map((p) => p.toJson()).toList(),
      },
    );
    ref.read(categoryListProvider.notifier).upsertCategory(updated);

    final existingItems = ref.read(
      planItemsForCategoryProvider((
        categoryId: categoryId,
        categoryKey: widget.category.categoryKey,
      )),
    );

    for (final pet in _pets) {
      // 1. N일째 리스트 자동 등록 (데려온 날)
      final petAdoptTitle = '${pet.name} 만난 날';
      if (!existingItems.any((i) => i.title == petAdoptTitle || i.categoryInstanceId == pet.id && i.title.contains('만난 날'))) {
        ref.read(planListProvider.notifier).addItem(
              PlanItem(
                id: 'plan-pet-adopt-${pet.id}-${DateTime.now().microsecondsSinceEpoch}',
                title: petAdoptTitle,
                date: pet.adoptionDate,
                categoryKey: widget.category.categoryKey,
                categoryInstanceId: pet.id,
                photoUrl: pet.photoUrl ?? 'emoji:${pet.icon}',
                isAllDay: true,
                displayMode: DdayDisplayMode.daysCount,
              ),
            );
      }

      // 생일이 있는 경우: N일째 카운트업 & 매년 반복 롤링 D-Day 듀얼 등록
      if (!pet.isBirthUnknown && pet.birthDate != null) {
        // [A] N일째 리스트: '태어난 지 N일째' (출생일부터 누적 카운트업)
        final petBornTitle = '${pet.name} 태어난 날';
        if (!existingItems.any((i) => i.title == petBornTitle || i.categoryInstanceId == pet.id && i.title.contains('태어난 날'))) {
          ref.read(planListProvider.notifier).addItem(
                PlanItem(
                  id: 'plan-pet-born-${pet.id}-${DateTime.now().microsecondsSinceEpoch}',
                  title: petBornTitle,
                  date: pet.birthDate!,
                  categoryKey: widget.category.categoryKey,
                  categoryInstanceId: pet.id,
                  photoUrl: pet.photoUrl ?? 'emoji:${pet.icon}',
                  isAllDay: true,
                  displayMode: DdayDisplayMode.daysCount,
                ),
              );
        }

        // [B] 세부 D-Day 리스트: 생일 매년 반복 롤링 D-Day 등록
        final petBirthDDayTitle = '${pet.name} 생일';
        if (!existingItems.any((i) => i.title == petBirthDDayTitle || i.categoryInstanceId == pet.id && i.title.contains('생일'))) {
          ref.read(planListProvider.notifier).addItem(
                PlanItem(
                  id: 'plan-pet-birth-${pet.id}-${DateTime.now().microsecondsSinceEpoch}',
                  title: petBirthDDayTitle,
                  date: pet.birthDate!,
                  categoryKey: widget.category.categoryKey,
                  categoryInstanceId: pet.id,
                  photoUrl: pet.photoUrl ?? 'emoji:${pet.icon}',
                  isAllDay: true,
                  repeatConfig: RepeatConfig.yearlyDefault,
                  displayMode: DdayDisplayMode.dday,
                ),
              );
        }
      }
    }

    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: mediaQuery.size.height * 0.85),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 4),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD1D1D6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Row(
                          children: [
                            Text('🐾', style: TextStyle(fontSize: 17)),
                            SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                '반려동물 패밀리 프로필 설정',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: AppColors.protoHeading),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.grey, size: 20),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () => dismissBottomSheetSafely(context),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                for (int i = 0; i < _pets.length; i++) ...[
                  _buildPetCard(i),
                  const SizedBox(height: 12),
                ],
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      final newP = PetProfile(
                        id: 'pet_${DateTime.now().microsecondsSinceEpoch}',
                        name: '새로운 친구',
                        species: '말티즈',
                        icon: '🐶',
                        personality: '',
                        adoptionDate: DateTime.now(),
                      );
                      _pets.add(newP);
                      _selectedCategoryByPetId[newP.id] = '강아지';
                    });
                  },
                  icon: Icon(Icons.add_rounded, size: 17, color: CategoryThemeTokens.fromCategory(widget.category).accentTextColor),
                  label: Text('반려동물 추가 등록', style: TextStyle(color: CategoryThemeTokens.fromCategory(widget.category).accentTextColor, fontSize: 13, fontWeight: FontWeight.w700)),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: CategoryThemeTokens.fromCategory(widget.category).cardTintColor,
                    side: BorderSide(color: CategoryThemeTokens.fromCategory(widget.category).borderColor, width: 1),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CategoryThemeTokens.fromCategory(widget.category).accentColor,
                      foregroundColor: CategoryThemeTokens.fromCategory(widget.category).onAccentColor,
                      elevation: 0,
                      minimumSize: const Size(double.infinity, 44),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                    onPressed: _save,
                    child: const Text('설정 완료', style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPetCard(int index) {
    final tokens = CategoryThemeTokens.fromCategory(widget.category);
    final pet = _pets[index];
    final selectedCatName = _selectedCategoryByPetId[pet.id] ?? _findCategoryNameForPet(pet);
    final currentCatOption = kPetCategories.firstWhere(
      (c) => c.categoryName == selectedCatName,
      orElse: () => kPetCategories.first,
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tokens.sheetHeaderTintColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: tokens.borderColor, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: tokens.iconBadgeBgColor,
                      shape: BoxShape.circle,
                    ),
                    child: Text(pet.icon, style: const TextStyle(fontSize: 18)),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '#${index + 1} ${pet.name}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppColors.protoHeading),
                  ),
                ],
              ),
              if (_pets.length > 1)
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: Icon(Icons.delete_outline_rounded, color: tokens.subTones.statusDanger.foreground, size: 22),
                  onPressed: () {
                    setState(() {
                      _selectedCategoryByPetId.remove(pet.id);
                      _pets.removeAt(index);
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),

          // 1. 프로필 아바타 (사진 보관함 / 카메라 촬영 / 이모티콘)
          Center(
            child: Stack(
              children: [
                GestureDetector(
                  onTap: () => _showImagePickerActionSheet(index),
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: tokens.iconBadgeBgColor,
                      border: Border.all(color: tokens.borderColor, width: 2.5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: () {
                        final avatarProvider =
                            getPetAvatarImageProvider(pet.photoUrl);
                        if (avatarProvider == null) {
                          return Center(
                            child: Text(pet.icon, style: const TextStyle(fontSize: 42)),
                          );
                        }
                        return Image(
                          image: avatarProvider,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Center(
                            child: Text(pet.icon, style: const TextStyle(fontSize: 40)),
                          ),
                        );
                      }(),
                    ),
                  ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: GestureDetector(
                    onTap: () => _showImagePickerActionSheet(index),
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: tokens.accentColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Icon(Icons.camera_alt_rounded, color: tokens.onAccentColor, size: 15),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              '프로필 사진 터치 시 변경',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(height: 16),

          // 2. 이름 입력
          const Text('이름', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF374151))),
          const SizedBox(height: 6),
          TextFormField(
            key: ValueKey('pet_name_${pet.id}'),
            initialValue: pet.name,
            decoration: InputDecoration(
              hintText: '예: 뽀삐, 나비, 토리',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE5E7EB))),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            ),
            onChanged: (val) {
              if (index >= 0 && index < _pets.length) {
                _pets[index] = _pets[index].copyWith(name: val.trim());
              }
            },
          ),
          const SizedBox(height: 16),

          // 3. 1단계: 동물 대분류 탭
          const Text('동물 종류 (대분류)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF374151))),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                for (final cat in kPetCategories) ...[
                  GestureDetector(
                    onTap: () {
                      if (index < 0 || index >= _pets.length) return;
                      setState(() {
                        final cur = _pets[index];
                        _selectedCategoryByPetId[cur.id] = cat.categoryName;
                        _pets[index] = cur.copyWith(
                          icon: cat.icon,
                          species: cat.breeds.contains(cur.species) ? cur.species : cat.breeds.first,
                        );
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6.5),
                      decoration: BoxDecoration(
                        color: selectedCatName == cat.categoryName ? tokens.borderAndBadgeColor : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: selectedCatName == cat.categoryName ? tokens.accentColor : const Color(0xFFE5E7EB),
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(cat.icon, style: const TextStyle(fontSize: 15)),
                          const SizedBox(width: 4),
                          Text(
                            cat.categoryName,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: selectedCatName == cat.categoryName ? FontWeight.w800 : FontWeight.w600,
                              color: selectedCatName == cat.categoryName ? tokens.accentTextColor : AppColors.protoHeading,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 4. 2단계: 세부 품종 선택 칩 & 직접 입력
          Text(
            '$selectedCatName 세부 품종 / 종류',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF374151)),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                for (final breed in currentCatOption.breeds) ...[
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      onTap: () {
                        if (index < 0 || index >= _pets.length) return;
                        setState(() {
                          _pets[index] = _pets[index].copyWith(species: breed);
                        });
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: pet.species == breed ? tokens.borderAndBadgeColor : const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: pet.species == breed ? tokens.accentColor : Colors.transparent,
                            width: 1.2,
                          ),
                        ),
                        child: Text(
                          breed,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: pet.species == breed ? FontWeight.bold : FontWeight.normal,
                            color: pet.species == breed ? tokens.accentTextColor : const Color(0xFF4B5563),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            key: ValueKey('pet_species_${pet.id}_$selectedCatName'),
            initialValue: pet.species,
            decoration: InputDecoration(
              hintText: '품종 직접 입력 또는 수정 (선택)',
              prefixIcon: const Icon(Icons.pets_rounded, size: 18, color: Color(0xFF9CA3AF)),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE5E7EB))),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            onChanged: (val) {
              if (index >= 0 && index < _pets.length) {
                _pets[index] = _pets[index].copyWith(species: val.trim());
              }
            },
          ),
          const SizedBox(height: 16),

          // 5. 데려온 날 (처음 만난 날)
          const Text('데려온 날 (처음 만난 날)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF374151))),
          const SizedBox(height: 6),
          InkWell(
            onTap: () async {
              final picked = await showHaruDatePicker(
                context,
                initialDate: pet.adoptionDate,
                firstDate: DateTime(1900),
                lastDate: DateTime(2100),
              );
              if (picked != null && mounted && index >= 0 && index < _pets.length) {
                setState(() {
                  _pets[index] = _pets[index].copyWith(adoptionDate: picked);
                });
              }
            },
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E7EB)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _formatDate(pet.adoptionDate),
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: tokens.accentTextColor),
                  ),
                  Icon(Icons.calendar_today_rounded, size: 16, color: tokens.accentTextColor),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 6. 생일 설정
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('생일 설정', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF374151))),
              Row(
                children: [
                  Checkbox(
                    value: pet.isBirthUnknown,
                    activeColor: tokens.accentColor,
                    onChanged: (val) {
                      if (index < 0 || index >= _pets.length) return;
                      setState(() {
                        _pets[index] = _pets[index].copyWith(isBirthUnknown: val ?? false);
                      });
                    },
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  const Text('생일 모름', style: TextStyle(fontSize: 12, color: Colors.grey)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (pet.isBirthUnknown)
            TextFormField(
              key: ValueKey('pet_approx_age_${pet.id}'),
              initialValue: pet.approxAgeText,
              decoration: InputDecoration(
                hintText: '추정 나이 입력 (예: 2살, 6개월)',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE5E7EB))),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              onChanged: (val) {
                if (index >= 0 && index < _pets.length) {
                  _pets[index] = _pets[index].copyWith(approxAgeText: val.trim());
                }
              },
            )
          else
            InkWell(
              onTap: () async {
                final picked = await showHaruDatePicker(
                  context,
                  initialDate: pet.birthDate ?? DateTime.now().subtract(const Duration(days: 365)),
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2100),
                );
                if (picked != null && mounted && index >= 0 && index < _pets.length) {
                  setState(() {
                    _pets[index] = _pets[index].copyWith(birthDate: picked);
                  });
                }
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      pet.birthDate != null ? _formatDate(pet.birthDate!) : '생일 날짜 선택',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: tokens.accentTextColor),
                    ),
                    Icon(Icons.cake_rounded, size: 16, color: tokens.accentTextColor),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),

          // 7. 성격 및 특징 (메모/한줄소개)
          const Text('성격 및 특징 (한 줄 소개)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF374151))),
          const SizedBox(height: 6),
          TextFormField(
            key: ValueKey('pet_personality_${pet.id}'),
            initialValue: pet.personality,
            decoration: InputDecoration(
              hintText: '예: 간식 좋아하고 호기심 많은 개구쟁이 🐾',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFE5E7EB))),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            onChanged: (val) {
              if (index >= 0 && index < _pets.length) {
                _pets[index] = _pets[index].copyWith(personality: val.trim());
              }
            },
          ),
        ],
      ),
    );
  }
}

/// 내용 입력 시트가 있는 카테고리 타입 — 이 타입들은 "카테고리 설정 → 내용
/// 입력(저장)"까지 마쳐야 대시보드에 추가된다.
const Set<String> kCategoryKeysWithContentSheet = {
  'military',
  'baby',
  'solo',
  'fandom',
  'pet',
  'custom',
};

/// [category] 타입에 맞는 내용 입력 시트를 띄운다. 저장하면 true.
/// 시트가 없는 타입이면 null을 바로 돌려준다.
Future<bool?> showContentSheetForCategory(
  BuildContext context, {
  required CategoryModel category,
  required WidgetRef ref,
}) {
  return switch (category.categoryKey) {
    'military' => showMilitaryOnboardingSheet(context, category: category, ref: ref),
    'baby' => showBabyOnboardingSheet(context, category: category, ref: ref),
    'solo' => showSoloOnboardingSheet(context, category: category, ref: ref),
    'fandom' => showFandomOnboardingSheet(context, category: category, ref: ref),
    'pet' => showPetOnboardingSheet(context, category: category, ref: ref),
    'custom' => showCustomOnboardingSheet(context, category: category, ref: ref),
    _ => Future.value(null),
  };
}
