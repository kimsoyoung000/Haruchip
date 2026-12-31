import 'dart:async';
import '../../../core/sample_data.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_touch_target.dart';
import '../../../design_system/app_typography.dart';
import '../../../design_system/colors.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../categories/models/category.dart';
import '../../categories/providers/category_provider.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../shared/widgets/add_event_bottom_sheet.dart';
import '../../trash/models/trash_item.dart';
import '../../trash/providers/trash_provider.dart';
import '../data/calendar_mock_data.dart';
import '../data/room_remote.dart';
import '../logic/calendar_event_actions.dart';
import '../logic/korean_calendar_holidays.dart';
import '../models/calendar_event.dart';
import '../models/schedule_room.dart';
import '../providers/calendar_display_settings_provider.dart';
import '../providers/schedule_room_provider.dart';
import '../widgets/add_room_notice_dialog.dart';
import '../widgets/add_room_vote_dialog.dart';
import '../widgets/month_grid.dart';
import '../widgets/room_availability_month_grid.dart';
import '../widgets/room_management_drawer.dart';
import 'settlement_screen.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 모임 상세 화면 (공유 캘린더 · 일정 조율 · 공지/투표 · 스마트 정산)
class ScheduleRoomDetailScreen extends ConsumerStatefulWidget {
  const ScheduleRoomDetailScreen({super.key, required this.roomId});

  final String roomId;

  @override
  ConsumerState<ScheduleRoomDetailScreen> createState() =>
      _ScheduleRoomDetailScreenState();
}

