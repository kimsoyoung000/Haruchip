import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/typography.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../shared/widgets/common_date_time_picker.dart';
import '../../trash/logic/trash_service.dart';
import '../models/hobby_item.dart';
import '../providers/hobby_provider.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

CategoryThemeTokens get _hobbyTokens =>
    CategoryThemeRegistry.instance.activeTokensForKey('hobby');
Color get _kSageBg => _hobbyTokens.borderAndBadgeColor;
Color get _kSageAccent => _hobbyTokens.accentTextColor;
Color get _kSageBorder => _hobbyTokens.borderColor;

/// 취미 세부 일정 추가 및 수정 모달 (직접 입력 지원 + 파스텔 세이지)
class AddHobbyScheduleModal extends ConsumerStatefulWidget {
  const AddHobbyScheduleModal({
    super.key,
    required this.hobbyId,
    this.initialSchedule,
  });

  final String hobbyId;
  final HobbyScheduleItem? initialSchedule;

  static Future<void> show(
    BuildContext context, {
    required String hobbyId,
    HobbyScheduleItem? initialSchedule,
  }) {
    return showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AddHobbyScheduleModal(
        hobbyId: hobbyId,
        initialSchedule: initialSchedule,
      ),
    );
  }

  @override
  ConsumerState<AddHobbyScheduleModal> createState() =>
      _AddHobbyScheduleModalState();
}

class _AddHobbyScheduleModalState extends ConsumerState<AddHobbyScheduleModal> {
  late final TextEditingController _titleController;
  late final TextEditingController _locationController;
  late final TextEditingController _memoController;
  final FocusNode _titleFocusNode = FocusNode();

  late DateTime _selectedDate;
  late bool _hasTime;
  TimeOfDay _selectedTime = const TimeOfDay(hour: 14, minute: 0);
  bool _isCustomInputSelected = false;

  static const List<String> _quickSuggestions = [
    '원데이 레슨',
    '주말 정기 러닝',
    '장비 점검 & 청소',
    '합주 / 연습 세션',
    '온라인 강좌 수강',
  ];

  @override
  void initState() {
    super.initState();
    final sched = widget.initialSchedule;
    _titleController = TextEditingController(text: sched?.title ?? '');
    _locationController = TextEditingController(text: sched?.location ?? '');
    _memoController = TextEditingController(text: sched?.memo ?? '');
    _selectedDate = sched?.date ?? DateTime.now().add(const Duration(days: 3));
    _hasTime = sched?.hasTime ?? true;

    if (sched != null) {
      _isCustomInputSelected = !_quickSuggestions.contains(sched.title);
      if (sched.hasTime) {
        _selectedTime =
            TimeOfDay(hour: sched.date.hour, minute: sched.date.minute);
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _locationController.dispose();
    _memoController.dispose();
    _titleFocusNode.dispose();
    super.dispose();
  }

  void _onSave() {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('일정 내용을 입력해 주세요.')),
      );
      return;
    }

