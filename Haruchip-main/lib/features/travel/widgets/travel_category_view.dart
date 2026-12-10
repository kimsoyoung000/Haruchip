import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../models/trip_item.dart';
import '../providers/travel_provider.dart';
import 'add_day_schedule_modal.dart';
import 'add_trip_modal.dart';
import 'trip_detail_sheet.dart';

const Color _kSkyBg = Color(0xFFE0F2FE);
const Color _kSkySoftBg = Color(0xFFF0F9FF);
const Color _kSkyText = Color(0xFF0369A1);
const Color _kSkyBorder = Color(0xFFBAE6FD);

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

/// 하루칩 파스텔 스카이블루 여행 카테고리 메인 뷰
///
/// - 일자별 일정(Day 1, Day 2...) 최상단 아코디언 + 동선 순번 칩 + 드래그 순서 변경 + 중간 추가
/// - 독립 여행 가계부 (결제자 / 금액 / 항목 + 총 지출 & 1/N 정산)
/// - 1줄 접기/열기 심플 짐 싸기 + 직접 추가 + 이전 여행 짐 복사
/// - 종료 여행 자동 보관함([지난 여행 보관함]) & 동행 친구 이름 영구 보존
class TravelCategoryView extends ConsumerStatefulWidget {
  const TravelCategoryView({super.key});

  @override
  ConsumerState<TravelCategoryView> createState() => _TravelCategoryViewState();
}

