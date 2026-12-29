import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_typography.dart';
import '../../../design_system/colors.dart';
import '../../categories/providers/category_provider.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../shared/widgets/haru_calendar_picker.dart';
import '../../shared/widgets/smart_delete_confirmation_sheet.dart';
import '../../trash/logic/trash_service.dart';
import '../../widgets/providers/home_widget_provider.dart';
import '../models/wedding_extras_models.dart';
import '../providers/wedding_extras_provider.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

String _fmtDateWithWd(DateTime d) {
  const weekdays = ['월', '화', '수', '목', '금', '토', '일'];
  final wd = weekdays[(d.weekday - 1).clamp(0, 6)];
  return '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}($wd)';
}

/// [청첩장 모임 & 하객/보증인원] 독립 관리 섹션
///
/// 1) 보증인원 카운터 대시보드: 계약 보증인원 | 현재 확정 하객 | 차이(±N명)
/// 2) 청첩장 모임(청모) 리스트: 모임명, 날짜/장소, 소속(신랑/신부/공동), 인원, 1인당 식대, 완료 토글
class WeddingInvitationMeetingSection extends ConsumerWidget {
  const WeddingInvitationMeetingSection({super.key, this.categoryId});

  final String? categoryId;

  static const Color _butterYellow = AppColors.chipYellowBg; // #FFE699
  static const Color _deepBrown = AppColors.chipYellowText; // #3A2E1A
  static const Color _softGray = Color(0xFFF8F9FA);

  bool get _hasCategoryId => categoryId != null && categoryId!.isNotEmpty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = ref.watch(
      categoryThemeTokensByIdProvider((
        categoryId: categoryId,
        categoryKey: 'wedding',
      )),
    );
    final extras = _hasCategoryId
        ? ref.watch(weddingExtrasByCategoryProvider(categoryId!))
        : ref.watch(weddingExtrasProvider);
    final diff = extras.guestDiff;
    final diffText = diff == 0 ? '0명' : (diff > 0 ? '+$diff명' : '$diff명');
    final sortedMeetings = List<WeddingInvitationMeeting>.from(extras.meetings)
      ..sort(compareMeetingsByCloseness);

