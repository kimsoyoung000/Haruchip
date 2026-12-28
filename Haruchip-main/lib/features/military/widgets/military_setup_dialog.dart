import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/typography.dart';
import '../../shared/widgets/haru_calendar_picker.dart';
import '../models/military_rank.dart';
import '../providers/military_provider.dart';

/// 군대(곰신) 복무 정보 설정 다이얼로그 — CLAUDE.md §5.3.
///
/// 입대일/전역일(필수) + 다음 휴가일(선택) + 정기휴가(총 부여/사용 일수)를 편집하며,
/// 저장 시 `categoryId` 스코프([militaryServiceByCategoryProvider]) 및
/// 전역([militaryServiceProvider])·카테고리 메타데이터와 즉시 동기화된다.
Future<void> showMilitarySetupDialog(
  BuildContext context, {
  String? categoryId,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _MilitarySetupDialog(categoryId: categoryId),
  );
}

class _MilitarySetupDialog extends ConsumerStatefulWidget {
  const _MilitarySetupDialog({this.categoryId});

  final String? categoryId;

  @override
  ConsumerState<_MilitarySetupDialog> createState() =>
      _MilitarySetupDialogState();
}

class _MilitarySetupDialogState extends ConsumerState<_MilitarySetupDialog> {
  late DateTime _enlistDate;
  late DateTime _dischargeDate;
  late MilitaryBranch _branch;
  DateTime? _nextLeaveDate;
  late final TextEditingController _totalVacationCtrl;
  late final TextEditingController _usedVacationCtrl;

  @override
  void initState() {
    super.initState();
    final catId = widget.categoryId;
    final service = catId != null && catId.isNotEmpty
        ? ref.read(militaryServiceByCategoryProvider(catId))
        : ref.read(militaryServiceProvider);
    _enlistDate = service.enlistDate;
    _dischargeDate = service.dischargeDate;
    _branch = service.branch;
    _nextLeaveDate = service.nextLeaveDate;
    _totalVacationCtrl =
        TextEditingController(text: '${service.totalVacationDays}');
    _usedVacationCtrl =
        TextEditingController(text: '${service.usedRegularLeaveDays}');
  }

  @override
  void dispose() {
    _totalVacationCtrl.dispose();
    _usedVacationCtrl.dispose();
    super.dispose();
  }

  int get _parsedTotalVacation =>
      (int.tryParse(_totalVacationCtrl.text.trim()) ?? 0).clamp(0, 999);

  int get _parsedUsedVacation =>
      (int.tryParse(_usedVacationCtrl.text.trim()) ?? 0).clamp(0, 999);

  int get _remainingVacation =>
      (_parsedTotalVacation - _parsedUsedVacation).clamp(0, 999);

  /// 군종을 바꾸면 전역일을 §5.3 총 복무기간 기준으로 다시 제안한다.
  /// 이후에도 [_pickDischargeDate]로 직접 수정할 수 있다(휴가/연장복무 등
  /// 예외 대응).
  void _selectBranch(MilitaryBranch branch) {
    setState(() {
      _branch = branch;
      _dischargeDate = defaultDischargeDate(_enlistDate, branch);
    });
  }

