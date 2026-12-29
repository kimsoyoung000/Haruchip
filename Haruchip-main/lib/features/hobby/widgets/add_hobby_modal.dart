import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/typography.dart';
import '../../shared/widgets/common_date_time_picker.dart';
import '../data/hobby_default_data.dart';
import '../models/hobby_item.dart';
import '../providers/hobby_provider.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

CategoryThemeTokens get _hobbyTokens =>
    CategoryThemeRegistry.instance.activeTokensForKey('hobby');
Color get _kSageBg => _hobbyTokens.borderAndBadgeColor;
Color get _kSageSoft => _hobbyTokens.cardTintColor;
Color get _kSageAccent => _hobbyTokens.accentTextColor;
Color get _kSageBorder => _hobbyTokens.borderColor;

/// 새 취미 등록 및 기존 취미 수정 모달 바텀시트 (파스텔 세이지 & 확장 아이콘)
class AddHobbyModal extends ConsumerStatefulWidget {
  const AddHobbyModal({
    super.key,
    this.initialHobby,
    this.categoryId,
  });

  final HobbyItem? initialHobby;
  final String? categoryId;

  static Future<HobbyItem?> show(
    BuildContext context, {
    HobbyItem? initialHobby,
    String? categoryId,
  }) {
    return showAppModalBottomSheet<HobbyItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AddHobbyModal(
        initialHobby: initialHobby,
        categoryId: categoryId ?? initialHobby?.categoryId,
      ),
    );
  }

  @override
  ConsumerState<AddHobbyModal> createState() => _AddHobbyModalState();
}

class _AddHobbyModalState extends ConsumerState<AddHobbyModal> {
  late final TextEditingController _nameController;
  late final TextEditingController _memoController;
  late String _selectedIcon;
  late DateTime _selectedStartDate;
  String _selectedGroup = kHobbyIconGroupNames.first;

