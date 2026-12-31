import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../core/utils/safe_image_widget.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../trash/logic/trash_service.dart';
import '../models/hobby_item.dart';
import '../providers/hobby_provider.dart';
import 'add_hobby_modal.dart';
import 'add_hobby_schedule_modal.dart';

/// 취미(Hobby) 카테고리 슬림 뷰: 고유 `categoryId` 테마 토큰 + 취미 기록 보관함 + 개별 수정/삭제 액션
class HobbyCategoryView extends ConsumerStatefulWidget {
  const HobbyCategoryView({super.key, this.categoryId});

  final String? categoryId;

  @override
  ConsumerState<HobbyCategoryView> createState() => _HobbyCategoryViewState();
}

class _HobbyCategoryViewState extends ConsumerState<HobbyCategoryView> {
  bool _isArchiveExpanded = false;
  CategoryThemeTokens _hobbyTokens = CategoryThemeTokens.forCategoryKey('hobby');

  Color get _kSageBg => _hobbyTokens.borderAndBadgeColor;
  Color get _kSageSoft => _hobbyTokens.cardTintColor;
  Color get _kSageAccent => _hobbyTokens.accentTextColor;
  Color get _kSageBorder => _hobbyTokens.borderColor;

  @override
  Widget build(BuildContext context) {
    final categoryId = widget.categoryId;
    _hobbyTokens = ref.watch(
      categoryThemeTokensByIdProvider((
        categoryId: categoryId,
        categoryKey: 'hobby',
      )),
    );
    final hobbies = categoryId != null && categoryId.isNotEmpty
        ? ref.watch(hobbiesForCategoryProvider(categoryId))
        : ref.watch(hobbyListProvider);
    final selectedHobby = categoryId != null && categoryId.isNotEmpty
        ? ref.watch(selectedHobbyByCategoryProvider(categoryId))
        : ref.watch(selectedHobbyProvider);
    final selectedHobbyId = categoryId != null && categoryId.isNotEmpty
        ? ref.watch(selectedHobbyIdByCategoryProvider(categoryId))
        : ref.watch(selectedHobbyIdProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 복수 취미 가로 선택 칩 바 (+ 새 취미 버튼은 여기만 유지)
        _buildHobbySelectorBar(context, ref, hobbies, selectedHobbyId),
        const SizedBox(height: 10),

        // 2. 상단 대표 취미 슬림 카드 (수정 아이콘 배치)
        if (selectedHobby != null)
          _buildTopHobbyCard(context, selectedHobby)
        else
          _buildEmptyHobbyCard(context),

        const SizedBox(height: 12),

        // 3. 다가오는 취미 일정 리스트 + 취미 기록 보관함
        if (selectedHobby != null)
          _buildScheduleSection(context, ref, selectedHobby),
      ],
    );
  }

  Widget _buildHobbySelectorBar(
    BuildContext context,
    WidgetRef ref,
    List<HobbyItem> hobbies,
    String? selectedHobbyId,
  ) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          for (final hobby in hobbies)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InkWell(
                onTap: () {
                  final catId = widget.categoryId;
                  if (catId != null && catId.isNotEmpty) {
                    ref
                        .read(selectedHobbyIdByCategoryProvider(catId).notifier)
                        .state = hobby.id;
                  } else {
                    ref.read(selectedHobbyIdProvider.notifier).state = hobby.id;
                  }
                },
                borderRadius: BorderRadius.circular(18),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: hobby.id == selectedHobbyId
                        ? _kSageBg
                        : AppColors.cleanWhiteBg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: hobby.id == selectedHobbyId
                          ? _kSageAccent
                          : AppColors.border,
                      width: hobby.id == selectedHobbyId ? 1.3 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(hobby.icon, style: const TextStyle(fontSize: 13)),
                      const SizedBox(width: 5),
                      Text(
                        hobby.name,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: hobby.id == selectedHobbyId
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: hobby.id == selectedHobbyId
                              ? _kSageAccent
                              : AppColors.protoCardText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // 유일한 [+ 새 취미] 액션 칩
          InkWell(
            onTap: () => AddHobbyModal.show(
              context,
              categoryId: widget.categoryId,
            ),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _kSageSoft,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _kSageBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, size: 14, color: _kSageAccent),
                  SizedBox(width: 3),
                  Text(
                    '새 취미',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _kSageAccent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopHobbyCard(BuildContext context, HobbyItem hobby) {
    final now = DateTime.now();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: _kSageSoft,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kSageBorder.withValues(alpha: 0.7)),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: _kSageBorder, width: 1.4),
            ),
            alignment: Alignment.center,
            child: hobby.imagePath != null && hobby.imagePath!.trim().isNotEmpty
                ? ClipOval(
                    child: buildUserImage(
                      hobby.imagePath!,
                      width: 50,
                      height: 50,
                      fit: BoxFit.cover,
                      fallback: Text(hobby.icon, style: const TextStyle(fontSize: 24)),
                    ),
                  )
                : Text(hobby.icon, style: const TextStyle(fontSize: 24)),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hobby.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.protoHeading,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: _kSageBg,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: _kSageBorder),
                      ),
                      child: Text(
                        hobby.daysSinceStartText(now),
                        style: TextStyle(
                          color: _kSageAccent,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      hobby.formattedStartDate,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppColors.protoSubtitle,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // 카드 우측 상단에는 수정(연필) 아이콘만 깔끔하게 배치
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            icon: Icon(
              Icons.edit_outlined,
              size: 18,
              color: _kSageAccent,
            ),
            tooltip: '취미 수정',
            onPressed: () => AddHobbyModal.show(
              context,
              initialHobby: hobby,
              categoryId: widget.categoryId,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyHobbyCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 14),
      decoration: BoxDecoration(
        color: _kSageSoft,
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Text('🎨', style: TextStyle(fontSize: 30)),
          const SizedBox(height: 6),
          const Text(
            '등록된 취미가 없어요',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.protoHeading,
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            onPressed: () => AddHobbyModal.show(
              context,
              categoryId: widget.categoryId,
            ),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('취미 등록하기',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            style: ElevatedButton.styleFrom(
              backgroundColor: _kSageBg,
              foregroundColor: _kSageAccent,
              side: BorderSide(color: _kSageBorder),
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScheduleSection(
    BuildContext context,
    WidgetRef ref,
    HobbyItem hobby,
  ) {
    final schedules = ref.watch(schedulesForHobbyProvider(hobby.id));
    final now = DateTime.now();
    final activeSchedules =
        schedules.where((s) => !s.isCompleted && !s.isPast(now)).toList();
    final archivedSchedules =
        schedules.where((s) => s.isCompleted || s.isPast(now)).toList();
    final upcomingCount = activeSchedules.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '다가오는 취미 일정',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.protoHeading,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 1.5),
              decoration: BoxDecoration(
                color: _kSageBg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                '$upcomingCount',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: _kSageAccent,
                ),
              ),
            ),
            const Spacer(),
            InkWell(
              onTap: () =>
                  AddHobbyScheduleModal.show(context, hobbyId: hobby.id),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
                decoration: BoxDecoration(
                  color: _kSageBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _kSageBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 13, color: _kSageAccent),
                    SizedBox(width: 2),
                    Text(
                      '일정 추가',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _kSageAccent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        if (activeSchedules.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE5E8EB)),
            ),
            alignment: Alignment.center,
            child: const Text(
              '등록된 취미 일정이 없어요. [일정 추가]로 계획해보세요.',
              style: TextStyle(fontSize: 12, color: AppColors.protoSubtitle),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: activeSchedules.length,
            separatorBuilder: (_, __) => const SizedBox(height: 7),
            itemBuilder: (context, index) =>
                _buildScheduleCard(context, ref, activeSchedules[index], now),
          ),

        // 취미 기록 보관함 (완료·지난 일정 분리)
        if (archivedSchedules.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE5E8EB)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  key: const Key('hobby_archive_toggle_header'),
                  onTap: () => setState(
                    () => _isArchiveExpanded = !_isArchiveExpanded,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.inventory_2_outlined,
                          size: 16,
                          color: Color(0xFF6B7280),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '취미 보관함 (${archivedSchedules.length})',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF191F28),
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          _isArchiveExpanded
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: const Color(0xFFB0B8C1),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_isArchiveExpanded) ...[
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: Color(0xFFF2F4F6),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                    child: Column(
                      children: [
                        for (int i = 0; i < archivedSchedules.length; i++) ...[
                          _buildScheduleCard(
                            context,
                            ref,
                            archivedSchedules[i],
                            now,
                            inArchive: true,
                          ),
                          if (i < archivedSchedules.length - 1)
                            const SizedBox(height: 6),
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildScheduleCard(
    BuildContext context,
    WidgetRef ref,
    HobbyScheduleItem item,
    DateTime now, {
    bool inArchive = false,
  }) {
    final isPast = item.isPast(now);
    final isDone = item.isCompleted || isPast;
    final dDayText = item.dDayBadge(now);

    return InkWell(
      onTap: () => AddHobbyScheduleModal.show(
        context,
        hobbyId: item.hobbyId,
        initialSchedule: item,
      ),
      borderRadius: BorderRadius.circular(13),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: inArchive ? const Color(0xFFF2F4F6) : const Color(0xFFE5E8EB),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            InkWell(
              onTap: () {
                ref
                    .read(hobbyScheduleListProvider.notifier)
                    .toggleSchedule(item.id);
              },
              borderRadius: BorderRadius.circular(5),
              child: Container(
                width: 19,
                height: 19,
                decoration: BoxDecoration(
                  color: item.isCompleted ? _kSageAccent : Colors.white,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: item.isCompleted
                        ? _kSageAccent
                        : const Color(0xFFCBD5E1),
                    width: 1.4,
                  ),
                ),
                alignment: Alignment.center,
                child: item.isCompleted
                    ? const Icon(Icons.check_rounded,
                        size: 13, color: Colors.white)
                    : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          item.isCompleted ? FontWeight.w500 : FontWeight.w600,
                      color: item.isCompleted
                          ? const Color(0xFF9CA3AF)
                          : (isPast
                              ? AppColors.protoSubtitle
                              : AppColors.protoHeading),
                      decoration: item.isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${item.formattedDateTime}${item.location != null && item.location!.isNotEmpty ? ' · ${item.location!}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.protoSubtitle,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3),
              decoration: BoxDecoration(
                color: isDone ? AppColors.surfaceMuted : _kSageBg,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Text(
                item.isCompleted ? '완료' : dDayText,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: isDone ? AppColors.protoSubtitle : _kSageAccent,
                ),
              ),
            ),
            const SizedBox(width: 2),
            IconButton(
              icon: const Icon(
                Icons.edit_outlined,
                size: 15,
                color: Color(0xFFB0B8C1),
              ),
              tooltip: '일정 수정',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              onPressed: () => AddHobbyScheduleModal.show(
                context,
                hobbyId: item.hobbyId,
                initialSchedule: item,
              ),
            ),
            IconButton(
              key: Key('hobby_schedule_delete_btn_${item.id}'),
              icon: const Icon(
                Icons.delete_outline_rounded,
                size: 16,
                color: Color(0xFFB0B8C1),
              ),
              tooltip: '일정 삭제',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
              onPressed: () {
                final myUid = ref.read(friendSystemProvider).myProfile.id;
                ref.read(trashServiceProvider).trashHobbySchedule(
                      schedule: item,
                      ownerUserId: myUid,
                    );
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                  const SnackBar(
                    content: Text('취미 일정이 휴지통으로 이동되었습니다. (30일 이내 복원 가능)'),
                    behavior: SnackBarBehavior.floating,
                    duration: Duration(seconds: 2),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
