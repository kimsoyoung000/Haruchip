import 'package:flutter/material.dart';

import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../models/schedule_room.dart';

/// 모임 방 목록의 방 카드 컴포넌트 (컴팩트 상하 두께 및 정보 밀도 향상)
class RoomCard extends StatelessWidget {
  const RoomCard({
    super.key,
    required this.room,
    required this.onTap,
    this.onCancelPendingInvite,
  });

  final ScheduleRoom room;
  final VoidCallback onTap;
  final ValueChanged<String>? onCancelPendingInvite;

  Color _hexToColor(String hex) {
    final clean = hex.replaceAll('#', '').trim();
    final parsed = int.tryParse(clean.length == 6 ? 'FF$clean' : clean, radix: 16);
    return Color(parsed ?? 0xFFF2B84B);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();

    final todayEvents = room.events
        .where((e) =>
            e.date.year == now.year &&
            e.date.month == now.month &&
            e.date.day == now.day)
        .toList();

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: AppLayoutTokens.cardInternalPadding,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: AppLayoutTokens.luxuryCardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: Category Tag & Member Count (초대 코드 UI 영구 삭제)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      room.categoryTag,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF475569),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.chipYellowBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${room.members.length}명 참여 중',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.chipYellowText,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),

            // Room Title
            Text(
              room.name,
              style: AppTypography.cardTitle.copyWith(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),

            // Members Avatar Chips
            Wrap(
              spacing: 5,
              runSpacing: 5,
              children: [
                for (final m in room.members)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: _hexToColor(m.colorHex).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _hexToColor(m.colorHex).withValues(alpha: 0.5),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: _hexToColor(m.colorHex),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        HaruChipIconViewer(
                          iconKey: m.icon,
                          size: 13,
                          circular: true,
                        ),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            '${m.name}${m.isHost ? ' (방장)' : (m.isCoHost ? ' (부방장)' : '')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final pending in room.pendingInvites)
                  Container(
                    key: Key('room_card_pending_invite_${room.id}_${pending.uid}'),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFFD1D5DB),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Opacity(
                          opacity: 0.5,
                          child: HaruChipIconViewer(
                            iconKey: pending.avatarIcon,
                            size: 13,
                            circular: true,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${pending.nickname} 요청중...',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                        ),
                        if (onCancelPendingInvite != null) ...[
                          const SizedBox(width: 4),
                          GestureDetector(
                            key: Key(
                              'room_card_cancel_invite_${room.id}_${pending.uid}',
                            ),
                            onTap: () => onCancelPendingInvite!(pending.uid),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: const Color(0xFFD1D5DB),
                                ),
                              ),
                              child: const Text(
                                '취소',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 9),

            // Today's Shared Schedule Box
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: todayEvents.isNotEmpty
                    ? const Color(0xFFF0FDF4)
                    : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: todayEvents.isNotEmpty
                      ? const Color(0xFF86EFAC)
                      : const Color(0xFFE2E8F0),
                ),
              ),
              child: todayEvents.isNotEmpty
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.stars_rounded, size: 14, color: Color(0xFF16A34A)),
                            SizedBox(width: 5),
                            Text(
                              '오늘의 모임 일정',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF15803D),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        for (final ev in todayEvents) ...[
                          Row(
                            children: [
                              Text(
                                ev.isAllDay ? '종일' : (ev.time ?? ''),
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF166534),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  ev.title,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF0F172A),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (ev.location != null) ...[
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    '📍 ${ev.location}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 10.5, color: Color(0xFF475569)),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ],
                    )
                  : const Row(
                      children: [
                        Icon(Icons.event_available_rounded, size: 14, color: Color(0xFF94A3B8)),
                        SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            '오늘 예정된 모임 일정이 없습니다',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        SizedBox(width: 4),
                        Text(
                          '탭하여 조율하기 >',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0F172A),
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
}
