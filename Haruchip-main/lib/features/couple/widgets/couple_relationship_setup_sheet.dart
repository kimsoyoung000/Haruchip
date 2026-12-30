import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../design_system/colors.dart';
import '../../categories/providers/category_provider.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../shared/widgets/haru_calendar_picker.dart';
import '../../shared/widgets/inline_friend_invite_sheet.dart';
import '../models/couple_relationship.dart';
import '../providers/couple_provider.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 커플 "만난 날 및 재회 설정" 컴팩트 화이트 바텀시트
///
/// - 커플 상세 화면과 온보딩/카테고리 추가 흐름이 함께 사용한다.
/// - [isInitialized]가 `false`이면 시작일 기본값을 무조건 오늘 날짜(Today)로 열어
///   휠 피커가 과거 목업 날짜(2024년 등)로 잡히지 않도록 보장한다.
/// - 모든 날짜 필드(시작일/이별일/재회일) 터치 시 중간 팝업 없이 인라인 휠 피커로 직행한다.
Future<bool> showCoupleRelationshipSetupSheet(
  BuildContext context,
  WidgetRef ref, {
  String? categoryId,
  bool isInitialized = true,
}) async {
  final tokens = ref.read(
    categoryThemeTokensByIdProvider((
      categoryId: categoryId,
      categoryKey: 'couple',
    )),
  );
  final couple = (categoryId != null && categoryId.isNotEmpty)
      ? ref.read(coupleByCategoryProvider(categoryId))
      : ref.read(coupleProvider);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  final isLegacyMockStart = !isInitialized ||
      (couple.startDate.year == 2024 &&
          couple.startDate.month == 5 &&
          couple.startDate.day == 14 &&
          !isInitialized);

  DateTime tempStartDate = isLegacyMockStart ? today : couple.startDate;
  List<ReunionPeriod> tempReunions = isInitialized
      ? couple.reunions.map((r) => r.copyWith()).toList()
      : <ReunionPeriod>[];

  String formatDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  final saved = await showAppModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setModalState) {
          final mediaQuery = MediaQuery.of(context);
          final currentNow = DateTime.now();
          final currentToday =
              DateTime(currentNow.year, currentNow.month, currentNow.day);
          final totalElapsed = currentToday
              .difference(DateTime(
                tempStartDate.year,
                tempStartDate.month,
                tempStartDate.day,
              ))
              .inDays;
          final breakupDays =
              tempReunions.fold<int>(0, (sum, r) => sum + r.length.inDays);
          final previewDays = (totalElapsed - breakupDays).clamp(0, 99999);

          return Padding(
            padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: mediaQuery.size.height * 0.72,
              ),
              child: Container(
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // 드래그 핸들
                      Container(
                        margin: const EdgeInsets.only(top: 10, bottom: 4),
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE5E7EB),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      // 헤더
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 2, 10, 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Expanded(
                              child: Text(
                                '만난 날 및 재회 설정',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.protoHeading,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                color: Color(0xFF9CA3AF),
                                size: 20,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              onPressed: () =>
                                  dismissBottomSheetSafely(ctx, result: false),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1, color: Color(0xFFF3F4F6)),
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // 현재 연애 일수 프리뷰 카드 (전역 테마 토큰 연동)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                decoration: BoxDecoration(
                                  color: tokens.cardTintColor,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: tokens.borderColor),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.favorite_rounded,
                                      color: tokens.accentColor,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 10),
                                    Text(
                                      '현재 연애 일수',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: tokens.mutedTextColor,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      '${previewDays + 1}일',
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w900,
                                        color: tokens.accentTextColor,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),

                              // 섹션 0: 함께하는 연인 인라인 친구 검색·초대 (`categoryId` 우선 분리)
                              Consumer(
                                builder: (consumerCtx, cRef, _) {
                                  final hasCatId =
                                      categoryId != null && categoryId.isNotEmpty;
                                  final allowLegacy = !hasCatId ||
                                      cRef.watch(
                                        isPrimaryLegacyCategoryProvider((
                                          categoryId: categoryId,
                                          categoryKey: 'couple',
                                        )),
                                      );
                                  final link = cRef.watch(
                                    friendSystemProvider.select(
                                      (s) => s.partnerForCategory(
                                        categoryId: categoryId,
                                        categoryKey: 'couple',
                                        allowLegacyKeyFallback: allowLegacy,
                                      ),
                                    ),
                                  );
                                  final pendingReq = cRef.watch(
                                    friendSystemProvider.select(
                                      (s) => s.pendingOutgoingCategoryRequest(
                                        categoryId: categoryId,
                                        categoryKey: 'couple',
                                        allowLegacyKeyFallback: allowLegacy,
                                      ),
                                    ),
                                  );
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: link == null && pendingReq != null
                                          ? const Color(0xFFF3F4F6)
                                          : AppColors.cleanCanvasBg,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          link == null && pendingReq != null
                                              ? Icons.hourglass_top_rounded
                                              : Icons.person_add_alt_1_rounded,
                                          size: 18,
                                          color: link == null && pendingReq != null
                                              ? const Color(0xFF9CA3AF)
                                              : AppColors.protoHeading,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                '함께하는 연인 연결',
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: link == null &&
                                                          pendingReq != null
                                                      ? const Color(0xFF6B7280)
                                                      : AppColors.protoHeading,
                                                ),
                                              ),
                                              Text(
                                                link != null
                                                    ? '${link.partner.fullHandle} 연결됨'
                                                    : (pendingReq != null
                                                        ? pendingReq
                                                            .outgoingPendingLabel
                                                        : '내 친구 목록에서 연동 요청하기'),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: link == null &&
                                                          pendingReq != null
                                                      ? const Color(0xFF9CA3AF)
                                                      : AppColors.protoSubtitle,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        if (link == null && pendingReq != null)
                                          TextButton(
                                            key: Key(
                                              'couple_setup_cancel_pending_${pendingReq.id}',
                                            ),
                                            onPressed: () async {
                                              await cRef
                                                  .read(
                                                    friendSystemProvider
                                                        .notifier,
                                                  )
                                                  .cancelCategoryShareRequest(
                                                    pendingReq.id,
                                                  );
                                            },
                                            style: TextButton.styleFrom(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 4,
                                              ),
                                              minimumSize: Size.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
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
                                          key: const Key(
                                            'couple_setup_invite_partner_btn',
                                          ),
                                          onPressed: () async {
                                            final picked =
                                                await showInlineFriendInviteSheet(
                                              consumerCtx,
                                              title: '커플 연동 요청',
                                              subtitle:
                                                  '먼저 친구로 수락된 내 친구 목록에서만 연동 요청을 보낼 수 있어요.',
                                              allowMultiSelect: false,
                                              friendsOnly: true,
                                              singleActionLabel: '요청',
                                            );
                                            if (picked == null ||
                                                picked.isEmpty) {
                                              return;
                                            }
                                            final partner = picked.first;
                                            final res = await cRef
                                                .read(friendSystemProvider
                                                    .notifier)
                                                .sendCategoryShareRequest(
                                                  categoryKey: 'couple',
                                                  categoryId: categoryId,
                                                  categoryName: '커플',
                                                  target: partner,
                                                );
                                            if (consumerCtx.mounted) {
                                              ScaffoldMessenger.of(consumerCtx)
                                                  .showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    res.ok
                                                        ? '${partner.nickname}님에게 커플 연동 요청을 보냈어요. 수락하면 연동됩니다.'
                                                        : (res.error ??
                                                            '연동 요청을 보내지 못했어요.'),
                                                  ),
                                                  behavior:
                                                      SnackBarBehavior.floating,
                                                ),
                                              );
                                            }
                                          },
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                tokens.borderAndBadgeColor,
                                            foregroundColor:
                                                tokens.accentTextColor,
                                            elevation: 0,
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 6,
                                            ),
                                            minimumSize: Size.zero,
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                          ),
                                          child: Text(
                                            link != null ? '변경' : '연동 요청',
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 14),

                              // 섹션 1: 처음 만난 날 (시작일) -> 즉시 인라인 휠 피커 직행
                              const Text(
                                '처음 만난 날 (시작일)',
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.protoHeading,
                                ),
                              ),
                              const SizedBox(height: 6),
                              InkWell(
                                key: const Key('couple_start_date_field'),
                                onTap: () async {
                                  final picked = await showHaruDatePicker(
                                    context,
                                    initialDate: tempStartDate,
                                    firstDate: DateTime(1950),
                                    lastDate: DateTime(2100),
                                    title: '처음 만난 날',
                                  );
                                  if (picked != null) {
                                    setModalState(() => tempStartDate = picked);
                                  }
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 11,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8F9FA),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        formatDate(tempStartDate),
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.protoHeading,
                                        ),
                                      ),
                                      Icon(
                                        Icons.calendar_today_rounded,
                                        size: 16,
                                        color: tokens.accentTextColor,
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              const SizedBox(height: 14),

                              // 섹션 2: 이별 / 재회 이력 (컴팩트 축약)
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    '이별 / 재회 이력',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.protoHeading,
                                    ),
                                  ),
                                  TextButton(
                                    key: const Key('couple_add_reunion_button'),
                                    onPressed: () {
                                      setModalState(() {
                                        tempReunions.add(
                                          ReunionPeriod(
                                            breakupDate: currentToday,
                                            reuniteDate: currentToday,
                                          ),
                                        );
                                      });
                                    },
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      foregroundColor: tokens.accentTextColor,
                                    ),
                                    child: Text(
                                      '+ 재회 추가',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
                                        color: tokens.accentTextColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              const Text(
                                '이별 기간만큼 총 연애 일수에서 제외됩니다.',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF9CA3AF),
                                ),
                              ),
                              const SizedBox(height: 8),

                              if (tempReunions.isEmpty)
                                Container(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8F9FA),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Text(
                                    '등록된 이별/재회 기간이 없습니다.',
                                    style: TextStyle(
                                      color: Color(0xFF9CA3AF),
                                      fontSize: 12,
                                    ),
                                  ),
                                )
                              else
                                for (int i = 0; i < tempReunions.length; i++)
                                  Container(
                                    margin: const EdgeInsets.only(bottom: 8),
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8F9FA),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              '기간 #${i + 1}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                                color: Color(0xFF4B5563),
                                              ),
                                            ),
                                            IconButton(
                                              padding: EdgeInsets.zero,
                                              constraints:
                                                  const BoxConstraints(),
                                              icon: Icon(
                                                Icons.close_rounded,
                                                color: tokens.subTones.statusDanger.foreground,
                                                size: 16,
                                              ),
                                              onPressed: () {
                                                setModalState(() {
                                                  tempReunions.removeAt(i);
                                                });
                                              },
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            // 이별일 -> 인라인 휠 피커 직행
                                            Expanded(
                                              child: InkWell(
                                                onTap: () async {
                                                  final picked =
                                                      await showHaruDatePicker(
                                                    context,
                                                    initialDate: tempReunions[i]
                                                        .breakupDate,
                                                    firstDate: DateTime(1950),
                                                    lastDate: DateTime(2100),
                                                    title: '이별일 선택',
                                                  );
                                                  if (picked != null) {
                                                    setModalState(() {
                                                      tempReunions[i] =
                                                          tempReunions[i]
                                                              .copyWith(
                                                        breakupDate: picked,
                                                      );
                                                    });
                                                  }
                                                },
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 10,
                                                    vertical: 7,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      const Text(
                                                        '이별일',
                                                        style: TextStyle(
                                                          fontSize: 10,
                                                          color:
                                                              Color(0xFF9CA3AF),
                                                        ),
                                                      ),
                                                      Text(
                                                        formatDate(
                                                            tempReunions[i]
                                                                .breakupDate),
                                                        style: const TextStyle(
                                                          fontSize: 12.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: AppColors
                                                              .protoHeading,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const Padding(
                                              padding: EdgeInsets.symmetric(
                                                  horizontal: 6),
                                              child: Text(
                                                '~',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                  color: Color(0xFF9CA3AF),
                                                ),
                                              ),
                                            ),
                                            // 재회일 -> 인라인 휠 피커 직행
                                            Expanded(
                                              child: InkWell(
                                                onTap: () async {
                                                  final picked =
                                                      await showHaruDatePicker(
                                                    context,
                                                    initialDate: tempReunions[i]
                                                            .reuniteDate ??
                                                        currentToday,
                                                    firstDate: DateTime(1950),
                                                    lastDate: DateTime(2100),
                                                    title: '재회일 선택',
                                                  );
                                                  if (picked != null) {
                                                    setModalState(() {
                                                      tempReunions[i] =
                                                          tempReunions[i]
                                                              .copyWith(
                                                        reuniteDate: picked,
                                                      );
                                                    });
                                                  }
                                                },
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                child: Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 10,
                                                    vertical: 7,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      const Text(
                                                        '재회일',
                                                        style: TextStyle(
                                                          fontSize: 10,
                                                          color:
                                                              Color(0xFF9CA3AF),
                                                        ),
                                                      ),
                                                      Text(
                                                        tempReunions[i]
                                                                    .reuniteDate !=
                                                                null
                                                            ? formatDate(
                                                                tempReunions[i]
                                                                    .reuniteDate!)
                                                            : '미재회',
                                                        style: const TextStyle(
                                                          fontSize: 12.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: AppColors
                                                              .protoHeading,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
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
                        ),
                      ),
                      // 하단 설정 완료 버튼 (전역 테마 토큰 연동)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                        child: SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            key: const Key('couple_setup_submit_button'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: tokens.accentColor,
                              foregroundColor: tokens.onAccentColor,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () {
                              if (categoryId != null && categoryId.isNotEmpty) {
                                ref
                                    .read(
                                      coupleByCategoryProvider(categoryId)
                                          .notifier,
                                    )
                                    .updateRelationship(
                                      startDate: tempStartDate,
                                      reunions: tempReunions,
                                    );
                              } else {
                                ref
                                    .read(coupleProvider.notifier)
                                    .updateRelationship(
                                      startDate: tempStartDate,
                                      reunions: tempReunions,
                                    );
                              }
                              Navigator.pop(ctx, true);
                            },
                            child: Text(
                              '설정 완료',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: tokens.onAccentColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
  return saved == true;
}