class _ScheduleRoomDetailScreenState
    extends ConsumerState<ScheduleRoomDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late DateTime _focusedMonth;
  late DateTime _selectedCalendarDate;
  final Map<String, TextEditingController> _commentControllers = {};
  final Set<String> _expandedSettlementAccordions = {};

  /// 일정 조율 탭에서 저장 전 임시로 고른 내 가능 날짜 (null = 저장된 값 그대로)
  Set<String>? _draftMyDates;
  final _meetingCommentController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    final today = DateTime.now();
    _focusedMonth = DateTime(today.year, today.month, 1);
    _selectedCalendarDate = DateTime(today.year, today.month, today.day);
  }

  @override
  void dispose() {
    _tabController.dispose();
    for (final c in _commentControllers.values) {
      c.dispose();
    }
    _meetingCommentController.dispose();
    super.dispose();
  }

  Color _hexToColor(String hex) {
    final clean = hex.replaceAll('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }

  void _previousMonth() {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1, 1);
    });
  }

  void _nextMonth() {
    setState(() {
      _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 1);
    });
  }

  String _shortDateLabel(String yyyyMMdd) {
    final parts = yyyyMMdd.split('-');
    if (parts.length != 3) return yyyyMMdd;
    final date = DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
    const days = ['월', '화', '수', '목', '금', '토', '일'];
    final weekday = days[date.weekday - 1];
    return '${date.month}/${date.day}($weekday)';
  }

  /// 방장 전용: [dateStr]로 모임 확정. 확인 창을 거치고, 다른 날로 다시 확정하면
  /// 기존 확정 일정(개인 캘린더·공유 캘린더)을 새 날짜로 옮긴다(중복 생성 X).
  Future<void> _handleConfirmDate(BuildContext context, ScheduleRoom room, String dateStr) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('${_shortDateLabel(dateStr)}로 모임을 확정할까요?'),
        content: Text(
          room.confirmedDate == null
              ? '확정하면 공유 캘린더와 내 캘린더에 모임 일정이 추가돼요.'
              : '기존 확정일(${_shortDateLabel(room.confirmedDate!)})이 이 날짜로 바뀌어요.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            style: TextButton.styleFrom(
              minimumSize: const Size(64, AppSpacing.minTouchTarget),
            ),
            child: const Text('취소'),
          ),
          const SizedBox(width: AppSpacing.sm),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.chipYellowBg,
              foregroundColor: AppColors.chipYellowText,
              elevation: 0,
              minimumSize: const Size(80, AppSpacing.minTouchTarget),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('확정하기', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;

    ref.read(scheduleRoomsProvider.notifier).confirmDate(widget.roomId, dateStr);

    final parts = dateStr.split('-');
    if (parts.length == 3) {
      final date = DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );

      // 내 개인 캘린더 사본 — 연결된 개인 카테고리가 있으면 해당 categoryId로 라우팅,
      // 없으면 기본 'plan'으로 고정 id 재확정 시 날짜만 갱신한다.
      final linkedCats = _linkedCategoriesForRoom(room);
      final linkedCat = linkedCats.isNotEmpty ? linkedCats.first : null;
      final planId = 'plan-room-${room.id}-meeting';
      final plans = ref.read(planListProvider.notifier);
      final existing = ref.read(planListProvider).where((p) => p.id == planId);
      if (existing.isNotEmpty) {
        plans.updateItem(existing.first.copyWith(date: date));
      } else {
        plans.addItem(PlanItem(
          id: planId,
          categoryKey: linkedCat?.categoryKey ?? 'plan',
          categoryInstanceId: linkedCat?.id,
          title: '[${room.name}] 확정 모임',
          date: date,
          roomLinks: [room.id],
        ));
      }

      // 공유 캘린더 일정 — 동일 eventId 재등록 시 DELETE/POST 레이스를 막기 위해 순차 교체
      final eventId = 'room-ev-${room.id}-meeting';
      final rooms = ref.read(scheduleRoomsProvider.notifier);
      unawaited(
        rooms.replaceRoomEventSequentially(
          room.id,
          RoomSharedEvent(
            id: eventId,
            roomId: room.id,
            title: '[모임 확정] ${room.name}',
            authorUid: room.members
                    .where((m) => m.isHost)
                    .firstOrNull
                    ?.uid ??
                room.members.firstOrNull?.uid ??
                '',
            date: date,
            isAllDay: true,
            participantUids: room.members.map((m) => m.uid).toList(),
            isSharedGroupEvent: true,
            linkedCategoryId: linkedCat?.id,
            linkedCategoryKey: linkedCat?.categoryKey,
            linkedEntityId: planId,
          ),
        ),
      );
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('🎉 $dateStr 날짜로 모임 일정이 확정되었습니다!')),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 모임방 서버 동기화 실패(권한·네트워크)를 사용자에게 알린다.
    ref.listen<String?>(roomSyncErrorProvider, (_, msg) {
      if (msg == null) return;
      if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(SnackBar(content: Text(msg)));
      ref.read(roomSyncErrorProvider.notifier).state = null;
    });
    final rooms = ref.watch(scheduleRoomsProvider);
    final isRoomsLoading = ref.watch(scheduleRoomsLoadingProvider);
    final hasRoom = rooms.any((r) => r.id == widget.roomId);
    final room = rooms.firstWhere(
      (r) => r.id == widget.roomId,
      // 예시 방은 테스트에서만. 앱에서는 없는 방을 다른 방으로 대신 보여주지 않는다.
      orElse: () => showSampleData
          ? mockScheduleRooms.first
          : ScheduleRoom.fromJson({'id': widget.roomId}),
    );

    if (isRoomsLoading && !hasRoom) {
      return Scaffold(
        backgroundColor: AppColors.cleanCanvasBg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            constraints: const BoxConstraints(
              minWidth: AppSpacing.minTouchTarget,
              minHeight: AppSpacing.minTouchTarget,
            ),
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              size: 20,
              color: AppColors.protoHeading,
            ),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Text(
            '모임 불러오는 중',
            style: AppTypography.cardTitle.copyWith(
              color: const Color(0xFF0F172A),
            ),
          ),
        ),
        body: const SafeArea(child: RoomDetailSkeleton()),
      );
    }

    if (!hasRoom && !showSampleData) {
      return Scaffold(
        backgroundColor: AppColors.cleanCanvasBg,
        appBar: AppBar(backgroundColor: Colors.white, elevation: 0),
        body: const Center(child: Text('모임을 찾을 수 없어요')),
      );
    }

    final myProfile = ref.watch(currentUserProfileProvider);
    final isOfflineLegacy = ref.watch(roomRemoteProvider) == null;
    final myMember = room.members
            .where((m) => m.uid == myProfile.uid)
            .firstOrNull ??
        (isOfflineLegacy
            ? room.members.where((m) => m.name == myProfile.name).firstOrNull
            : null) ??
        RoomMember(
          uid: myProfile.uid,
          name: myProfile.name,
          icon: myProfile.icon,
        );

    final pinnedNotices = room.notices.where((n) => n.isPinned).toList();

    return Scaffold(
      backgroundColor: AppColors.cleanCanvasBg,
      endDrawer: RoomManagementDrawer(
        room: room,
        myMember: myMember,
        onSelectTab: (idx) => _tabController.animateTo(idx),
        onRoomExited: () {
          if (mounted) Navigator.of(context).pop();
        },
      ),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          constraints: const BoxConstraints(
            minWidth: AppSpacing.minTouchTarget,
            minHeight: AppSpacing.minTouchTarget,
          ),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: AppColors.protoHeading),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                room.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.sectionTitle.copyWith(
                  color: const Color(0xFF0F172A),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs + 2),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.chipYellowBg.withValues(alpha: 0.75),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                room.categoryTag,
                style: AppTypography.micro.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.chipYellowText,
                ),
              ),
            ),
          ],
        ),
        actions: [
          // 햄버거(☰) 및 중복 컬러 아이콘 제거 -> 단일 [프로필/서랍] 통합 버튼 (48dp 터치 영역)
          Builder(
            builder: (scaffoldCtx) => IconButton(
              key: const Key('open_room_drawer_button'),
              constraints: const BoxConstraints(
                minWidth: AppSpacing.minTouchTarget,
                minHeight: AppSpacing.minTouchTarget,
              ),
              icon: const Icon(Icons.person_pin_rounded, color: Color(0xFF0F172A)),
              tooltip: '모임 프로필 및 관리 서랍',
              onPressed: () => Scaffold.of(scaffoldCtx).openEndDrawer(),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: const Color(0xFF0F172A),
          unselectedLabelColor: const Color(0xFF94A3B8),
          indicatorColor: const Color(0xFF0F172A),
          indicatorWeight: 3,
          labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
          tabs: const [
            Tab(text: '공유 캘린더'),
            Tab(text: '일정 조율'),
            Tab(text: '공지 / 투표'),
            Tab(text: '정산 장부'),
          ],
        ),
      ),
      body: Column(
        children: [
          // 상단 고정(Pin) 공지 배너
          if (pinnedNotices.isNotEmpty) _buildPinnedNoticesBanner(room, pinnedNotices),

          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _maxWidth(_buildSharedCalendarTab(room, myMember)),
                _maxWidth(_buildAvailabilityTab(room, myMember)),
                _maxWidth(_buildNoticeAndVoteTab(room, myMember)),
                _maxWidth(_buildSettlementTab(room, myMember)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 탭 내용을 [kRoomContentMaxWidth] 폭으로 가운데 정렬 — 폰에서는 그대로 꽉 차고,
  /// 넓은 화면에서는 카드·달력이 한 폭으로 맞춰진다.
  Widget _maxWidth(Widget child) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kRoomContentMaxWidth),
          child: child,
        ),
      );

  // 0. 상단 고정(Pin) 공지사항 배너
  Widget _buildPinnedNoticesBanner(ScheduleRoom room, List<RoomNotice> pinnedNotices) {
    return Container(
      width: double.infinity,
      color: const Color(0xFFFFFBEB),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const Icon(Icons.push_pin, size: 16, color: Color(0xFFD97706)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Text(
                      '📌 고정 공지',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFD97706)),
                    ),
                    if (pinnedNotices.length > 1)
                      Text(
                        ' (외 ${pinnedNotices.length - 1}건)',
                        style: const TextStyle(fontSize: 10, color: Color(0xFF92400E)),
                      ),
                  ],
                ),
                Text(
                  pinnedNotices.first.content,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: Color(0xFF1E293B), fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFFD97706)),
            onPressed: () {
              _tabController.animateTo(2); // 공지 탭으로 이동
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  // 1. 공유 캘린더 탭
  /// 이 모임방에 연결된 카테고리 목록 (`linkedRoomId` 또는 `partnerRoomId` 일치)
  List<Category> _linkedCategoriesForRoom(ScheduleRoom room) {
    final cats = ref.watch(categoryListProvider);
    return cats.where((c) {
      if (c.isDeleted) return false;
      final meta = c.metadata;
      if (meta == null) return false;
      return meta['linkedRoomId']?.toString() == room.id ||
          meta['partnerRoomId']?.toString() == room.id;
    }).toList();
  }

  /// 메인 캘린더/디데이에서 이 방에 공유(roomLinks)했거나, 이 방에 연결된 카테고리(`category_id`)로
  /// 등록한 내 일정. 모임 확정 시 자동으로 만들어지는 개인 사본('plan-room-')이나
  /// 이미 room.events에 등록된 동일 일정은 중복 제외한다.
  List<RoomSharedEvent> _linkedMyEvents(
    ScheduleRoom room,
    RoomMember myMember,
    CurrentUserProfile myProfile,
  ) {
    final existingIds = room.events.map((e) => e.id).toSet();
    final existingLinkedEntityIds = room.events
        .map((e) => e.linkedEntityId)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();
    final roomNotifier = ref.read(scheduleRoomsProvider.notifier);
    final linkedCategoryIds =
        _linkedCategoriesForRoom(room).map((c) => c.id).toSet();
    bool alreadyInRoomEvents(PlanItem p) {
      if (existingIds.contains('room-plan-${p.id}')) return true;
      if (existingLinkedEntityIds.contains(p.id)) return true;
      final mappedId = roomNotifier.mirrorEventIdFor(p.id, room.id);
      if (mappedId != null && existingIds.contains(mappedId)) return true;
      return room.events.any(
        (e) =>
            (e.authorUid == myMember.uid || e.authorUid == myProfile.uid) &&
            e.title == p.title &&
            e.date.year == p.date.year &&
            e.date.month == p.date.month &&
            e.date.day == p.date.day,
      );
    }

    return [
      for (final p in ref.watch(planListProvider))
        if ((p.roomLinks.contains(room.id) ||
                (p.categoryInstanceId != null &&
                    linkedCategoryIds.contains(p.categoryInstanceId))) &&
            !p.id.startsWith('plan-room-') &&
            !alreadyInRoomEvents(p))
          RoomSharedEvent(
            id: 'mycal-${p.id}',
            roomId: room.id,
            title: p.title,
            authorUid: myMember.uid,
            date: p.date,
            endDate: p.endDate,
            isAllDay: p.isAllDay || p.deadlineTime == null,
            time: (p.isAllDay || p.deadlineTime == null)
                ? null
                : '${p.deadlineTime!.hour.toString().padLeft(2, '0')}:${p.deadlineTime!.minute.toString().padLeft(2, '0')}',
            participantUids: [myMember.uid],
            isSharedGroupEvent: false,
            linkedCategoryId: p.categoryInstanceId,
            linkedCategoryKey: p.categoryKey,
            linkedEntityId: p.id,
          ),
    ];
  }

  /// 모임 일정의 작성자 멤버를 안전하게 찾는다.
  /// 디데이/일반 캘린더에서 연동된 내 일정은 디데이 카테고리 색이 아니라
  /// 이 모임에서 내가 설정한 모임 색상(`myMember.colorHex`)이 항상 적용되도록 보장한다.
  RoomMember _resolveEventAuthor(
    ScheduleRoom room,
    RoomSharedEvent ev,
    RoomMember myMember,
    CurrentUserProfile myProfile,
  ) {
    final exact = room.members.where((m) => m.uid == ev.authorUid).firstOrNull;
    if (exact != null) return exact;
    if (ev.authorUid == myProfile.uid ||
        ev.authorUid == myMember.uid ||
        ev.id.startsWith('mycal-')) {
      return myMember;
    }
    return const RoomMember(
      uid: '',
      name: '멤버',
      icon: '👤',
      colorHex: '#FFE699',
    );
  }

  String _weekdayKo(DateTime d) {
    const days = ['월', '화', '수', '목', '금', '토', '일'];
    return days[d.weekday - 1];
  }

  void _openAddRoomEventSheet(ScheduleRoom room, DateTime date) {
    final linkedCats = _linkedCategoriesForRoom(room);
    final linkedCat = linkedCats.isNotEmpty ? linkedCats.first : null;
    showAddEventBottomSheet(
      context,
      categoryKey: linkedCat?.categoryKey ?? 'plan',
      categoryInstanceId: linkedCat?.id,
      initialRoomId: room.id,
      initialDate: date,
    );
  }

  void _openRoomEventDetail(
    ScheduleRoom room,
    RoomSharedEvent ev, {
    required RoomMember myMember,
    required bool fromMyCalendar,
  }) {
    final linkedPlanId = ev.linkedEntityId ??
        ref
            .read(scheduleRoomsProvider.notifier)
            .planIdForMirrorEvent(room.id, ev.id) ??
        (ev.id.startsWith('mycal-')
            ? ev.id.substring('mycal-'.length)
            : (ev.id.startsWith('room-plan-')
                ? ev.id.substring('room-plan-'.length)
                : null));
    if (linkedPlanId != null && linkedPlanId.isNotEmpty) {
      final matched = ref
          .read(planListProvider)
          .where((p) => p.id == linkedPlanId)
          .firstOrNull;
      if (matched != null) {
        showAddEventBottomSheet(
          context,
          categoryKey: matched.categoryKey,
          categoryInstanceId: matched.categoryInstanceId,
          initialDate: matched.date,
          existingItem: matched,
        );
        return;
      }
    }
    handleRoomCalendarEventLongPress(
      context,
      ref,
      room: room,
      event: ev,
      myMember: myMember,
      fromMyCalendar: fromMyCalendar,
    );
  }

  /// 모임 공유 캘린더 — 일반 하루칩 캘린더(CalendarScreen)와 100% 동일한 디자인·가독성·여백·폰트
  Widget _buildSharedCalendarTab(ScheduleRoom room, RoomMember myMember) {
    final myProfile = ref.watch(currentUserProfileProvider);
    final linked = _linkedMyEvents(room, myMember, myProfile);
    final linkedIds = {for (final e in linked) e.id};
    final allEvents = [...room.events, ...linked];
    final selectedEvents = allEvents.where((e) {
      final d = DateTime(
        _selectedCalendarDate.year,
        _selectedCalendarDate.month,
        _selectedCalendarDate.day,
      );
      final s = DateTime(e.date.year, e.date.month, e.date.day);
      final end = e.endDate != null
          ? DateTime(e.endDate!.year, e.endDate!.month, e.endDate!.day)
          : s;
      return !d.isBefore(s) && !d.isAfter(end);
    }).toList();

    final displaySettings = ref.watch(calendarDisplaySettingsProvider);
    final mappedEvents = allEvents.map((ev) {
      final author = _resolveEventAuthor(room, ev, myMember, myProfile);
      return CalendarEvent(
        id: ev.id,
        title: ev.title,
        date: DateTime(ev.date.year, ev.date.month, ev.date.day),
        endDate: ev.endDate != null
            ? DateTime(ev.endDate!.year, ev.endDate!.month, ev.endDate!.day)
            : null,
        time: ev.isAllDay ? null : ev.time,
        source: 'group',
        categoryKey: 'group_${room.id}',
        // 디데이/일반 캘린더에서 모임으로 연동한 일정은 디데이 카테고리 색이 아니라
        // 내가 설정한 모임 색상(author.colorHex)으로 표시, 2인 이상 공통 모임 일정은 모임 대표색
        colorHex: ev.isEffectiveSharedGroupEvent
            ? room.sharedEventColorHex
            : author.colorHex,
        fillLabelBackground: true,
      );
    }).toList();

    List<CalendarEvent> eventsOnDate(DateTime date) {
      final d = DateTime(date.year, date.month, date.day);
      return mappedEvents.where((e) {
        final s = DateTime(e.date.year, e.date.month, e.date.day);
        final end = e.endDate != null
            ? DateTime(e.endDate!.year, e.endDate!.month, e.endDate!.day)
            : s;
        return !d.isBefore(s) && !d.isAfter(end);
      }).toList();
    }

    return ColoredBox(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.xs,
          AppSpacing.lg,
          AppSpacing.xs,
        ),
        child: Column(
          key: const Key('room_fullscreen_calendar_container'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. 일반 하루칩 캘린더와 동일한 최상단 연·월 헤더 (큰 월 숫자 + 연도 + ▾ + < >)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AppTouchTarget(
                  key: const Key('room_calendar_year_month_button'),
                  alignment: Alignment.centerLeft,
                  tooltip: '연·월 선택',
                  onTap: _showYearMonthWheelPicker,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '${_focusedMonth.month}',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF111827),
                          height: 1.0,
                          letterSpacing: -0.5,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        '${_focusedMonth.year}',
                        style: AppTypography.label.copyWith(
                          fontSize: 11,
                          color: const Color(0xFF9CA3AF),
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 16,
                        color: Color(0xFF6B7280),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: _previousMonth,
                  icon: const Icon(
                    Icons.chevron_left_rounded,
                    size: 22,
                    color: Color(0xFF111827),
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  tooltip: '이전 달',
                ),
                IconButton(
                  onPressed: _nextMonth,
                  icon: const Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                    color: Color(0xFF111827),
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  tooltip: '다음 달',
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),

            // 2. 일반 하루칩 캘린더와 동일한 적응형 MonthGrid + 하단 선택일 상세 섹션
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final bool ultraCompact = constraints.maxHeight < 250;
                  final double reservedBottomH = ultraCompact ? 42.0 : 96.0;
                  final double calendarHeight =
                      (constraints.maxHeight - reservedBottomH)
                          .clamp(190.0, 520.0);

                  return ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context)
                        .copyWith(scrollbars: false),
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: calendarHeight,
                            child: MonthGrid(
                              focusedMonth: _focusedMonth,
                              selectedDate: _selectedCalendarDate,
                              hasEventOnDate: (d) => eventsOnDate(d).isNotEmpty,
                              getEventsOnDate: eventsOnDate,
                              allEvents: mappedEvents,
                              onDateSelected: (d) =>
                                  setState(() => _selectedCalendarDate = d),
                              onDateDoubleTap: (d) =>
                                  _openAddRoomEventSheet(room, d),
                              onEventLongPress: (calEv) {
                                final matched = allEvents
                                    .where((e) => e.id == calEv.id)
                                    .firstOrNull;
                                if (matched == null) return;
                                handleRoomCalendarEventLongPress(
                                  context,
                                  ref,
                                  room: room,
                                  event: matched,
                                  myMember: myMember,
                                  fromMyCalendar: linkedIds.contains(matched.id),
                                );
                              },
                              onPreviousMonth: _previousMonth,
                              onNextMonth: _nextMonth,
                              displaySettings: displaySettings,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),

                          // 하단 선택일 날짜 헤더 (일반 캘린더와 동일한 폰트·간격·공휴일 배지)
                          Builder(
                            builder: (context) {
                              final selectedDayInfo =
                                  KoreanCalendarHolidays.infoForDate(
                                _selectedCalendarDate,
                              );
                              final dateColor =
                                  (selectedDayInfo?.isHoliday ?? false) ||
                                          _selectedCalendarDate.weekday ==
                                              DateTime.sunday
                                      ? MonthGrid.kHolidayRed
                                      : (_selectedCalendarDate.weekday ==
                                              DateTime.saturday
                                          ? MonthGrid.kSaturdayBlue
                                          : const Color(0xFF111827));
                              return Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      '${_selectedCalendarDate.year}년 ${_selectedCalendarDate.month}월 ${_selectedCalendarDate.day}일 (${_weekdayKo(_selectedCalendarDate)})',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.cardTitle.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: dateColor,
                                      ),
                                    ),
                                  ),
                                  if (selectedDayInfo != null) ...[
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: selectedDayInfo.isHoliday
                                              ? const Color(0xFFFFF1F2)
                                              : const Color(0xFFF3F4F6),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          selectedDayInfo.allLabels.join(' · '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: selectedDayInfo.isHoliday
                                                ? MonthGrid.kHolidayRed
                                                : MonthGrid.kAnniversaryText,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              );
                            },
                          ),

                          if (!ultraCompact) ...[
                            const SizedBox(height: AppSpacing.xs + 2),
                            for (final ev in selectedEvents)
                              _buildEventTile(
                                room,
                                ev,
                                myMember: myMember,
                                myProfile: myProfile,
                                fromMyCalendar: linkedIds.contains(ev.id),
                              ),
                            const SizedBox(height: AppSpacing.xs),
                            // '+ 새로운 일정' 미니멀 풀와이드 버튼 (일반 캘린더와 100% 동일)
                            InkWell(
                              key: const Key('room_calendar_add_event_btn'),
                              onTap: () => _openAddRoomEventSheet(
                                room,
                                _selectedCalendarDate,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: AppSpacing.minTouchTarget,
                                ),
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: AppSpacing.md,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF3F4F6),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.add_rounded,
                                          size: 16,
                                          color: Color(0xFF374151),
                                        ),
                                        const SizedBox(width: AppSpacing.xs + 2),
                                        Text(
                                          '새로운 일정',
                                          style: AppTypography.body.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFF374151),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (selectedEvents.isNotEmpty)
                              const SizedBox(height: AppSpacing.md),
                          ],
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
    );
  }

  Future<void> _showYearMonthWheelPicker() async {
    int pickedYear = _focusedMonth.year;
    int pickedMonth = _focusedMonth.month;
    const firstYear = 1900;
    const lastYear = 2100;
    final yearCtrl = FixedExtentScrollController(
      initialItem: (pickedYear - firstYear).clamp(0, lastYear - firstYear),
    );
    final monthCtrl = FixedExtentScrollController(
      initialItem: (pickedMonth - 1).clamp(0, 11),
    );

    final result = await showAppModalBottomSheet<DateTime>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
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
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '연 · 월 이동',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.protoHeading,
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        Navigator.pop(ctx, DateTime(pickedYear, pickedMonth, 1)),
                    style: TextButton.styleFrom(
                      backgroundColor: AppColors.chipYellowBg,
                      foregroundColor: AppColors.chipYellowText,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text(
                      '완료',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 160,
                child: Row(
                  children: [
                    Expanded(
                      child: CupertinoPicker.builder(
                        scrollController: yearCtrl,
                        itemExtent: 36,
                        childCount: lastYear - firstYear + 1,
                        onSelectedItemChanged: (i) => pickedYear = firstYear + i,
                        itemBuilder: (_, i) => Center(
                          child: Text(
                            '${firstYear + i}년',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: CupertinoPicker.builder(
                        scrollController: monthCtrl,
                        itemExtent: 36,
                        childCount: 12,
                        onSelectedItemChanged: (i) => pickedMonth = i + 1,
                        itemBuilder: (_, i) => Center(
                          child: Text(
                            '${i + 1}월',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      yearCtrl.dispose();
      monthCtrl.dispose();
    });
    if (result != null && mounted) {
      setState(() => _focusedMonth = result);
    }
  }

  /// 일반 하루칩 캘린더(_buildMinimalEventCard)와 동일한 미니멀 플랫 일정 카드.
  /// - 디데이/일반 캘린더에서 연동된 내 일정은 내 모임 색상(`myMember.colorHex`)으로 표시.
  /// - 탭 시 원본 개인 일정 편집(연동 표시 포함) 또는 모임 퀵 액션 열기.
  Widget _buildEventTile(
    ScheduleRoom room,
    RoomSharedEvent ev, {
    required RoomMember myMember,
    required CurrentUserProfile myProfile,
    bool fromMyCalendar = false,
  }) {
    final author = _resolveEventAuthor(room, ev, myMember, myProfile);
    final isCommonGroup = ev.isEffectiveSharedGroupEvent;
    final badgeColorHex =
        isCommonGroup ? room.sharedEventColorHex : author.colorHex;
    final accent = _hexToColor(badgeColorHex);
    final bgColor = resolveCalendarLabelPastelBg(accent);
    final canModify = canModifyRoomEvent(ev, myMember);

    final startOnly = DateTime(ev.date.year, ev.date.month, ev.date.day);
    final endOnly = ev.endDate != null
        ? DateTime(ev.endDate!.year, ev.endDate!.month, ev.endDate!.day)
        : startOnly;
    final isMultiDay = endOnly.isAfter(startOnly);

    final metaParts = <String>[
      if (isCommonGroup)
        (ev.participantUids.length >= 2
            ? '공통 모임 (${ev.participantUids.length}명)'
            : '공통 모임')
      else
        author.name,
      if (isMultiDay)
        '${startOnly.month}.${startOnly.day} ~ ${endOnly.month}.${endOnly.day}',
      if (ev.location != null && ev.location!.trim().isNotEmpty)
        ev.location!.trim(),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: Key('room_event_tile_${ev.id}'),
          borderRadius: BorderRadius.circular(10),
          onTap: () => _openRoomEventDetail(
            room,
            ev,
            myMember: myMember,
            fromMyCalendar: fromMyCalendar,
          ),
          onLongPress: () => handleRoomCalendarEventLongPress(
            context,
            ref,
            room: room,
            event: ev,
            myMember: myMember,
            fromMyCalendar: fromMyCalendar,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                if (!ev.isAllDay && ev.time != null && ev.time!.isNotEmpty) ...[
                  SizedBox(
                    width: 42,
                    child: Text(
                      ev.time!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: kCalendarLabelDarkText,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                Container(
                  width: 3,
                  height: 22,
                  decoration: BoxDecoration(
                    color: accent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        ev.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: kCalendarLabelDarkText,
                        ),
                      ),
                      if (metaParts.isNotEmpty)
                        Text(
                          metaParts.join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF6B7280),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                ),
                if (fromMyCalendar) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      '내 캘린더',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF64748B),
                      ),
                    ),
                  ),
                ] else if (canModify) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    key: Key('room_event_delete_btn_${ev.id}'),
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      size: 16,
                      color: Color(0xFF6B7280),
                    ),
                    onPressed: () => confirmAndDeleteRoomEvent(
                      context,
                      ref,
                      room: room,
                      event: ev,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                  ),
                ] else ...[
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: Color(0xFF9CA3AF),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 2. 일정 조율 탭
  //
  // 날짜를 누르면 "임시 선택"만 바뀌고, [저장하기]를 눌러야 멤버들에게 반영된다.
  // 아래 "겹치는 날짜"에서 방장만 모임 날짜를 확정할 수 있고, 확정된 모임에는
  // 멤버 각자 댓글을 단다.
  Widget _buildAvailabilityTab(ScheduleRoom room, RoomMember myMember) {
    final myUid = myMember.uid;
    final savedMine = {
      for (final e in room.dates.entries)
        if (e.value.contains(myUid)) e.key,
    };
    final draft = _draftMyDates ?? savedMine;
    final isDirty = draft.length != savedMine.length || !draft.containsAll(savedMine);

    // 달력에는 저장 전 임시 선택까지 반영해서 보여준다.
    final previewDates = <String, List<String>>{};
    for (final e in room.dates.entries) {
      final others = e.value.where((u) => u != myUid).toList();
      if (others.isNotEmpty) previewDates[e.key] = others;
    }
    for (final d in draft) {
      previewDates.putIfAbsent(d, () => []).add(myUid);
    }
    final previewRoom = room.copyWith(dates: previewDates);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF), // Soft Blue
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: const Row(
              children: [
                Icon(Icons.touch_app_outlined, size: 20, color: Color(0xFF2563EB)),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '가능한 날짜를 모두 고른 뒤 [저장하기]를 눌러주세요. 저장해야 멤버들에게 보여요.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF1E40AF), fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          RoomAvailabilityMonthGrid(
            room: previewRoom,
            focusedMonth: _focusedMonth,
            myUid: myUid,
            onDateToggle: (dateStr) {
              setState(() {
                final next = {...draft};
                if (!next.remove(dateStr)) next.add(dateStr);
                _draftMyDates = next;
              });
            },
            onPreviousMonth: _previousMonth,
            onNextMonth: _nextMonth,
          ),
          const SizedBox(height: 12),

          // 저장 / 취소
          Row(
            children: [
              Expanded(
                child: Text(
                  isDirty ? '저장하지 않은 변경이 있어요' : '내 가능 날짜 ${savedMine.length}일 저장됨',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: isDirty ? const Color(0xFFB45309) : const Color(0xFF64748B),
                  ),
                ),
              ),
              if (isDirty) ...[
                TextButton(
                  onPressed: () => setState(() => _draftMyDates = null),
                  child: const Text('변경 취소'),
                ),
                const SizedBox(width: 4),
              ],
              ElevatedButton(
                onPressed: isDirty
                    ? () {
                        ref.read(scheduleRoomsProvider.notifier).setMyAvailability(room.id, myUid, draft);
                        setState(() => _draftMyDates = null);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('✅ 가능 날짜 ${draft.length}일을 저장했어요.')),
                        );
                      }
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: const Text('저장하기', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          const SizedBox(height: 20),

          if (room.confirmedDate != null) ...[
            _buildConfirmedMeetingCard(room, myMember),
            const SizedBox(height: 20),
          ],

          _buildOverlapDates(room, myMember),
        ],
      ),
    );
  }

  /// 화면 맨 아래 "겹치는 날짜" — 저장된 가능 날짜 중 **2명 이상 겹친 날만**, 인원 많은 순.
  /// 방장만 [이 날짜로 확정]을 누를 수 있다.
  Widget _buildOverlapDates(ScheduleRoom room, RoomMember myMember) {
    final total = room.members.length;
    final entries = room.dates.entries.where((e) => e.value.length >= 2).toList()
      ..sort((a, b) {
        final byCount = b.value.length.compareTo(a.value.length);
        return byCount != 0 ? byCount : a.key.compareTo(b.key);
      });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '겹치는 날짜',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
            ),
            const Spacer(),
            Text(
              myMember.isHost ? '방장만 확정할 수 있어요' : '날짜 확정은 방장이 해요',
              style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Center(
              child: Text(
                total < 2 ? '멤버가 2명 이상 모이면 겹치는 날짜가 보여요' : '아직 2명 이상 겹치는 날짜가 없어요',
                style: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
              ),
            ),
          )
        else
          for (final e in entries.take(8))
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: e.value.length == total ? const Color(0xFFFEF9C3) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: e.value.length == total ? const Color(0xFFFDE047) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              _shortDateLabel(e.key),
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              e.value.length == total ? '전원 가능' : '${e.value.length}/$total명',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: e.value.length == total ? const Color(0xFF854D0E) : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          room.members
                              .where((m) => e.value.contains(m.uid))
                              .map((m) => m.name)
                              .join(', '),
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  if (room.confirmedDate == e.key)
                    const Text('확정됨 ✓', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF16A34A)))
                  else if (myMember.isHost)
                    ElevatedButton(
                      onPressed: () => _handleConfirmDate(context, room, e.key),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F172A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                      child: const Text('이 날짜로 확정', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            ),
      ],
    );
  }

  /// 확정된 모임 + 멤버 댓글.
  Widget _buildConfirmedMeetingCard(ScheduleRoom room, RoomMember myMember) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF0F172A), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '📌 모임 확정: ${_shortDateLabel(room.confirmedDate!)}',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
          ),
          const SizedBox(height: 4),
          const Text(
            '참석 여부나 하고 싶은 말을 남겨주세요.',
            style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 10),
          for (final c in room.meetingComments)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HaruChipIconViewer(iconKey: c.authorIcon, size: 16, circular: true),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${c.authorName}  ',
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                          ),
                          TextSpan(text: c.content),
                        ],
                      ),
                      style: const TextStyle(fontSize: 13, color: Color(0xFF334155)),
                    ),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _meetingCommentController,
                  maxLength: 1000,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '예: 참석! 7시쯤 도착해요',
                    isDense: true,
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                  ),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () {
                  final text = _meetingCommentController.text.trim();
                  if (text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('댓글 내용을 입력해주세요.')),
                    );
                    return;
                  }
                  ref.read(scheduleRoomsProvider.notifier).addMeetingComment(
                        room.id,
                        NoticeComment(
                          id: 'mc-${DateTime.now().microsecondsSinceEpoch}',
                          authorUid: myMember.uid,
                          authorName: myMember.name,
                          authorIcon: myMember.icon,
                          content: text,
                          createdAt: DateTime.now(),
                        ),
                      );
                  _meetingCommentController.clear();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: const Text('등록', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 3. 공지/투표 탭
  Widget _buildNoticeAndVoteTab(ScheduleRoom room, RoomMember myMember) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Notices Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '📌 공지 / 메모',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
              ),
              ElevatedButton.icon(
                onPressed: () async {
                  final newNotice = await showAddRoomNoticeDialog(
                    context,
                    authorName: myMember.name,
                    authorIcon: myMember.icon,
                    authorUid: myMember.uid,
                  );
                  if (newNotice != null) {
                    ref.read(scheduleRoomsProvider.notifier).addRoomNotice(room.id, newNotice);
                  }
                },
                icon: const Icon(Icons.edit_note_rounded, size: 16),
                label: const Text('공지 작성', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.chipYellowBg,
                  foregroundColor: AppColors.chipYellowText,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (room.notices.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Center(
                child: Text('등록된 공지가 없습니다.', style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8))),
              ),
            )
          else
            for (final notice in room.notices)
              _buildNoticeCard(room, notice, myMember),

          const SizedBox(height: 24),

          // Votes Section
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '🗳️ 모임 투표',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
              ),
              ElevatedButton.icon(
                onPressed: () async {
                  final newVote = await showAddRoomVoteDialog(
                    context,
                    authorUid: myMember.uid,
                  );
                  if (newVote != null) {
                    ref.read(scheduleRoomsProvider.notifier).createRoomVote(room.id, newVote);
                  }
                },
                icon: const Icon(Icons.how_to_vote_rounded, size: 16),
                label: const Text('투표 만들기', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.chipYellowBg,
                  foregroundColor: AppColors.chipYellowText,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (room.votes.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Center(
                child: Text('진행 중인 투표가 없습니다.', style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8))),
              ),
            )
          else
            for (final vote in room.votes)
              _RoomVoteCard(
                key: ValueKey(vote.id),
                room: room,
                vote: vote,
                myMember: myMember,
              ),
        ],
      ),
    );
  }

  // 공지사항 카드 (핀 고정, 읽음 확인, 댓글)
  Widget _buildNoticeCard(ScheduleRoom room, RoomNotice notice, RoomMember myMember) {
    final hasRead = notice.confirmedMemberUids.contains(myMember.uid);
    final confirmedMembers = room.members
        .where((m) => notice.confirmedMemberUids.contains(m.uid))
        .toList();

    _commentControllers.putIfAbsent(notice.id, () => TextEditingController());
    final commentCtrl = _commentControllers[notice.id]!;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: notice.isPinned ? const Color(0xFFFFFBEB) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: notice.isPinned ? const Color(0xFFFDE68A) : const Color(0xFFE2E8F0),
          width: notice.isPinned ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (notice.isPinned)
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Icon(Icons.push_pin, size: 14, color: Color(0xFFD97706)),
                ),
              HaruChipIconViewer(
                iconKey: notice.authorIcon,
                size: 14,
                circular: true,
              ),
              const SizedBox(width: 5),
              Text(
                notice.authorName,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
              ),
              const Spacer(),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, size: 18, color: Colors.grey),
                onSelected: (val) async {
                  if (val == 'pin') {
                    ref.read(scheduleRoomsProvider.notifier).togglePinNotice(room.id, notice.id);
                  } else if (val == 'edit') {
                    final updated = await showAddRoomNoticeDialog(
                      context,
                      authorName: notice.authorName,
                      authorIcon: notice.authorIcon,
                      authorUid: notice.authorUid,
                      existingNotice: notice,
                    );
                    if (updated != null) {
                      ref.read(scheduleRoomsProvider.notifier).updateRoomNotice(room.id, updated);
                    }
                  } else if (val == 'delete') {
                    ref.read(trashBinProvider.notifier).moveToTrash(
                          TrashItem(
                            id: 'trash-notice-${notice.id}',
                            entityType: TrashEntityType.notice,
                            originalTitle: notice.content,
                            deletedAt: DateTime.now(),
                            originalData: notice.toJson(),
                            roomId: room.id,
                            authorName: notice.authorName,
                          ),
                        );
                    ref.read(scheduleRoomsProvider.notifier).deleteRoomNotice(room.id, notice.id);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('공지가 휴지통으로 이동되었습니다 (15일 보존)')),
                    );
                  }
                },
                itemBuilder: (ctx) => [
                  PopupMenuItem(
                    value: 'pin',
                    child: Text(notice.isPinned ? '📌 핀 고정 해제' : '📌 상단 핀 고정'),
                  ),
                  const PopupMenuItem(
                    value: 'edit',
                    child: Text('✏️ 공지 수정'),
                  ),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text('🗑️ 삭제 (휴지통)'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            notice.content,
            style: const TextStyle(fontSize: 14, color: Color(0xFF1E293B), height: 1.4),
          ),
          const SizedBox(height: 12),

          // 읽음 / 확인 완료 버튼 & 확인한 멤버 프로필 목록
          Row(
            children: [
              InkWell(
                onTap: () {
                  ref.read(scheduleRoomsProvider.notifier).toggleNoticeRead(room.id, notice.id, myMember.uid);
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: hasRead ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: hasRead ? const Color(0xFF86EFAC) : const Color(0xFFCBD5E1),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        hasRead ? Icons.check_circle_rounded : Icons.thumb_up_alt_outlined,
                        size: 14,
                        color: hasRead ? const Color(0xFF16A34A) : const Color(0xFF475569),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        hasRead ? '확인 완료' : '확인했습니다',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: hasRead ? const Color(0xFF16A34A) : const Color(0xFF475569),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              if (confirmedMembers.isNotEmpty)
                Expanded(
                  child: Text(
                    '${confirmedMembers.length}명 확인 (${confirmedMembers.map((m) => m.name).join(', ')})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                  ),
                ),
            ],
          ),

          // 댓글 피드
          if (notice.comments.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            const SizedBox(height: 8),
            for (final c in notice.comments)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    HaruChipIconViewer(iconKey: c.authorIcon, size: 15, circular: true),
                    const SizedBox(width: 6),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: const TextStyle(fontSize: 12, color: Color(0xFF334155)),
                          children: [
                            TextSpan(text: '${c.authorName}: ', style: const TextStyle(fontWeight: FontWeight.bold)),
                            TextSpan(text: c.content),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],

          // 댓글 작성 필드
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: commentCtrl,
                  decoration: InputDecoration(
                    hintText: '공지에 댓글 달기...',
                    hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFC),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                icon: const Icon(Icons.send_rounded, size: 18, color: Color(0xFF0F172A)),
                onPressed: () {
                  final text = commentCtrl.text.trim();
                  if (text.isNotEmpty) {
                    ref.read(scheduleRoomsProvider.notifier).addNoticeComment(
                          room.id,
                          notice.id,
                          NoticeComment(
                            id: 'cmt-${DateTime.now().microsecondsSinceEpoch}',
                            authorUid: myMember.uid,
                            authorName: myMember.name,
                            authorIcon: myMember.icon,
                            content: text,
                            createdAt: DateTime.now(),
                          ),
                        );
                    commentCtrl.clear();
                  }
                },
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 4. 정산 장부 탭 (누적 히스토리 피드, 송금 상태 토글, 프로그레스 바)
  Widget _buildSettlementTab(ScheduleRoom room, RoomMember myMember) {
    final history = room.settlementHistory;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.account_balance_wallet_outlined, size: 20, color: Color(0xFF0F172A)),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '스마트 N차 정산 및 송금 장부',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '1차, 2차... N차 차수별 정산과 술값/특정 항목 예외 공제를 영수증 카드로 기록하고, 멤버별 송금 여부를 실시간 추적하세요.',
                  style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SettlementScreen(roomId: room.id),
                        ),
                      );
                    },
                    icon: const Icon(Icons.calculate_outlined, size: 18),
                    label: const Text('+ 새 정산 계산 및 영수증 발행', style: TextStyle(fontWeight: FontWeight.w800)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.chipYellowBg,
                      foregroundColor: AppColors.chipYellowText,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      elevation: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Cumulative Settlement History Feed
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  '🧾 정산 영수증 히스토리',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '총 ${history.length}건',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (history.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 30),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Center(
                child: Text('발행된 정산 영수증이 없습니다.', style: TextStyle(fontSize: 13, color: Color(0xFF94A3B8))),
              ),
            )
          else
            for (final record in history)
              _buildSettlementRecordCard(room, record, myMember),
        ],
      ),
    );
  }

  // 정산 영수증 카드 (송금 상태 토글, 프로그레스 바, 차수별 상세 아코디언)
  Widget _buildSettlementRecordCard(ScheduleRoom room, SettlementRecord record, RoomMember myMember) {
    final isExpanded = _expandedSettlementAccordions.contains(record.id);

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Card Header: Date & Title & Menu
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${record.date.year}.${record.date.month.toString().padLeft(2, '0')}.${record.date.day.toString().padLeft(2, '0')}',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    record.title,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                  ),
                ],
              ),
              ),
              Row(
                children: [
                  Text(
                    '${record.totalAmount}원',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF0F172A)),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_rounded, size: 18, color: Colors.grey),
                    onSelected: (val) {
                      if (val == 'delete') {
                        ref.read(trashBinProvider.notifier).moveToTrash(
                              TrashItem(
                                id: 'trash-settle-${record.id}',
                                entityType: TrashEntityType.settlement,
                                originalTitle: record.title,
                                deletedAt: DateTime.now(),
                                originalData: record.toJson(),
                                roomId: room.id,
                              ),
                            );
                        ref.read(scheduleRoomsProvider.notifier).deleteSettlementRecord(room.id, record.id);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('정산 내역이 휴지통으로 이동되었습니다 (15일 보존)')),
                        );
                      }
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(value: 'delete', child: Text('🗑️ 삭제 (휴지통)')),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 송금 완료 현황 프로그레스 바
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '송금 완료 현황 (${record.completedTransfersCount}/${record.totalTransferTargetCount}명)',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
              ),
              Text(
                '${(record.transferProgress * 100).toInt()}%',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF16A34A)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: record.transferProgress,
              backgroundColor: const Color(0xFFF1F5F9),
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF16A34A)),
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 14),

          // 멤버별 송금 상태 칩 목록
          const Text('멤버별 송금 상태 (터치하여 토글)', style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8), fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: record.transferStatus.entries.map((entry) {
              final memberUid = entry.key;
              final isTransferred = entry.value;
              final member = room.members.firstWhere(
                (m) => m.uid == memberUid,
                orElse: () => RoomMember(uid: memberUid, name: memberUid, icon: '👤'),
              );
              final owedAmount = record.perMemberAmounts[memberUid] ?? 0;

              return InkWell(
                onTap: () {
                  ref.read(scheduleRoomsProvider.notifier).toggleTransferStatus(room.id, record.id, memberUid);
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: isTransferred ? const Color(0xFFDCFCE7) : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isTransferred ? const Color(0xFF86EFAC) : const Color(0xFFFECACA),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HaruChipIconViewer(iconKey: member.icon, size: 15, circular: true),
                      const SizedBox(width: 4),
                      Text(
                        member.name,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      const SizedBox(width: 6),
                      if (owedAmount > 0)
                        Text(
                          '$owedAmount원 ',
                          style: const TextStyle(fontSize: 10, color: Color(0xFF64748B)),
                        ),
                      Icon(
                        isTransferred ? Icons.check_circle_rounded : Icons.pending_outlined,
                        size: 14,
                        color: isTransferred ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        isTransferred ? '완료' : '미입금',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isTransferred ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 8),

          // 아코디언 토글 (1차, 2차 내역, 예외 차감 내역)
          InkWell(
            onTap: () {
              setState(() {
                if (isExpanded) {
                  _expandedSettlementAccordions.remove(record.id);
                } else {
                  _expandedSettlementAccordions.add(record.id);
                }
              });
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    isExpanded ? '차수별 상세 내역 접기' : '차수별 상세 내역 보기 (${record.rounds.length}개 차수)',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                  ),
                ),
                Icon(
                  isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                  color: const Color(0xFF2563EB),
                ),
              ],
            ),
          ),

          if (isExpanded) ...[
            const SizedBox(height: 10),
            for (final r in record.rounds)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${r.roundNumber}차: ${r.title}',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        ),
                        Text(
                          '${r.totalAmount}원',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '결제자: ${r.payerUid} | 참여자: ${r.attendeeUids.join(', ')}',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                    ),
                    if (r.exceptions.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      for (final exp in r.exceptions)
                        Text(
                          '└ 예외: ${exp.name} ${exp.amount}원 (${exp.exemptMemberUids.join(', ')} 제외)',
                          style: const TextStyle(fontSize: 11, color: Color(0xFFDC2626)),
                        ),
                    ],
                  ],
                ),
              ),
          ],

          const SizedBox(height: 8),
          const Text('송금할 금액과 수취 계좌는 정산 계산 화면에서 확인해 주세요.', style: TextStyle(fontSize: 11, color: Color(0xFF64748B))),

        ],
      ),
    );
  }
}

