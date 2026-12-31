import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/security/input_sanitizer.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';
import '../../../design_system/colors.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../friends/models/battle_tag_user.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 커플·군대·웨딩(단일 선택) 및 모임·일정방(다중 선택) 공용 인라인 친구 선택·추가 바텀시트.
///
/// - 기존 친구 시스템(`friendSystemProvider`)의 친구 목록·배틀태그/닉네임 검색·친구 요청/수락
///   메서드를 그대로 재사용한다 (백엔드 API·DB 구조 변경 없음).
/// - 이미 등록된 친구는 상단 목록에서 탭 한 번으로 즉시 선택할 수 있다.
/// - 검색창 입력 시 내 친구 목록을 실시간 필터링하는 동시에 전체 유저 검색 API를 호출해,
///   아직 친구가 아닌 유저도 `[친구 추가 후 초대]` 버튼으로 친구 추가와 초대를 한 번에 진행한다.
Future<List<BattleTagUser>?> showInlineFriendInviteSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  bool allowMultiSelect = false,
  bool friendsOnly = false,
  Set<String> excludedUids = const {},
  List<BattleTagUser> initialSelected = const [],
  String singleActionLabel = '연결',
  String multiSubmitLabelPrefix = '선택한 친구 초대',
}) {
  return showAppModalBottomSheet<List<BattleTagUser>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => InlineFriendInviteSheet(
      title: title,
      subtitle: subtitle,
      allowMultiSelect: allowMultiSelect,
      friendsOnly: friendsOnly,
      excludedUids: excludedUids,
      initialSelected: initialSelected,
      singleActionLabel: singleActionLabel,
      multiSubmitLabelPrefix: multiSubmitLabelPrefix,
    ),
  );
}

class InlineFriendInviteSheet extends ConsumerStatefulWidget {
  const InlineFriendInviteSheet({
    super.key,
    required this.title,
    this.subtitle,
    this.allowMultiSelect = false,
    this.friendsOnly = false,
    this.excludedUids = const {},
    this.initialSelected = const [],
    this.singleActionLabel = '연결',
    this.multiSubmitLabelPrefix = '선택한 친구 초대',
  });

  final String title;
  final String? subtitle;
  final bool allowMultiSelect;

  /// true 면 이미 친구로 수락되어 친구 목록에 떠 있는 사람만 선택 가능 (카테고리 연동 전제 조건)
  final bool friendsOnly;
  final Set<String> excludedUids;
  final List<BattleTagUser> initialSelected;
  final String singleActionLabel;
  final String multiSubmitLabelPrefix;

  @override
  ConsumerState<InlineFriendInviteSheet> createState() =>
      _InlineFriendInviteSheetState();
}

