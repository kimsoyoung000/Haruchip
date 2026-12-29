import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../shared/widgets/smart_delete_confirmation_sheet.dart';
import '../../trash/logic/trash_service.dart';
import '../models/trip_item.dart';
import '../providers/travel_provider.dart';
import 'add_day_schedule_modal.dart';
import 'add_trip_modal.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

CategoryThemeTokens get _travelTokens =>
    CategoryThemeRegistry.instance.activeTokensForKey('travel');
Color get _kSkyBg => _travelTokens.borderAndBadgeColor;
Color get _kSkySoftBg => _travelTokens.cardTintColor;
Color get _kSkyText => _travelTokens.accentTextColor;
Color get _kSkyBorder => _travelTokens.borderColor;
Color get _kDangerText => _travelTokens.subTones.statusDanger.foreground;

String _formatDetailWon(int amount) {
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

/// 단일 여행 상세 바텀시트 (지난 여행 보관함 열람 및 빠른 편집용)
/// - Day별 일정 아코디언 / 심플 짐 싸기 / 여행 가계부
class TripDetailSheet extends ConsumerStatefulWidget {
  const TripDetailSheet({
    super.key,
    required this.tripId,
  });

  final String tripId;

  static Future<void> show(BuildContext context, String tripId) {
    return showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TripDetailSheet(tripId: tripId),
    );
  }

  @override
  ConsumerState<TripDetailSheet> createState() => _TripDetailSheetState();
}

