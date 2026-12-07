import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../models/hobby_item.dart';
import '../providers/hobby_provider.dart';
import 'add_hobby_modal.dart';
import 'add_hobby_schedule_modal.dart';

const Color _kSageBg = Color(0xFFECFDF5);
const Color _kSageSoft = Color(0xFFF0FDF4);
const Color _kSageAccent = Color(0xFF059669);
const Color _kSageBorder = Color(0xFFA7F3D0);

/// 취미(Hobby) 카테고리 슬림 뷰: 중복 버튼 제거 & 파스텔 세이지 톤앤매너
class HobbyCategoryView extends ConsumerWidget {
  const HobbyCategoryView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hobbies = ref.watch(hobbyListProvider);
    final selectedHobby = ref.watch(selectedHobbyProvider);
    final selectedHobbyId = ref.watch(selectedHobbyIdProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 복수 취미 가로 선택 칩 바 (+ 새 취미 버튼은 여기만 유지)
        _buildHobbySelectorBar(context, ref, hobbies, selectedHobbyId),
        const SizedBox(height: 9),

        // 2. 상단 대표 취미 슬림 카드 (중복 '+ 취미 추가' 제거, 수정 아이콘만 배치)
        if (selectedHobby != null)
          _buildTopHobbyCard(context, selectedHobby)
        else
          _buildEmptyHobbyCard(context),

        const SizedBox(height: 10),

        // 3. 다가오는 취미 일정 리스트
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
                  ref.read(selectedHobbyIdProvider.notifier).state = hobby.id;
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
            onTap: () => AddHobbyModal.show(context),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _kSageSoft,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _kSageBorder),
              ),
              child: const Row(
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
            child: hobby.imagePath != null
                ? ClipOval(
                    child: Image.file(
                      File(hobby.imagePath!),
                      width: 50,
                      height: 50,
                      fit: BoxFit.cover,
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
                        style: const TextStyle(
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
            icon: const Icon(
              Icons.edit_outlined,
              size: 18,
              color: _kSageAccent,
            ),
            tooltip: '취미 수정',
            onPressed: () => AddHobbyModal.show(context, initialHobby: hobby),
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
            onPressed: () => AddHobbyModal.show(context),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('취미 등록하기',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            style: ElevatedButton.styleFrom(
              backgroundColor: _kSageBg,
              foregroundColor: _kSageAccent,
              side: const BorderSide(color: _kSageBorder),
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
    final upcomingCount =
        schedules.where((s) => !s.isCompleted && !s.isPast(now)).length;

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
                style: const TextStyle(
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
                child: const Row(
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

        if (schedules.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 14),
            decoration: BoxDecoration(
              color: AppColors.cleanWhiteBg,
              borderRadius: BorderRadius.circular(14),
              boxShadow: AppLayoutTokens.luxuryCardShadow,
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
            itemCount: schedules.length,
            separatorBuilder: (_, __) => const SizedBox(height: 6),
            itemBuilder: (context, index) =>
                _buildScheduleCard(context, ref, schedules[index], now),
          ),
      ],
    );
  }

  Widget _buildScheduleCard(
    BuildContext context,
    WidgetRef ref,
    HobbyScheduleItem item,
    DateTime now,
  ) {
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
          color: isDone ? AppColors.cleanCanvasBg : AppColors.cleanWhiteBg,
          borderRadius: BorderRadius.circular(13),
          boxShadow: isDone ? null : AppLayoutTokens.luxuryCardShadow,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
                      fontWeight: FontWeight.w700,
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
            const SizedBox(width: 8),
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
                  fontWeight: FontWeight.w800,
                  color: isDone ? AppColors.protoSubtitle : _kSageAccent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
