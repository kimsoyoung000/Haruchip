import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/sample_data.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/typography.dart';
import '../../friends/models/battle_tag_user.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../shared/widgets/common_date_time_picker.dart';
import '../../shared/widgets/inline_friend_invite_sheet.dart';
import '../models/trip_item.dart';
import '../providers/travel_provider.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

CategoryThemeTokens get _travelTokens =>
    CategoryThemeRegistry.instance.activeTokensForKey('travel');
Color get _kSkyBg => _travelTokens.borderAndBadgeColor;
Color get _kSkyText => _travelTokens.accentTextColor;
Color get _kSkyBorder => _travelTokens.borderColor;

/// 새 여행 추가 / 여행 정보 수정 모달 (심플 3필드: 여행 명칭 · 여행 기간 · 동행 친구)
class AddTripModal extends ConsumerStatefulWidget {
  const AddTripModal({
    super.key,
    this.initialTrip,
    this.categoryId,
    this.initialDestination,
    this.initialStartDate,
    this.initialEndDate,
  });

  final TripItem? initialTrip;
  final String? categoryId;
  final String? initialDestination;
  final DateTime? initialStartDate;
  final DateTime? initialEndDate;

  static Future<TripItem?> show(
    BuildContext context, {
    TripItem? initialTrip,
    String? categoryId,
    String? initialDestination,
    DateTime? initialStartDate,
    DateTime? initialEndDate,
  }) {
    return showAppModalBottomSheet<TripItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => AddTripModal(
        initialTrip: initialTrip,
        categoryId: categoryId ?? initialTrip?.categoryId,
        initialDestination: initialDestination,
        initialStartDate: initialStartDate,
        initialEndDate: initialEndDate,
      ),
    );
  }

  @override
  ConsumerState<AddTripModal> createState() => _AddTripModalState();
}

class _AddTripModalState extends ConsumerState<AddTripModal> {
  late final TextEditingController _destinationController;
  late DateTime _startDate;
  late DateTime _endDate;
  late Set<String> _selectedFriendIds;
  late Map<String, String> _selectedNamesByUid;
  late List<String> _preservedOrphanNames;

  @override
  void initState() {
    super.initState();
    final trip = widget.initialTrip;
    final now = DateTime.now();

    _destinationController = TextEditingController(
      text: trip?.destination ?? widget.initialDestination ?? '',
    );
    _startDate = trip?.startDate ??
        widget.initialStartDate ??
        now.add(const Duration(days: 7));
    _endDate = trip?.endDate ??
        widget.initialEndDate ??
        _startDate.add(const Duration(days: 2));
    if (_endDate.isBefore(_startDate)) {
      _endDate = _startDate;
    }
    _selectedFriendIds = Set<String>.from(trip?.companionUserIds ?? const []);
    _selectedNamesByUid = {};
    if (trip != null) {
      for (int i = 0; i < trip.companionUserIds.length; i++) {
        if (i < trip.companionNames.length) {
          _selectedNamesByUid[trip.companionUserIds[i]] =
              trip.companionNames[i];
        }
      }
    }
    _preservedOrphanNames = List<String>.from(trip?.companionNames ?? const []);
  }

  @override
  void dispose() {
    _destinationController.dispose();
    super.dispose();
  }

  List<_SelectableCompanion> _loadAvailableFriends() {
    final friendState = ref.watch(friendSystemProvider);
    if (friendState.friends.isNotEmpty) {
      return friendState.friends
          .map(
            (f) => _SelectableCompanion(
              uid: f.uid,
              nickname: f.nickname,
            ),
          )
          .toList();
    }
    if (!showSampleData) return const [];
    return kDiscoverableSampleUsers
        .map(
          (u) => _SelectableCompanion(
            uid: u.uid,
            nickname: u.nickname,
          ),
        )
        .toList();
  }