class _TripDetailSheetState extends ConsumerState<TripDetailSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _packingInputController = TextEditingController();
  final Set<int> _expandedDays = {1};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _packingInputController.dispose();
    super.dispose();
  }

  Future<void> _confirmDeleteTrip(TripItem trip) async {
    final companionLabel = trip.companionNames.isNotEmpty
        ? trip.companionNames.join(', ')
        : '${trip.companionUserIds.length}명';
    final targets = <SmartDeleteTarget>[
      const SmartDeleteTarget(
        scope: DeleteTargetScope.personalCalendar,
        title: '내 캘린더',
        initialSelected: true,
      ),
      const SmartDeleteTarget(
        scope: DeleteTargetScope.linkedCategory,
        title: '지난 여행 보관함 (내 목록)',
        subtitle: '휴지통으로 이동하며 30일 이내 개별 복구 가능',
        initialSelected: true,
      ),
      if (trip.linkedRoomId != null && trip.linkedRoomId!.isNotEmpty)
        const SmartDeleteTarget(
          scope: DeleteTargetScope.roomShared,
          title: '모임 공유 일정',
          initialSelected: false,
        ),
      if (trip.companionUserIds.isNotEmpty)
        SmartDeleteTarget(
          scope: DeleteTargetScope.sharedPartnerOrCompanions,
          title: '동행인($companionLabel) 보관함에서도 함께 삭제',
          subtitle: '해제하면 내 보관함에서만 삭제되고 동행인 기록은 그대로 남아요',
          initialSelected: false,
        ),
    ];

    final selection = await showSmartDeleteConfirmationSheet(
      context,
      itemTitle: trip.destination,
      targets: targets,
    );
    if (selection == null || !mounted) return;
    if (selection.deleteLinkedCategory || selection.deletePersonalCalendar) {
      final myUid = ref.read(friendSystemProvider).myProfile.id;
      ref.read(trashServiceProvider).trashTravelTrip(
            trip: trip,
            ownerUserId: myUid,
            deleteForCompanions: selection.deleteForSharedOthers,
            deleteRoomMirrors: selection.deleteRoomShared,
          );
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(travelTripListProvider);
    final matches = trips.where((t) => t.id == widget.tripId);
    if (matches.isEmpty) {
      return const SizedBox.shrink();
    }
    final trip = matches.first;

    return Container(
      height: MediaQuery.sizeOf(context).height * 0.82,
      decoration: const BoxDecoration(
        color: AppColors.protoBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
            decoration: const BoxDecoration(
              color: AppColors.cleanWhiteBg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5E7EB),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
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
                          const SizedBox(height: 2),
                          Text(
                            trip.companionNames.isNotEmpty
                                ? '${trip.dateRangeText} · 동행 ${trip.companionNames.join(', ')}'
                                : trip.dateRangeText,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF6B7280),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _kSkyBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        trip.dDayBadge(),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: _kSkyText,
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: const Icon(
                        Icons.more_vert_rounded,
                        size: 20,
                        color: Color(0xFF6B7280),
                      ),
                      color: AppColors.cleanWhiteBg,
                      surfaceTintColor: Colors.transparent,
                      elevation: 4,
                      shadowColor: const Color(0x1F000000),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: const BorderSide(color: Color(0xFFF1F5F9)),
                      ),
                      onSelected: (val) {
                        if (val == 'edit') {
                          AddTripModal.show(context, initialTrip: trip);
                        } else if (val == 'delete') {
                          _confirmDeleteTrip(trip);
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem<String>(
                          value: 'edit',
                          height: 40,
                          child: Text(
                            '여행 정보 수정',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        PopupMenuItem<String>(
                          value: 'delete',
                          height: 40,
                          child: Text(
                            '여행 삭제',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: _kDangerText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TabBar(
                  controller: _tabController,
                  labelColor: _kSkyText,
                  unselectedLabelColor: const Color(0xFF6B7280),
                  indicatorColor: _kSkyText,
                  labelStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                  tabs: const [
                    Tab(text: '일자별 일정'),
                    Tab(text: '짐 싸기'),
                    Tab(text: '가계부'),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _buildDayTab(trip),
                _buildPackingTab(trip),
                _buildBudgetTab(trip),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayTab(TripItem trip) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        for (int day = 1; day <= trip.durationInDays; day++) ...[
          _buildDayAccordion(trip, day),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _buildDayAccordion(TripItem trip, int dayNumber) {
    final isExpanded = _expandedDays.contains(dayNumber);
    final items =
        trip.daySchedules.where((s) => s.dayNumber == dayNumber).toList();

    return Container(
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(14),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () {
              setState(() {
                if (isExpanded) {
                  _expandedDays.remove(dayNumber);
                } else {
                  _expandedDays.add(dayNumber);
                }
              });
            },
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
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _kSkyText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '일정 ${items.length}개',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => AddDayScheduleModal.show(
                      context,
                      trip: trip,
                      dayNumber: dayNumber,
                    ),
                    icon: Icon(Icons.add_rounded,
                        size: 18, color: _kSkyText),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                  ),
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
            if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  '등록된 일정이 없습니다.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    for (int i = 0; i < items.length; i++) ...[
                      Row(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _kSkyBg,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '${i + 1}',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: _kSkyText,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  items[i].title,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.protoHeading,
                                  ),
                                ),
                                if (items[i].time != null ||
                                    items[i].location != null)
                                  Text(
                                    [
                                      if (items[i].time != null) items[i].time!,
                                      if (items[i].location != null)
                                        items[i].location!,
                                    ].join(' · '),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: Color(0xFF6B7280),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (i < items.length - 1) const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildPackingTab(TripItem trip) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.cleanWhiteBg,
            borderRadius: BorderRadius.circular(14),
            boxShadow: AppLayoutTokens.luxuryCardShadow,
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _packingInputController,
                      style: const TextStyle(fontSize: 12.5),
                      decoration: InputDecoration(
                        hintText: '직접 챙길 짐 추가',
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
                  ElevatedButton(
                    onPressed: () {
                      final text = _packingInputController.text.trim();
                      if (text.isEmpty) return;
                      ref
                          .read(travelTripListProvider.notifier)
                          .addPackingItem(trip.id, text);
                      _packingInputController.clear();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _kSkyBg,
                      foregroundColor: _kSkyText,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(color: _kSkyBorder),
                      ),
                    ),
                    child: const Text(
                      '추가',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              for (final item in trip.packingList)
                InkWell(
                  onTap: () => ref
                      .read(travelTripListProvider.notifier)
                      .togglePackingItem(trip.id, item.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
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
                              fontSize: 13,
                              color: item.isChecked
                                  ? const Color(0xFF9CA3AF)
                                  : AppColors.protoHeading,
                              decoration: item.isChecked
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBudgetTab(TripItem trip) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.cleanWhiteBg,
            borderRadius: BorderRadius.circular(14),
            boxShadow: AppLayoutTokens.luxuryCardShadow,
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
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
                              color: Color(0xFF6B7280),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _formatDetailWon(trip.totalExpenseAmount),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.protoHeading,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '1인당 정산 (${trip.participantCount}명)',
                            style: TextStyle(
                              fontSize: 11,
                              color: _kSkyText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _formatDetailWon(trip.perPersonExpenseAmount),
                            style: TextStyle(
                              fontSize: 15,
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
              if (trip.expenses.isEmpty)
                const Text(
                  '등록된 지출 내역이 없습니다.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
                )
              else
                for (final exp in trip.expenses)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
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
                            style: TextStyle(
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
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          _formatDetailWon(exp.amount),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      ],
    );
  }
}