class _InlineFriendInviteSheetState
    extends ConsumerState<InlineFriendInviteSheet> {
  final TextEditingController _searchController = TextEditingController();
  final Map<String, BattleTagUser> _selectedUsers = {};
  final Set<String> _addingUids = {};

  Timer? _debounce;
  int _searchSeq = 0;
  String _query = '';
  bool _isSearchingRemote = false;
  bool _hasCompletedRemoteSearch = false;
  List<BattleTagUser> _remoteResults = const [];

  @override
  void initState() {
    super.initState();
    for (final user in widget.initialSelected) {
      if (!widget.excludedUids.contains(user.uid)) {
        _selectedUsers[user.uid] = user;
      }
    }
    Future.microtask(() {
      if (!mounted) return;
      ref.read(friendSystemProvider.notifier).refreshFromServer();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String raw) {
    final trimmed = raw.trim();
    setState(() => _query = trimmed);

    _debounce?.cancel();
    if (widget.friendsOnly) return;
    final compact = trimmed.replaceAll(' ', '');
    if (compact.length < 2) {
      _searchSeq++;
      setState(() {
        _isSearchingRemote = false;
        _hasCompletedRemoteSearch = false;
        _remoteResults = const [];
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 240), () {
      _runRemoteSearch(trimmed);
    });
  }

  Future<void> _runRemoteSearch(String rawQuery) async {
    final compact = rawQuery.replaceAll(' ', '');
    if (compact.length < 2) return;

    final seq = ++_searchSeq;
    setState(() => _isSearchingRemote = true);

    final notifier = ref.read(friendSystemProvider.notifier);
    final merged = <String, BattleTagUser>{};

    try {
      final suggestions = await notifier.suggestUsersByPrefix(
        rawQuery,
        limit: 8,
      );
      for (final u in suggestions) {
        merged[u.uid] = u;
      }
      if (rawQuery.contains('#')) {
        final exact = await notifier.searchByFullHandle(rawQuery);
        if (exact != null) {
          merged[exact.uid] = exact;
        }
      }
    } catch (_) {
      // 오프라인·검색 오류 시 로컬/기존 친구 필터링 결과만 안전하게 유지
    }

    if (!mounted || seq != _searchSeq) return;
    setState(() {
      _remoteResults = merged.values.toList(growable: false);
      _isSearchingRemote = false;
      _hasCompletedRemoteSearch = true;
    });
  }

  void _handleSelectFriend(BattleTagUser user) {
    if (!widget.allowMultiSelect) {
      Navigator.of(context).pop(<BattleTagUser>[user]);
      return;
    }
    setState(() {
      if (_selectedUsers.containsKey(user.uid)) {
        _selectedUsers.remove(user.uid);
      } else {
        _selectedUsers[user.uid] = user;
      }
    });
  }

  Future<void> _handleAddAndInvite(
    FriendSystemState state,
    BattleTagUser user,
  ) async {
    if (_addingUids.contains(user.uid)) return;
    setState(() => _addingUids.add(user.uid));

    try {
      final notifier = ref.read(friendSystemProvider.notifier);
      final rel = state.relationshipFor(user.uid);
      if (rel != null && rel.status == FriendStatus.incoming) {
        final res = await notifier.acceptFriendRequest(rel.id);
        if (!mounted) return;
        if (!res.ok) {
          if (res.error != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(res.error!),
                behavior: SnackBarBehavior.floating,
              ),
            );
          }
          return;
        }
      } else if (!state.isFriend(user.uid)) {
        await notifier.sendFriendRequest(user);
      }
      if (!mounted) return;

      if (!widget.allowMultiSelect) {
        Navigator.of(context).pop(<BattleTagUser>[user]);
        return;
      }

      setState(() {
        _selectedUsers[user.uid] = user;
      });
    } finally {
      if (mounted) {
        setState(() => _addingUids.remove(user.uid));
      }
    }
  }

  bool _matchesQuery(FriendSystemState state, BattleTagUser user, String q) {
    if (q.isEmpty) return true;
    final lower = q.toLowerCase();
    final alias = state.aliasFor(user.uid)?.toLowerCase() ?? '';
    return user.nickname.toLowerCase().contains(lower) ||
        user.tag.toLowerCase().contains(lower) ||
        user.fullHandle.toLowerCase().contains(lower) ||
        alias.contains(lower);
  }

  @override
  Widget build(BuildContext context) {
    final friendState = ref.watch(friendSystemProvider);
    final mediaQuery = MediaQuery.of(context);

    final allAvailableFriends = friendState.friends
        .where((f) => !widget.excludedUids.contains(f.uid))
        .toList(growable: false);

    final filteredFriends = allAvailableFriends
        .where((f) => _matchesQuery(friendState, f, _query))
        .toList(growable: false);

    final friendUidSet = allAvailableFriends.map((f) => f.uid).toSet();
    final myUid = friendState.myProfile.id;

    // 전체 유저 검색 결과 중 아직 내 친구가 아닌 유저만 하단 섹션에 노출
    final discoverableUsers = _remoteResults
        .where((u) =>
            u.uid != myUid &&
            !widget.excludedUids.contains(u.uid) &&
            !friendUidSet.contains(u.uid) &&
            !friendState.isBlocked(u.uid))
        .toList(growable: false);

    final compactQueryLen = _query.replaceAll(' ', '').length;

    return Padding(
      padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: mediaQuery.size.height * 0.85,
        ),
        child: Container(
          key: const Key('inline_friend_invite_sheet'),
          decoration: const BoxDecoration(
            color: AppColors.cleanWhiteBg,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 드래그 핸들
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 6),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // 상단 헤더
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.xs,
                    AppSpacing.xs,
                    AppSpacing.sm,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xs),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.title,
                                style: AppTypography.cardTitle.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.protoHeading,
                                ),
                              ),
                              if (widget.subtitle != null &&
                                  widget.subtitle!.isNotEmpty) ...[
                                const SizedBox(height: AppSpacing.xs),
                                Text(
                                  widget.subtitle!,
                                  style: AppTypography.label.copyWith(
                                    color: AppColors.protoSubtitle,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 20,
                          color: AppColors.protoRadioUnselected,
                        ),
                        tooltip: '닫기',
                        constraints: const BoxConstraints(
                          minWidth: AppSpacing.minTouchTarget,
                          minHeight: AppSpacing.minTouchTarget,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),

                // 배틀태그 / 닉네임 인라인 검색창
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    2,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  child: TextField(
                    key: const Key('inline_friend_invite_search_input'),
                    controller: _searchController,
                    inputFormatters: [
                      HaruInputSanitizer.battleTagInputFormatter,
                    ],
                    onChanged: _onQueryChanged,
                    onSubmitted: (v) {
                      _debounce?.cancel();
                      if (!widget.friendsOnly) {
                        _runRemoteSearch(v.trim());
                      }
                    },
                    decoration: InputDecoration(
                      hintText: widget.friendsOnly
                          ? '내 친구 목록에서 이름 또는 #태그 검색'
                          : '닉네임 또는 닉네임#태그로 검색 · 바로 추가',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: AppColors.protoRadioUnselected,
                      ),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 19,
                        color: AppColors.protoSubtitle,
                      ),
                      suffixIcon: _isSearchingRemote
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.chipGoldOutline,
                                ),
                              ),
                            )
                          : (_query.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.cancel_rounded,
                                    size: 17,
                                    color: AppColors.protoRadioUnselected,
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    _onQueryChanged('');
                                  },
                                )
                              : null),
                      filled: true,
                      fillColor: AppColors.cleanCanvasBg,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),

                const Divider(height: 1, color: AppColors.surfaceMuted),

                // 스크롤 영역: 상단(내 친구) + 하단(전체 유저 검색 결과)
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.lg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1) 내 친구 목록 섹션
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _query.isEmpty
                                  ? '내 친구 (${filteredFriends.length}명)'
                                  : '내 친구 검색 결과 (${filteredFriends.length}명)',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.protoHeading,
                              ),
                            ),
                            if (widget.allowMultiSelect &&
                                _selectedUsers.isNotEmpty)
                              Text(
                                '${_selectedUsers.length}명 선택됨',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.protoStepLabel,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        if (filteredFriends.isEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: 18,
                              horizontal: 14,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.cleanCanvasBg,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              widget.friendsOnly
                                  ? (_query.isEmpty
                                      ? '연동 요청할 수 있는 친구가 없어요.\n먼저 설정 → 친구에서 친구 요청을 수락해 친구가 되어주세요.'
                                      : '일치하는 내 친구가 없어요.\n친구 목록에 있는 사람에게만 연동 요청을 보낼 수 있어요.')
                                  : (_query.isEmpty
                                      ? '아직 등록된 친구가 없어요.\n위 검색창에 닉네임#태그를 입력해 바로 친구 추가 후 초대해 보세요.'
                                      : '일치하는 내 친구가 없어요.\n아래 전체 유저 검색 결과에서 바로 친구 추가 후 초대할 수 있어요.'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppColors.protoSubtitle,
                                height: 1.45,
                              ),
                            ),
                          )
                        else
                          for (final friend in filteredFriends)
                            _buildExistingFriendRow(friendState, friend),

                        // 2) 전체 유저 검색 결과 섹션 (friendsOnly 가 아닐 때만 2글자 이상 입력 시 표시)
                        if (!widget.friendsOnly && compactQueryLen >= 2) ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Divider(
                              height: 1,
                              color: AppColors.surfaceMuted,
                            ),
                          ),
                          Row(
                            children: [
                              const Text(
                                '전체 유저 검색 결과',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.protoHeading,
                                ),
                              ),
                              const SizedBox(width: 6),
                              if (_isSearchingRemote)
                                const Text(
                                  '검색 중...',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.protoSubtitle,
                                  ),
                                )
                              else
                                Text(
                                  '(${discoverableUsers.length}명)',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.protoSubtitle,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          if (discoverableUsers.isNotEmpty)
                            for (final user in discoverableUsers)
                              _buildDiscoverableUserRow(friendState, user)
                          else if (_isSearchingRemote)
                            const FriendSearchListSkeleton(itemCount: 3)
                          else if (_hasCompletedRemoteSearch &&
                              !_isSearchingRemote)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                vertical: 14,
                                horizontal: 14,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.cleanCanvasBg,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Text(
                                '추가로 초대할 수 있는 새로운 유저를 찾지 못했어요.\n닉네임 또는 닉네임#태그를 다시 확인해 주세요.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.protoSubtitle,
                                  height: 1.45,
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),

                // 다중 선택 모드 하단 선택 칩 미리보기 + 확인 버튼
                if (widget.allowMultiSelect) _buildMultiSelectFooter(friendState),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExistingFriendRow(
    FriendSystemState state,
    BattleTagUser friend,
  ) {
    final isSelected = _selectedUsers.containsKey(friend.uid);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: isSelected
            ? AppColors.chipYellowBg.withValues(alpha: 0.32)
            : AppColors.cleanCanvasBg,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          key: Key('inline_friend_row_${friend.uid}'),
          onTap: () => _handleSelectFriend(friend),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isSelected
                    ? AppColors.chipGoldOutline
                    : Colors.transparent,
                width: 1.2,
              ),
            ),
            child: Row(
              children: [
                HaruChipIconViewer(
                  iconKey: friend.avatarIcon,
                  size: 30,
                  circular: true,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    state.displayLabelFor(friend),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.protoHeading,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (widget.allowMultiSelect)
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.chipYellowBg
                          : AppColors.cleanWhiteBg,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.chipGoldOutline
                            : AppColors.border,
                        width: 1.4,
                      ),
                    ),
                    child: isSelected
                        ? const Icon(
                            Icons.check_rounded,
                            size: 15,
                            color: AppColors.chipYellowText,
                          )
                        : null,
                  )
                else
                  ElevatedButton(
                    onPressed: () => _handleSelectFriend(friend),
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
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      widget.singleActionLabel,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDiscoverableUserRow(
    FriendSystemState state,
    BattleTagUser user,
  ) {
    final rel = state.relationshipFor(user.uid);
    final isIncoming = rel?.status == FriendStatus.incoming;
    final isPending = rel?.status == FriendStatus.pending;
    final isSelected = _selectedUsers.containsKey(user.uid);
    final isBusy = _addingUids.contains(user.uid);

    return Container(
      key: Key('inline_discover_user_${user.uid}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isSelected
            ? AppColors.chipYellowBg.withValues(alpha: 0.32)
            : AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSelected ? AppColors.chipGoldOutline : AppColors.border,
          width: isSelected ? 1.2 : 1,
        ),
      ),
      child: Row(
        children: [
          HaruChipIconViewer(
            iconKey: user.avatarIcon,
            size: 30,
            circular: true,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.fullHandle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.protoHeading,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isIncoming
                      ? '나에게 친구 요청을 보낸 유저'
                      : (isPending ? '친구 요청 전송됨' : '아직 친구가 아닌 유저'),
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.protoSubtitle,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (widget.allowMultiSelect && isSelected)
            OutlinedButton.icon(
              onPressed: () => setState(() => _selectedUsers.remove(user.uid)),
              icon: const Icon(Icons.check_rounded, size: 14),
              label: const Text(
                '선택됨',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.chipYellowText,
                backgroundColor: AppColors.chipYellowBg,
                side: const BorderSide(color: AppColors.chipGoldOutline),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            )
          else
            ElevatedButton(
              key: Key('inline_friend_add_and_invite_${user.uid}'),
              onPressed: isBusy ? null : () => _handleAddAndInvite(state, user),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.chipYellowBg,
                foregroundColor: AppColors.chipYellowText,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: isBusy
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.chipYellowText,
                      ),
                    )
                  : Text(
                      isIncoming ? '수락 후 초대' : '친구 추가 후 초대',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
        ],
      ),
    );
  }

  Widget _buildMultiSelectFooter(FriendSystemState state) {
    final selectedList = _selectedUsers.values.toList(growable: false);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.lg,
      ),
      decoration: const BoxDecoration(
        color: AppColors.cleanWhiteBg,
        border: Border(top: BorderSide(color: AppColors.surfaceMuted)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (selectedList.isNotEmpty) ...[
            SizedBox(
              height: 34,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: selectedList.length,
                separatorBuilder: (_, __) => const SizedBox(width: 6),
                itemBuilder: (_, idx) {
                  final u = selectedList[idx];
                  return InputChip(
                    label: Text(
                      state.aliasFor(u.uid) ?? u.nickname,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.chipYellowText,
                      ),
                    ),
                    backgroundColor: AppColors.chipYellowBg,
                    deleteIconColor: AppColors.chipYellowText,
                    side: const BorderSide(color: AppColors.chipGoldOutline),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    onDeleted: () => setState(() => _selectedUsers.remove(u.uid)),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
          ],
          ElevatedButton(
            key: const Key('inline_friend_invite_confirm_btn'),
            onPressed: selectedList.isEmpty
                ? null
                : () => Navigator.of(context).pop(selectedList),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.chipYellowBg,
              foregroundColor: AppColors.chipYellowText,
              disabledBackgroundColor: AppColors.surfaceMuted,
              disabledForegroundColor: AppColors.protoRadioUnselected,
              elevation: 0,
              minimumSize: const Size(double.infinity, 46),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              selectedList.isEmpty
                  ? '초대할 친구를 선택해 주세요'
                  : '${widget.multiSubmitLabelPrefix} (${selectedList.length}명)',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