class _TravelCategoryViewState extends ConsumerState<TravelCategoryView> {
  String? _selectedTripId;
  int _activeSubTabIndex = 0; // 0: 일자별 일정, 1: 여행 가계부
  final Map<String, Set<int>> _expandedDaysByTrip = {};
  bool _isPackingExpanded = false;
  bool _isArchiveExpanded = false;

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
    final allTrips = ref.watch(travelTripListProvider);
    final activeTrips = ref.watch(activeTripsProvider);
    final archivedTrips = ref.watch(archivedTripsProvider);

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
          _buildEmptyActiveState()
        else ...[
          if (activeTrips.length > 1) ...[
            _buildTripSelectorChips(activeTrips, selectedTrip!),
            const SizedBox(height: 10),
          ],
          _buildActiveTripCard(
            context,
            trip: selectedTrip!,
            allTrips: allTrips,
            availableFriends: availableFriends,
          ),
        ],
        if (archivedTrips.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildArchiveSection(context, archivedTrips, availableFriends),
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

  Widget _buildEmptyActiveState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _kSkyBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.flight_takeoff_rounded,
              color: _kSkyText,
              size: 22,
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            '예정된 여행이 없어요',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.protoHeading,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            '우측 상단 + 버튼으로 새 여행을 등록해보세요',
            style: TextStyle(fontSize: 12, color: Color(0xFF8E8E93)),
          ),
        ],
      ),
    );
  }

  Widget _buildTripSelectorChips(
    List<TripItem> activeTrips,
    TripItem selectedTrip,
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
                        ? _kSkyBg
                        : AppColors.cleanWhiteBg,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: trip.id == selectedTrip.id
                          ? _kSkyText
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
                              ? _kSkyText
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
                              ? _kSkyText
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
  }) {
    final nights = trip.durationInDays > 1 ? trip.durationInDays - 1 : 0;
    final durationLabel = nights > 0 ? '$nights박 ${trip.durationInDays}일' : '당일';
    final displayCompanions =
        _resolveDisplayCompanionNames(trip, availableFriends);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. 상단 심플 여행 헤더 카드 (여행명 + 기간 + D-Day + 동행 친구 + 메뉴)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.cleanWhiteBg,
            borderRadius: BorderRadius.circular(16),
            boxShadow: AppLayoutTokens.luxuryCardShadow,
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
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: AppColors.protoHeading,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${trip.shortDateRangeText} · $durationLabel',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFF6B7280),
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
                      style: const TextStyle(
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
              const SizedBox(height: 10),
              // 동행 친구 칩 영역 (보존된 이름 + 동행 추가)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final name in displayCompanions)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _kSkySoftBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _kSkyBorder),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.person_rounded,
                            size: 13,
                            color: _kSkyText,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _kSkyText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  InkWell(
                    key: Key('trip_add_companion_chip_${trip.id}'),
                    onTap: () => _showCompanionPickerModal(
                      context,
                      trip,
                      availableFriends,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.protoBackground,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: const Color(0xFFE5E7EB)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.person_add_alt_1_rounded,
                            size: 13,
                            color: Color(0xFF4B5563),
                          ),
                          SizedBox(width: 4),
                          Text(
                            '동행 친구 추가',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF4B5563),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 내부 2탭 스위치: [일자별 일정] | [여행 가계부]
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppColors.protoBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _buildInnerTabButton(
                      key: const Key('travel_tab_itinerary'),
                      label: '일자별 일정',
                      isSelected: _activeSubTabIndex == 0,
                      onTap: () => setState(() => _activeSubTabIndex = 0),
                    ),
                    _buildInnerTabButton(
                      key: const Key('travel_tab_budget'),
                      label: '여행 가계부',
                      isSelected: _activeSubTabIndex == 1,
                      onTap: () => setState(() => _activeSubTabIndex = 1),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. 메인 탭 컨텐츠 (일자별 일정 우선 배치 / 여행 가계부)
        if (_activeSubTabIndex == 0)
          _buildDayAccordionSection(context, trip)
        else
          _buildTripBudgetSection(context, trip, displayCompanions),

        const SizedBox(height: 10),

        // 3. 심플 1줄 접기/열기 짐 싸기 체크리스트
        _buildCompactPackingCard(context, trip, allTrips),
      ],
    );
  }

  Widget _buildInnerTabButton({
    required Key key,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? AppColors.cleanWhiteBg : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: isSelected ? AppLayoutTokens.luxuryCardShadow : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              color: isSelected ? _kSkyText : const Color(0xFF6B7280),
            ),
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
          AddTripModal.show(context, initialTrip: trip);
        } else if (value == 'delete') {
          _confirmDeleteTrip(context, trip);
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem<String>(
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
                  size: 16, color: Color(0xFFEF4444)),
              SizedBox(width: 8),
              Text(
                '여행 삭제',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFEF4444),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _confirmDeleteTrip(BuildContext context, TripItem trip) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.cleanWhiteBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          '여행 삭제',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        content: Text(
          '[${trip.destination}] 여행을 삭제할까요?',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () {
              ref.read(travelTripListProvider.notifier).deleteTrip(trip.id);
              Navigator.of(ctx).pop();
            },
            style:
                TextButton.styleFrom(foregroundColor: const Color(0xFFEF4444)),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
  }

  /// 일자별(Day 1, Day 2...) 접기/열기 아코디언 + 동선 순번 칩 + 드래그 순서 변경 + 중간 추가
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
          if (day < totalDays) const SizedBox(height: 8),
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
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(14),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Day 헤더 (탭하여 접기/열기)
          InkWell(
            key: Key('day_accordion_header_$dayNumber'),
            onTap: onToggle,
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _kSkyBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Day $dayNumber',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _kSkyText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    dateLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '일정 ${dayItems.length}개',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF9CA3AF),
                    ),
                  ),
                  const Spacer(),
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
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _kSkySoftBg,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: _kSkyBorder),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded, size: 13, color: _kSkyText),
                          SizedBox(width: 2),
                          Text(
                            '일정',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _kSkyText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: const Color(0xFF6B7280),
                  ),
                ],
              ),
            ),
          ),

          if (isExpanded) ...[
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: dayItems.isEmpty
                  ? _buildEmptyDayPlaceholder(context, trip, dayNumber)
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 동선 순번 칩 프리뷰 (① → ② → ③)
                        _buildRouteSequencePreview(dayItems),
                        const SizedBox(height: 10),

                        // 드래그 앤 드롭 순서 변경 + 중간 추가(+) 지원 리스트
                        ReorderableListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          buildDefaultDragHandles: false,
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
                            return Column(
                              key: ValueKey('day_sched_${item.id}'),
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildScheduleRowCard(
                                  context,
                                  trip: trip,
                                  item: item,
                                  index: index,
                                ),
                                _buildInlineInsertBar(
                                  context,
                                  trip: trip,
                                  dayNumber: dayNumber,
                                  insertIndex: index + 1,
                                ),
                              ],
                            );
                          },
                        ),
                      ],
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
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.protoBackground,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_circle_outline_rounded, size: 15, color: _kSkyText),
            SizedBox(width: 6),
            Text(
              '이 날의 첫 일정을 추가해보세요',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF6B7280),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 지도 외부 유료 API 없이 동선 순번(① → ② → ③)을 한눈에 보여주는 라인 칩 프리뷰
  Widget _buildRouteSequencePreview(List<DayScheduleItem> dayItems) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: _kSkySoftBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kSkyBorder),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (int i = 0; i < dayItems.length; i++) ...[
              Container(
                width: 18,
                height: 18,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: _kSkyText,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${i + 1}',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Text(
                dayItems[i].title,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.protoHeading,
                ),
              ),
              if (i < dayItems.length - 1) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    size: 13,
                    color: _kSkyText,
                  ),
                ),
              ],
            ],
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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.protoBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEDF2F7)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 동선 순번 뱃지
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: _kSkyBg,
              shape: BoxShape.circle,
            ),
            child: Text(
              '${index + 1}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: _kSkyText,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: () => AddDayScheduleModal.show(
                context,
                trip: trip,
                dayNumber: item.dayNumber,
                initialItem: item,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.protoHeading,
                    ),
                  ),
                  if (subtitleParts.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.join(' · '),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF6B7280),
                      ),
                    ),
                  ],
                  if (transportSummary != null) ...[
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _kSkyBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            item.transportType == ScheduleTransportType.flight
                                ? Icons.flight_rounded
                                : Icons.train_rounded,
                            size: 12,
                            color: _kSkyText,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            transportSummary,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _kSkyText,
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
          IconButton(
            onPressed: () => ref
                .read(travelTripListProvider.notifier)
                .deleteDaySchedule(trip.id, item.id),
            icon: const Icon(
              Icons.close_rounded,
              size: 16,
              color: Color(0xFF9CA3AF),
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            tooltip: '일정 삭제',
          ),
          ReorderableDragStartListener(
            index: index,
            child: const Padding(
              padding: EdgeInsets.only(left: 2),
              child: Icon(
                Icons.drag_indicator_rounded,
                size: 18,
                color: Color(0xFF9CA3AF),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 일정과 일정 사이에 새 일정을 바로 삽입할 수 있는 미니 '+' 버튼 바
  Widget _buildInlineInsertBar(
    BuildContext context, {
    required TripItem trip,
    required int dayNumber,
    required int insertIndex,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Center(
        child: InkWell(
          key: Key('insert_schedule_day_${dayNumber}_at_$insertIndex'),
          onTap: () => AddDayScheduleModal.show(
            context,
            trip: trip,
            dayNumber: dayNumber,
            insertAtDayIndex: insertIndex,
          ),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.add_rounded, size: 13, color: Color(0xFF94A3B8)),
                SizedBox(width: 2),
                Text(
                  '중간 추가',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
        ),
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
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
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _kSkyText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatWon(perPerson),
                        key: const Key('travel_budget_per_person_text'),
                        style: const TextStyle(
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
                  child: const Text(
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
                for (final exp in trip.expenses)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.protoBackground,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _kSkyBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              exp.payerName,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _kSkyText,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              exp.description,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.protoHeading,
                              ),
                            ),
                          ),
                          Text(
                            _formatWon(exp.amount),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.protoHeading,
                            ),
                          ),
                          const SizedBox(width: 4),
                          InkWell(
                            onTap: () => ref
                                .read(travelTripListProvider.notifier)
                                .deleteExpense(trip.id, exp.id),
                            child: const Padding(
                              padding: EdgeInsets.all(2),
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
    );
  }

  void _handleAddExpense(TripItem trip) {
    final desc = _expenseDescController.text.trim();
    final amount = int.tryParse(_expenseAmountController.text.trim()) ?? 0;
    if (desc.isEmpty || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('항목 내용과 금액을 입력해 주세요.')),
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

  /// 심플 1줄 접기/열기 짐 싸기 체크리스트 (카테고리 분류·게이지 제거, 직접 추가 + 이전 여행 짐 복사)
  Widget _buildCompactPackingCard(
    BuildContext context,
    TripItem trip,
    List<TripItem> allTrips,
  ) {
    final otherTrips = allTrips
        .where((t) => t.id != trip.id && t.packingList.isNotEmpty)
        .toList();

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(14),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const Key('travel_packing_toggle_header'),
            onTap: () =>
                setState(() => _isPackingExpanded = !_isPackingExpanded),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  const Icon(
                    Icons.luggage_rounded,
                    size: 17,
                    color: _kSkyText,
                  ),
                  const SizedBox(width: 7),
                  Text(
                    '짐 싸기 (${trip.completedPackingCount}/${trip.totalPackingCount})',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.protoHeading,
                    ),
                  ),
                  const Spacer(),
                  if (otherTrips.isNotEmpty)
                    TextButton(
                      key: const Key('copy_previous_packing_button'),
                      onPressed: () =>
                          _showCopyPackingDialog(context, trip, otherTrips),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minimumSize: const Size(0, 24),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        foregroundColor: _kSkyText,
                      ),
                      child: const Text(
                        '이전 여행 짐 복사',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  const SizedBox(width: 4),
                  Icon(
                    _isPackingExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: const Color(0xFF6B7280),
                  ),
                ],
              ),
            ),
          ),
          if (_isPackingExpanded) ...[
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
                            color: _kSkyBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _kSkyBorder),
                          ),
                          child: const Text(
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
                  const SizedBox(height: 8),
                  if (trip.packingList.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Center(
                        child: Text(
                          '챙길 짐을 직접 추가하거나 이전 여행에서 복사해보세요',
                          style:
                              TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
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
                                vertical: 5,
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
                                        ? _kSkyText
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
                                      padding: EdgeInsets.all(2),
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
                trailing: const Icon(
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

  /// 종료일이 지난 여행 자동 보관함([지난 여행 보관함])
  Widget _buildArchiveSection(
    BuildContext context,
    List<TripItem> archivedTrips,
    List<_CompanionCandidate> availableFriends,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(14),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const Key('travel_archive_toggle_header'),
            onTap: () =>
                setState(() => _isArchiveExpanded = !_isArchiveExpanded),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  const Icon(
                    Icons.inventory_2_outlined,
                    size: 16,
                    color: Color(0xFF6B7280),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    '지난 여행 보관함 (${archivedTrips.length})',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF4B5563),
                    ),
                  ),
                  const Spacer(),
                  Icon(
                    _isArchiveExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: const Color(0xFF6B7280),
                  ),
                ],
              ),
            ),
          ),
          if (_isArchiveExpanded) ...[
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Column(
                children: [
                  for (final trip in archivedTrips) ...[
                    InkWell(
                      onTap: () => TripDetailSheet.show(context, trip.id),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.protoBackground,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    trip.destination,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.protoHeading,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _buildArchivedSubtitle(
                                      trip,
                                      availableFriends,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFF6B7280),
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
                    ),
                    if (trip.id != archivedTrips.last.id)
                      const SizedBox(height: 6),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _buildArchivedSubtitle(
    TripItem trip,
    List<_CompanionCandidate> availableFriends,
  ) {
    final companions = _resolveDisplayCompanionNames(trip, availableFriends);
    if (companions.isEmpty) {
      return trip.dateRangeText;
    }
    return '${trip.dateRangeText} · 동행 ${companions.join(', ')}';
  }

  void _showCompanionPickerModal(
    BuildContext context,
    TripItem trip,
    List<_CompanionCandidate> availableFriends,
  ) {
    final selectedIds = Set<String>.from(trip.companionUserIds);
    final knownNicknames = availableFriends.map((f) => f.nickname).toSet();
    final preservedOrphans = trip.companionNames
        .where((name) => !knownNicknames.contains(name))
        .toList();

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (modalCtx, setModalState) {
          return Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 20),
            decoration: const BoxDecoration(
              color: AppColors.cleanWhiteBg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5E7EB),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const Text(
                  '동행 친구 선택',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.protoHeading,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  '선택된 친구 이름은 친구가 삭제되어도 여행 기록에 안전하게 보존됩니다.',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF6B7280)),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final friend in availableFriends)
                      InkWell(
                        onTap: () {
                          setModalState(() {
                            if (selectedIds.contains(friend.uid)) {
                              selectedIds.remove(friend.uid);
                            } else {
                              selectedIds.add(friend.uid);
                            }
                          });
                        },
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: selectedIds.contains(friend.uid)
                                ? _kSkyBg
                                : AppColors.protoBackground,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: selectedIds.contains(friend.uid)
                                  ? _kSkyText
                                  : const Color(0xFFE5E7EB),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                selectedIds.contains(friend.uid)
                                    ? Icons.check_circle_rounded
                                    : Icons.person_outline_rounded,
                                size: 15,
                                color: selectedIds.contains(friend.uid)
                                    ? _kSkyText
                                    : const Color(0xFF6B7280),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                friend.nickname,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: selectedIds.contains(friend.uid)
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: selectedIds.contains(friend.uid)
                                      ? _kSkyText
                                      : AppColors.protoHeading,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  key: const Key('companion_picker_save_button'),
                  onPressed: () {
                    final byUid = {
                      for (final f in availableFriends) f.uid: f.nickname,
                    };
                    final names = <String>[
                      for (final uid in selectedIds)
                        if (byUid[uid] != null) byUid[uid]!,
                      ...preservedOrphans,
                    ];
                    ref.read(travelTripListProvider.notifier).setCompanions(
                          trip.id,
                          selectedIds.toList(),
                          companionNames: names,
                        );
                    Navigator.of(ctx).pop();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kSkyBg,
                    foregroundColor: _kSkyText,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: _kSkyBorder),
                    ),
                  ),
                  child: const Text(
                    '선택 완료',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          );
        },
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
