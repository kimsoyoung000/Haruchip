import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/security/input_sanitizer.dart';
import '../../../design_system/colors.dart';
import '../models/battle_tag_user.dart';
import '../providers/friend_system_provider.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// [설정 > 내 친구 N명] 터치 시 열리는 독립 [친구 관리] 바텀시트 모달
Future<void> showFriendManagementModal(BuildContext context) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.84,
        ),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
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
                    color: const Color(0xFFE5E7EB),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 10, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '친구 관리',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.protoHeading,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: Color(0xFF9CA3AF),
                        ),
                        onPressed: () => dismissBottomSheetSafely(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFF3F4F6)),
                const Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 20),
                    child: FriendManagementCard(embeddedInModal: true),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// 통합 친구 관리 모듈 (배틀태그 검색 · 받은 요청 · 내 친구 목록 · 차단 목록 관리)
class FriendManagementCard extends ConsumerStatefulWidget {
  const FriendManagementCard({super.key, this.embeddedInModal = false});

  final bool embeddedInModal;

  @override
  ConsumerState<FriendManagementCard> createState() =>
      _FriendManagementCardState();
}

class _FriendManagementCardState extends ConsumerState<FriendManagementCard> {
  final TextEditingController _searchController = TextEditingController();
  BattleTagUser? _searchResult;
  List<BattleTagUser> _suggestions = const [];
  bool _hasSearched = false;
  bool _isSearching = false;
  bool _showBlockedList = false;
  int _selectedTabIndex = 0; // 0: 친구 요청, 1: 카테고리 요청

