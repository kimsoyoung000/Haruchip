import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sample_data.dart';
import '../../../core/theme/category_theme_repository.dart';
import '../../../design_system/colors.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../shared/widgets/inline_friend_invite_sheet.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 신랑/신부 2인 공동 관리 연동 상태 Provider
final weddingCouplePartnerProvider = StateProvider<String?>((ref) => null);

/// 신랑/신부 2인 공동 관리 초대 코드 생성/입력 바텀시트 모달
class WeddingCoupleShareModal extends ConsumerStatefulWidget {
  const WeddingCoupleShareModal({super.key, this.categoryId});

  final String? categoryId;

  static Future<void> show(BuildContext context, {String? categoryId}) {
    return showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WeddingCoupleShareModal(categoryId: categoryId),
    );
  }

  @override
  ConsumerState<WeddingCoupleShareModal> createState() => _WeddingCoupleShareModalState();
}

class _WeddingCoupleShareModalState extends ConsumerState<WeddingCoupleShareModal> {
  final TextEditingController _codeController = TextEditingController();
  final String _myInviteCode = 'WED-7729-HARU';

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _copyMyCode() {
    Clipboard.setData(ClipboardData(text: _myInviteCode));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('📋 내 초대 코드가 클립보드에 복사되었습니다.'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _connectPartner() {
    FocusScope.of(context).unfocus();
    final inputCode = _codeController.text.trim();
    if (inputCode.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('상대방 초대 코드를 입력해주세요.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    ref.read(weddingCouplePartnerProvider.notifier).state = inputCode;
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('🎉 신랑 · 신부 2인 공동 관리가 성공적으로 연결되었습니다!'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 3),
      ),
    );
  }

  Future<void> _invitePartnerFromFriends() async {
    final picked = await showInlineFriendInviteSheet(
      context,
      title: '결혼준비 연동 요청',
      subtitle: '먼저 친구로 수락된 내 친구 목록에서만 연동 요청을 보낼 수 있어요.',
      allowMultiSelect: false,
      friendsOnly: true,
      singleActionLabel: '요청',
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    final partner = picked.first;
    final res = await ref
        .read(friendSystemProvider.notifier)
        .sendCategoryShareRequest(
          categoryKey: 'wedding',
          categoryId: widget.categoryId,
          categoryName: '결혼준비',
          target: partner,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res.ok
              ? '${partner.nickname}님에게 결혼준비 연동 요청을 보냈어요. 수락하면 연동됩니다.'
              : (res.error ?? '연동 요청을 보내지 못했어요.'),
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ref.watch(
      categoryThemeTokensByIdProvider((
        categoryId: widget.categoryId,
        categoryKey: 'wedding',
      )),
    );
    final partnerCode = ref.watch(weddingCouplePartnerProvider);
    final linkKey =
        (widget.categoryId != null && widget.categoryId!.isNotEmpty)
            ? widget.categoryId!
            : 'wedding';
    final linkedPartner = ref.watch(
      friendSystemProvider.select(
        (s) => s.partnerFor(linkKey) ?? s.partnerFor('wedding'),
      ),
    );
    final pendingReq = ref.watch(
      friendSystemProvider.select(
        (s) => s.pendingOutgoingCategoryRequest(
          categoryId: widget.categoryId,
          categoryKey: 'wedding',
          allowLegacyKeyFallback: true,
        ),
      ),
    );
    final connectedLabel = linkedPartner?.partner.fullHandle ?? partnerCode;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        16,
        24,
        MediaQuery.viewInsetsOf(context).bottom + 28,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 드래그 바
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // 상단 헤더
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: tokens.iconBadgeBgColor,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text('💍', style: TextStyle(fontSize: 22)),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '신랑 · 신부 공동 관리',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.protoHeading,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        '일정과 예산을 실시간으로 함께 조율해요',
                        style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => dismissBottomSheetSafely(context),
                  icon: const Icon(Icons.close_rounded, color: Color(0xFF94A3B8)),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // 현재 연동 상태 배지 (대기 중 요청이 있으면 회색 `OOO님 요청중...` + [취소] 표시)
            if (connectedLabel == null && pendingReq != null)
              Container(
                key: Key('wedding_pending_share_${pendingReq.id}'),
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.hourglass_top_rounded,
                      size: 18,
                      color: Color(0xFF9CA3AF),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        pendingReq.outgoingPendingLabel,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF9CA3AF),
                        ),
                      ),
                    ),
                    TextButton(
                      key: Key('wedding_cancel_pending_${pendingReq.id}'),
                      onPressed: () async {
                        await ref
                            .read(friendSystemProvider.notifier)
                            .cancelCategoryShareRequest(pendingReq.id);
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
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
              )
            else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: connectedLabel != null
                      ? tokens.subTones.statusDone.background
                      : tokens.cardTintColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: connectedLabel != null
                        ? tokens.subTones.statusDone.border
                        : tokens.borderColor,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      connectedLabel != null ? Icons.favorite_rounded : Icons.sync_rounded,
                      size: 20,
                      color: connectedLabel != null
                          ? tokens.subTones.statusDone.foreground
                          : tokens.accentTextColor,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        connectedLabel != null
                            ? '공동 관리 파트너 ($connectedLabel) 연결됨 💕'
                            : '파트너 연결 대기 중 (내 친구에게 연동 요청을 보내보세요)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: connectedLabel != null
                              ? tokens.subTones.statusDone.foreground
                              : tokens.accentTextColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 14),

            // Section 0: 내 친구 선택 · 배틀태그 검색 후 바로 초대 (단일 선택)
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                key: const Key('wedding_inline_friend_invite_btn'),
                onPressed: _invitePartnerFromFriends,
                icon: const Icon(Icons.person_search_rounded, size: 18),
                label: Text(
                  connectedLabel != null
                      ? '다른 친구로 파트너 변경하기'
                      : '내 친구에서 검색 · 바로 초대하기',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: tokens.accentColor,
                  foregroundColor: tokens.onAccentColor,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            if (showSampleData) ...[
              // Section 1: 내 초대 코드 (테스트/샘플 환경 전용)
              const Text(
                '내 초대 코드',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: tokens.cardTintColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: tokens.borderColor),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _myInviteCode,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                        color: tokens.accentTextColor,
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: _copyMyCode,
                      icon: const Icon(Icons.copy_rounded, size: 14),
                      label: const Text('코드 복사', style: TextStyle(fontSize: 12.5)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: tokens.accentTextColor,
                        side: BorderSide(color: tokens.borderColor),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Section 2: 상대방 초대 코드 입력 (테스트/샘플 환경 전용)
              const Text(
                '상대방 초대 코드 등록',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _codeController,
                      decoration: InputDecoration(
                        hintText: '예: WED-1234-LOVE',
                        hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: tokens.accentColor, width: 1.5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton(
                    onPressed: _connectPartner,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: tokens.accentColor,
                      foregroundColor: tokens.onAccentColor,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('연결하기', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  ),
                ],
              ),
              const SizedBox(height: 24),
            ],

            // 하단 팁 카드
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFF64748B)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '둘 중 한 명이 체크리스트나 예산을 수정하면 상대방 기기에도 즉시 동기화됩니다.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B), height: 1.4),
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
