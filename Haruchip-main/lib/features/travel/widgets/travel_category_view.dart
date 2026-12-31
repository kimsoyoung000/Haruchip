import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sample_data.dart';
import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_touch_target.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/typography.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';
import '../../friends/models/battle_tag_user.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../shared/widgets/inline_friend_invite_sheet.dart';
import '../../shared/widgets/smart_delete_confirmation_sheet.dart';
import '../../trash/logic/trash_service.dart';
import '../models/trip_item.dart';
import '../providers/travel_provider.dart';
import 'add_day_schedule_modal.dart';
import 'add_trip_modal.dart';
import 'trip_detail_sheet.dart';

CategoryThemeTokens get _travelTokens =>
    CategoryThemeRegistry.instance.activeTokensForKey('travel');
Color get _kSkyBg => _travelTokens.borderAndBadgeColor;
Color get _kSkySoftBg => _travelTokens.cardTintColor;
Color get _kSkyText => _travelTokens.accentTextColor;
Color get _kSkyBorder => _travelTokens.borderColor;
Color get _kDangerText => _travelTokens.subTones.statusDanger.foreground;
const Color _kCardBg = Color(0xFFFFFFFF);
const Color _kCardBorder = Color(0xFFE5E8EB);
const Color _kDivider = Color(0xFFF2F4F6);
const Color _kTitleText = Color(0xFF191F28);
const Color _kMutedText = Color(0xFF6B7280);
const Color _kMutedIcon = Color(0xFFB0B8C1);
const List<BoxShadow> _kSubtleCardShadow = [
  BoxShadow(
    color: Color(0x05000000),
    blurRadius: 6,
    offset: Offset(0, 2),
  ),
];

String _formatWon(int amount) {
  final str = amount.toString();
  final buffer = StringBuffer();
  for (int i = 0; i < str.length; i++) {
    final fromEnd = str.length - i;
    buffer.write(str[i]);
    if (fromEnd > 1 && fromEnd % 3 == 1) {
      buffer.write(',');
    }
  }
  buffer.write('원');
  return buffer.toString();
}

/// 하루칩 화이트 미니멀 여행 카테고리 메인 뷰
///
/// - 순백색(#FFFFFF) + 1px 보더(#E5E8EB) 기반의 깔끔한 일자별(Day 1, Day 2...) 타임라인 아코디언
/// - 여행(Trip) 단위 공통 인라인 친구 검색·초대 시트 연결 및 선택 친구 칩 표시/해제
/// - 독립 여행 가계부 (결제자 / 금액 / 항목 + 총 지출 & 1/N 정산)
/// - 1줄 접기/열기 심플 짐 싸기 + 직접 추가 + 이전 여행 짐 복사
/// - 종료 여행 자동 보관함([지난 여행 보관함]) & 동행 친구 이름 영구 보존
class TravelCategoryView extends ConsumerStatefulWidget {
  const TravelCategoryView({super.key, this.categoryId});

  final String? categoryId;

  @override
  ConsumerState<TravelCategoryView> createState() => _TravelCategoryViewState();
}

class _TravelCategoryViewState extends ConsumerState<TravelCategoryView> {
  String? _selectedTripId;
  int _activeSubTabIndex = 0; // 0: 일자별 일정, 1: 짐 싸기, 2: 여행 가계부
  final Map<String, Set<int>> _expandedDaysByTrip = {};

  final TextEditingController _packingInputController = TextEditingController();
  final TextEditingController _expenseDescController = TextEditingController();
  final TextEditingController _expenseAmountController =
      TextEditingController();
  String _selectedPayer = '나';

  @override
  void dispose() {
    _packingInputController.dispose();
    _expenseDescController.dispose();
    _expenseAmountController.dispose();
    super.dispose();
  }

  Set<int> _expandedDaysFor(String tripId) {
    return _expandedDaysByTrip.putIfAbsent(tripId, () => {1});
  }