  @override
  void initState() {
    super.initState();
    // 열 때마다 서버에서 받은/보낸 요청을 새로 받는다
    Future.microtask(() {
      if (mounted) ref.read(friendSystemProvider.notifier).refreshFromServer();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _onSearchChanged(String raw) async {
    final compact = raw.replaceAll(' ', '');
    if (compact.length < 2) {
      if (_suggestions.isNotEmpty) {
        setState(() => _suggestions = const []);
      }
      return;
    }
    final list = await ref
        .read(friendSystemProvider.notifier)
        .suggestUsersByPrefix(raw, limit: 4);
    if (!mounted) return;
    setState(() => _suggestions = list);
  }

  void _selectSuggestion(BattleTagUser user) {
    _searchController.text = user.fullHandle;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: user.fullHandle.length),
    );
    setState(() {
      _suggestions = const [];
      _searchResult = user;
      _hasSearched = true;
      _isSearching = false;
    });
  }

  Future<void> _performSearch() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _isSearching = true;
      _hasSearched = false;
      _suggestions = const [];
    });
    final notifier = ref.read(friendSystemProvider.notifier);
    // 태그 없이 "#닉네임" 만 입력하면 같은 닉네임 사람들을 목록으로 보여준다
    if (!query.replaceFirst(RegExp(r'^#+'), '').contains('#')) {
      final list = await notifier.suggestUsersByPrefix(query, limit: 20);
      if (!mounted) return;
      setState(() {
        _suggestions = list;
        _searchResult = null;
        _hasSearched = list.isEmpty;
        _isSearching = false;
      });
      return;
    }
    final found = await notifier.searchByFullHandle(query);
    if (!mounted) return;
    setState(() {
      _searchResult = found;
      _hasSearched = true;
      _isSearching = false;
    });
  }

  Future<void> _showAliasEditDialog(
    BuildContext context,
    BattleTagUser friend,
    String? currentAlias,
  ) {
    return showDialog<void>(
      context: context,
      builder: (_) => _FriendAliasEditDialog(
        friend: friend,
        currentAlias: currentAlias,
      ),
    );
  }

  Widget _buildTabBar(FriendSystemState state) {
    final friendReqCount = state.incomingRequests.length;
    final categoryReqCount = state.incomingCategoryRequests.length;

    Widget buildTab({
      required Key key,
      required String label,
      required int badgeCount,
      required bool selected,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          key: key,
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            decoration: BoxDecoration(
              color: selected ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 6,
                        offset: const Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: selected
                          ? AppColors.protoHeading
                          : const Color(0xFF6B7280),
                    ),
                  ),
                ),
                if (badgeCount > 0) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFEAEA),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$badgeCount',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFE11D48),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.cleanCanvasBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          buildTab(
            key: const Key('friend_tab_friend_requests'),
            label: '친구 요청',
            badgeCount: friendReqCount,
            selected: _selectedTabIndex == 0,
            onTap: () => setState(() => _selectedTabIndex = 0),
          ),
          buildTab(
            key: const Key('friend_tab_category_requests'),
            label: '카테고리 요청',
            badgeCount: categoryReqCount,
            selected: _selectedTabIndex == 1,
            onTap: () => setState(() => _selectedTabIndex = 1),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryRequestsTab(FriendSystemState state) {
    final incoming = state.incomingCategoryRequests;
    final outgoing = state.outgoingCategoryRequests;

    return Column(
      key: const Key('category_requests_tab_body'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '받은 카테고리 요청 (${incoming.length})',
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: AppColors.protoHeading,
          ),
        ),
        const SizedBox(height: 8),
        if (incoming.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
            decoration: BoxDecoration(
              color: AppColors.cleanCanvasBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text(
              '받은 카테고리 연동 요청이 아직 없어요.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
            ),
          )
        else
          for (final req in incoming)
            Container(
              key: Key('incoming_category_req_${req.id}'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBF0),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.chipGoldOutline.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      HaruChipIconViewer(
                        iconKey: req.fromUser.avatarIcon,
                        size: 26,
                        circular: true,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              req.incomingMessage,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.protoHeading,
                                height: 1.35,
                              ),
                            ),
                            if (req.isTripScope &&
                                req.targetTripTitle != null &&
                                req.targetTripTitle!.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: const Color(0xFFE5E7EB),
                                  ),
                                ),
                                child: Text(
                                  '연동 여행 일정: ${req.targetTripTitle}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF4B5563),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton.icon(
                        key: Key('category_req_reject_${req.id}'),
                        onPressed: () async {
                          final res = await ref
                              .read(friendSystemProvider.notifier)
                              .rejectCategoryShareRequest(req.id);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                res.ok
                                    ? '[${req.categoryLabel}] 요청을 거절했습니다.'
                                    : (res.error ?? '요청을 거절하지 못했어요.'),
                              ),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        },
                        icon: const Icon(Icons.close_rounded, size: 14),
                        label: const Text(
                          '거절',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF6B7280),
                          side: const BorderSide(color: Color(0xFFD1D5DB)),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      ElevatedButton(
                        key: Key('category_req_accept_${req.id}'),
                        onPressed: () async {
                          final res = await ref
                              .read(friendSystemProvider.notifier)
                              .acceptCategoryShareRequest(req.id);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                res.ok
                                    ? (req.isTripScope
                                        ? '[${req.targetTripTitle ?? '여행'}] 일정이 내 여행 목록에 연동되었어요!'
                                        : '[${req.categoryLabel}] 카테고리가 연동되었어요!')
                                    : (res.error ?? '요청을 수락하지 못했어요.'),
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
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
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
                    ],
                  ),
                ],
              ),
            ),

        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Divider(height: 1, color: Color(0xFFF3F4F6)),
        ),

        Text(
          '보낸 카테고리 요청 (${outgoing.length})',
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: AppColors.protoHeading,
          ),
        ),
        const SizedBox(height: 8),
        if (outgoing.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Text(
              '대기 중인 카테고리 연동 요청이 없어요.',
              style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
            ),
          )
        else
          for (final req in outgoing)
            Container(
              key: Key('outgoing_category_req_${req.id}'),
              margin: const EdgeInsets.only(bottom: 6),
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Opacity(
                    opacity: 0.5,
                    child: HaruChipIconViewer(
                      iconKey: req.toUser.avatarIcon,
                      size: 24,
                      circular: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          req.outgoingPendingLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF9CA3AF),
                          ),
                        ),
                        Text(
                          req.isTripScope && req.targetTripTitle != null
                              ? '[${req.categoryLabel}] ${req.targetTripTitle}'
                              : '[${req.categoryLabel}] 카테고리',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF9CA3AF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    key: Key('category_req_cancel_${req.id}'),
                    onPressed: () async {
                      final res = await ref
                          .read(friendSystemProvider.notifier)
                          .cancelCategoryShareRequest(req.id);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            res.ok
                                ? '${req.toUser.nickname}님에게 보낸 [${req.categoryLabel}] 요청을 취소했습니다.'
                                : (res.error ?? '요청을 취소하지 못했어요.'),
                          ),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      '취소',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF6B7280),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(friendSystemProvider);

    return Container(
      key: const Key('settings_friend_management_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTabBar(state),
          const SizedBox(height: 12),
          if (_selectedTabIndex == 1) ...[
            _buildCategoryRequestsTab(state),
          ] else ...[
          // 1) 친구 검색 및 추가 (닉네임#태그)
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('friend_search_input'),
                  controller: _searchController,
                  inputFormatters: [
                    HaruInputSanitizer.battleTagInputFormatter,
                  ],
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) => _performSearch(),
                  decoration: InputDecoration(
                    hintText: '닉네임 또는 닉네임#태그 검색 (2글자 이상)',
                    hintStyle: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF9CA3AF),
                    ),
                    filled: true,
                    fillColor: AppColors.cleanCanvasBg,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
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
              ElevatedButton(
                key: const Key('friend_search_button'),
                onPressed: _isSearching ? null : _performSearch,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.chipYellowBg,
                  foregroundColor: AppColors.chipYellowText,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  '검색',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),

          // 실시간 자동완성 추천 드롭다운 (최대 4명 노출)
          if (_suggestions.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              key: const Key('friend_autocomplete_dropdown'),
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < _suggestions.length; i++) ...[
                    InkWell(
                      key: Key('friend_suggestion_${_suggestions[i].uid}'),
                      onTap: () => _selectSuggestion(_suggestions[i]),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        child: Row(
                          children: [
                            HaruChipIconViewer(
                              iconKey: _suggestions[i].avatarIcon,
                              size: 24,
                              circular: true,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _suggestions[i].fullHandle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.protoHeading,
                                ),
                              ),
                            ),
                            const Icon(
                              Icons.north_west_rounded,
                              size: 14,
                              color: Color(0xFF9CA3AF),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (i != _suggestions.length - 1)
                      const Divider(height: 1, color: Color(0xFFF3F4F6)),
                  ],
                ],
              ),
            ),
          ],

          // 검색 결과 카드
          if (_hasSearched) ...[
            const SizedBox(height: 10),
            if (_searchResult == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  '일치하는 닉네임#태그 유저를 찾지 못했어요.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                ),
              )
            else
              _buildSearchResultTile(state, _searchResult!),
          ],

          // 2) 받은 친구 요청
          if (state.incomingRequests.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1, color: Color(0xFFF3F4F6)),
            ),
            Text(
              '받은 친구 요청 (${state.incomingRequests.length})',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppColors.protoHeading,
              ),
            ),
            const SizedBox(height: 8),
            for (final req in state.incomingRequests)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFFBF0),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    HaruChipIconViewer(
                      iconKey: req.fromUser.avatarIcon,
                      size: 26,
                      circular: true,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        req.fromUser.fullHandle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.protoHeading,
                        ),
                      ),
                    ),
                    ElevatedButton(
                      key: Key('friend_accept_request_${req.id}'),
                      onPressed: () async {
                        final res = await ref
                            .read(friendSystemProvider.notifier)
                            .acceptFriendRequest(req.id);
                        if (!context.mounted) return;
                        if (!res.ok && res.error != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(res.error!),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.chipYellowBg,
                        foregroundColor: AppColors.chipYellowText,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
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
                    const SizedBox(width: 4),
                    IconButton(
                      key: Key('friend_reject_request_${req.id}'),
                      tooltip: '거절',
                      onPressed: () async {
                        final res = await ref
                            .read(friendSystemProvider.notifier)
                            .rejectFriendRequest(req.id);
                        if (!context.mounted) return;
                        if (!res.ok && res.error != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(res.error!),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      },
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: Color(0xFF9CA3AF),
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFFE5E7EB)),
                      ),
                    ),
                  ],
                ),
              ),
          ],

          // 2-b) 보낸 친구 요청 (수락 전 회색/흐린 스타일로 `OOO 요청중...` + [취소] 제공)
          if (state.pendingRelationships.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Divider(height: 1, color: Color(0xFFF3F4F6)),
            ),
            Text(
              '보낸 친구 요청 (${state.pendingRelationships.length})',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppColors.protoHeading,
              ),
            ),
            const SizedBox(height: 8),
            for (final rel in state.pendingRelationships)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Opacity(
                      opacity: 0.5,
                      child: HaruChipIconViewer(
                        iconKey: rel.targetUser.avatarIcon,
                        size: 26,
                        circular: true,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${rel.targetUser.nickname} 요청중...',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                          Text(
                            rel.targetUser.fullHandle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      key: Key('friend_remind_request_${rel.targetUser.id}'),
                      onPressed: () async {
                        final res = await ref
                            .read(friendSystemProvider.notifier)
                            .remindFriendRequest(rel.targetUser.id);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(res.ok
                                ? '${rel.targetUser.fullHandle}님에게 다시 알렸어요.'
                                : (res.error ?? '다시 알림을 보내지 못했어요.')),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        '다시 알림',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.chipYellowText,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    TextButton(
                      key: Key('friend_cancel_request_${rel.targetUser.id}'),
                      onPressed: () async {
                        final res = await ref
                            .read(friendSystemProvider.notifier)
                            .cancelFriendRequest(rel.targetUser.id);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              res.ok
                                  ? '${rel.targetUser.fullHandle}님에게 보낸 요청을 취소했습니다.'
                                  : (res.error ?? '친구 요청을 취소하지 못했어요.'),
                            ),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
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
                          color: Color(0xFF6B7280),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: Color(0xFFF3F4F6)),
          ),

          // 3) 내 친구 목록 (N명)
          Text(
            '내 친구 목록 (${state.friends.length}명)',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppColors.protoHeading,
            ),
          ),
          const SizedBox(height: 8),
          if (state.friends.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text(
                '아직 등록된 친구가 없습니다.',
                style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
              ),
            )
          else
            for (final friend in state.friends)
              Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.cleanCanvasBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    HaruChipIconViewer(
                      iconKey: friend.avatarIcon,
                      size: 26,
                      circular: true,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.displayLabelFor(friend),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.protoHeading,
                        ),
                      ),
                    ),
                    IconButton(
                      key: Key('friend_alias_btn_${friend.uid}'),
                      tooltip: '별명 설정',
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 30, minHeight: 30),
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 16,
                        color: Color(0xFF8C7E6A),
                      ),
                      onPressed: () => _showAliasEditDialog(
                        context,
                        friend,
                        state.aliasFor(friend.uid),
                      ),
                    ),
                    PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        size: 18,
                        color: Color(0xFF6B7280),
                      ),
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      onSelected: (action) {
                        final notifier =
                            ref.read(friendSystemProvider.notifier);
                        if (action == 'alias') {
                          _showAliasEditDialog(
                            context,
                            friend,
                            state.aliasFor(friend.uid),
                          );
                        } else if (action == 'delete') {
                          notifier.removeFriend(friend.uid);
                        } else if (action == 'block') {
                          notifier.blockUser(friend);
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem<String>(
                          value: 'alias',
                          child: Text(
                            '별명 설정',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Text(
                            '친구 삭제',
                            style: TextStyle(fontSize: 13),
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'block',
                          child: Text(
                            '차단하기',
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFFE11D48),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: Color(0xFFF3F4F6)),
          ),

          // 4) 차단 목록 관리
          InkWell(
            onTap: () => setState(() => _showBlockedList = !_showBlockedList),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '차단 목록 관리 (${state.blockedUsers.length}명)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                  Icon(
                    _showBlockedList
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: const Color(0xFF9CA3AF),
                  ),
                ],
              ),
            ),
          ),
          if (_showBlockedList) ...[
            const SizedBox(height: 8),
            if (state.blockedUsers.isEmpty)
              const Text(
                '차단된 사용자가 없습니다.',
                style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
              )
            else
              for (final blocked in state.blockedUsers)
                Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          blocked.fullHandle,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF7F1D1D),
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => ref
                            .read(friendSystemProvider.notifier)
                            .unblockUser(blocked.uid),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          '차단 해제',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFE11D48),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
          ],
          ],
        ],
      ),
    );
  }

  Widget _buildSearchResultTile(FriendSystemState state, BattleTagUser user) {
    final alreadyFriend = state.isFriend(user.uid);
    final alreadySent = state.hasSentRequest(user.uid);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: alreadySent ? const Color(0xFFF3F4F6) : AppColors.cleanCanvasBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Opacity(
            opacity: alreadySent ? 0.5 : 1.0,
            child: HaruChipIconViewer(
              iconKey: user.avatarIcon,
              size: 28,
              circular: true,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              alreadySent ? '${user.nickname} 요청중...' : user.fullHandle,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: alreadySent
                    ? const Color(0xFF9CA3AF)
                    : AppColors.protoHeading,
              ),
            ),
          ),
          if (alreadyFriend)
            const Text(
              '이미 친구',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF2E6B3E),
              ),
            )
          else if (alreadySent)
            TextButton(
              key: Key('friend_search_cancel_request_${user.uid}'),
              onPressed: () async {
                final res = await ref
                    .read(friendSystemProvider.notifier)
                    .cancelFriendRequest(user.uid);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      res.ok
                          ? '${user.fullHandle}님에게 보낸 요청을 취소했습니다.'
                          : (res.error ?? '친구 요청을 취소하지 못했어요.'),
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
            )
          else
            ElevatedButton(
              key: const Key('friend_send_request_button'),
              onPressed: () async {
                final res = await ref
                    .read(friendSystemProvider.notifier)
                    .sendFriendRequest(user);
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(res.ok
                        ? '${user.fullHandle}님에게 친구 요청을 보냈습니다.'
                        : (res.error ?? '친구 요청을 보내지 못했어요.')),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.chipYellowBg,
                foregroundColor: AppColors.chipYellowText,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              child: const Text(
                '친구 요청',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
        ],
      ),
    );
  }
}

