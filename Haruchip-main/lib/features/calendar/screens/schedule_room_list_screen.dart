import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/app_spacing.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../home/providers/main_tab_provider.dart';
import '../data/room_remote.dart';
import '../models/schedule_room.dart';
import '../providers/schedule_room_provider.dart';
import '../widgets/create_room_dialog.dart';
import '../widgets/room_card.dart';
import 'schedule_room_detail_screen.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 일정 조율 & 정산 방 목록 (칩 모임 메인 로비) 화면
///
/// - 텍스트 난수 초대 코드 및 [코드로 참가] UI 영구 제거
/// - 100% 친구 초대 수락([받은 모임 초대]) 및 [새 모임 만들기] 방식으로 전환
class ScheduleRoomListScreen extends ConsumerWidget {
  const ScheduleRoomListScreen({super.key, this.onCreateRoom});

  final VoidCallback? onCreateRoom;

  void _showPendingInvitationsSheet(BuildContext context, WidgetRef ref) {
    showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Consumer(
        builder: (context, ref, _) {
          final invites = ref.watch(pendingRoomInvitationsProvider);
          final myBattle = ref.watch(friendSystemProvider).myProfile;
          final myRoomProfile = ref.watch(currentUserProfileProvider);

          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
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
                  const SizedBox(height: AppSpacing.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '받은 모임 초대 (${invites.length})',
                        style: AppTypography.cardTitle.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.protoHeading,
                        ),
                      ),
                      IconButton(
                        tooltip: '닫기',
                        constraints: const BoxConstraints(
                          minWidth: AppSpacing.minTouchTarget,
                          minHeight: AppSpacing.minTouchTarget,
                        ),
                        icon: const Icon(Icons.close_rounded,
                            size: 20, color: Color(0xFF9CA3AF)),
                        onPressed: () => dismissBottomSheetSafely(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (invites.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 28,
                        horizontal: 16,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.cleanCanvasBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Text(
                        '받은 모임 초대가 아직 없어요.\n친구가 모임에서 초대하면 여기에 바로 표시됩니다.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF6B7280),
                          height: 1.5,
                        ),
                      ),
                    )
                  else
                    for (final inv in invites)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.cleanCanvasBg,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    inv.roomName,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.protoHeading,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${inv.inviterName}님의 초대 · ${inv.categoryTag}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFF6B7280),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              key: Key('room_invite_reject_sheet_${inv.id}'),
                              tooltip: '거절',
                              onPressed: () {
                                ref
                                    .read(scheduleRoomsProvider.notifier)
                                    .rejectRoomInvitation(inv.id);
                              },
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: Color(0xFF9CA3AF),
                              ),
                              constraints: const BoxConstraints(
                                minWidth: 36,
                                minHeight: 36,
                              ),
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.white,
                                side: const BorderSide(
                                  color: Color(0xFFE5E7EB),
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            ElevatedButton(
                              key: Key('room_invite_accept_sheet_${inv.id}'),
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                final res = await ref
                                    .read(scheduleRoomsProvider.notifier)
                                    .acceptRoomInvitation(
                                      inv,
                                      RoomMember(
                                        uid: myRoomProfile.uid,
                                        name: myBattle.nickname,
                                        icon: myBattle.avatarIcon,
                                        colorHex: myRoomProfile.colorHex,
                                      ),
                                    );
                                if (res.ok && ctx.mounted) {
                                  Navigator.pop(ctx);
                                }
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      res.ok
                                          ? '[${inv.roomName}] 모임에 참여했습니다!'
                                          : (res.error ?? '모임 초대를 수락하지 못했어요.'),
                                    ),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.chipYellowBg,
                                foregroundColor: AppColors.chipYellowText,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.md,
                                  vertical: AppSpacing.sm,
                                ),
                                minimumSize: const Size(
                                  AppSpacing.minTouchTarget,
                                  AppSpacing.minTouchTarget,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(9),
                                ),
                              ),
                              child: Text(
                                '수락',
                                style: AppTypography.label.copyWith(
                                  color: AppColors.chipYellowText,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<String?>(roomSyncErrorProvider, (_, msg) {
      if (msg == null) return;
      final isCurrentRoute = ModalRoute.of(context)?.isCurrent ?? false;
      final isRoomTab = ref.read(mainTabIndexProvider) == 2;
      if (!isCurrentRoute || !isRoomTab) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(SnackBar(content: Text(msg)));
      ref.read(roomSyncErrorProvider.notifier).state = null;
    });
    final rooms = ref.watch(scheduleRoomsProvider);
    final isRoomsLoading = ref.watch(scheduleRoomsLoadingProvider);
    final pendingInvites = ref.watch(pendingRoomInvitationsProvider);

    return Scaffold(
      backgroundColor: AppColors.cleanCanvasBg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: AppLayoutTokens.listScreenPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 상단 타이틀 (16dp 왼쪽 기준선 + 20sp 화면 제목 계층)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '칩 모임',
                          style: AppTypography.screenTitle.copyWith(
                            color: const Color(0xFF0F172A),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          '그룹 캘린더 조율 · 공지 · 스마트 N차 정산',
                          style: AppTypography.label.copyWith(
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),

              // 상단 액션: [+ 새 모임 만들기] & [받은 모임 초대] (48dp 터치 높이 + 8dp 버튼 간격)
              Row(
                children: [
                  Expanded(
                    flex: 6,
                    child: ElevatedButton.icon(
                      key: const Key('create_room_cta_button'),
                      onPressed: () {
                        if (onCreateRoom != null) {
                          onCreateRoom!();
                        } else {
                          showCreateRoomDialog(context);
                        }
                      },
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: Text(
                        '새 모임 만들기',
                        style: AppTypography.label.copyWith(
                          color: AppColors.chipYellowText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.chipYellowBg,
                        foregroundColor: AppColors.chipYellowText,
                        overlayColor: const Color(0xFFF7D779),
                        minimumSize: const Size(0, AppSpacing.minTouchTarget),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.sm,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    flex: 5,
                    child: ElevatedButton.icon(
                      key: const Key('received_room_invites_button'),
                      onPressed: () {
                        ref
                            .read(scheduleRoomsProvider.notifier)
                            .refreshReceivedRoomInvitations();
                        _showPendingInvitationsSheet(context, ref);
                      },
                      icon: const Icon(Icons.mail_outline_rounded, size: 16),
                      label: Text(
                        pendingInvites.isEmpty
                            ? '받은 모임 초대'
                            : '받은 초대 (${pendingInvites.length})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.label.copyWith(
                          color: AppColors.protoHeading,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.protoHeading,
                        minimumSize: const Size(0, AppSpacing.minTouchTarget),
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: AppSpacing.sm,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              // 받은 모임 요청 인라인 섹션 (받는 사람 화면에 즉시 노출 + [수락] / [X])
              if (pendingInvites.isNotEmpty) ...[
                Text(
                  '받은 모임 요청 (${pendingInvites.length})',
                  style: AppTypography.cardTitle.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final inv in pendingInvites)
                  Container(
                    key: Key('inline_room_invite_card_${inv.id}'),
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBF0),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.chipGoldOutline.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                inv.roomName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.protoHeading,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${inv.inviterName}님의 모임 요청 · ${inv.categoryTag}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          key: Key('inline_room_invite_accept_${inv.id}'),
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final myBattle =
                                ref.read(friendSystemProvider).myProfile;
                            final myRoomProfile =
                                ref.read(currentUserProfileProvider);
                            final res = await ref
                                .read(scheduleRoomsProvider.notifier)
                                .acceptRoomInvitation(
                                  inv,
                                  RoomMember(
                                    uid: myRoomProfile.uid,
                                    name: myBattle.nickname,
                                    icon: myBattle.avatarIcon,
                                    colorHex: myRoomProfile.colorHex,
                                  ),
                                );
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  res.ok
                                      ? '[${inv.roomName}] 모임에 참여했습니다!'
                                      : (res.error ?? '모임 초대를 수락하지 못했어요.'),
                                ),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.chipYellowBg,
                            foregroundColor: AppColors.chipYellowText,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          child: const Text(
                            '수락',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          key: Key('inline_room_invite_reject_${inv.id}'),
                          tooltip: '거절',
                          onPressed: () {
                            ref
                                .read(scheduleRoomsProvider.notifier)
                                .rejectRoomInvitation(inv.id);
                          },
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 17,
                            color: Color(0xFF9CA3AF),
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFFE5E7EB)),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
              ],

              // 섹션 헤더
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    isRoomsLoading && rooms.isEmpty
                        ? '참여 중인 모임'
                        : '참여 중인 모임 (${rooms.length})',
                    style: AppTypography.cardTitle.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),

              // 모임 카드 목록 (초기 원격 로딩 중 & 캐시 없음 → 스켈레톤 UI)
              if (isRoomsLoading && rooms.isEmpty)
                const RoomListSkeleton(itemCount: 3)
              else if (rooms.isEmpty)
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.groups_outlined,
                          size: 40, color: Color(0xFF94A3B8)),
                      const SizedBox(height: 10),
                      const Text(
                        '참여 중인 모임이 없습니다',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF334155),
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        '새 모임을 만들거나 친구의 모임 초대를 수락해 참여해보세요!',
                        style:
                            TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: () => showCreateRoomDialog(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.chipYellowBg,
                          foregroundColor: AppColors.chipYellowText,
                          overlayColor: const Color(0xFFF7D779),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          elevation: 0,
                        ),
                        child: const Text(
                          '모임 개설하기',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                )
              else
                for (final room in rooms) ...[
                  RoomCard(
                    room: room,
                    onCancelPendingInvite: (targetUid) {
                      ref
                          .read(scheduleRoomsProvider.notifier)
                          .cancelRoomInvitation(room.id, targetUid);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('보낸 모임 요청을 취소했습니다.'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              ScheduleRoomDetailScreen(roomId: room.id),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
            ],
          ),
        ),
      ),
    );
  }
}