  Future<void> _pickDateRange() async {
    final picked = await showCommonDateRangePickerModal(
      context,
      initialStartDate: _startDate,
      initialEndDate: _endDate,
      isAllDay: true,
      showAllDayToggle: false,
      accentColor: _kSkyText,
      title: '여행 기간 설정',
    );

    if (!mounted) return;
    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
    }
  }

  Future<void> _openFriendInviteSheet(
    List<_SelectableCompanion> availableFriends,
  ) async {
    final friendState = ref.read(friendSystemProvider);
    final knownByUid = <String, BattleTagUser>{
      if (showSampleData)
        for (final u in kDiscoverableSampleUsers) u.uid: u,
      for (final f in friendState.friends) f.uid: f,
    };

    final initialSelected = <BattleTagUser>[];
    for (final uid in _selectedFriendIds) {
      final known = knownByUid[uid];
      if (known != null) {
        initialSelected.add(known);
      } else {
        final fallback = _selectedNamesByUid[uid] ?? '동행 친구';
        initialSelected.add(
          BattleTagUser(uid: uid, nickname: fallback, tag: '0000'),
        );
      }
    }

    final result = await showInlineFriendInviteSheet(
      context,
      title: '동행 친구 초대',
      subtitle: '내 친구를 선택하거나 닉네임#태그로 검색해 바로 친구 추가 후 초대할 수 있어요.',
      allowMultiSelect: true,
      initialSelected: initialSelected,
      multiSubmitLabelPrefix: '동행 친구 선택',
    );
    if (!mounted || result == null) return;

    setState(() {
      _selectedFriendIds = result.map((u) => u.uid).toSet();
      _selectedNamesByUid = {
        for (final u in result) u.uid: u.nickname,
      };
    });
  }

  void _saveTrip(List<_SelectableCompanion> availableFriends) {
    final dest = _destinationController.text.trim();
    if (dest.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('여행 명칭을 입력해 주세요.')),
      );
      return;
    }

    final activeByUid = {
      for (final f in availableFriends) f.uid: f.nickname,
      ..._selectedNamesByUid,
    };

    // 현재 선택된 친구 닉네임 + 이미 친구 목록에서 삭제되었더라도 기존에 보존되어 있던 닉네임 유지
    final selectedNames = <String>[
      for (final uid in _selectedFriendIds)
        if (activeByUid[uid] != null) activeByUid[uid]!,
    ];

    final knownNicknames = activeByUid.values.toSet();
    final orphanPreserved = _preservedOrphanNames
        .where((name) => !knownNicknames.contains(name))
        .toList();

    final finalCompanionNames = <String>{
      ...selectedNames,
      ...orphanPreserved,
    }.toList();

    if (widget.initialTrip != null) {
      final updated = widget.initialTrip!.copyWith(
        destination: dest,
        startDate: _startDate,
        endDate: _endDate,
        companionUserIds: _selectedFriendIds.toList(),
        companionNames: finalCompanionNames,
      );
      ref.read(travelTripListProvider.notifier).updateTrip(updated);
      if (!updated.detachedFromShared && updated.companionUserIds.isNotEmpty) {
        final catId = updated.categoryId ?? widget.categoryId ?? 'travel';
        ref.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
              eventId: 'travel-trip-${updated.id}',
              categoryKey: 'travel',
              categoryId: catId,
              title: updated.destination,
              startDate: updated.startDate,
              endDate: updated.endDate,
              sourceType: 'travel_trip',
              isAllDay: true,
              targetUids: updated.companionUserIds,
              targetNames: updated.companionNames,
              explicitRoomId: 'travel_${catId}_${updated.id}',
            );
      }
      Navigator.of(context).pop(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('[$dest] 여행 정보가 수정되었습니다.')),
      );
    } else {
      final newTrip = TripItem(
        id: 'trip-${DateTime.now().millisecondsSinceEpoch}',
        destination: dest,
        startDate: _startDate,
        endDate: _endDate,
        themeColorHex: '#0369A1',
        companionUserIds: _selectedFriendIds.toList(),
        companionNames: finalCompanionNames,
        categoryId: widget.categoryId,
      );
      ref.read(travelTripListProvider.notifier).addTrip(newTrip);
      if (newTrip.companionUserIds.isNotEmpty) {
        final catId = newTrip.categoryId ?? widget.categoryId ?? 'travel';
        ref.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
              eventId: 'travel-trip-${newTrip.id}',
              categoryKey: 'travel',
              categoryId: catId,
              title: newTrip.destination,
              startDate: newTrip.startDate,
              endDate: newTrip.endDate,
              sourceType: 'travel_trip',
              isAllDay: true,
              targetUids: newTrip.companionUserIds,
              targetNames: newTrip.companionNames,
              explicitRoomId: 'travel_${catId}_${newTrip.id}',
            );
      }
      Navigator.of(context).pop(newTrip);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('[$dest] 여행이 등록되었습니다.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final availableFriends = _loadAvailableFriends();
    final durationDays = _endDate.difference(_startDate).inDays + 1;
    final nights = durationDays > 1 ? durationDays - 1 : 0;
    final startStr =
        '${_startDate.year}.${_startDate.month.toString().padLeft(2, '0')}.${_startDate.day.toString().padLeft(2, '0')}';
    final endStr =
        '${_endDate.year}.${_endDate.month.toString().padLeft(2, '0')}.${_endDate.day.toString().padLeft(2, '0')}';

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: EdgeInsets.fromLTRB(
        14,
        14,
        14,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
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
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.initialTrip != null ? '여행 정보 수정' : '새 여행 등록',
                  style: AppTypography.heading2.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.protoHeading,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => dismissBottomSheetSafely(context),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 1. 여행 명칭
            const Text(
              '여행 명칭',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF4B5563),
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              key: const Key('add_trip_destination_input'),
              controller: _destinationController,
              decoration: InputDecoration(
                hintText: '예: 제주도 힐링 여행, 경주 1박 2일',
                hintStyle:
                    const TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
                filled: true,
                fillColor: AppColors.protoBackground,
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: _kSkyText, width: 1.4),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 2. 여행 기간 (시작일 ~ 종료일)
            const Text(
              '여행 기간',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF4B5563),
              ),
            ),
            const SizedBox(height: 6),
            InkWell(
              key: const Key('add_trip_date_range_button'),
              onTap: _pickDateRange,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                decoration: BoxDecoration(
                  color: AppColors.protoBackground,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.calendar_today_rounded,
                          size: 16,
                          color: _kSkyText,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$startStr ~ $endStr',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.protoHeading,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _kSkyBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        nights > 0 ? '$nights박 $durationDays일' : '당일치기',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _kSkyText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 3. 동행 친구 선택 (공통 인라인 친구 검색·초대 시트 연결 + 선택 칩 해제)
            const Text(
              '동행 친구 선택 (선택)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF4B5563),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final uid in _selectedFriendIds)
                  Builder(
                    builder: (context) {
                      final matched = availableFriends
                          .where((f) => f.uid == uid)
                          .toList();
                      final label = matched.isNotEmpty
                          ? matched.first.nickname
                          : (_selectedNamesByUid[uid] ?? '동행 친구');
                      return Container(
                        padding: const EdgeInsets.fromLTRB(11, 6, 8, 6),
                        decoration: BoxDecoration(
                          color: _kSkyBg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: _kSkyBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.person_rounded,
                              size: 14,
                              color: _kSkyText,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _kSkyText,
                              ),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: () {
                                setState(() {
                                  _selectedFriendIds.remove(uid);
                                  _selectedNamesByUid.remove(uid);
                                });
                              },
                              borderRadius: BorderRadius.circular(999),
                              child: Icon(
                                Icons.close_rounded,
                                size: 14,
                                color: _kSkyText,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                InkWell(
                  key: const Key('add_trip_open_friend_invite_btn'),
                  onTap: () => _openFriendInviteSheet(availableFriends),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0xFFE5E8EB)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.person_add_alt_1_rounded,
                          size: 14,
                          color: Color(0xFF4B5563),
                        ),
                        SizedBox(width: 5),
                        Text(
                          '친구 검색 · 추가',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.protoHeading,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // 저장 버튼
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                key: const Key('add_trip_submit_button'),
                onPressed: () => _saveTrip(availableFriends),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kSkyBg,
                  foregroundColor: _kSkyText,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: _kSkyBorder),
                  ),
                ),
                child: Text(
                  widget.initialTrip != null ? '여행 정보 수정' : '여행 등록하기',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectableCompanion {
  const _SelectableCompanion({
    required this.uid,
    required this.nickname,
  });

  final String uid;
  final String nickname;
}