/// 개별 투표 카드 위젯 — 마감 기한이 있는 활성 투표에만 1초 카운트다운 타이머를 국소화한다.
class _RoomVoteCard extends ConsumerStatefulWidget {
  const _RoomVoteCard({
    super.key,
    required this.room,
    required this.vote,
    required this.myMember,
  });

  final ScheduleRoom room;
  final RoomVote vote;
  final RoomMember myMember;

  @override
  ConsumerState<_RoomVoteCard> createState() => _RoomVoteCardState();
}

class _RoomVoteCardState extends ConsumerState<_RoomVoteCard> {
  Timer? _countdownTimer;

  bool get _needsCountdownTimer =>
      !widget.vote.isClosed &&
      widget.vote.deadline != null &&
      !widget.vote.isExpiredOrClosed;

  @override
  void initState() {
    super.initState();
    _syncCountdownTimer();
  }

  @override
  void didUpdateWidget(covariant _RoomVoteCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncCountdownTimer();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _syncCountdownTimer() {
    if (_needsCountdownTimer) {
      _countdownTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {});
        if (!_needsCountdownTimer) {
          _countdownTimer?.cancel();
          _countdownTimer = null;
        }
      });
    } else {
      _countdownTimer?.cancel();
      _countdownTimer = null;
    }
  }

  Color _hexToColor(String hex) {
    final clean = hex.replaceAll('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final room = widget.room;
    final vote = widget.vote;
    final myMember = widget.myMember;
    final totalVoters =
        vote.options.fold<int>(0, (sum, o) => sum + o.voterUids.length);
    final isClosed = vote.isExpiredOrClosed;
    final isCreator = vote.authorUid == myMember.uid ||
        (room.members.isNotEmpty && room.members.first.uid == myMember.uid);
    final myVotedCount =
        vote.options.where((o) => o.voterUids.contains(myMember.uid)).length;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header badges & Countdown Timer
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isClosed
                      ? const Color(0xFFF1F5F9)
                      : const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isClosed ? '종료됨' : (vote.allowMultiple ? '복수 투표' : '단일 투표'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isClosed
                        ? const Color(0xFF64748B)
                        : const Color(0xFF2563EB),
                  ),
                ),
              ),
              if (vote.isAnonymous) ...[
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3E8FF),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    '익명',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF7E22CE),
                    ),
                  ),
                ),
              ],
              const Spacer(),
              // Realtime Countdown Timer — 좁은 폭에서는 남은 시간 글자를 말줄임
              Flexible(
                flex: 4,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isClosed
                        ? const Color(0xFFF1F5F9)
                        : const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 12,
                        color: isClosed
                            ? const Color(0xFF64748B)
                            : const Color(0xFFDC2626),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          vote.remainingTimeLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isClosed
                                ? const Color(0xFF64748B)
                                : const Color(0xFFDC2626),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (isCreator) ...[
                const SizedBox(width: 4),
                PopupMenuButton<String>(
                  icon: const Icon(
                    Icons.more_vert_rounded,
                    size: 18,
                    color: Colors.grey,
                  ),
                  onSelected: (val) async {
                    if (val == 'edit') {
                      final updated = await showAddRoomVoteDialog(
                        context,
                        authorUid: myMember.uid,
                        existingVote: vote,
                      );
                      if (updated != null && mounted) {
                        ref
                            .read(scheduleRoomsProvider.notifier)
                            .updateRoomVote(room.id, updated);
                      }
                    } else if (val == 'close') {
                      ref
                          .read(scheduleRoomsProvider.notifier)
                          .closeRoomVote(room.id, vote.id);
                    } else if (val == 'delete') {
                      ref.read(trashBinProvider.notifier).moveToTrash(
                            TrashItem(
                              id: 'trash-vote-${vote.id}',
                              entityType: TrashEntityType.vote,
                              originalTitle: vote.title,
                              deletedAt: DateTime.now(),
                              originalData: vote.toJson(),
                              roomId: room.id,
                            ),
                          );
                      ref
                          .read(scheduleRoomsProvider.notifier)
                          .deleteRoomVote(room.id, vote.id);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('투표가 휴지통으로 이동되었습니다 (15일 보존)'),
                        ),
                      );
                    }
                  },
                  itemBuilder: (ctx) => [
                    if (!isClosed)
                      const PopupMenuItem(
                        value: 'close',
                        child: Text('🔒 조기 마감하기'),
                      ),
                    const PopupMenuItem(value: 'edit', child: Text('✏️ 투표 수정')),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('🗑️ 삭제 (휴지통)'),
                    ),
                  ],
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            vote.title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
          if (vote.description != null) ...[
            const SizedBox(height: 4),
            Text(
              vote.description!,
              style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
            ),
          ],
          const SizedBox(height: 12),

          // Options List with Bar Gauges
          for (final opt in vote.options) ...[
            () {
              final isVoted = opt.voterUids.contains(myMember.uid);
              final ratio =
                  totalVoters == 0 ? 0.0 : (opt.voterUids.length / totalVoters);
              final voterMembers = room.members
                  .where((m) => opt.voterUids.contains(m.uid))
                  .toList();

              return GestureDetector(
                onTap: isClosed
                    ? null
                    : () {
                        ref.read(scheduleRoomsProvider.notifier).castVote(
                              roomId: room.id,
                              voteId: vote.id,
                              optionId: opt.id,
                              voterUid: myMember.uid,
                            );
                      },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isVoted ? const Color(0xFFF8FAFC) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isVoted
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFE2E8F0),
                      width: isVoted ? 1.5 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isVoted
                                ? Icons.check_circle_rounded
                                : Icons.radio_button_unchecked_rounded,
                            size: 16,
                            color: isVoted
                                ? const Color(0xFF0F172A)
                                : Colors.grey,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              opt.text,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight:
                                    isVoted ? FontWeight.w800 : FontWeight.w600,
                                color: const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          Text(
                            '${opt.voterUids.length}표 (${(ratio * 100).toInt()}%)',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      // Progress Bar Gauge
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio,
                          backgroundColor: const Color(0xFFF1F5F9),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            isVoted
                                ? const Color(0xFF0F172A)
                                : const Color(0xFF94A3B8),
                          ),
                          minHeight: 6,
                        ),
                      ),
                      // 익명이 아닐 경우 투표자 프로필 뱃지 노출
                      if (!vote.isAnonymous && voterMembers.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 4,
                          children: voterMembers.map((m) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _hexToColor(m.colorHex)
                                    .withValues(alpha: 0.3),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  HaruChipIconViewer(
                                    iconKey: m.icon,
                                    size: 11,
                                    circular: true,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    m.name,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }(),
          ],

          // 다시 투표하기 버튼
          if (!isClosed && myVotedCount > 0)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () {
                  ref
                      .read(scheduleRoomsProvider.notifier)
                      .reVote(room.id, vote.id, myMember.uid);
                },
                icon: const Icon(Icons.refresh_rounded, size: 14),
                label: const Text(
                  '다시 투표하기',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