  @override
  Widget build(BuildContext context) {
    final categoryId = widget.categoryId;
    final tokens = categoryId != null && categoryId.isNotEmpty
        ? ref.watch(
            categoryThemeTokensByIdProvider((
              categoryId: categoryId,
              categoryKey: 'travel',
            )),
          )
        : ref.watch(categoryThemeTokensByKeyProvider('travel'));
    final allTrips = categoryId != null && categoryId.isNotEmpty
        ? ref.watch(travelTripsForCategoryProvider(categoryId))
        : ref.watch(travelTripListProvider);
    final activeTrips = categoryId != null && categoryId.isNotEmpty
        ? ref.watch(activeTripsForCategoryProvider(categoryId))
        : ref.watch(activeTripsProvider);

    final availableFriends = _resolveAvailableFriends();

    // 선택된 활성 여행 결정
    TripItem? selectedTrip;
    if (activeTrips.isNotEmpty) {
      final matched = activeTrips.where((t) => t.id == _selectedTripId);
      selectedTrip = matched.isNotEmpty ? matched.first : activeTrips.first;
    }

    if (selectedTrip != null &&
        !selectedTrip.allParticipantNames.contains(_selectedPayer)) {
      _selectedPayer = '나';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (activeTrips.isEmpty)
          _buildEmptyActiveState(tokens)
        else ...[
          if (activeTrips.length > 1) ...[
            _buildTripSelectorChips(activeTrips, selectedTrip!, tokens),
            const SizedBox(height: 10),
          ],
          _buildActiveTripCard(
            context,
            trip: selectedTrip!,
            allTrips: allTrips,
            availableFriends: availableFriends,
            tokens: tokens,
          ),
        ],
        const SizedBox(height: 20),
      ],
    );
  }

  List<_CompanionCandidate> _resolveAvailableFriends() {
    final friendState = ref.watch(friendSystemProvider);
    if (friendState.friends.isNotEmpty) {
      return friendState.friends
          .map(
            (f) => _CompanionCandidate(
              uid: f.uid,
              nickname: f.nickname,
            ),
          )
          .toList();
    }
    if (!showSampleData) return const [];
    return kDiscoverableSampleUsers
        .map(
          (u) => _CompanionCandidate(
            uid: u.uid,
            nickname: u.nickname,
          ),
        )
        .toList();
  }

  /// 친구 목록에서 삭제된 친구라도 `trip.companionNames` 텍스트는 절대 지워지지 않고 보존 표시
  List<String> _resolveDisplayCompanionNames(
    TripItem trip,
    List<_CompanionCandidate> availableFriends,
  ) {
    final byUid = {for (final f in availableFriends) f.uid: f.nickname};
    final result = <String>[];
    for (final name in trip.companionNames) {
      final trimmed = name.trim();
      if (trimmed.isNotEmpty && !result.contains(trimmed)) {
        result.add(trimmed);
      }
    }
    for (final uid in trip.companionUserIds) {
      final nick = byUid[uid];
      if (nick != null && nick.trim().isNotEmpty && !result.contains(nick)) {
        result.add(nick);
      }
    }
    return result;
  }

  Widget _buildEmptyActiveState(CategoryThemeTokens tokens) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      decoration: BoxDecoration(
        color: _kCardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _kCardBorder, width: 1),
        boxShadow: _kSubtleCardShadow,
      ),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: tokens.cardTintColor,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.flight_takeoff_rounded,
              color: tokens.accentTextColor,
              size: 22,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            '예정된 여행이 없어요',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: _kTitleText,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            '우측 상단 + 버튼으로 새 여행을 등록해보세요',
            style: TextStyle(fontSize: 12.5, color: _kMutedText),
          ),
        ],
      ),
    );
  }

  Widget _buildTripSelectorChips(
    List<TripItem> activeTrips,
    TripItem selectedTrip,
    CategoryThemeTokens tokens,
  ) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final trip in activeTrips)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InkWell(
                onTap: () => setState(() {
                  _selectedTripId = trip.id;
                  _selectedPayer = '나';
                }),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: trip.id == selectedTrip.id
                        ? tokens.borderAndBadgeColor
                        : AppColors.cleanWhiteBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: trip.id == selectedTrip.id
                          ? tokens.accentTextColor
                          : const Color(0xFFE5E7EB),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        trip.destination,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: trip.id == selectedTrip.id
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: trip.id == selectedTrip.id
                              ? tokens.accentTextColor
                              : AppColors.protoHeading,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        trip.dDayBadge(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: trip.id == selectedTrip.id
                              ? tokens.accentTextColor
                              : const Color(0xFF6B7280),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildActiveTripCard(
    BuildContext context, {
    required TripItem trip,
    required List<TripItem> allTrips,
    required List<_CompanionCandidate> availableFriends,
    required CategoryThemeTokens tokens,
  }) {
    final nights = trip.durationInDays > 1 ? trip.durationInDays - 1 : 0;
    final durationLabel = nights > 0 ? '$nights박 ${trip.durationInDays}일' : '당일';
    final displayCompanions =
        _resolveDisplayCompanionNames(trip, availableFriends);
    final pendingTripRequests = ref.watch(
      friendSystemProvider.select((s) => s.pendingOutgoingTripRequests(trip.id)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. 상단 심플 여행 헤더 카드 (여행명 + 기간 + D-Day + 동행 친구 + 메뉴)
        Container(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          decoration: BoxDecoration(
            color: _kCardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _kCardBorder, width: 1),
            boxShadow: _kSubtleCardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          trip.destination,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.heading2.copyWith(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w700,
                            color: _kTitleText,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${trip.shortDateRangeText} · $durationLabel',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: _kMutedText,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _kSkyBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      trip.dDayBadge(),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _kSkyText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  _buildModernTripPopupMenu(context, trip),
                ],
              ),
              const SizedBox(height: 12),
              // 동행 친구 칩 영역 (선택된 친구 표시/해제 + 공통 인라인 친구 검색·초대)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final name in displayCompanions)
                    Container(
                      padding: const EdgeInsets.fromLTRB(9, 4, 6, 4),
                      decoration: BoxDecoration(
                        color: _kSkySoftBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _kSkyBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.person_rounded,
                            size: 13,
                            color: _kSkyText,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            name,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _kSkyText,
                            ),
                          ),
                          const SizedBox(width: 3),
                          InkWell(
                            key: Key('trip_remove_companion_${trip.id}_$name'),
                            onTap: () => _removeCompanionFromTrip(
                              trip,
                              name,
                              availableFriends,
                            ),
                            borderRadius: BorderRadius.circular(999),
                            child: Padding(
                              padding: EdgeInsets.all(1),
                              child: Icon(
                                Icons.close_rounded,
                                size: 13,
                                color: _kSkyText,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  for (final pending in pendingTripRequests)
                    Container(
                      key: Key('trip_pending_share_${trip.id}_${pending.id}'),
                      padding: const EdgeInsets.fromLTRB(9, 4, 6, 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFFD1D5DB)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.hourglass_top_rounded,
                            size: 12,
                            color: Color(0xFF9CA3AF),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            pending.outgoingPendingLabel,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF9CA3AF),
                            ),
                          ),
                          const SizedBox(width: 4),
                          InkWell(
                            key: Key(
                              'trip_cancel_pending_${trip.id}_${pending.id}',
                            ),
                            onTap: () async {
                              final res = await ref
                                  .read(friendSystemProvider.notifier)
                                  .cancelCategoryShareRequest(pending.id);
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    res.ok
                                        ? '${pending.toUser.nickname}님에게 보낸 여행 연동 요청을 취소했습니다.'
                                        : (res.error ?? '요청을 취소하지 못했어요.'),
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: const Color(0xFFD1D5DB),
                                ),
                              ),
                              child: const Text(
                                '취소',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF6B7280),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  InkWell(
                    key: Key('trip_add_companion_chip_${trip.id}'),
                    onTap: () => _openInlineCompanionInviteSheet(
                      context,
                      trip,
                      availableFriends,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4.5,
                      ),
                      decoration: BoxDecoration(
                        color: _kCardBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _kCardBorder),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.person_add_alt_1_rounded,
                            size: 13,
                            color: _kMutedText,
                          ),
                          SizedBox(width: 4),
                          Text(
                            '동행 친구 추가',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: _kTitleText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 내부 3탭 스위치: [일자별 일정] | [짐 싸기] | [여행 가계부] (보관함 상세 시트와 구조 통일)
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: tokens.cardTintColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: tokens.borderColor),
                ),
                child: Row(
                  children: [
                    _buildInnerTabButton(
                      key: const Key('travel_tab_itinerary'),
                      label: '일자별 일정',
                      isSelected: _activeSubTabIndex == 0,
                      tokens: tokens,
                      onTap: () => setState(() => _activeSubTabIndex = 0),
                    ),
                    _buildInnerTabButton(
                      key: const Key('travel_tab_packing'),
                      label: '짐 싸기',
                      badgeText: trip.totalPackingCount > 0
                          ? '${trip.completedPackingCount}/${trip.totalPackingCount}'
                          : null,
                      isSelected: _activeSubTabIndex == 1,
                      tokens: tokens,
                      onTap: () => setState(() => _activeSubTabIndex = 1),
                    ),
                    _buildInnerTabButton(
                      key: const Key('travel_tab_budget'),
                      label: '여행 가계부',
                      isSelected: _activeSubTabIndex == 2,
                      tokens: tokens,
                      onTap: () => setState(() => _activeSubTabIndex = 2),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. 메인 탭 컨텐츠 (일자별 일정 | 짐 싸기 | 여행 가계부)
        if (_activeSubTabIndex == 0)
          _buildDayAccordionSection(context, trip)
        else if (_activeSubTabIndex == 1)
          _buildPackingTabSection(context, trip, allTrips, tokens)
        else
          _buildTripBudgetSection(context, trip, displayCompanions),
      ],
    );
  }

  Widget _buildInnerTabButton({
    required Key key,
    required String label,
    String? badgeText,
    required bool isSelected,
    required CategoryThemeTokens tokens,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? _kCardBg : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: isSelected
                ? Border.all(color: tokens.borderColor, width: 0.8)
                : null,
            boxShadow: isSelected ? _kSubtleCardShadow : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: isSelected ? tokens.accentTextColor : _kMutedText,
                  ),
                ),
              ),
              if (badgeText != null) ...[
                const SizedBox(width: 4),
                Text(
                  badgeText,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: isSelected
                        ? tokens.accentTextColor.withValues(alpha: 0.8)
                        : _kMutedText,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModernTripPopupMenu(BuildContext context, TripItem trip) {
    return PopupMenuButton<String>(
      key: Key('trip_popup_menu_${trip.id}'),
      icon: const Icon(
        Icons.more_horiz_rounded,
        size: 20,
        color: Color(0xFF6B7280),
      ),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
      color: AppColors.cleanWhiteBg,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      shadowColor: const Color(0x1F000000),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFF1F5F9)),
      ),
      onSelected: (value) {
        if (value == 'edit') {
          AddTripModal.show(
            context,
            initialTrip: trip,
            categoryId: widget.categoryId,
          );
        } else if (value == 'delete') {
          _confirmDeleteTrip(context, trip);
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem<String>(
          value: 'edit',
          height: 40,
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 16, color: AppColors.protoHeading),
              SizedBox(width: 8),
              Text(
                '여행 정보 수정',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'delete',
          height: 40,
          child: Row(
            children: [
              Icon(Icons.delete_outline_rounded,
                  size: 16, color: _kDangerText),
              const SizedBox(width: 8),
              Text(
                '여행 삭제',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _kDangerText,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _confirmDeleteTrip(BuildContext context, TripItem trip) async {
    final tokens = ref.read(
      categoryThemeTokensByIdProvider((
        categoryId: trip.categoryId ?? widget.categoryId,
        categoryKey: 'travel',
      )),
    );
    final targets = <SmartDeleteTarget>[
      const SmartDeleteTarget(
        scope: DeleteTargetScope.personalCalendar,
        title: '내 캘린더',
        subtitle: '캘린더에 표시된 여행 기간 일정',
        initialSelected: true,
      ),
      const SmartDeleteTarget(
        scope: DeleteTargetScope.linkedCategory,
        title: '내 여행 목록에서만 삭제',
        subtitle: '상대방 데이터는 유지되며 내 휴지통에 30일 보관돼요',
        initialSelected: true,
      ),
      if (trip.linkedRoomId != null && trip.linkedRoomId!.isNotEmpty)
        const SmartDeleteTarget(
          scope: DeleteTargetScope.roomShared,
          title: '모임 공유 일정',
          subtitle: '연결된 모임방에 올라간 여행 공유 일정',
          initialSelected: false,
        ),
    ];

    final selection = await showSmartDeleteConfirmationSheet(
      context,
      itemTitle: trip.destination,
      targets: targets,
      themeTokens: tokens,
    );
    if (selection == null || !mounted) return;
    if (selection.deleteLinkedCategory || selection.deletePersonalCalendar) {
      final myUid = ref.read(friendSystemProvider).myProfile.id;
      ref.read(trashServiceProvider).trashTravelTrip(
            trip: trip,
            ownerUserId: myUid,
            deleteForCompanions: false,
            deleteRoomMirrors: selection.deleteRoomShared,
          );
    }
  }

  /// 일자별(Day 1, Day 2...) 접기/열기 타임라인 아코디언 + 드래그 순서 변경
  Widget _buildDayAccordionSection(BuildContext context, TripItem trip) {
    final expandedDays = _expandedDaysFor(trip.id);
    final totalDays = trip.durationInDays;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int day = 1; day <= totalDays; day++) ...[
          _buildSingleDayAccordion(
            context,
            trip: trip,
            dayNumber: day,
            isExpanded: expandedDays.contains(day),
            onToggle: () {
              setState(() {
                if (expandedDays.contains(day)) {
                  expandedDays.remove(day);
                } else {
                  expandedDays.add(day);
                }
              });
            },
          ),
          if (day < totalDays) const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _buildSingleDayAccordion(
    BuildContext context, {
    required TripItem trip,
    required int dayNumber,
    required bool isExpanded,
    required VoidCallback onToggle,
  }) {
    final dayDate = trip.startDate.add(Duration(days: dayNumber - 1));
    final dateLabel =
        '${dayDate.month}.${dayDate.day.toString().padLeft(2, '0')}';
    final dayItems =
        trip.daySchedules.where((s) => s.dayNumber == dayNumber).toList();

    return Container(
      decoration: BoxDecoration(
        color: _kCardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kCardBorder, width: 1),
        boxShadow: _kSubtleCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Day 헤더 (탭하여 접기/열기 + 우측 + 일정 버튼으로 추가 통일)
          InkWell(
            key: Key('day_accordion_header_$dayNumber'),
            onTap: onToggle,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.xs,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3.5,
                          ),
                          decoration: BoxDecoration(
                            color: _kSkyBg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            'Day $dayNumber',
                            style: AppTypography.label.copyWith(
                              fontWeight: FontWeight.w800,
                              color: _kSkyText,
                            ),
                          ),
                        ),
                        Text(
                          dateLabel,
                          style: AppTypography.label.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _kTitleText,
                          ),
                        ),
                        Text(
                          '일정 ${dayItems.length}개',
                          style: AppTypography.label.copyWith(
                            fontSize: 11.5,
                            color: _kMutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  InkWell(
                    key: Key('day_add_schedule_btn_$dayNumber'),
                    onTap: () => AddDayScheduleModal.show(
                      context,
                      trip: trip,
                      dayNumber: dayNumber,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4.5,
                      ),
                      decoration: BoxDecoration(
                        color: _kSkySoftBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _kSkyBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded, size: 13.5, color: _kSkyText),
                          const SizedBox(width: 2),
                          Text(
                            '일정',
                            style: AppTypography.label.copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _kSkyText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs + 2),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: _kMutedIcon,
                  ),
                ],
              ),
            ),
          ),

          if (isExpanded) ...[
            const Divider(height: 1, thickness: 1, color: _kDivider),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: dayItems.isEmpty
                  ? _buildEmptyDayPlaceholder(context, trip, dayNumber)
                  : ReorderableListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      proxyDecorator: (child, index, animation) {
                        return Material(
                          color: _kCardBg,
                          elevation: 3,
                          shadowColor: const Color(0x1A000000),
                          borderRadius: BorderRadius.circular(12),
                          child: child,
                        );
                      },
                      itemCount: dayItems.length,
                      // ignore: deprecated_member_use
                      onReorder: (oldIndex, newIndex) {
                        ref
                            .read(travelTripListProvider.notifier)
                            .reorderDaySchedules(
                              trip.id,
                              dayNumber,
                              oldIndex,
                              newIndex,
                            );
                      },
                      itemBuilder: (ctx, index) {
                        final item = dayItems[index];
                        final isLast = index == dayItems.length - 1;
                        return Column(
                          key: ValueKey('day_sched_${item.id}'),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildScheduleRowCard(
                              context,
                              trip: trip,
                              item: item,
                              index: index,
                            ),
                            if (!isLast)
                              const Divider(
                                height: 1,
                                thickness: 1,
                                color: _kDivider,
                              ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEmptyDayPlaceholder(
    BuildContext context,
    TripItem trip,
    int dayNumber,
  ) {
    return InkWell(
      onTap: () => AddDayScheduleModal.show(
        context,
        trip: trip,
        dayNumber: dayNumber,
      ),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_circle_outline_rounded, size: 15, color: _kSkyText),
            SizedBox(width: 6),
            Text(
              '이 날의 첫 일정을 추가해보세요',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: _kMutedText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScheduleRowCard(
    BuildContext context, {
    required TripItem trip,
    required DayScheduleItem item,
    required int index,
  }) {
    final transportSummary = item.transportSummary;
    final subtitleParts = <String>[
      if (item.time != null && item.time!.trim().isNotEmpty) item.time!.trim(),
      if (item.location != null && item.location!.trim().isNotEmpty)
        item.location!.trim(),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 타임라인 순번 뱃지
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _kSkySoftBg,
              shape: BoxShape.circle,
            ),
            child: Text(
              '${index + 1}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: _kSkyText,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              onTap: () => AddDayScheduleModal.show(
                context,
                trip: trip,
                dayNumber: item.dayNumber,
                initialItem: item,
              ),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _kTitleText,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (subtitleParts.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitleParts.join(' · '),
                        style: const TextStyle(
                          fontSize: 12,
                          color: _kMutedText,
                        ),
                      ),
                    ],
                    if (transportSummary != null) ...[
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7.5,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: _kSkySoftBg,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: _kSkyBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 1.5),
                              child: Icon(
                                item.transportType == ScheduleTransportType.flight
                                    ? Icons.flight_rounded
                                    : Icons.train_rounded,
                                size: 12,
                                color: _kSkyText,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Flexible(
                              child: Text(
                                transportSummary,
                                softWrap: true,
                                style: AppTypography.label.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: _kSkyText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            onPressed: () => ref
                .read(travelTripListProvider.notifier)
                .deleteDaySchedule(trip.id, item.id),
            icon: const Icon(
              Icons.close_rounded,
              size: 16,
              color: _kMutedIcon,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            tooltip: '일정 삭제',
          ),
          ReorderableDragStartListener(
            index: index,
            child: const Padding(
              padding: EdgeInsets.only(left: 2),
              child: Icon(
                Icons.drag_indicator_rounded,
                size: 18,
                color: _kMutedIcon,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 독립 여행 가계부 탭 (결제자 · 금액 · 항목 + 총 지출 & 1/N 정산)
  Widget _buildTripBudgetSection(
    BuildContext context,
    TripItem trip,
    List<String> displayCompanions,
  ) {
    final participants = ['나', ...displayCompanions];
    if (!participants.contains(_selectedPayer)) {
      _selectedPayer = '나';
    }
    final total = trip.totalExpenseAmount;
    final perPerson = participants.isEmpty
        ? total
        : (total / participants.length).round();

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: _kCardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _kCardBorder, width: 1),
        boxShadow: _kSubtleCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 정산 요약 배너
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: _kSkySoftBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _kSkyBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '총 지출 금액',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatWon(total),
                        key: const Key('travel_budget_total_text'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.protoHeading,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(width: 1, height: 30, color: _kSkyBorder),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '1인당 정산 (${participants.length}명)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _kSkyText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatWon(perPerson),
                        key: const Key('travel_budget_per_person_text'),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: _kSkyText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 결제자 선택 칩
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const Text(
                  '결제자',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF6B7280),
                  ),
                ),
                const SizedBox(width: 8),
                for (final name in participants)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      onTap: () => setState(() => _selectedPayer = name),
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _selectedPayer == name
                              ? _kSkyBg
                              : AppColors.protoBackground,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: _selectedPayer == name
                                ? _kSkyText
                                : const Color(0xFFE5E7EB),
                          ),
                        ),
                        child: Text(
                          name,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: _selectedPayer == name
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: _selectedPayer == name
                                ? _kSkyText
                                : AppColors.protoHeading,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // 항목 + 금액 + 등록
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  key: const Key('travel_expense_desc_input'),
                  controller: _expenseDescController,
                  style: const TextStyle(fontSize: 12.5),
                  decoration: InputDecoration(
                    hintText: '항목 (예: 흑돼지 저녁)',
                    hintStyle:
                        const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.protoBackground,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                flex: 2,
                child: TextField(
                  key: const Key('travel_expense_amount_input'),
                  controller: _expenseAmountController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(fontSize: 12.5),
                  decoration: InputDecoration(
                    hintText: '금액(원)',
                    hintStyle:
                        const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                    isDense: true,
                    filled: true,
                    fillColor: AppColors.protoBackground,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                key: const Key('travel_expense_add_button'),
                onTap: () => _handleAddExpense(trip),
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: _kSkyBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _kSkyBorder),
                  ),
                  child: Text(
                    '추가',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _kSkyText,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (trip.expenses.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Text(
                  '아직 등록된 지출 내역이 없어요',
                  style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                ),
              ),
            )
          else
            Column(
              children: [
                const Divider(height: 1, thickness: 1, color: _kDivider),
                for (int i = 0; i < trip.expenses.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _kSkySoftBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            trip.expenses[i].payerName,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _kSkyText,
                            ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            trip.expenses[i].description,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: _kTitleText,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatWon(trip.expenses[i].amount),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: _kTitleText,
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => ref
                              .read(travelTripListProvider.notifier)
                              .deleteExpense(trip.id, trip.expenses[i].id),
                          borderRadius: BorderRadius.circular(999),
                          child: const Padding(
                            padding: EdgeInsets.all(2),
                            child: Icon(
                              Icons.close_rounded,
                              size: 15,
                              color: _kMutedIcon,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i < trip.expenses.length - 1)
                    const Divider(height: 1, thickness: 1, color: _kDivider),
                ],
              ],
            ),
        ],
      ),
    );
  }

  void _handleAddExpense(TripItem trip) {
    final desc = _expenseDescController.text.trim();
    final cleanedAmount =
        _expenseAmountController.text.replaceAll(',', '').trim();
    final amount = int.tryParse(cleanedAmount) ?? 0;
    if (desc.isEmpty || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('항목 내용과 1원 이상의 금액을 입력해 주세요.')),
      );
      return;
    }
    ref.read(travelTripListProvider.notifier).addExpense(
          trip.id,
          TripExpenseItem(
            id: 'exp-${DateTime.now().microsecondsSinceEpoch}',
            payerName: _selectedPayer,
            amount: amount,
            description: desc,
            createdAt: DateTime.now(),
          ),
        );
    _expenseDescController.clear();
    _expenseAmountController.clear();
  }

  /// 2번째 탭 전용: 짐 싸기 체크리스트 (직접 추가 + 이전 여행 짐 복사)
  Widget _buildPackingTabSection(
    BuildContext context,
    TripItem trip,
    List<TripItem> allTrips,
    CategoryThemeTokens tokens,
  ) {
    final otherTrips = allTrips
        .where((t) => t.id != trip.id && t.packingList.isNotEmpty)
        .toList();

    return Container(
      key: const Key('travel_packing_tab_section'),
      decoration: BoxDecoration(
        color: _kCardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kCardBorder, width: 1),
        boxShadow: _kSubtleCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.luggage_rounded,
                        size: 17,
                        color: tokens.accentTextColor,
                      ),
                      const SizedBox(width: AppSpacing.sm - 1),
                      Flexible(
                        child: Text(
                          '짐 싸기 (${trip.completedPackingCount}/${trip.totalPackingCount})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.body.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.protoHeading,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (otherTrips.isNotEmpty)
                  TextButton(
                    key: const Key('copy_previous_packing_button'),
                    onPressed: () => _showCopyPackingDialog(
                      context,
                      trip,
                      otherTrips,
                    ),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: tokens.accentTextColor,
                    ),
                    child: Text(
                      '이전 여행 짐 복사',
                      style: AppTypography.label.copyWith(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: tokens.accentTextColor,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('travel_packing_direct_input'),
                        controller: _packingInputController,
                        style: const TextStyle(fontSize: 12.5),
                        onSubmitted: (_) => _submitPackingItem(trip.id),
                        decoration: InputDecoration(
                          hintText: '직접 챙길 짐 추가',
                          hintStyle: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF9CA3AF),
                          ),
                          isDense: true,
                          filled: true,
                          fillColor: AppColors.protoBackground,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 9,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      key: const Key('travel_packing_add_button'),
                      onTap: () => _submitPackingItem(trip.id),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.borderAndBadgeColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: tokens.borderColor),
                        ),
                        child: Text(
                          '추가',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: tokens.accentTextColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (trip.packingList.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Center(
                      child: Text(
                        '챙길 짐을 직접 추가하거나 이전 여행에서 복사해보세요',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF9CA3AF),
                        ),
                      ),
                    ),
                  )
                else
                  Column(
                    children: [
                      for (final item in trip.packingList)
                        InkWell(
                          onTap: () => ref
                              .read(travelTripListProvider.notifier)
                              .togglePackingItem(trip.id, item.id),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 6,
                              horizontal: 2,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  item.isChecked
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  size: 18,
                                  color: item.isChecked
                                      ? tokens.accentTextColor
                                      : const Color(0xFFCBD5E1),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    item.title,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                      color: item.isChecked
                                          ? const Color(0xFF9CA3AF)
                                          : AppColors.protoHeading,
                                      decoration: item.isChecked
                                          ? TextDecoration.lineThrough
                                          : TextDecoration.none,
                                    ),
                                  ),
                                ),
                                InkWell(
                                  onTap: () => ref
                                      .read(travelTripListProvider.notifier)
                                      .removePackingItem(trip.id, item.id),
                                  child: const Padding(
                                    padding: EdgeInsets.all(4),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 15,
                                      color: Color(0xFF9CA3AF),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _submitPackingItem(String tripId) {
    final text = _packingInputController.text.trim();
    if (text.isEmpty) return;
    ref.read(travelTripListProvider.notifier).addPackingItem(tripId, text);
    _packingInputController.clear();
  }

  void _showCopyPackingDialog(
    BuildContext context,
    TripItem targetTrip,
    List<TripItem> otherTrips,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cleanWhiteBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          '이전 여행 짐 복사',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: otherTrips.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, idx) {
              final source = otherTrips[idx];
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  source.destination,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  '${source.shortDateRangeText} · ${source.packingList.length}개 항목',
                  style: const TextStyle(fontSize: 11.5),
                ),
                trailing: Icon(
                  Icons.copy_rounded,
                  size: 16,
                  color: _kSkyText,
                ),
                onTap: () {
                  ref
                      .read(travelTripListProvider.notifier)
                      .copyPackingListFrom(targetTrip.id, source.id);
                  Navigator.of(ctx).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('[${source.destination}] 짐 목록을 복사했습니다.'),
                    ),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('닫기'),
          ),
        ],
      ),
    );
  }

  /// 여행 칩의 × 버튼으로 특정 동행 친구만 간편 해제
  void _removeCompanionFromTrip(
    TripItem trip,
    String targetName,
    List<_CompanionCandidate> availableFriends,
  ) {
    final uidsToRemove = availableFriends
        .where((f) => f.nickname.trim() == targetName.trim())
        .map((f) => f.uid)
        .toSet();

    final nextIds = trip.companionUserIds
        .where((uid) => !uidsToRemove.contains(uid))
        .toList();
    final nextNames = trip.companionNames
        .where((n) => n.trim() != targetName.trim())
        .toList();

    ref.read(travelTripListProvider.notifier).setCompanions(
          trip.id,
          nextIds,
          companionNames: nextNames,
        );
  }

  /// 여행 1건 연동 요청 시트 호출 (친구로 수락된 내 친구 목록에서만 선택 → 수락 전 `OOO님 요청중...` 표시)
  Future<void> _openInlineCompanionInviteSheet(
    BuildContext context,
    TripItem trip,
    List<_CompanionCandidate> availableFriends,
  ) async {
    final friendState = ref.read(friendSystemProvider);
    final pendingUids = friendState
        .pendingOutgoingTripRequests(trip.id)
        .map((r) => r.toUser.id)
        .toSet();
    final excluded = <String>{
      ...trip.companionUserIds,
      ...pendingUids,
    };

    final selectedUsers = await showInlineFriendInviteSheet(
      context,
      title: '${trip.destination} 여행 연동 요청',
      subtitle: '이 여행 일정 1개만 친구와 연동됩니다. 내 친구 목록에서 선택해 주세요.',
      allowMultiSelect: true,
      friendsOnly: true,
      excludedUids: excluded,
      multiSubmitLabelPrefix: '여행 연동 요청 보내기',
    );
    if (!mounted || selectedUsers == null || selectedUsers.isEmpty) return;

    final notifier = ref.read(friendSystemProvider.notifier);
    var sentCount = 0;
    String? lastError;
    for (final user in selectedUsers) {
      final res = await notifier.sendCategoryShareRequest(
        categoryKey: 'travel',
        categoryId: widget.categoryId ?? trip.categoryId,
        categoryName: '여행',
        target: user,
        trip: trip,
      );
      if (res.ok) {
        sentCount++;
      } else {
        lastError = res.error;
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(this.context).showSnackBar(
      SnackBar(
        content: Text(
          sentCount > 0
              ? '친구 $sentCount명에게 [${trip.destination}] 여행 연동 요청을 보냈어요.'
              : (lastError ?? '여행 연동 요청을 보내지 못했어요.'),
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

class _CompanionCandidate {
  const _CompanionCandidate({
    required this.uid,
    required this.nickname,
  });

  final String uid;
  final String nickname;
}

/// 상단 AppBar 보관함 아이콘 탭 시 열리는 [지난 여행 보관함] 바텀시트
Future<void> showTravelArchiveSheet(
  BuildContext context, {
  String? categoryId,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TravelArchiveModalSheet(categoryId: categoryId),
  );
}

class _TravelArchiveModalSheet extends ConsumerWidget {
  const _TravelArchiveModalSheet({this.categoryId});

  final String? categoryId;

  List<String> _resolveDisplayCompanions(
    TripItem trip,
    FriendSystemState friendState,
  ) {
    final byUid = <String, String>{
      if (showSampleData)
        for (final u in kDiscoverableSampleUsers) u.uid: u.nickname,
      for (final f in friendState.friends) f.uid: f.nickname,
    };
    final result = <String>[];
    for (final name in trip.companionNames) {
      final trimmed = name.trim();
      if (trimmed.isNotEmpty && !result.contains(trimmed)) {
        result.add(trimmed);
      }
    }
    for (final uid in trip.companionUserIds) {
      final nick = byUid[uid];
      if (nick != null && nick.trim().isNotEmpty && !result.contains(nick)) {
        result.add(nick);
      }
    }
    return result;
  }

  Future<void> _confirmDeleteArchivedTrip(
    BuildContext context,
    WidgetRef ref,
    TripItem trip,
    CategoryThemeTokens tokens,
  ) async {
    final targets = <SmartDeleteTarget>[
      const SmartDeleteTarget(
        scope: DeleteTargetScope.personalCalendar,
        title: '내 캘린더',
        initialSelected: true,
      ),
      const SmartDeleteTarget(
        scope: DeleteTargetScope.linkedCategory,
        title: '지난 여행 보관함 (내 목록에서만 삭제)',
        subtitle: '상대방 기록은 유지되며 내 휴지통에 30일 보관돼요',
        initialSelected: true,
      ),
      if (trip.linkedRoomId != null && trip.linkedRoomId!.isNotEmpty)
        const SmartDeleteTarget(
          scope: DeleteTargetScope.roomShared,
          title: '모임 공유 일정',
          initialSelected: false,
        ),
    ];

    final selection = await showSmartDeleteConfirmationSheet(
      context,
      itemTitle: trip.destination,
      targets: targets,
      themeTokens: tokens,
    );
    if (selection == null) return;
    if (selection.deleteLinkedCategory || selection.deletePersonalCalendar) {
      final myUid = ref.read(friendSystemProvider).myProfile.id;
      ref.read(trashServiceProvider).trashTravelTrip(
            trip: trip,
            ownerUserId: myUid,
            deleteForCompanions: false,
            deleteRoomMirrors: selection.deleteRoomShared,
          );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catId = categoryId;
    final tokens = catId != null && catId.isNotEmpty
        ? ref.watch(
            categoryThemeTokensByIdProvider((
              categoryId: catId,
              categoryKey: 'travel',
            )),
          )
        : ref.watch(categoryThemeTokensByKeyProvider('travel'));
    final archivedTrips = catId != null && catId.isNotEmpty
        ? ref.watch(archivedTripsForCategoryProvider(catId))
        : ref.watch(archivedTripsProvider);
    final friendState = ref.watch(friendSystemProvider);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      child: Container(
        key: const Key('travel_archive_modal_sheet'),
        decoration: const BoxDecoration(
          color: _kCardBg,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: AppSpacing.sm),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      size: 18,
                      color: tokens.accentTextColor,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      '지난 여행 보관함',
                      style: AppTypography.sectionTitle.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: _kTitleText,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: tokens.borderAndBadgeColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${archivedTrips.length}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: tokens.accentTextColor,
                        ),
                      ),
                    ),
                    const Spacer(),
                    AppTouchTarget(
                      onTap: () => Navigator.of(context).pop(),
                      child: const Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: _kMutedText,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, thickness: 1, color: _kDivider),
              if (archivedTrips.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: AppSpacing.xl,
                    horizontal: AppSpacing.lg,
                  ),
                  child: Column(
                    children: [
                      Icon(
                        Icons.inventory_2_outlined,
                        size: 32,
                        color: _kMutedIcon,
                      ),
                      SizedBox(height: AppSpacing.sm),
                      Text(
                        '지난 여행 기록이 아직 없어요',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _kTitleText,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        '종료일이 지난 여행이 자동으로 보관됩니다',
                        style: TextStyle(fontSize: 12, color: _kMutedText),
                      ),
                    ],
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.xs,
                      AppSpacing.lg,
                      AppSpacing.lg,
                    ),
                    itemCount: archivedTrips.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, thickness: 1, color: _kDivider),
                    itemBuilder: (ctx, i) {
                      final trip = archivedTrips[i];
                      final companions =
                          _resolveDisplayCompanions(trip, friendState);
                      final subtitle = companions.isEmpty
                          ? trip.dateRangeText
                          : '${trip.dateRangeText} · 동행 ${companions.join(', ')}';

                      return InkWell(
                        key: Key('travel_archive_item_${trip.id}'),
                        onTap: () => TripDetailSheet.show(context, trip.id),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      trip.destination,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: _kTitleText,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      subtitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: _kMutedText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  size: 17,
                                  color: _kMutedText,
                                ),
                                tooltip: '여행 수정',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                onPressed: () => AddTripModal.show(
                                  context,
                                  initialTrip: trip,
                                  categoryId: catId ?? trip.categoryId,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 17,
                                  color: _kMutedText,
                                ),
                                tooltip: '여행 삭제',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 32,
                                ),
                                onPressed: () => _confirmDeleteArchivedTrip(
                                  context,
                                  ref,
                                  trip,
                                  tokens,
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: _kMutedIcon,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