    final scheduleDate = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _hasTime ? _selectedTime.hour : 0,
      _hasTime ? _selectedTime.minute : 0,
    );

    final isEdit = widget.initialSchedule != null;
    final scheduleId = widget.initialSchedule?.id ??
        'sched-${DateTime.now().millisecondsSinceEpoch}';

    final item = HobbyScheduleItem(
      id: scheduleId,
      hobbyId: widget.hobbyId,
      title: title,
      date: scheduleDate,
      hasTime: _hasTime,
      location: _locationController.text.trim().isEmpty
          ? null
          : _locationController.text.trim(),
      memo: _memoController.text.trim().isEmpty
          ? null
          : _memoController.text.trim(),
      isCompleted: widget.initialSchedule?.isCompleted ?? false,
      createdAt: widget.initialSchedule?.createdAt ?? DateTime.now(),
    );

    if (isEdit) {
      ref.read(hobbyScheduleListProvider.notifier).updateSchedule(item);
    } else {
      ref.read(hobbyScheduleListProvider.notifier).addSchedule(item);
    }

    Navigator.pop(context);
  }

  void _onDelete() {
    final target = widget.initialSchedule;
    if (target == null) return;
    FocusScope.of(context).unfocus();
    final myUid = ref.read(friendSystemProvider).myProfile.id;
    ref.read(trashServiceProvider).trashHobbySchedule(
          schedule: target,
          ownerUserId: myUid,
        );
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.pop(context);
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('취미 일정이 휴지통으로 이동되었습니다. (15일 이내 복원 가능)'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  InputDecoration _inputDeco(String hint, {Widget? prefixIcon}) =>
      InputDecoration(
        hintText: hint,
        prefixIcon: prefixIcon,
        hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)),
        isDense: true,
        filled: true,
        fillColor: AppColors.cleanCanvasBg,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
    final isEdit = widget.initialSchedule != null;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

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

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isEdit ? '취미 일정 수정' : '새 취미 일정 추가',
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
            const SizedBox(height: 8),

            // 빠른 선택 + [일정 내용 직접 입력] 칩
            const Text(
              '일정 선택 또는 직접 입력',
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
                children: [
                  // [일정 내용 직접 입력] 전용 칩
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      key: const Key('hobby_schedule_custom_input_chip'),
                      onTap: () {
                        setState(() {
                          _isCustomInputSelected = true;
                          if (_quickSuggestions.contains(_titleController.text)) {
                            _titleController.clear();
                          }
                        });
                        _titleFocusNode.requestFocus();
                      },
                      borderRadius: BorderRadius.circular(9),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 5.5),
                        decoration: BoxDecoration(
                          color: _isCustomInputSelected
                              ? _kSageBg
                              : AppColors.cleanCanvasBg,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: _isCustomInputSelected
                                ? _kSageAccent
                                : AppColors.border,
                            width: _isCustomInputSelected ? 1.3 : 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.edit_outlined,
                              size: 13,
                              color: _isCustomInputSelected
                                  ? _kSageAccent
                                  : AppColors.protoCardText,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '일정 내용 직접 입력',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _isCustomInputSelected
                                    ? _kSageAccent
                                    : AppColors.protoCardText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  for (final suggestion in _quickSuggestions)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _isCustomInputSelected = false;
                            _titleController.text = suggestion;
                          });
                        },
                        borderRadius: BorderRadius.circular(9),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 5.5),
                          decoration: BoxDecoration(
                            color: !_isCustomInputSelected &&
                                    _titleController.text == suggestion
                                ? _kSageBg
                                : AppColors.cleanCanvasBg,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: !_isCustomInputSelected &&
                                      _titleController.text == suggestion
                                  ? _kSageAccent
                                  : AppColors.border,
                            ),
                          ),
                          child: Text(
                            suggestion,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: !_isCustomInputSelected &&
                                      _titleController.text == suggestion
                                  ? _kSageAccent
                                  : AppColors.protoCardText,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 일정 이름 (직접 입력 필드)
            TextField(
              controller: _titleController,
              focusNode: _titleFocusNode,
              onChanged: (val) {
                if (!_isCustomInputSelected && !_quickSuggestions.contains(val)) {
                  setState(() => _isCustomInputSelected = true);
                }
              },
              style: const TextStyle(fontSize: 13),
              decoration: _inputDeco('원하는 취미 루틴·약속을 자유롭게 입력하세요'),
            ),
            const SizedBox(height: 12),

            CommonDateTimePicker(
              initialStartDate: DateTime(
                _selectedDate.year,
                _selectedDate.month,
                _selectedDate.day,
                _selectedTime.hour,
                _selectedTime.minute,
              ),
              hasEndDate: false,
              isAllDay: !_hasTime,
              showAllDayToggle: true,
              accentColor: _kSageAccent,
              onDateTimeChanged: (start, _, isAllDay) {
                setState(() {
                  _selectedDate = DateTime(start.year, start.month, start.day);
                  _selectedTime =
                      TimeOfDay(hour: start.hour, minute: start.minute);
                  _hasTime = !isAllDay;
                });
              },
            ),
            const SizedBox(height: 10),

            // 장소 & 메모
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _locationController,
                    style: const TextStyle(fontSize: 12.5),
                    decoration: _inputDeco(
                      '장소 (선택)',
                      prefixIcon: const Icon(Icons.location_on_outlined,
                          size: 16, color: AppColors.protoSubtitle),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _memoController,
                    style: const TextStyle(fontSize: 12.5),
                    decoration: _inputDeco('메모 (선택)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 저장 & 삭제 버튼
            Row(
              children: [
                if (isEdit) ...[
                  IconButton(
                    onPressed: _onDelete,
                    icon: const Icon(Icons.delete_outline_rounded,
                        color: AppColors.danger),
                    tooltip: '일정 삭제',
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
                      isEdit ? '수정 완료' : '일정 등록하기',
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
