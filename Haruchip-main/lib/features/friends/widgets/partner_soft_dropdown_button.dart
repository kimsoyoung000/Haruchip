import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/colors.dart';
import '../../categories/providers/category_provider.dart';
import '../../shared/widgets/inline_friend_invite_sheet.dart';
import '../models/battle_tag_user.dart';
import '../providers/friend_system_provider.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 커플 · 군대(곰신) · 결혼 준비 상세 화면 앱바 우측 소프트 드롭다운(Flyout) 파트너 공유 버튼
class PartnerSoftDropdownButton extends ConsumerStatefulWidget {
  const PartnerSoftDropdownButton({
    super.key,
    required this.categoryKey,
    required this.categoryName,
    this.categoryId,
  });

  final String categoryKey; // 'couple' | 'military' | 'wedding'
  final String categoryName;
  final String? categoryId;

  @override
  ConsumerState<PartnerSoftDropdownButton> createState() =>
      _PartnerSoftDropdownButtonState();
}

class _PartnerSoftDropdownButtonState
    extends ConsumerState<PartnerSoftDropdownButton>
    with SingleTickerProviderStateMixin {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  late final AnimationController _animController;
  late final Animation<double> _fadeAnim;
  late final Animation<Offset> _slideAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    _fadeAnim = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOut,
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, -0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    ));
  }

  @override
  void dispose() {
    _removeOverlay(immediate: true);
    _animController.dispose();
    super.dispose();
  }

  void _toggleDropdown() {
    if (_overlayEntry != null) {
      _removeOverlay();
    } else {
      _showOverlay();
    }
  }

  Future<void> _removeOverlay({bool immediate = false}) async {
    if (_overlayEntry == null) return;
    if (!immediate && _animController.isCompleted) {
      await _animController.reverse();
    }
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _showOverlay() {
    final overlay = Overlay.of(context);
    _overlayEntry = OverlayEntry(
      builder: (overlayCtx) {
        return Stack(
          children: [
            // 외부 영역 탭 시 부드럽게 닫힘
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: () => _removeOverlay(),
              ),
            ),
            CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              targetAnchor: Alignment.bottomRight,
              followerAnchor: Alignment.topRight,
              offset: const Offset(0, 6),
              child: FadeTransition(
                opacity: _fadeAnim,
                child: SlideTransition(
                  position: _slideAnim,
                  child: Material(
                    color: Colors.transparent,
                    child: Consumer(
                      builder: (ctx, ref, _) {
                        final allowLegacy = widget.categoryId == null
                            ? true
                            : ref.watch(
                                isPrimaryLegacyCategoryProvider((
                                  categoryId: widget.categoryId!,
                                  categoryKey: widget.categoryKey,
                                )),
                              );
                        final state = ref.watch(friendSystemProvider);
                        final link = state.partnerForCategory(
                          categoryId: widget.categoryId,
                          categoryKey: widget.categoryKey,
                          allowLegacyKeyFallback: allowLegacy,
                        );
                        final pendingReq = state.pendingOutgoingCategoryRequest(
                          categoryId: widget.categoryId,
                          categoryKey: widget.categoryKey,
                          allowLegacyKeyFallback: allowLegacy,
                        );
                        return _buildFlyoutCard(link, pendingReq);
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
    overlay.insert(_overlayEntry!);
    _animController.forward(from: 0.0);
  }

  Widget _buildFlyoutCard(
    CategoryPartnerLink? link,
    CategoryShareRequest? pendingReq,
  ) {
    return Container(
      key: Key('partner_soft_flyout_${widget.categoryKey}'),
      width: 256,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: link != null
          ? _buildConnectedBody(link)
          : (pendingReq != null
              ? _buildPendingBody(pendingReq)
              : _buildUnconnectedBody()),
    );
  }

  Widget _buildPendingBody(CategoryShareRequest pending) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.hourglass_top_rounded, size: 16, color: Color(0xFF9CA3AF)),
            SizedBox(width: 6),
            Text(
              '카테고리 연동 요청중',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Color(0xFF6B7280),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          key: Key('partner_pending_row_${pending.id}'),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Opacity(
                opacity: 0.5,
                child: HaruChipIconViewer(
                  iconKey: pending.toUser.avatarIcon,
                  size: 24,
                  circular: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  pending.outgoingPendingLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF9CA3AF),
                  ),
                ),
              ),
              TextButton(
                key: Key('partner_cancel_pending_${pending.id}'),
                onPressed: () async {
                  final res = await ref
                      .read(friendSystemProvider.notifier)
                      .cancelCategoryShareRequest(pending.id);
                  await _removeOverlay(immediate: true);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        res.ok
                            ? '${pending.toUser.nickname}님에게 보낸 연동 요청을 취소했습니다.'
                            : (res.error ?? '연동 요청을 취소하지 못했어요.'),
                      ),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text(
                  '취소',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildUnconnectedBody() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Row(
          children: [
            Icon(Icons.group_outlined, size: 17, color: AppColors.protoHeading),
            SizedBox(width: 6),
            Text(
              '파트너 실시간 공유',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppColors.protoHeading,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          '아직 함께하는 파트너가 없어요',
          style: TextStyle(
            fontSize: 12.5,
            color: Color(0xFF6B7280),
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 12),
        ElevatedButton(
          key: const Key('partner_invite_from_friends_btn'),
          onPressed: () async {
            await _removeOverlay(immediate: true);
            if (!mounted) return;
            _showInviteFriendBottomSheet();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.chipYellowBg,
            foregroundColor: AppColors.chipYellowText,
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: const Text(
            '내 친구에서 초대하기',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }

  Widget _buildConnectedBody(CategoryPartnerLink link) {
    return InkWell(
      key: const Key('partner_connected_profile_row'),
      onTap: () async {
        await _removeOverlay(immediate: true);
        if (!mounted) return;
        _showPartnerDetailSheet(link);
      },
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Color(0xFFF3FAF4),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: HaruChipIconViewer(
                iconKey: link.partner.avatarIcon,
                size: 24,
                circular: true,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    link.partner.fullHandle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.protoHeading,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8F5E9),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      '실시간 동기화 중 💚',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF2E6B3E),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: Color(0xFF9CA3AF),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showInviteFriendBottomSheet() async {
    final picked = await showInlineFriendInviteSheet(
      context,
      title: '${widget.categoryName} 연동 요청',
      subtitle: '먼저 친구로 수락된 내 친구 목록에서만 연동 요청을 보낼 수 있어요.',
      allowMultiSelect: false,
      friendsOnly: true,
      singleActionLabel: '요청',
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    final friend = picked.first;
    final res = await ref
        .read(friendSystemProvider.notifier)
        .sendCategoryShareRequest(
          categoryKey: widget.categoryKey,
          categoryId: widget.categoryId,
          categoryName: widget.categoryName,
          target: friend,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.ok
              ? '${friend.nickname}님에게 연동 요청을 보냈어요. 수락하면 바로 연동됩니다.'
              : (res.error ?? '연동 요청을 보내지 못했어요.'),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _showPartnerDetailSheet(CategoryPartnerLink link) async {
    await showAppModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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
              const SizedBox(height: 16),
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: Color(0xFFF3FAF4),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: HaruChipIconViewer(
                  iconKey: link.partner.avatarIcon,
                  size: 34,
                  circular: true,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                link.partner.fullHandle,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.protoHeading,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  '실시간 동기화 중 💚',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF2E6B3E),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  key: const Key('partner_disconnect_btn'),
                  onPressed: () {
                    ref
                        .read(friendSystemProvider.notifier)
                        .disconnectCategoryPartner(
                          widget.categoryKey,
                          categoryId: widget.categoryId,
                        );
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('파트너 연결이 해제되었습니다.'),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFE11D48),
                    side: const BorderSide(color: Color(0xFFFECDD3)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    '연결 해제',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allowLegacy = widget.categoryId == null
        ? true
        : ref.watch(
            isPrimaryLegacyCategoryProvider((
              categoryId: widget.categoryId!,
              categoryKey: widget.categoryKey,
            )),
          );
    final link = ref.watch(
      friendSystemProvider.select(
        (s) => s.partnerForCategory(
          categoryId: widget.categoryId,
          categoryKey: widget.categoryKey,
          allowLegacyKeyFallback: allowLegacy,
        ),
      ),
    );
    final pendingReq = ref.watch(
      friendSystemProvider.select(
        (s) => s.pendingOutgoingCategoryRequest(
          categoryId: widget.categoryId,
          categoryKey: widget.categoryKey,
          allowLegacyKeyFallback: allowLegacy,
        ),
      ),
    );

    return CompositedTransformTarget(
      link: _layerLink,
      child: IconButton(
        key: Key('partner_share_dropdown_button_${widget.categoryKey}'),
        onPressed: _toggleDropdown,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(
          minWidth: AppSpacing.minTouchTarget,
          minHeight: AppSpacing.minTouchTarget,
        ),
        tooltip: '파트너 공유',
        icon: Stack(
          clipBehavior: Clip.none,
          children: [
            const Icon(
              Icons.group_outlined,
              size: 21,
              color: AppColors.protoHeading,
            ),
            if (link != null || pendingReq != null)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: link != null
                        ? const Color(0xFF22C55E)
                        : const Color(0xFF9CA3AF),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