    return Column(
      key: const Key('wedding_invitation_meetings_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 상단 헤더 + 단일 [+] 라운드 아이콘 버튼
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  const Flexible(
                    child: Text(
                      '청첩장 모임',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.protoHeading,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: tokens.borderAndBadgeColor,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${sortedMeetings.length}건',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: tokens.accentTextColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              key: const Key('wedding_add_meeting_btn'),
              onTap: () => _showMeetingEditSheet(context, ref),
              borderRadius: BorderRadius.circular(999),
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: tokens.borderAndBadgeColor,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.add_rounded,
                  size: 19,
                  color: tokens.accentTextColor,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),

        // 1. 보증인원 카운터 대시보드 (탭하여 보증인원/기타 하객 수정)
        Material(
          color: Colors.transparent,
          child: InkWell(
            key: const Key('wedding_guest_counter_card'),
            onTap: () => _showGuestCountEditSheet(context, ref, extras),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [tokens.cardTintColor, tokens.cardTintStrongColor],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: tokens.borderColor),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.035),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildCounterCol(
                      '계약 보증인원',
                      '${extras.guaranteedGuests}명',
                      tokens.accentTextColor,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 24,
                    color: tokens.borderColor,
                  ),
                  Expanded(
                    child: _buildCounterCol(
                      '현재 확정 하객',
                      '${extras.totalConfirmedGuests}명',
                      tokens.accentTextColor,
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 24,
                    color: tokens.borderColor,
                  ),
                  Expanded(
                    child: _buildCounterCol(
                      '차이',
                      diffText,
                      diff >= 0
                          ? tokens.subTones.statusDone.foreground
                          : tokens.subTones.statusWarning.foreground,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),

        // 2. 청첩장 모임(청모) D-Day 임박순 슬림 리스트
        if (sortedMeetings.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.025),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: const Text(
              '등록된 청첩장 모임이 없습니다. 우측 [+]로 추가해 보세요.',
              style: TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
            ),
          )
        else
          Container(
            key: const Key('wedding_meetings_sorted_list'),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(9, 8, 9, 4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(15),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.025),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              children: [
                for (final meeting in sortedMeetings)
                  _buildMeetingCard(context, ref, meeting),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildCounterCol(String label, String value, Color valueColor) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: Color(0xFF8C7E6A),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w900,
            color: valueColor,
          ),
        ),
      ],
    );
  }

  /// 1줄 슬림 청모 타일: `[체크] 모임명 · 📍장소 · N명 -------- [ 2026.11.29(일) · D-3 ]`
  Widget _buildMeetingCard(
    BuildContext context,
    WidgetRef ref,
    WeddingInvitationMeeting meeting,
  ) {
    final badgeText = meeting.formattedDateWithWeekdayAndDday();
    final hasDate = meeting.meetingDate != null;
    final detailMeta =
        '${meeting.location.isNotEmpty ? '· 📍${meeting.location} ' : ''}· ${meeting.attendeeCount}명';

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: _softGray,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: Key('wedding_meeting_card_${meeting.id}'),
          onTap: () => _showMeetingEditSheet(context, ref, existing: meeting),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm + 1,
              vertical: AppSpacing.sm - 1,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                InkWell(
                  key: Key('wedding_meeting_check_${meeting.id}'),
                  onTap: () {
                    if (_hasCategoryId) {
                      ref
                          .read(
                            weddingExtrasByCategoryProvider(categoryId!)
                                .notifier,
                          )
                          .toggleMeetingCompleted(meeting.id);
                    } else {
                      ref
                          .read(weddingExtrasProvider.notifier)
                          .toggleMeetingCompleted(meeting.id);
                    }
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: 19,
                    height: 19,
                    decoration: BoxDecoration(
                      color: meeting.isCompleted ? _butterYellow : Colors.white,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: meeting.isCompleted
                        ? const Icon(
                            Icons.check_rounded,
                            size: 13,
                            color: _deepBrown,
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.xs + 2,
                    runSpacing: AppSpacing.xs,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: AppSpacing.xs,
                        runSpacing: 2,
                        children: [
                          Text(
                            meeting.title,
                            style: AppTypography.label.copyWith(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: meeting.isCompleted
                                  ? const Color(0xFF9CA3AF)
                                  : _deepBrown,
                              decoration: meeting.isCompleted
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          Text(
                            detailMeta,
                            style: AppTypography.label.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: meeting.isCompleted
                                  ? const Color(0xFFB0B7C3)
                                  : const Color(0xFF8C7E6A),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: meeting.isCompleted
                              ? const Color(0xFFECEEF1)
                              : (hasDate
                                  ? const Color(0xFFFFF4CC)
                                  : Colors.white),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Text(
                          badgeText,
                          style: AppTypography.micro.copyWith(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: meeting.isCompleted
                                ? const Color(0xFF9CA3AF)
                                : (hasDate
                                    ? _deepBrown
                                    : const Color(0xFF9CA3AF)),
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
      ),
    );
  }

  Future<void> _showGuestCountEditSheet(
    BuildContext context,
    WidgetRef ref,
    WeddingExtrasState extras,
  ) {
    return showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _GuestCountEditSheet(
        categoryId: categoryId,
        extras: extras,
      ),
    );
  }

  Future<void> _showMeetingEditSheet(
    BuildContext context,
    WidgetRef ref, {
    WeddingInvitationMeeting? existing,
  }) {
    return showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _InvitationMeetingEditSheet(
        categoryId: categoryId,
        existing: existing,
      ),
    );
  }
}

class _GuestCountEditSheet extends ConsumerStatefulWidget {
  const _GuestCountEditSheet({
    required this.categoryId,
    required this.extras,
  });

  final String? categoryId;
  final WeddingExtrasState extras;

  @override
  ConsumerState<_GuestCountEditSheet> createState() =>
      _GuestCountEditSheetState();
}

class _GuestCountEditSheetState extends ConsumerState<_GuestCountEditSheet> {
  static const Color _butterYellow = AppColors.chipYellowBg;
  static const Color _deepBrown = AppColors.chipYellowText;
  static const Color _softGray = Color(0xFFF8F9FA);

  late final TextEditingController _guaranteedCtrl;
  late final TextEditingController _extraCtrl;

  bool get _hasCategoryId =>
      widget.categoryId != null && widget.categoryId!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _guaranteedCtrl = TextEditingController(
      text: widget.extras.guaranteedGuests.toString(),
    );
    _extraCtrl = TextEditingController(
      text: widget.extras.extraConfirmedGuests.toString(),
    );
  }

  @override
  void dispose() {
    _guaranteedCtrl.dispose();
    _extraCtrl.dispose();
    super.dispose();
  }

  void _save() {
    FocusScope.of(context).unfocus();
    final g = int.tryParse(_guaranteedCtrl.text.trim()) ??
        widget.extras.guaranteedGuests;
    final e = int.tryParse(_extraCtrl.text.trim()) ??
        widget.extras.extraConfirmedGuests;
    if (_hasCategoryId) {
      ref
          .read(weddingExtrasByCategoryProvider(widget.categoryId!).notifier)
          .setGuestCounts(
            guaranteedGuests: g,
            extraConfirmedGuests: e,
          );
    } else {
      ref.read(weddingExtrasProvider.notifier).setGuestCounts(
            guaranteedGuests: g,
            extraConfirmedGuests: e,
          );
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ref.watch(
      categoryThemeTokensByIdProvider((
        categoryId: widget.categoryId,
        categoryKey: 'wedding',
      )),
    );
    final btnBg = tokens.borderAndBadgeColor;
    final btnFg = tokens.accentTextColor;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 34,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5E7EB),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                '보증인원 및 하객 수 설정',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: btnFg,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _buildSheetNumField(
                      key: const Key('wedding_guaranteed_guests_input'),
                      label: '웨딩홀 계약 보증인원',
                      controller: _guaranteedCtrl,
                      suffix: '명',
                      textColor: _deepBrown,
                      fillColor: _softGray,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildSheetNumField(
                      key: const Key('wedding_extra_guests_input'),
                      label: '청모 외 확정 하객',
                      controller: _extraCtrl,
                      suffix: '명',
                      textColor: _deepBrown,
                      fillColor: _softGray,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '청첩장 모임 등록 인원(${widget.extras.meetingGuestsTotal}명)과 자동 합산됩니다.',
                style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF9CA3AF),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  key: const Key('wedding_guest_count_save_btn'),
                  onPressed: _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: btnBg,
                    foregroundColor: _butterYellow == btnBg ? _deepBrown : btnFg,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    '저장하기',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InvitationMeetingEditSheet extends ConsumerStatefulWidget {
  const _InvitationMeetingEditSheet({
    required this.categoryId,
    this.existing,
  });

  final String? categoryId;
  final WeddingInvitationMeeting? existing;

  @override
  ConsumerState<_InvitationMeetingEditSheet> createState() =>
      _InvitationMeetingEditSheetState();
}

class _InvitationMeetingEditSheetState
    extends ConsumerState<_InvitationMeetingEditSheet> {
  static const Color _deepBrown = AppColors.chipYellowText;
  static const Color _softGray = Color(0xFFF8F9FA);

  late final TextEditingController _titleCtrl;
  late final TextEditingController _locCtrl;
  late final TextEditingController _countCtrl;
  late final TextEditingController _mealCtrl;
  DateTime? _selectedDate;
  late GuestAffiliation _affiliation;

  bool get _hasCategoryId =>
      widget.categoryId != null && widget.categoryId!.isNotEmpty;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _titleCtrl = TextEditingController(text: existing?.title ?? '');
    _locCtrl = TextEditingController(text: existing?.location ?? '');
    _countCtrl = TextEditingController(
      text: (existing?.attendeeCount ?? 4).toString(),
    );
    _mealCtrl = TextEditingController(
      text: (existing?.mealCostPerPerson ?? 50000).toString(),
    );
    _selectedDate = existing?.meetingDate;
    _affiliation = existing?.affiliation ?? GuestAffiliation.joint;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _locCtrl.dispose();
    _countCtrl.dispose();
    _mealCtrl.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final existing = widget.existing;
    if (existing == null) return;
    FocusScope.of(context).unfocus();

    final effectiveCatId = _hasCategoryId
        ? widget.categoryId!
        : (ref
                .read(categoryListProvider)
                .where((c) => !c.isDeleted && c.categoryKey == 'wedding')
                .firstOrNull
                ?.id ??
            'wedding');
    final liveCat = ref
        .read(categoryListProvider)
        .where((c) => !c.isDeleted && c.id == effectiveCatId)
        .firstOrNull;
    final partnerLink =
        ref.read(friendSystemProvider.notifier).resolvePartnerLink(
              categoryKey: 'wedding',
              categoryId: effectiveCatId,
              categoryMetadata: liveCat?.metadata,
            );
    final tokens = ref.read(
      categoryThemeTokensByIdProvider((
        categoryId: widget.categoryId,
        categoryKey: 'wedding',
      )),
    );

    final targets = <SmartDeleteTarget>[
      SmartDeleteTarget(
        scope: DeleteTargetScope.linkedCategory,
        title: '청첩장 모임 (${liveCat?.name ?? '결혼 준비'})',
        subtitle: '모임 목록에서 제거하고 30일 휴지통으로 이동해요',
        initialSelected: true,
      ),
      if (existing.meetingDate != null)
        const SmartDeleteTarget(
          scope: DeleteTargetScope.personalCalendar,
          title: '내 캘린더 연동 일정',
          subtitle: '캘린더에 표시된 청첩장 모임 일정도 함께 정리해요',
          initialSelected: true,
        ),
      if (partnerLink != null)
        SmartDeleteTarget(
          scope: DeleteTargetScope.sharedPartnerOrCompanions,
          title: '상대방(${partnerLink.partner.nickname})에게서도 함께 삭제',
          subtitle: '해제하면 내 것만 삭제(공유 격리)되고 상대방 데이터는 유지돼요',
          initialSelected: false,
        ),
    ];

    final selection = await showSmartDeleteConfirmationSheet(
      context,
      itemTitle: existing.title,
      targets: targets,
      themeTokens: tokens,
    );
    if (selection == null || !mounted) return;

    final myUid = ref.read(friendSystemProvider).myProfile.id;
    if (selection.deleteLinkedCategory || selection.deletePersonalCalendar) {
      if (_hasCategoryId ||
          ref
              .read(categoryListProvider)
              .any((c) => !c.isDeleted && c.id == effectiveCatId)) {
        ref.read(trashServiceProvider).trashWeddingMeeting(
              categoryId: effectiveCatId,
              meeting: existing,
              ownerUserId: myUid,
              detachedFromShared: !selection.deleteForSharedOthers,
            );
      } else {
        ref.read(weddingExtrasProvider.notifier).deleteMeeting(existing.id);
      }
    }

    if (selection.deleteForSharedOthers && partnerLink != null) {
      ref.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
            eventId: 'shared-del-wed-meet-${existing.id}',
            categoryKey: 'wedding',
            categoryId: effectiveCatId,
            title: existing.title,
            startDate: existing.meetingDate ?? DateTime.now(),
            sourceType: 'shared_event_delete',
            targetUids: [partnerLink.partner.id],
            targetNames: [partnerLink.partner.nickname],
            explicitRoomId: partnerLink.roomId,
          );
    }

    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('청첩장 모임이 휴지통으로 이동되었습니다. (30일 이내 개별 복원 가능)'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _save() {
    FocusScope.of(context).unfocus();
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final count = int.tryParse(_countCtrl.text.trim()) ?? 1;
    final meal = int.tryParse(_mealCtrl.text.replaceAll(',', '').trim()) ?? 0;
    final existing = widget.existing;

    final WeddingInvitationMeeting savedMeeting;
    if (existing != null) {
      final updated = existing.copyWith(
        title: title,
        location: _locCtrl.text.trim(),
        meetingDate: _selectedDate,
        clearMeetingDate: _selectedDate == null,
        affiliation: _affiliation,
        attendeeCount: count,
        mealCostPerPerson: meal,
      );
      if (_hasCategoryId) {
        ref
            .read(weddingExtrasByCategoryProvider(widget.categoryId!).notifier)
            .updateMeeting(updated);
      } else {
        ref.read(weddingExtrasProvider.notifier).updateMeeting(updated);
      }
      savedMeeting = updated;
    } else {
      final created = WeddingInvitationMeeting(
        id: 'meeting-${DateTime.now().microsecondsSinceEpoch}',
        title: title,
        location: _locCtrl.text.trim(),
        meetingDate: _selectedDate,
        affiliation: _affiliation,
        attendeeCount: count,
        mealCostPerPerson: meal,
      );
      if (_hasCategoryId) {
        ref
            .read(weddingExtrasByCategoryProvider(widget.categoryId!).notifier)
            .addMeeting(created);
      } else {
        ref.read(weddingExtrasProvider.notifier).addMeeting(created);
      }
      savedMeeting = created;
    }

    // 연결된 파트너(예비신랑/예비신부)가 있다면 청첩장 모임 추가·수정을 공유 큐에 자동 동기화
    final effectiveCatId = _hasCategoryId
        ? widget.categoryId!
        : (ref
                .read(categoryListProvider)
                .where((c) => !c.isDeleted && c.categoryKey == 'wedding')
                .firstOrNull
                ?.id ??
            'wedding');
    final liveCat = ref
        .read(categoryListProvider)
        .where((c) => !c.isDeleted && c.id == effectiveCatId)
        .firstOrNull;
    final partnerLink =
        ref.read(friendSystemProvider.notifier).resolvePartnerLink(
              categoryKey: 'wedding',
              categoryId: effectiveCatId,
              categoryMetadata: liveCat?.metadata,
            );
    if (partnerLink != null) {
      ref.read(friendSystemProvider.notifier).syncSharedCalendarEvent(
            eventId: 'wedding-meet-${savedMeeting.id}',
            categoryKey: 'wedding',
            categoryId: effectiveCatId,
            title: savedMeeting.title,
            startDate: savedMeeting.meetingDate ?? DateTime.now(),
            sourceType: 'wedding_meeting',
            isAllDay: true,
            targetUids: [partnerLink.partner.id],
            targetNames: [partnerLink.partner.nickname],
            explicitRoomId: partnerLink.roomId,
          );
    }

    unawaited(syncHomeWidgetsFromWidgetRef(ref));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = ref.watch(
      categoryThemeTokensByIdProvider((
        categoryId: widget.categoryId,
        categoryKey: 'wedding',
      )),
    );
    final selectedBg = tokens.borderAndBadgeColor;
    final selectedFg = tokens.accentTextColor;
    final existing = widget.existing;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 34,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5E7EB),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Text(
                  existing != null ? '청첩장 모임 수정' : '새 청첩장 모임 등록',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: selectedFg,
                  ),
                ),
                const SizedBox(height: 10),
                _buildSheetTextField(
                  key: const Key('wedding_meeting_title_input'),
                  label: '모임명',
                  controller: _titleCtrl,
                  hint: '예: 초등 동창 청모, 회사 동기 모임',
                  textColor: _deepBrown,
                  fillColor: _softGray,
                ),
                const SizedBox(height: 8),
                _buildSheetTextField(
                  key: const Key('wedding_meeting_location_input'),
                  label: '장소',
                  controller: _locCtrl,
                  hint: '예: 강남역 모임 식당',
                  textColor: _deepBrown,
                  fillColor: _softGray,
                ),
                const SizedBox(height: 8),
                const Text(
                  '소속 구분',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8C7E6A),
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    for (final a in GuestAffiliation.values) ...[
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _affiliation = a),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color:
                                  _affiliation == a ? selectedBg : _softGray,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              a.labelKo,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: _affiliation == a
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: _affiliation == a
                                    ? selectedFg
                                    : const Color(0xFF6B7280),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (a != GuestAffiliation.values.last)
                        const SizedBox(width: 6),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '모임 날짜',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF8C7E6A),
                  ),
                ),
                const SizedBox(height: 4),
                InkWell(
                  onTap: () async {
                    FocusScope.of(context).unfocus();
                    final picked = await showHaruDatePicker(
                      context,
                      initialDate: _selectedDate ?? DateTime.now(),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2040),
                    );
                    if (picked != null && mounted) {
                      setState(() => _selectedDate = picked);
                    }
                  },
                  borderRadius: BorderRadius.circular(11),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: _softGray,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Text(
                      _selectedDate != null
                          ? _fmtDateWithWd(_selectedDate!)
                          : '날짜 선택 (미정)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: _selectedDate != null
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _selectedDate != null
                            ? _deepBrown
                            : const Color(0xFF9CA3AF),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildSheetNumField(
                        key: const Key('wedding_meeting_count_input'),
                        label: '참석 인원수',
                        controller: _countCtrl,
                        suffix: '명',
                        textColor: _deepBrown,
                        fillColor: _softGray,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildSheetNumField(
                        label: '1인당 예상 식대',
                        controller: _mealCtrl,
                        suffix: '원',
                        textColor: _deepBrown,
                        fillColor: _softGray,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (existing != null) ...[
                      TextButton(
                        key: const Key('wedding_meeting_delete_btn'),
                        onPressed: _delete,
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFF9CA3AF),
                        ),
                        child: const Text(
                          '삭제',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: ElevatedButton(
                          key: const Key('wedding_meeting_save_btn'),
                          onPressed: _save,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: selectedBg,
                            foregroundColor: selectedFg,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            existing != null ? '수정 저장' : '모임 추가',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _buildSheetTextField({
  Key? key,
  required String label,
  required TextEditingController controller,
  required String hint,
  required Color textColor,
  required Color fillColor,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: Color(0xFF8C7E6A),
        ),
      ),
      const SizedBox(height: 4),
      TextField(
        key: key,
        controller: controller,
        style: TextStyle(fontSize: 13, color: textColor),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
          filled: true,
          fillColor: fillColor,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    ],
  );
}

Widget _buildSheetNumField({
  Key? key,
  required String label,
  required TextEditingController controller,
  required String suffix,
  required Color textColor,
  required Color fillColor,
}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: Color(0xFF8C7E6A),
        ),
      ),
      const SizedBox(height: 4),
      TextField(
        key: key,
        controller: controller,
        keyboardType: TextInputType.number,
        style: TextStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
        decoration: InputDecoration(
          suffixText: suffix,
          suffixStyle: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Color(0xFF8C7E6A),
          ),
          filled: true,
          fillColor: fillColor,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(11),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    ],
  );
}