  @override
  void initState() {
    super.initState();
    final hobby = widget.initialHobby;
    _nameController = TextEditingController(text: hobby?.name ?? '');
    _memoController = TextEditingController(text: hobby?.memo ?? '');
    _selectedIcon = hobby?.icon ?? '🎸';
    _selectedStartDate = hobby?.startDate ?? DateTime.now();

    final match = kHobbyIconOptions.where((o) => o.icon == _selectedIcon).firstOrNull;
    if (match != null) {
      _selectedGroup = match.group;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _memoController.dispose();
    super.dispose();
  }

  void _onPickStartDate() async {
    final picked = await showCommonDatePickerModal(
      context,
      initialDate: _selectedStartDate,
      firstDate: DateTime(1980),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      accentColor: _kSageAccent,
      title: '취미 시작일 선택',
    );
    if (picked != null && mounted) {
      setState(() => _selectedStartDate = picked);
    }
  }

  void _onSave() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('취미 이름을 입력해 주세요.')),
      );
      return;
    }

    final isEdit = widget.initialHobby != null;
    final hobbyId =
        widget.initialHobby?.id ?? 'hobby-${DateTime.now().millisecondsSinceEpoch}';

    final newHobby = HobbyItem(
      id: hobbyId,
      name: name,
      icon: _selectedIcon,
      startDate: _selectedStartDate,
      memo: _memoController.text.trim().isEmpty ? null : _memoController.text.trim(),
      colorHex: '#5E8B7E',
      createdAt: widget.initialHobby?.createdAt ?? DateTime.now(),
      categoryId: widget.categoryId ?? widget.initialHobby?.categoryId,
    );

    if (isEdit) {
      ref.read(hobbyListProvider.notifier).updateHobby(newHobby);
    } else {
      ref.read(hobbyListProvider.notifier).addHobby(newHobby);
      if (widget.categoryId != null && widget.categoryId!.isNotEmpty) {
        ref
            .read(selectedHobbyIdByCategoryProvider(widget.categoryId!).notifier)
            .state = hobbyId;
      } else {
        ref.read(selectedHobbyIdProvider.notifier).state = hobbyId;
      }
    }

    Navigator.pop(context, newHobby);
  }

  void _onDelete() {
    if (widget.initialHobby == null) return;
    ref.read(hobbyListProvider.notifier).deleteHobby(widget.initialHobby!.id);
    Navigator.pop(context);
  }

  InputDecoration _inputDeco(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)),
        isDense: true,
        filled: true,
        fillColor: AppColors.cleanCanvasBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: BorderSide(color: _kSageAccent, width: 1.3),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initialHobby != null;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final groupIcons =
        kHobbyIconOptions.where((o) => o.group == _selectedGroup).toList();

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: EdgeInsets.fromLTRB(14, 12, 14, bottomInset + 18),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 3.5,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // 타이틀 & 닫기
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isEdit ? '취미 수정하기' : '새 취미 등록',
                  style: AppTypography.heading2.copyWith(fontSize: 16),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: const Icon(Icons.close_rounded,
                      size: 20, color: AppColors.protoSubtitle),
                  onPressed: () => dismissBottomSheetSafely(context),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // 카테고리별 대표 아이콘 선택기
            const Text(
              '대표 아이콘',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.protoSubtitle,
              ),
            ),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: kHobbyIconGroupNames.map((group) {
                  final isSel = _selectedGroup == group;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      onTap: () => setState(() => _selectedGroup = group),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4.5),
                        decoration: BoxDecoration(
                          color: isSel ? _kSageBg : AppColors.cleanCanvasBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSel ? _kSageAccent : AppColors.border,
                          ),
                        ),
                        child: Text(
                          group,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                            color: isSel ? _kSageAccent : AppColors.protoCardText,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: groupIcons.map((opt) {
                final isSel = _selectedIcon == opt.icon;
                return InkWell(
                  onTap: () {
                    setState(() {
                      _selectedIcon = opt.icon;
                      if (_nameController.text.trim().isEmpty) {
                        _nameController.text = opt.label;
                      }
                    });
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: isSel ? _kSageBg : _kSageSoft.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSel ? _kSageAccent : AppColors.border,
                        width: isSel ? 1.3 : 0.9,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(opt.icon, style: const TextStyle(fontSize: 15)),
                        const SizedBox(width: 4),
                        Text(
                          opt.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: isSel ? FontWeight.w700 : FontWeight.w500,
                            color: isSel ? _kSageAccent : AppColors.protoHeading,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),

            // 취미 이름
            const Text(
              '취미 이름',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.protoSubtitle,
              ),
            ),
            const SizedBox(height: 5),
            TextField(
              controller: _nameController,
              style: const TextStyle(fontSize: 13),
              decoration: _inputDeco('예: 기타 연습, 클라이밍, 베이킹, 러닝'),
            ),
            const SizedBox(height: 10),

            // 시작일 선택
            const Text(
              '취미 시작일',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.protoSubtitle,
              ),
            ),
            const SizedBox(height: 5),
            InkWell(
              onTap: _onPickStartDate,
              borderRadius: BorderRadius.circular(11),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.cleanCanvasBg,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.calendar_month_rounded,
                            size: 16, color: _kSageAccent),
                        const SizedBox(width: 7),
                        Text(
                          '${_selectedStartDate.year}.${_selectedStartDate.month.toString().padLeft(2, '0')}.${_selectedStartDate.day.toString().padLeft(2, '0')}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.protoHeading,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '변경',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _kSageAccent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),

            // 메모 (선택)
            const Text(
              '메모 (선택)',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.protoSubtitle,
              ),
            ),
            const SizedBox(height: 5),
            TextField(
              controller: _memoController,
              style: const TextStyle(fontSize: 13),
              decoration: _inputDeco('예: 주 2회 꾸준히 하기'),
            ),
            const SizedBox(height: 14),

            // 파스텔 세이지 저장 버튼
            Row(
              children: [
                if (isEdit) ...[
                  IconButton(
                    onPressed: _onDelete,
                    icon: const Icon(Icons.delete_outline_rounded,
                        color: AppColors.danger),
                    tooltip: '취미 삭제',
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: ElevatedButton(
                    onPressed: _onSave,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kSageBg,
                      foregroundColor: _kSageAccent,
                      side: BorderSide(color: _kSageBorder),
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      isEdit ? '수정 완료' : '취미 추가하기',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