  String _formatDate(DateTime date) =>
      '${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')}';

  Future<void> _pickEnlistDate() async {
    final picked = await showHaruDatePicker(
      context,
      initialDate: _enlistDate,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _enlistDate = picked);
    }
  }

  Future<void> _pickDischargeDate() async {
    final picked = await showHaruDatePicker(
      context,
      initialDate: _dischargeDate,
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _dischargeDate = picked);
    }
  }

  Future<void> _pickNextLeaveDate() async {
    final picked = await showHaruDatePicker(
      context,
      initialDate: _nextLeaveDate ?? DateTime.now(),
      firstDate: DateTime(1900),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _nextLeaveDate = picked);
    }
  }

  void _handleSave() {
    final total = _parsedTotalVacation;
    final used = _parsedUsedVacation;
    final catId = widget.categoryId;
    if (catId != null && catId.isNotEmpty) {
      final notifier =
          ref.read(militaryServiceByCategoryProvider(catId).notifier);
      notifier.setService(
        enlistDate: _enlistDate,
        dischargeDate: _dischargeDate,
        branch: _branch,
      );
      notifier.setNextLeave(_nextLeaveDate);
      notifier.updateRegularVacation(total: total, used: used);
    } else {
      final notifier = ref.read(militaryServiceProvider.notifier);
      notifier.setService(
        enlistDate: _enlistDate,
        dischargeDate: _dischargeDate,
        branch: _branch,
      );
      notifier.setNextLeave(_nextLeaveDate);
      notifier.updateRegularVacation(total: total, used: used);
    }
    Navigator.of(context).pop();
  }

  Widget _sectionLabel(String text) => Text(
        text,
        style: AppTypography.caption.copyWith(color: AppColors.protoSubtitle),
      );

  Widget _dateField({
    required DateTime? date,
    required VoidCallback onTap,
    String placeholder = '날짜를 선택해주세요',
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.calendar_month_rounded,
              size: 16,
              color: AppColors.protoStepLabel,
            ),
            const SizedBox(width: 8),
            Text(
              date == null ? placeholder : _formatDate(date),
              style: AppTypography.cardLabel.copyWith(
                color: AppColors.protoHeading,
                fontSize: 13.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catId = widget.categoryId;
    final tokens = catId != null && catId.isNotEmpty
        ? ref.watch(
            categoryThemeTokensByIdProvider((
              categoryId: catId,
              categoryKey: 'military',
            )),
          )
        : ref.watch(categoryThemeTokensByKeyProvider('military'));
    final maxH = MediaQuery.of(context).size.height * 0.85;
    return GestureDetector(
      onTap: () => Navigator.of(context).pop(),
      child: SafeArea(
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: GestureDetector(
            onTap: () {},
            child: Container(
              width: double.infinity,
              constraints: BoxConstraints(maxWidth: 380, maxHeight: maxH),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.protoCardBg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '군대 (곰신) 설정',
                            style: AppTypography.heading2.copyWith(
                              color: AppColors.protoHeading,
                              fontSize: 16.5,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => Navigator.of(context).pop(),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(
                              Icons.close_rounded,
                              size: 19,
                              color: AppColors.protoSubtitle,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _sectionLabel('군종'),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final branch in MilitaryBranch.values)
                          _BranchChip(
                            label: branch.labelKo,
                            selected: _branch == branch,
                            tokens: tokens,
                            onTap: () => _selectBranch(branch),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _sectionLabel('입대일'),
                    const SizedBox(height: 5),
                    _dateField(date: _enlistDate, onTap: _pickEnlistDate),
                    const SizedBox(height: 10),
                    _sectionLabel('전역일 (군종 선택 시 자동 제안, 직접 수정 가능)'),
                    const SizedBox(height: 5),
                    _dateField(date: _dischargeDate, onTap: _pickDischargeDate),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _sectionLabel('다음 휴가일 (선택)'),
                        if (_nextLeaveDate != null)
                          GestureDetector(
                            onTap: () => setState(() => _nextLeaveDate = null),
                            child: Text(
                              '지우기',
                              style: AppTypography.caption.copyWith(
                                color: AppColors.protoSubtitle,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    _dateField(
                      date: _nextLeaveDate,
                      onTap: _pickNextLeaveDate,
                      placeholder: '휴가일을 선택해주세요',
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _sectionLabel('정기휴가 (일수)'),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: tokens.borderAndBadgeColor,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '남은 휴가 $_remainingVacation일',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: tokens.accentTextColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('military_setup_total_vacation_input'),
                            controller: _totalVacationCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: '총 부여 일수',
                              suffixText: '일',
                              isDense: true,
                              filled: true,
                              fillColor: AppColors.surfaceMuted,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            key: const Key('military_setup_used_vacation_input'),
                            controller: _usedVacationCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(3),
                            ],
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: '사용한 일수',
                              suffixText: '일',
                              isDense: true,
                              filled: true,
                              fillColor: AppColors.surfaceMuted,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _handleSave,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: tokens.accentColor,
                          foregroundColor: tokens.onAccentColor,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('저장'),
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('닫기'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 군종 선택 칩 — 전역 카테고리 테마 토큰 연동
class _BranchChip extends StatelessWidget {
  const _BranchChip({
    required this.label,
    required this.selected,
    required this.tokens,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final CategoryThemeTokens tokens;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? tokens.borderAndBadgeColor
              : AppColors.surfaceMuted,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? tokens.accentColor : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Text(
          label,
          style: AppTypography.caption.copyWith(
            color: selected
                ? tokens.accentTextColor
                : AppColors.protoCardText,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