class _FriendAliasEditDialog extends ConsumerStatefulWidget {
  const _FriendAliasEditDialog({
    required this.friend,
    this.currentAlias,
  });

  final BattleTagUser friend;
  final String? currentAlias;

  @override
  ConsumerState<_FriendAliasEditDialog> createState() =>
      _FriendAliasEditDialogState();
}

class _FriendAliasEditDialogState
    extends ConsumerState<_FriendAliasEditDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.currentAlias ?? '');
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _cancel() {
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop();
  }

  void _save() {
    FocusScope.of(context).unfocus();
    ref
        .read(friendSystemProvider.notifier)
        .setFriendAlias(widget.friend.uid, _ctrl.text);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: const Text(
        '친구 별명 설정',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: AppColors.protoHeading,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${widget.friend.fullHandle}님에게 나만 볼 수 있는 별명을 지정할 수 있어요.',
            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('friend_alias_input'),
            controller: _ctrl,
            maxLength: 12,
            autofocus: true,
            decoration: InputDecoration(
              hintText: '별명 입력 (비우면 원래 닉네임 표시)',
              filled: true,
              fillColor: AppColors.cleanCanvasBg,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(11),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _cancel,
          child: const Text('취소', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          key: const Key('friend_alias_save_btn'),
          onPressed: _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.chipYellowBg,
            foregroundColor: AppColors.chipYellowText,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: const Text(
            '저장',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}
