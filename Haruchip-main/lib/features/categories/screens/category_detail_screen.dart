import '../../../core/sample_data.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../core/utils/safe_image_widget.dart';
import '../../../design_system/app_spacing.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../../../services/calendar/external_calendar_push_service.dart';
import '../../../services/storage/user_session.dart';
import '../../../shared/widgets/app_skeleton.dart';
import '../../calendar/providers/schedule_room_provider.dart';
import '../../calendar/services/external_calendar_connector.dart';
import '../../friends/providers/friend_system_provider.dart';
import '../../friends/widgets/partner_soft_dropdown_button.dart';
import '../logic/repeat_rule.dart';
import '../../military/widgets/military_category_view.dart';
import '../../plan/models/plan_item.dart';
import '../../plan/providers/plan_provider.dart';
import '../../shared/widgets/add_event_bottom_sheet.dart';
import '../../trash/logic/trash_service.dart';
import '../../trash/models/trash_item.dart';
import '../../widgets/providers/home_widget_provider.dart';
import '../data/baby_health_database.dart';
import '../logic/category_entry_mirrors.dart';
import '../logic/exam_title_formatter.dart';
import '../logic/fandom_schedule_builder.dart';
import '../models/baby_profile.dart';
import '../models/birthday_profile.dart';
import '../models/category.dart';
import '../models/fandom_profile.dart';
import '../models/pet_profile.dart';
import '../providers/category_provider.dart';
import '../widgets/baby_care_history_modal.dart';
import '../widgets/baby_care_quick_bar_widget.dart';
import '../widgets/baby_growth_card_widget.dart';
import '../widgets/baby_growth_record_modal.dart';
import '../widgets/baby_growth_records_widget.dart';
import '../widgets/baby_health_checkup_widget.dart';
import '../widgets/baby_vaccine_timeline_widget.dart';
import '../widgets/birthday_friend_modal.dart';
import '../widgets/birthday_grid_card_widget.dart';
import '../widgets/category_edit_modal.dart';
import '../widgets/category_onboarding_sheets.dart';
import '../widgets/skin_theme_card_container.dart';
import '../widgets/fandom_member_list_widget.dart';
import '../widgets/fandom_mini_album_widget.dart';
import '../widgets/pet_family_card_carousel_widget.dart';
import '../../professional/models/appointment_model.dart';
import '../../professional/models/goal_model.dart';
import '../../professional/models/routine_model.dart';
import '../../professional/widgets/add_appointment_modal.dart';
import '../../professional/widgets/add_goal_modal.dart';
import '../../professional/widgets/add_routine_modal.dart';
import '../../professional/widgets/appointment_category_view.dart';
import '../../professional/widgets/goal_category_view.dart';
import '../../professional/widgets/professional_archive_modal.dart';
import '../../professional/widgets/routine_category_view.dart';
import '../controllers/exam_category_controller.dart';
import '../models/exam_model.dart';
import '../models/solo_profile.dart';
import '../widgets/add_exam_modal.dart';
import '../widgets/exam_card_widget.dart';
import '../widgets/exam_official_db_modal.dart';
import '../widgets/solo_top_card_widget.dart';
import '../../hobby/widgets/add_hobby_modal.dart';
import '../../hobby/widgets/hobby_category_view.dart';
import '../../group/widgets/add_group_modal.dart';
import '../../group/widgets/group_category_view.dart';
import '../../travel/providers/travel_provider.dart';
import '../../travel/widgets/add_trip_modal.dart';
import '../../travel/widgets/travel_category_view.dart';
import '../../wedding/widgets/wedding_category_view.dart';
import '../../../shared/widgets/app_modal_bottom_sheet.dart';

/// 전체 카테고리 범용 상세 화면 (듀얼 리스트 & 카테고리 온보딩 & 꾸미기 에디터 연동)
class CategoryDetailScreen extends ConsumerStatefulWidget {
  const CategoryDetailScreen({
    super.key,
    required this.category,
  });

  final CategoryModel category;

  @override
  ConsumerState<CategoryDetailScreen> createState() => _CategoryDetailScreenState();
}

class _CategoryDetailScreenState extends ConsumerState<CategoryDetailScreen> {
  late CategoryModel _category;

  // Edit / Reordering mode for 'N일째' items
  bool _isReorderingMode = false;
  List<PlanItem> _customCountUpOrder = [];

  // Edit & Hidden filter mode for Exam category
  bool _isExamEditMode = false;
  bool _showHiddenExamsOnly = false;
  bool _showPastTimelineEvents = false;
  bool _showAllTimelineEvents = false;

  // Countdown timer for real-time D-Day tick and auto-expiration
  Timer? _countdownTicker;

  // Baby section management definitions
  static const List<String> kDefaultBabySectionOrder = [
    'careQuickBar',
    'vaccineTimeline',
    'healthCheckup',
    'growthRecords',
    'countUpList',
    'dDayList',
  ];

  static const Map<String, ({String label, IconData icon, String subtitle})> kBabySectionMeta = {
    'careQuickBar': (
      label: '원터치 케어 타임로그',
      icon: Icons.timer_outlined,
      subtitle: '수유, 이유식, 수면, 기저귀를 원터치로 기록하고 길게 눌러 상세 입력해요',
    ),
    'vaccineTimeline': (
      label: '국가 표준 필수 예방접종',
      icon: Icons.vaccines_outlined,
      subtitle: '질병관리청 35회 표준 일정을 확인하고 접종 완료를 체크할 수 있어요',
    ),
    'healthCheckup': (
      label: '국가 영유아 건강검진',
      icon: Icons.medical_services_outlined,
      subtitle: '건강보험공단 1~8차 검진 기간과 마감 D-Day를 한눈에 관리해요',
    ),
    'growthRecords': (
      label: '신체 성장 기록',
      icon: Icons.straighten_rounded,
      subtitle: '키, 몸무게를 기록하고 항목을 탭하여 수치를 수정·삭제할 수 있어요',
    ),
    'countUpList': (
      label: 'N일째 리스트',
      icon: Icons.trending_up_rounded,
      subtitle: '생후 일수 및 성장 기념일을 카운트업으로 확인해요',
    ),
    'dDayList': (
      label: '세부 D-Day 리스트',
      icon: Icons.event_note_rounded,
      subtitle: '백일, 첫돌, 병원 예약 등 다가오는 일정을 모아봐요',
    ),
  };

  List<String> _getBabySectionOrder() {
    final meta = _category.metadata;
    if (meta?['babySectionOrder'] is List) {
      final list = (meta!['babySectionOrder'] as List).map((e) => e.toString()).toList();
      final existing = list.toSet();
      for (final sec in kDefaultBabySectionOrder) {
        if (!existing.contains(sec)) {
          list.add(sec);
        }
      }
      return list;
    }
    return List.from(kDefaultBabySectionOrder);
  }

  Set<String> _getBabyHiddenSections() {
    final meta = _category.metadata;
    if (meta?['babyHiddenSections'] is List) {
      return (meta!['babyHiddenSections'] as List).map((e) => e.toString()).toSet();
    }
    return {};
  }

  void _saveBabySectionConfig(List<String> order, Set<String> hidden) {
    final currentMeta = Map<String, dynamic>.from(_category.metadata ?? {});
    currentMeta['babySectionOrder'] = order;
    currentMeta['babyHiddenSections'] = hidden.toList();
    currentMeta['babySectionGuideShown'] = true;
    currentMeta['isInitialized'] = true;

    final updated = _category.copyWith(metadata: currentMeta);
    setState(() {
      _category = updated;
    });
    ref.read(categoryListProvider.notifier).updateCategory(updated);
  }

  void _openBabySectionManagementModal({bool isInitialGuide = false}) {
    final currentOrder = List<String>.from(_getBabySectionOrder());
    final currentHidden = Set<String>.from(_getBabyHiddenSections());

    final tokens = CategoryThemeTokens.fromCategory(_category);

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            return Container(
              height: MediaQuery.sizeOf(sheetContext).height * 0.78,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 16, 14, 12),
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: Color(0xFFF3F4F6))),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: BoxDecoration(
                                  color: tokens.borderAndBadgeColor,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  Icons.tune_rounded,
                                  size: 19,
                                  color: tokens.accentTextColor,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      isInitialGuide ? '시작 섹션 가이드' : '아기 메인 섹션 관리',
                                      style: const TextStyle(
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.protoHeading,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      isInitialGuide
                                          ? '사용할 섹션을 체크해 켜고 각 기능을 확인해보세요'
                                          : '체크박스로 표시/숨김 및 순서 재배치 · 섹션별 안내',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: Color(0xFF64748B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => dismissBottomSheetSafely(sheetContext),
                          icon: const Icon(Icons.close_rounded, color: Color(0xFF9CA3AF)),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Theme(
                      data: Theme.of(modalContext).copyWith(
                        canvasColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                      ),
                      child: ReorderableListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        itemCount: currentOrder.length,
                        // ignore: deprecated_member_use
                        onReorder: (oldIndex, newIndex) {
                          setModalState(() {
                            if (oldIndex < newIndex) newIndex -= 1;
                            final item = currentOrder.removeAt(oldIndex);
                            currentOrder.insert(newIndex, item);
                          });
                        },
                        itemBuilder: (context, index) {
                          final secKey = currentOrder[index];
                          final meta = kBabySectionMeta[secKey];
                          final isHidden = currentHidden.contains(secKey);

                          return Container(
                            key: ValueKey('sec-$secKey'),
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: isHidden ? const Color(0xFFF1F5F9) : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                            
boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 2))],
),
                            child: Row(
                              children: [
                                Checkbox(
                                  value: !isHidden,
                                  activeColor: tokens.accentColor,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                                  onChanged: (val) {
                                    setModalState(() {
                                      if (val == true) {
                                        currentHidden.remove(secKey);
                                      } else {
                                        currentHidden.add(secKey);
                                      }
                                    });
                                  },
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  meta?.icon ?? Icons.dashboard_customize_outlined,
                                  size: 20,
                                  color: isHidden ? const Color(0xFF94A3B8) : tokens.accentTextColor,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              meta?.label ?? secKey,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.bold,
                                                color: isHidden ? const Color(0xFF94A3B8) : AppColors.protoHeading,
                                                decoration: isHidden ? TextDecoration.lineThrough : null,
                                              ),
                                            ),
                                          ),
                                          if (isHidden) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFE2E8F0),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: const Text(
                                                '숨김',
                                                style: TextStyle(fontSize: 10, color: Color(0xFF64748B), fontWeight: FontWeight.bold),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        meta?.subtitle ?? '',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: isHidden ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                                  color: index > 0 ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                  onPressed: index > 0
                                      ? () {
                                          setModalState(() {
                                            final item = currentOrder.removeAt(index);
                                            currentOrder.insert(index - 1, item);
                                          });
                                        }
                                      : null,
                                ),
                                IconButton(
                                  icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                                  color: index < currentOrder.length - 1 ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                  onPressed: index < currentOrder.length - 1
                                      ? () {
                                          setModalState(() {
                                            final item = currentOrder.removeAt(index);
                                            currentOrder.insert(index + 1, item);
                                          });
                                        }
                                      : null,
                                ),
                                const SizedBox(width: 2),
                                ReorderableDragStartListener(
                                  index: index,
                                  child: const Icon(Icons.drag_handle_rounded, color: Color(0xFF94A3B8)),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(top: BorderSide(color: Color(0xFFE5E7EB))),
                    ),
                    child: Row(
                      children: [
                        TextButton(
                          onPressed: () {
                            setModalState(() {
                              currentOrder.clear();
                              currentOrder.addAll(kDefaultBabySectionOrder);
                              currentHidden.clear();
                            });
                          },
                          child: const Text('기본값 복원', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
                        ),
                        const Spacer(),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: tokens.accentColor,
                            foregroundColor: tokens.onAccentColor,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () {
                            _saveBabySectionConfig(currentOrder, currentHidden);
                            Navigator.pop(sheetContext);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('✨ 아기 메인 섹션 순서 및 표시 설정이 저장되었습니다.'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                          child: Text(
                            isInitialGuide ? '시작하기' : '저장 완료',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _category = widget.category;
    _countdownTicker = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted) return;
      // 바텀시트·모달이 위에 열려 있을 때는 배경 화면 전체 리빌드를 건너뛴다.
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) return;
      setState(() {});
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkOnboarding();
    });
  }

  @override
  void didUpdateWidget(covariant CategoryDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.category.id != widget.category.id) {
      _category = widget.category;
    }
  }

  @override
  void dispose() {
    _countdownTicker?.cancel();
    super.dispose();
  }

  void _checkOnboarding() {
    final meta = _category.metadata;
    final isInitialized = meta?['isInitialized'] == true;
    final hasPartnerMetadata =
        (meta?['partnerUid']?.toString().isNotEmpty ?? false) ||
            (meta?['partnerRoomId']?.toString().isNotEmpty ?? false);
    final hasPartnerLink = ref
            .read(friendSystemProvider)
            .partnerForCategory(
              categoryKey: _category.categoryKey,
              categoryId: _category.id,
              allowLegacyKeyFallback: true,
            ) !=
        null;
    if (isInitialized || hasPartnerMetadata || hasPartnerLink) return;
    final existingPlans = ref.read(
      planItemsForCategoryProvider((
        categoryId: _category.id,
        categoryKey: _category.categoryKey,
      )),
    );
    if (existingPlans.isNotEmpty &&
        kCategoryKeysWithFirstEntryForm.contains(_category.categoryKey)) {
      return;
    }

    switch (_category.categoryKey) {
      case 'military':
        showMilitaryOnboardingSheet(context, category: _category, ref: ref).then((updated) {
          if (updated == true && mounted) _reloadCategory();
        });
        break;
      case 'baby':
        showBabyOnboardingSheet(context, category: _category, ref: ref).then((updated) {
          if (updated == true && mounted) {
            _reloadCategory();
            final guideShown = _category.metadata?['babySectionGuideShown'] == true;
            if (!guideShown) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _openBabySectionManagementModal(isInitialGuide: true);
                }
              });
            }
          }
        });
        break;
      case 'solo':
        showSoloOnboardingSheet(context, category: _category, ref: ref).then((updated) {
          if (updated == true && mounted) _reloadCategory();
        });
        break;
      case 'fandom':
        showFandomOnboardingSheet(context, category: _category, ref: ref).then((updated) {
          if (updated == true && mounted) _reloadCategory();
        });
        break;
      case 'pet':
        showPetOnboardingSheet(context, category: _category, ref: ref).then((updated) {
          if (updated == true && mounted) _reloadCategory();
        });
        break;
      case final k when k == 'custom' || k.startsWith('custom_'):
        showCustomOnboardingSheet(context, category: _category, ref: ref).then((updated) {
          if (updated == true && mounted) _reloadCategory();
        });
        break;
      case 'exam':
      case 'birthday':
      case 'plan':
      case 'goal':
      case 'routine':
        showFirstEntryFormForCategory(
          context,
          categoryKey: _category.categoryKey,
          categoryId: _category.id,
        ).then((entry) {
          if (entry != null && mounted) {
            final currentMeta = Map<String, dynamic>.from(_category.metadata ?? {});
            currentMeta['isInitialized'] = true;
            final list = List<dynamic>.from(currentMeta[entry.metaKey] as List? ?? []);
            list.add(entry.json);
            currentMeta[entry.metaKey] = list;

            final updated = _category.copyWith(metadata: currentMeta);
            ref.read(categoryListProvider.notifier).updateCategory(updated);
            if (entry.mirrors.isNotEmpty) {
              ref.read(planListProvider.notifier).addItems(entry.mirrors);
              final roomNotifier = ref.read(scheduleRoomsProvider.notifier);
              final authorUid = ref.read(currentUserProfileProvider).uid;
              for (final mirror in entry.mirrors) {
                if (mirror.roomLinks.isNotEmpty) {
                  roomNotifier.syncPlanMirrorsForEdit(
                    item: mirror,
                    authorUid: authorUid,
                    previousRoomIds: const {},
                  );
                }
                if (mirror.calendarSync.google || mirror.calendarSync.naver) {
                  _pushToExternalCalendars(mirror);
                }
              }
            }
            _reloadCategory();
          }
        });
        break;
      default:
        // 설정 폼이 없는 카테고리는 즉시 진입
        break;
    }
  }

  void _pushToExternalCalendars(PlanItem item) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    unawaited(
      ExternalCalendarPushService.instance
          .pushPlanItem(
            item: item,
            categoryColorHex: _category.colorHex,
          )
          .then((results) {
        if (!mounted) return;
        notifyExternalCalendarPushResults(messenger, results);
      }),
    );
  }

  void _reloadCategory() {
    final categories = ref.read(categoryListProvider);
    final found = categories.where((c) => c.id == _category.id).toList();
    if (found.isNotEmpty && mounted) {
      setState(() {
        _category = found.first;
      });
    }
  }

  Future<void> _openEditModal() async {
    final updated = await showCategoryEditModal(
      context,
      category: _category,
    );

    if (updated != null && mounted) {
      setState(() {
        _category = updated;
      });
      ref.read(categoryListProvider.notifier).updateCategory(updated);
      unawaited(syncHomeWidgetsFromWidgetRef(ref));
    }
  }

  Future<void> _openCategorySpecificSettings() async {
    bool? saved;
    switch (_category.categoryKey) {
      case 'military':
        saved = await showMilitaryOnboardingSheet(context, category: _category, ref: ref);
        break;
      case 'baby':
        saved = await showBabyOnboardingSheet(context, category: _category, ref: ref);
        break;
      case 'solo':
        saved = await showSoloOnboardingSheet(context, category: _category, ref: ref);
        break;
      case 'fandom':
        saved = await showFandomOnboardingSheet(context, category: _category, ref: ref);
        break;
      case 'pet':
        saved = await showPetOnboardingSheet(context, category: _category, ref: ref);
        break;
      case final k when k == 'custom' || k.startsWith('custom_'):
        saved = await showCustomOnboardingSheet(context, category: _category, ref: ref);
        break;
      default:
        break;
    }
    if (saved == true && mounted) _reloadCategory();
  }

  List<String> _getFandomAlbumPhotos() {
    final meta = _category.metadata;
    if (meta != null && meta['albumPhotos'] is List) {
      return (meta['albumPhotos'] as List<dynamic>)
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .take(FandomMiniAlbumWidget.maxPhotos)
          .toList();
    }
    // 레거시 topkku.photocardUrl 단일 사진이 남아 있으면 미니 앨범 첫 장으로 마이그레이션
    if (meta != null && meta['topkku'] is Map) {
      final legacyUrl = (meta['topkku'] as Map)['photocardUrl'] as String?;
      if (legacyUrl != null && legacyUrl.isNotEmpty) {
        return [legacyUrl];
      }
    }
    return const [];
  }

  List<FandomMember> _getFandomMembers() {
    final meta = _category.metadata;
    final raw = meta?['members'];
    if (raw is List) {
      final result = <FandomMember>[];
      for (final m in raw) {
        if (m is! Map) continue;
        try {
          result.add(FandomMember.fromJson(Map<String, dynamic>.from(m)));
        } catch (_) {}
      }
      return result;
    }
    return const [];
  }

  void _saveFandomAlbumPhotos(List<String> photos) {
    final updatedMeta = Map<String, dynamic>.from(_category.metadata ?? {});
    updatedMeta['albumPhotos'] = photos.take(FandomMiniAlbumWidget.maxPhotos).toList();
    final updated = _category.copyWith(metadata: updatedMeta);
    setState(() => _category = updated);
    ref.read(categoryListProvider.notifier).updateCategory(updated);
  }

  void _saveFandomMembers(List<FandomMember> members) {
    final updatedMeta = Map<String, dynamic>.from(_category.metadata ?? {});
    updatedMeta['members'] = members.map((m) => m.toJson()).toList();
    final updated = _category.copyWith(metadata: updatedMeta);
    setState(() => _category = updated);
    ref.read(categoryListProvider.notifier).updateCategory(updated);
  }

  SoloProfile _getSoloProfile() {
    final meta = _category.metadata;
    final now = DateTime.now();
    if (meta?['soloProfile'] is Map) {
      try {
        return SoloProfile.fromJson(
          Map<String, dynamic>.from(meta!['soloProfile'] as Map),
        );
      } catch (_) {}
    }
    final rawSoloStart = meta?['soloStartDate']?.toString();
    final legacySoloStart =
        rawSoloStart != null ? DateTime.tryParse(rawSoloStart) : null;

    return SoloProfile(
      mode: SoloMode.selfCare,
      selfCareStartDate: legacySoloStart ?? now.subtract(const Duration(days: 30)),
      crushStartDate: now.subtract(const Duration(days: 7)),
      showTopCard: true,
    );
  }

  void _saveSoloProfile(SoloProfile profile) {
    final updatedMeta = Map<String, dynamic>.from(_category.metadata ?? {});
    updatedMeta['soloProfile'] = profile.toJson();
    updatedMeta['soloStartDate'] = profile.activeStartDate.toIso8601String();
    updatedMeta['isInitialized'] = true;

    final updated = _category.copyWith(metadata: updatedMeta);
    setState(() => _category = updated);
    ref.read(categoryListProvider.notifier).updateCategory(updated);

    // Sync primary count-up item (scoped strictly to this category instance)
    final planNotifier = ref.read(planListProvider.notifier);
    final soloItems = ref.read(
      planItemsForCategoryProvider((
        categoryId: _category.id,
        categoryKey: 'solo',
      )),
    );

    final primaryTitle = profile.mode == SoloMode.selfCare ? '나에게 집중하기 시작한 날' : '마음이 설레기 시작한 날';

    if (soloItems.isNotEmpty) {
      final first = soloItems.first;
      planNotifier.updateItem(
        first.copyWith(
          title: primaryTitle,
          date: profile.activeStartDate,
          displayMode: DdayDisplayMode.daysCount,
        ),
      );
    } else {
      planNotifier.addItem(
        PlanItem(
          id: 'plan-solo-${_category.id}-${DateTime.now().microsecondsSinceEpoch}',
          title: primaryTitle,
          date: profile.activeStartDate,
          categoryKey: 'solo',
          categoryInstanceId: _category.id,
          isAllDay: true,
          displayMode: DdayDisplayMode.daysCount,
        ),
      );
    }
  }

  void _addSoloTag(String newTag) {
    final profile = _getSoloProfile();
    if (!profile.tags.contains(newTag)) {
      final updatedTags = [...profile.tags, newTag];
      _saveSoloProfile(profile.copyWith(tags: updatedTags));
    }
  }

  void _openAddEventWithTag(String tag) {
    showAddEventBottomSheet(
      context,
      categoryKey: 'solo',
      categoryInstanceId: _category.id,
      initialTitle: tag,
    );
  }

  String _formatDate(DateTime d) =>
      '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

  String _calculateDaysCount(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(d.year, d.month, d.day);
    final diff = today.difference(target).inDays + 1;
    return diff > 0 ? '$diff일째' : 'D-Day';
  }

  String _calculateDDayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(d.year, d.month, d.day);
    final diff = target.difference(today).inDays;
    if (diff == 0) return 'D-Day';
    if (diff > 0) return 'D-$diff';
    return 'D+${-diff}';
  }

  List<BirthdayProfile> _getBirthdayFriends([List<PlanItem>? rawItems]) {
    final meta = _category.metadata;
    final friendsRaw = meta?['friends'];
    final List<PlanItem> planItems = rawItems ??
        ref.read(
          planItemsForCategoryProvider((
            categoryId: _category.id,
            categoryKey: 'birthday',
          )),
        );

    final metaList = <BirthdayProfile>[];
    if (friendsRaw is List) {
      for (final e in friendsRaw) {
        if (e is! Map) continue;
        try {
          metaList.add(BirthdayProfile.fromJson(Map<String, dynamic>.from(e)));
        } catch (_) {}
      }
    }

    if (friendsRaw == null &&
        meta?['isolatedInstance'] != true &&
        meta?['isInitialized'] != true &&
        planItems.isEmpty) {
      // 화면에서 정렬하므로 수정 가능한 새 목록으로 돌려준다 (const [] 정렬 시 앱이 멈춤)
      return showSampleData ? [...kDefaultMockBirthdayFriends] : <BirthdayProfile>[];
    }

    // metadata['friends']가 단일 원본이며, 캘린더/레거시 경로로 planListProvider에만
    // 들어온 생일 항목이 있다면 기본값(양력) 카드로 병합해 누락을 방지한다.
    final seenIds = {for (final f in metaList) f.id};
    final merged = List<BirthdayProfile>.from(metaList);
    for (final p in planItems) {
      if (seenIds.contains(p.id)) continue;
      seenIds.add(p.id);
      merged.add(
        BirthdayProfile(
          id: p.id,
          name: p.title,
          birthDate: DateTime(p.date.year, p.date.month, p.date.day),
          hasYear: true,
          isLunar: false,
          avatarType: BirthdayAvatarType.emoji,
          emoji: '🎂',
          photoUrl: p.photoUrl,
        ),
      );
    }
    return merged;
  }

  /// [before]에서 빠진(=사용자가 삭제한) 항목을 바로 지우지 않고 휴지통으로
  /// 보낸다 — 15일 안에 원래 카테고리로 복구할 수 있다. 수정은 id가
  /// 그대로라 해당하지 않는다.
  void _trashRemoved<T>({
    required List<T> before,
    required List<T> after,
    required String Function(T) idOf,
    required TrashEntityType type,
    required String metaKey,
    required Map<String, dynamic> Function(T) toJson,
    required String Function(T) titleOf,
    Set<String> Function(T)? mirrorPlanIdsOf,
  }) {
    final trash = ref.read(trashServiceProvider);
    for (final e in removedById(before, after, idOf)) {
      trash.trashCategoryEntry(
        type: type,
        category: _category,
        metaKey: metaKey,
        entry: toJson(e),
        title: titleOf(e),
        mirrorPlanIds: mirrorPlanIdsOf?.call(e) ?? const {},
      );
    }
  }

  void _saveBirthdayFriends(List<BirthdayProfile> friends) {
    final before = _getBirthdayFriends();
    _trashRemoved(
      before: before,
      after: friends,
      idOf: (f) => f.id,
      type: TrashEntityType.birthday,
      metaKey: 'friends',
      toJson: (f) => f.toJson(),
      titleOf: (f) => '${f.name} 생일',
      mirrorPlanIdsOf: (f) => {f.id},
    );
    final currentMeta = Map<String, dynamic>.from(_category.metadata ?? {});
    currentMeta['friends'] = friends.map((f) => f.toJson()).toList();
    currentMeta['isInitialized'] = true;

    final updated = _category.copyWith(metadata: currentMeta);
    setState(() {
      _category = updated;
    });
    ref.read(categoryListProvider.notifier).updateCategory(updated);

    // Sync with planListProvider + 모임방 + 외부(구글/네이버) 캘린더
    final planNotifier = ref.read(planListProvider.notifier);
    final allPlanItems = ref.read(planListProvider);
    final roomNotifier = ref.read(scheduleRoomsProvider.notifier);
    final authorUid = ref.read(currentUserProfileProvider).uid;

    final keptIds = {for (final f in friends) f.id};
    for (final removed in before) {
      if (!keptIds.contains(removed.id)) {
        final prevPlan = allPlanItems.where((p) => p.id == removed.id).firstOrNull;
        final prevRooms = <String>{...removed.roomLinks, ...?prevPlan?.roomLinks};
        planNotifier.removeItem(removed.id);
        if (prevRooms.isNotEmpty) {
          roomNotifier.removePlanMirrorsFromRooms(
            planId: removed.id,
            roomIds: prevRooms,
            authorUid: authorUid,
            title: prevPlan?.title ?? '${removed.name.trim()} 생일',
            date: prevPlan?.date ?? removed.nextBirthdayDate(),
          );
        }
      }
    }

    final beforeById = {for (final f in before) f.id: f};
    for (final friend in friends) {
      final trimmedName = friend.name.trim();
      final displayTitle =
          trimmedName.endsWith('생일') ? trimmedName : '$trimmedName 생일';
      final existing = allPlanItems.where((p) => p.id == friend.id).toList();
      final prevFriend = beforeById[friend.id];
      final previousRoomIds = <String>{
        ...?prevFriend?.roomLinks,
        if (existing.isNotEmpty) ...existing.first.roomLinks,
      };
      final syncFlags = CalendarSyncFlags(
        google: friend.syncGoogle,
        naver: friend.syncNaver,
        haruchip: true,
      );
      final PlanItem savedItem;
      if (existing.isNotEmpty) {
        savedItem = existing.first.copyWith(
          title: displayTitle,
          date: friend.nextBirthdayDate(),
          photoUrl: friend.photoUrl,
          calendarSync: syncFlags,
          roomLinks: friend.roomLinks,
        );
        planNotifier.updateItem(savedItem);
      } else {
        savedItem = birthdayMirror(friend, _category.id);
        planNotifier.addItem(savedItem);
      }
      if (previousRoomIds.isNotEmpty || savedItem.roomLinks.isNotEmpty) {
        roomNotifier.syncPlanMirrorsForEdit(
          item: savedItem,
          authorUid: authorUid,
          previousRoomIds: previousRoomIds,
          previousTitle: existing.isNotEmpty ? existing.first.title : null,
          previousDate: existing.isNotEmpty ? existing.first.date : null,
        );
      }
      if (savedItem.calendarSync.google || savedItem.calendarSync.naver) {
        _pushToExternalCalendars(savedItem);
      }
    }
  }

  Future<void> _openAddBirthdayFriend() async {
    final newFriend = await showBirthdayFriendModal(context);
    if (newFriend != null && mounted) {
      final friends = _getBirthdayFriends();
      final updated = [...friends, newFriend];
      _saveBirthdayFriends(updated);
    }
  }

  Future<void> _openEditBirthdayFriend(BirthdayProfile friend) async {
    final updatedFriend = await showBirthdayFriendModal(
      context,
      existingFriend: friend,
      allowDelete: true,
      onDelete: () {
        final friends = _getBirthdayFriends();
        final updated = friends.where((f) => f.id != friend.id).toList();
        _saveBirthdayFriends(updated);
        ref.read(planListProvider.notifier).removeItem(friend.id);
      },
    );
    if (updatedFriend != null && mounted) {
      final friends = _getBirthdayFriends();
      final updated = friends.map((f) => f.id == friend.id ? updatedFriend : f).toList();
      _saveBirthdayFriends(updated);
    }
  }

  // --- Professional Category (Goal / Appointment / Routine) Logic ---
  bool get _isProfessionalCategory =>
      ['plan', 'goal', 'routine'].contains(_category.categoryKey);

  // 1. Goal methods (단일 원본 planListProvider + 상세 metadata 병합)
  List<GoalItem> _getGoals([List<PlanItem>? rawItems]) {
    final List<PlanItem> planItems = rawItems ??
        ref.read(
          planItemsForCategoryProvider((
            categoryId: _category.id,
            categoryKey: 'goal',
          )),
        );
    final meta = _category.metadata;
    final raw = meta?['goals'];
    final metaList = <GoalItem>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is! Map) continue;
        try {
          metaList.add(GoalItem.fromJson(Map<String, dynamic>.from(e)));
        } catch (_) {}
      }
    }

    if (raw == null &&
        meta?['isolatedInstance'] != true &&
        meta?['isInitialized'] != true &&
        planItems.isEmpty) {
      return showSampleData ? kDefaultMockGoals : const [];
    }

    final metaById = {for (final g in metaList) g.id: g};
    final merged = <GoalItem>[];
    final seenIds = <String>{};

    // 1) planListProvider의 단일 원본 항목을 우선 반영 (캘린더에서 추가된 목표 포함)
    for (final p in planItems) {
      seenIds.add(p.id);
      final existing = metaById[p.id];
      if (existing != null) {
        merged.add(
          existing.copyWith(
            title: p.title,
            deadline: p.date,
            showInCalendar: true,
            syncGoogle: p.calendarSync.google || existing.syncGoogle,
            syncNaver: p.calendarSync.naver || existing.syncNaver,
            roomLinks: p.roomLinks,
          ),
        );
      } else {
        merged.add(
          GoalItem(
            id: p.id,
            title: p.title,
            goalType: GoalType.yearly,
            deadline: p.date,
            showInCalendar: true,
            syncGoogle: p.calendarSync.google,
            syncNaver: p.calendarSync.naver,
            roomLinks: p.roomLinks,
          ),
        );
      }
    }

    // 2) 마감일 미정 / 캘린더 미연동 / 보관된 목표 등 metadata 전용 항목 유지
    for (final g in metaList) {
      if (seenIds.contains(g.id)) continue;
      merged.add(g);
    }
    return merged;
  }

  void _saveGoals(List<GoalItem> goals) {
    final before = _getGoals();
    _trashRemoved(
      before: before,
      after: goals,
      idOf: (g) => g.id,
      type: TrashEntityType.goal,
      metaKey: 'goals',
      toJson: (g) => g.toJson(),
      titleOf: (g) => g.title,
      mirrorPlanIdsOf: (g) => {g.id},
    );
    final currentMeta = Map<String, dynamic>.from(_category.metadata ?? {});
    currentMeta['goals'] = goals.map((g) => g.toJson()).toList();
    currentMeta['isInitialized'] = true;

    final updated = _category.copyWith(metadata: currentMeta);
    setState(() {
      _category = updated;
    });
    ref.read(categoryListProvider.notifier).updateCategory(updated);

    final planNotifier = ref.read(planListProvider.notifier);
    final roomNotifier = ref.read(scheduleRoomsProvider.notifier);
    final authorUid = ref.read(currentUserProfileProvider).uid;
    final allPlanItems = ref.read(planListProvider);
    final keptIds = {for (final g in goals) g.id};
    for (final removed in before) {
      if (!keptIds.contains(removed.id)) {
        final prevPlan = allPlanItems.where((p) => p.id == removed.id).firstOrNull;
        final prevRooms = <String>{...removed.roomLinks, ...?prevPlan?.roomLinks};
        planNotifier.removeItem(removed.id);
        if (prevRooms.isNotEmpty) {
          roomNotifier.removePlanMirrorsFromRooms(
            planId: removed.id,
            roomIds: prevRooms,
            authorUid: authorUid,
            title: prevPlan?.title ?? removed.title,
            date: prevPlan?.date ?? removed.deadline,
          );
        }
      }
    }
    final beforeById = {for (final g in before) g.id: g};
    for (final g in goals) {
      final prevGoal = beforeById[g.id];
      final existing = allPlanItems.where((p) => p.id == g.id).toList();
      final previousRoomIds = <String>{
        ...?prevGoal?.roomLinks,
        if (existing.isNotEmpty) ...existing.first.roomLinks,
      };
      if (g.isArchived) {
        planNotifier.removeItem(g.id);
        if (previousRoomIds.isNotEmpty) {
          roomNotifier.removePlanMirrorsFromRooms(
            planId: g.id,
            roomIds: previousRoomIds,
            authorUid: authorUid,
            title: prevGoal?.title ?? g.title,
            date: prevGoal?.deadline ?? g.deadline,
          );
        }
        continue;
      }
      final syncFlags = CalendarSyncFlags(
        google: g.syncGoogle,
        naver: g.syncNaver,
        haruchip: g.showInCalendar,
      );
      final mirror = goalMirror(g, _category.id);
      if (mirror != null) {
        final PlanItem savedItem;
        if (existing.isNotEmpty) {
          savedItem = existing.first.copyWith(
            title: g.title,
            date: g.deadline!,
            categoryInstanceId: _category.id,
            calendarSync: syncFlags,
            roomLinks: g.roomLinks,
          );
          planNotifier.updateItem(savedItem);
        } else {
          savedItem = mirror;
          planNotifier.addItem(savedItem);
        }
        if (previousRoomIds.isNotEmpty || savedItem.roomLinks.isNotEmpty) {
          roomNotifier.syncPlanMirrorsForEdit(
            item: savedItem,
            authorUid: authorUid,
            previousRoomIds: previousRoomIds,
            previousTitle: existing.isNotEmpty ? existing.first.title : prevGoal?.title,
            previousDate: existing.isNotEmpty ? existing.first.date : prevGoal?.deadline,
          );
        }
        if (savedItem.calendarSync.google || savedItem.calendarSync.naver) {
          _pushToExternalCalendars(savedItem);
        }
      } else {
        planNotifier.removeItem(g.id);
        // 캘린더 표시는 껐더라도 마감일이 있고 모임/외부 캘린더 연동을 켰다면 반영
        if (g.deadline != null &&
            (g.roomLinks.isNotEmpty || previousRoomIds.isNotEmpty)) {
          final synthetic = PlanItem(
            id: g.id,
            title: g.title,
            date: g.deadline!,
            categoryKey: 'goal',
            categoryInstanceId: _category.id,
            calendarSync: syncFlags,
            roomLinks: g.roomLinks,
          );
          roomNotifier.syncPlanMirrorsForEdit(
            item: synthetic,
            authorUid: authorUid,
            previousRoomIds: previousRoomIds,
            previousTitle: prevGoal?.title,
            previousDate: prevGoal?.deadline,
          );
        } else if (previousRoomIds.isNotEmpty) {
          roomNotifier.removePlanMirrorsFromRooms(
            planId: g.id,
            roomIds: previousRoomIds,
            authorUid: authorUid,
            title: prevGoal?.title ?? g.title,
            date: prevGoal?.deadline ?? g.deadline,
          );
        }
        if (g.deadline != null && (g.syncGoogle || g.syncNaver)) {
          _pushToExternalCalendars(
            PlanItem(
              id: g.id,
              title: g.title,
              date: g.deadline!,
              categoryKey: 'goal',
              categoryInstanceId: _category.id,
              calendarSync: syncFlags,
              roomLinks: g.roomLinks,
            ),
          );
        }
      }
    }
  }

  Future<void> _openAddGoalModal([GoalItem? existing]) async {
    final result = await showAddGoalModal(context, existingGoal: existing);
    if (result != null && mounted) {
      final goals = _getGoals();
      List<GoalItem> updated;
      if (existing != null) {
        updated = goals.map((g) => g.id == existing.id ? result : g).toList();
      } else {
        updated = [result, ...goals];
      }
      _saveGoals(updated);
    }
  }

  // 2. Appointment methods (단일 원본 planListProvider + 상세 metadata 병합)
  List<AppointmentItem> _getAppointments([List<PlanItem>? rawItems]) {
    final List<PlanItem> planItems = rawItems ??
        ref.read(
          planItemsForCategoryProvider((
            categoryId: _category.id,
            categoryKey: 'plan',
          )),
        );
    final meta = _category.metadata;
    final raw = meta?['appointments'];
    final metaList = <AppointmentItem>[];
    if (raw is List) {
      for (final e in raw) {
        if (e is! Map) continue;
        try {
          metaList.add(AppointmentItem.fromJson(Map<String, dynamic>.from(e)));
        } catch (_) {}
      }
    }

    final metaById = {for (final a in metaList) a.id: a};
    final merged = <AppointmentItem>[];
    final seenIds = <String>{};

    // 1) planListProvider의 단일 원본 항목을 최우선 반영 (캘린더 추가 일정 포함)
    for (final p in planItems) {
      seenIds.add(p.id);
      final existing = metaById[p.id];
      final effectiveTime =
          p.isAllDay ? null : (p.deadlineTime ?? existing?.time);
      final effectiveAllDay = p.isAllDay || effectiveTime == null;
      merged.add(
        AppointmentItem(
          id: p.id,
          title: p.title,
          date: p.date,
          time: effectiveTime,
          isAllDay: effectiveAllDay,
          location: existing?.location,
          withPeople: existing?.withPeople ?? const [],
          subTasks: existing?.subTasks ?? const [],
          memo: existing?.memo,
          isArchived: existing?.isArchived ?? false,
          syncGoogle: p.calendarSync.google || (existing?.syncGoogle ?? false),
          syncNaver: p.calendarSync.naver || (existing?.syncNaver ?? false),
          roomLinks: p.roomLinks,
        ),
      );
    }

    // 2) 보관함 항목 또는 레거시 metadata 전용 항목 유지
    for (final a in metaList) {
      if (seenIds.contains(a.id)) continue;
      merged.add(a);
    }
    return merged;
  }

  void _saveAppointments(List<AppointmentItem> appointments) {
    final before = _getAppointments();
    _trashRemoved(
      before: before,
      after: appointments,
      idOf: (a) => a.id,
      type: TrashEntityType.appointment,
      metaKey: 'appointments',
      toJson: (a) => a.toJson(),
      titleOf: (a) => a.title,
      mirrorPlanIdsOf: (a) => {a.id},
    );
    final currentMeta = Map<String, dynamic>.from(_category.metadata ?? {});
    currentMeta['appointments'] = appointments.map((a) => a.toJson()).toList();
    currentMeta['isInitialized'] = true;

    final updated = _category.copyWith(metadata: currentMeta);
    setState(() {
      _category = updated;
    });
    ref.read(categoryListProvider.notifier).updateCategory(updated);

    final planNotifier = ref.read(planListProvider.notifier);
    final roomNotifier = ref.read(scheduleRoomsProvider.notifier);
    final authorUid = ref.read(currentUserProfileProvider).uid;
    final allPlanItems = ref.read(planListProvider);
    final keptIds = {for (final a in appointments) a.id};
    for (final removed in before) {
      if (!keptIds.contains(removed.id)) {
        final prevPlan = allPlanItems.where((p) => p.id == removed.id).firstOrNull;
        final prevRooms = <String>{...removed.roomLinks, ...?prevPlan?.roomLinks};
        planNotifier.removeItem(removed.id);
        if (prevRooms.isNotEmpty) {
          roomNotifier.removePlanMirrorsFromRooms(
            planId: removed.id,
            roomIds: prevRooms,
            authorUid: authorUid,
            title: prevPlan?.title ?? removed.title,
            date: prevPlan?.date ?? removed.date,
          );
        }
      }
    }
    final beforeById = {for (final a in before) a.id: a};
    for (final a in appointments) {
      final prevAppt = beforeById[a.id];
      final existing = allPlanItems.where((p) => p.id == a.id).toList();
      final previousRoomIds = <String>{
        ...?prevAppt?.roomLinks,
        if (existing.isNotEmpty) ...existing.first.roomLinks,
      };
      if (a.isArchived) {
        planNotifier.removeItem(a.id);
        if (previousRoomIds.isNotEmpty) {
          roomNotifier.removePlanMirrorsFromRooms(
            planId: a.id,
            roomIds: previousRoomIds,
            authorUid: authorUid,
            title: prevAppt?.title ?? a.title,
            date: prevAppt?.date ?? a.date,
          );
        }
        continue;
      }
      final syncFlags = CalendarSyncFlags(
        google: a.syncGoogle,
        naver: a.syncNaver,
        haruchip: true,
      );
      final PlanItem savedItem;
      if (existing.isNotEmpty) {
        final prev = existing.first;
        savedItem = PlanItem(
          id: prev.id,
          title: a.title,
          date: a.date,
          categoryKey: 'plan',
          categoryInstanceId: _category.id,
          displayMode: prev.displayMode,
          repeatConfig: prev.repeatConfig,
          calendarSync: syncFlags,
          reminder: prev.reminder,
          examTimeline: prev.examTimeline,
          kanbanStatus: prev.kanbanStatus,
          priority: prev.priority,
          deadlineTime: a.isAllDay ? null : a.time,
          endDate: prev.endDate,
          endDeadlineTime: prev.endDeadlineTime,
          isAllDay: a.isAllDay || a.time == null,
          photoUrl: prev.photoUrl,
          roomLinks: a.roomLinks,
          isPredicted: prev.isPredicted,
        );
        planNotifier.updateItem(savedItem);
      } else {
        savedItem = appointmentMirror(a, _category.id);
        planNotifier.addItem(savedItem);
      }
      if (previousRoomIds.isNotEmpty || savedItem.roomLinks.isNotEmpty) {
        roomNotifier.syncPlanMirrorsForEdit(
          item: savedItem,
          authorUid: authorUid,
          previousRoomIds: previousRoomIds,
          previousTitle: existing.isNotEmpty ? existing.first.title : prevAppt?.title,
          previousDate: existing.isNotEmpty ? existing.first.date : prevAppt?.date,
        );
      }
      if (savedItem.calendarSync.google || savedItem.calendarSync.naver) {
        _pushToExternalCalendars(savedItem);
      }
    }
  }

  Future<void> _openAddAppointmentModal([AppointmentItem? existing]) async {
    final result = await showAddAppointmentModal(context, existingAppointment: existing);
    if (result != null && mounted) {
      final appointments = _getAppointments();
      List<AppointmentItem> updated;
      if (existing != null) {
        updated = appointments.map((a) => a.id == existing.id ? result : a).toList();
      } else {
        updated = [result, ...appointments];
      }
      _saveAppointments(updated);
    }
  }

  // 3. Routine methods
  List<RoutineItem> _getRoutines() {
    final meta = _category.metadata;
    final raw = meta?['routines'];
    if (raw is List) {
      final result = <RoutineItem>[];
      for (final e in raw) {
        if (e is! Map) continue;
        try {
          result.add(RoutineItem.fromJson(Map<String, dynamic>.from(e)));
        } catch (_) {}
      }
      return result;
    }
    if (meta?['isolatedInstance'] == true) return const [];
    return showSampleData ? kDefaultMockRoutines : const [];
  }

  void _saveRoutines(List<RoutineItem> routines) {
    final before = _getRoutines();
    _trashRemoved(
      before: before,
      after: routines,
      idOf: (r) => r.id,
      type: TrashEntityType.routine,
      metaKey: 'routines',
      toJson: (r) => r.toJson(),
      titleOf: (r) => r.title,
    );
    final currentMeta = Map<String, dynamic>.from(_category.metadata ?? {});
    currentMeta['routines'] = routines.map((r) => r.toJson()).toList();
    currentMeta['isInitialized'] = true;

    final updated = _category.copyWith(metadata: currentMeta);
    setState(() {
      _category = updated;
    });
    ref.read(categoryListProvider.notifier).updateCategory(updated);

    final roomNotifier = ref.read(scheduleRoomsProvider.notifier);
    final authorUid = ref.read(currentUserProfileProvider).uid;
    final keptIds = {for (final r in routines) r.id};
    for (final removed in before) {
      if (!keptIds.contains(removed.id) && removed.roomLinks.isNotEmpty) {
        roomNotifier.removePlanMirrorsFromRooms(
          planId: removed.id,
          roomIds: removed.roomLinks.toSet(),
          authorUid: authorUid,
          title: removed.title,
          date: removed.nextUpcomingDate(),
        );
      }
    }
    final beforeById = {for (final r in before) r.id: r};
    for (final r in routines) {
      final prev = beforeById[r.id];
      final previousRoomIds = <String>{...?prev?.roomLinks};
      final nextDate = r.nextUpcomingDate();
      if (r.isArchived) {
        if (previousRoomIds.isNotEmpty) {
          roomNotifier.removePlanMirrorsFromRooms(
            planId: r.id,
            roomIds: previousRoomIds,
            authorUid: authorUid,
            title: prev?.title ?? r.title,
            date: nextDate,
          );
        }
        continue;
      }
      final synthetic = PlanItem(
        id: r.id,
        title: r.title,
        date: DateTime(nextDate.year, nextDate.month, nextDate.day),
        categoryKey: 'routine',
        categoryInstanceId: _category.id,
        repeatConfig: RepeatConfig(
          type: RepeatType.weekly,
          weekdays: r.daysOfWeek.toList()..sort(),
        ),
        deadlineTime: r.startTime,
        endDeadlineTime: r.endTime,
        isAllDay: false,
        calendarSync: CalendarSyncFlags(
          google: r.syncGoogle,
          naver: r.syncNaver,
          haruchip: r.showInCalendar,
        ),
        roomLinks: r.roomLinks,
      );
      if (previousRoomIds.isNotEmpty || r.roomLinks.isNotEmpty) {
        roomNotifier.syncPlanMirrorsForEdit(
          item: synthetic,
          authorUid: authorUid,
          previousRoomIds: previousRoomIds,
          previousTitle: prev?.title,
          previousDate: prev?.nextUpcomingDate(),
        );
      }
      if (r.syncGoogle || r.syncNaver) {
        _pushToExternalCalendars(synthetic);
      }
    }
    unawaited(syncHomeWidgetsFromWidgetRef(ref));
  }

  Future<void> _openAddRoutineModal([RoutineItem? existing]) async {
    final result = await showAddRoutineModal(context, existingRoutine: existing);
    if (result != null && mounted) {
      final routines = _getRoutines();
      List<RoutineItem> updated;
      if (existing != null) {
        updated = routines.map((r) => r.id == existing.id ? result : r).toList();
      } else {
        updated = [result, ...routines];
      }
      _saveRoutines(updated);
    }
  }

  // 4. 카테고리별 맞춤형 보관함 모달 (목표 보관함 / 일정·약속 보관함 / 루틴 보관함)
  void _openProfessionalArchiveModal() {
    final key = _category.categoryKey;
    showProfessionalArchiveModal(
      context,
      categoryKey: key,
      goals: key == 'goal' ? _getGoals() : const [],
      appointments:
          (key == 'plan' || key == 'appointment') ? _getAppointments() : const [],
      routines: key == 'routine' ? _getRoutines() : const [],
      onGoalsChanged: key == 'goal' ? (updated) => _saveGoals(updated) : null,
      onAppointmentsChanged: (key == 'plan' || key == 'appointment')
          ? (updated) => _saveAppointments(updated)
          : null,
      onRoutinesChanged:
          key == 'routine' ? (updated) => _saveRoutines(updated) : null,
    );
  }

  // 5. Baby category methods
  BabyProfile _getBabyProfile() {
    final meta = _category.metadata;
    if (meta?['babyProfile'] is Map) {
      try {
        return BabyProfile.fromJson(
          Map<String, dynamic>.from(meta!['babyProfile'] as Map),
        );
      } catch (_) {}
    }
    final rawBirthDate = meta?['birthDate']?.toString();
    return BabyProfile(
      name: meta?['babyName'] as String? ?? '우리 아기 👶',
      birthDate: (rawBirthDate != null ? DateTime.tryParse(rawBirthDate) : null) ??
          DateTime.now().subtract(const Duration(days: 100)),
      birthTime: meta?['birthTime'] as String?,
      gender: BabyGender.fromJson(meta?['gender'] as String?),
      bloodType: meta?['bloodType'] as String?,
      photoUrl: meta?['photoUrl'] as String?,
      feedingIntervalHours: meta?['feedingIntervalHours'] as int? ?? 3,
      vaccineDoses: kDefaultVaccineDoses,
      checkupDoses: kDefaultHealthCheckupDoses,
      careLogs: const [],
      growthRecords: const [],
    );
  }

  void _saveBabyProfile(BabyProfile profile) {
    final currentMeta = Map<String, dynamic>.from(_category.metadata ?? {});
    currentMeta['babyProfile'] = profile.toJson();
    currentMeta['babyName'] = profile.name;
    currentMeta['birthDate'] = profile.birthDate.toIso8601String();
    currentMeta['photoUrl'] = profile.photoUrl;
    currentMeta['gender'] = profile.gender.toJson();
    currentMeta['bloodType'] = profile.bloodType;
    currentMeta['feedingIntervalHours'] = profile.feedingIntervalHours;
    currentMeta['isInitialized'] = true;

    final updated = _category.copyWith(metadata: currentMeta);
    setState(() {
      _category = updated;
    });
    ref.read(categoryListProvider.notifier).updateCategory(updated);
  }

  void _handleQuickCareLog(BabyCareLogType type) {
    final profile = _getBabyProfile();
    final newLog = BabyCareLogItem(
      id: 'log-${DateTime.now().microsecondsSinceEpoch}',
      type: type,
      timestamp: DateTime.now(),
    );
    final updatedLogs = [...profile.careLogs, newLog];
    final updatedProfile = profile.copyWith(careLogs: updatedLogs);
    _saveBabyProfile(updatedProfile);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${type.emoji} ${type.label} 기록 완료 (${DateTime.now().hour.toString().padLeft(2, '0')}:${DateTime.now().minute.toString().padLeft(2, '0')})'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _handleDetailedCareLog(BabyCareLogItem item) {
    final profile = _getBabyProfile();
    final updatedLogs = [...profile.careLogs, item];
    final updatedProfile = profile.copyWith(careLogs: updatedLogs);
    _saveBabyProfile(updatedProfile);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${item.type.emoji} ${item.type.label} 상세 기록 완료'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _handleOpenCareHistory() async {
    final profile = _getBabyProfile();
    final result = await showBabyCareHistoryModal(
      context,
      careLogs: profile.careLogs,
      themeTokens: _themeTokens,
    );
    if (result != null && mounted) {
      final updatedProfile = profile.copyWith(careLogs: result);
      _saveBabyProfile(updatedProfile);
    }
  }

  void _handleToggleVaccine(VaccineDose dose) {
    final profile = _getBabyProfile();
    final doses = profile.vaccineDoses.isNotEmpty ? profile.vaccineDoses : kDefaultVaccineDoses;
    final updatedDoses = doses.map((d) {
      if (d.id == dose.id) {
        final willComplete = !d.isCompleted;
        return d.copyWith(
          isCompleted: willComplete,
          completedDate: willComplete ? DateTime.now() : null,
        );
      }
      return d;
    }).toList();
    final updatedProfile = profile.copyWith(vaccineDoses: updatedDoses);
    _saveBabyProfile(updatedProfile);
  }

  void _handleToggleCheckup(HealthCheckupDose dose) {
    final profile = _getBabyProfile();
    final doses = profile.checkupDoses.isNotEmpty ? profile.checkupDoses : kDefaultHealthCheckupDoses;
    final updatedDoses = doses.map((d) {
      if (d.stage == dose.stage) {
        final willComplete = !d.isCompleted;
        return d.copyWith(
          isCompleted: willComplete,
          completedDate: willComplete ? DateTime.now() : null,
        );
      }
      return d;
    }).toList();
    final updatedProfile = profile.copyWith(checkupDoses: updatedDoses);
    _saveBabyProfile(updatedProfile);
  }

  Future<void> _handleOpenAddGrowthRecord() async {
    final record = await showBabyGrowthRecordModal(
      context,
      themeTokens: _themeTokens,
    );
    if (record != null && mounted) {
      final profile = _getBabyProfile();
      final updatedRecords = [...profile.growthRecords, record];
      final updatedProfile = profile.copyWith(growthRecords: updatedRecords);
      _saveBabyProfile(updatedProfile);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('📏 신체 성장 기록이 저장되었습니다.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _handleOpenEditGrowthRecord(GrowthRecord existing) async {
    final result = await showBabyGrowthRecordModal(
      context,
      existingRecord: existing,
      onDelete: () => _handleDeleteGrowthRecord(existing.id),
      themeTokens: _themeTokens,
    );
    if (result != null && mounted) {
      final profile = _getBabyProfile();
      final updatedRecords = profile.growthRecords
          .map((r) => r.id == existing.id ? result : r)
          .toList();
      final updatedProfile = profile.copyWith(growthRecords: updatedRecords);
      _saveBabyProfile(updatedProfile);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('✏️ 신체 성장 기록이 수정되었습니다.'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  void _handleDeleteGrowthRecord(String recordId) {
    final profile = _getBabyProfile();
    final updatedRecords = profile.growthRecords
        .where((r) => r.id != recordId)
        .toList();
    final updatedProfile = profile.copyWith(growthRecords: updatedRecords);
    _saveBabyProfile(updatedProfile);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('🗑️ 신체 성장 기록이 삭제되었습니다.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  // 6. Exam category methods
  List<ExamProfile> _getExams() {
    final meta = _category.metadata;
    final raw = meta?['exams'];
    if (raw is List) {
      final result = <ExamProfile>[];
      for (final e in raw) {
        if (e is! Map) continue;
        try {
          result.add(ExamProfile.fromJson(Map<String, dynamic>.from(e)));
        } catch (_) {}
      }
      if (result.isNotEmpty ||
          meta?['isolatedInstance'] == true ||
          meta?['isInitialized'] == true) {
        return result;
      }
    }
    if (meta?['isolatedInstance'] == true || meta?['isInitialized'] == true) {
      return const [];
    }
    if (!showSampleData) return const [];
    // 시험이 하나도 없으면 테스트/샘플 환경에서만 예시 시험 1개를 보여준다.
    final now = DateTime.now();
    return [
      ExamProfile(
        id: 'default-exam-1',
        title: '정보처리기사 (2026년 정기 기사 2회차)',
        type: ExamType.qualification,
        categoryName: '국가기술자격',
        colorHex: '#6366F1',
        showInMainCalendar: true,
        stages: [
          ExamStageItem(
            id: 'st-1',
            stageType: ExamStageType.application,
            name: '원서 접수 마감',
            startDate: DateTime(now.year, 4, 15),
            endDate: DateTime(now.year, 4, 18),
            isCompleted: true,
          ),
          ExamStageItem(
            id: 'st-2',
            stageType: ExamStageType.writtenTest,
            name: '필기 시험 (CBT)',
            startDate: now.add(const Duration(days: 14)),
            testTime: '09:20 입실완료',
            location: '서울공업고등학교 CBT 2실',
            checklist: const ['신분증', '수험표', '컴싸'],
          ),
          ExamStageItem(
            id: 'st-3',
            stageType: ExamStageType.writtenResult,
            name: '필기 합격자 발표',
            startDate: now.add(const Duration(days: 35)),
            testTime: '오전 09:00',
          ),
          ExamStageItem(
            id: 'st-4',
            stageType: ExamStageType.practicalTest,
            name: '실기 시험 (필답형)',
            startDate: now.add(const Duration(days: 60)),
            testTime: '09:00 입실완료',
            checklist: const ['검정 볼펜', '신분증'],
          ),
          ExamStageItem(
            id: 'st-5',
            stageType: ExamStageType.finalResult,
            name: '최종 합격자 발표',
            startDate: now.add(const Duration(days: 90)),
          ),
        ],
      ),
    ];
  }

  void _saveExams(List<ExamProfile> exams) {
    _trashRemoved(
      before: _getExams(),
      after: exams,
      idOf: (e) => e.id,
      type: TrashEntityType.exam,
      metaKey: 'exams',
      toJson: (e) => e.toJson(),
      titleOf: (e) => e.title,
      mirrorPlanIdsOf: (e) => {
        for (final s in e.subjects) 'exam-plan-${s.id}',
        for (final s in e.stages) 'exam-plan-${s.id}',
      },
    );
    final currentMeta = Map<String, dynamic>.from(_category.metadata ?? {});
    currentMeta['exams'] = exams.map((e) => e.toJson()).toList();
    currentMeta['isInitialized'] = true;

    final updated = _category.copyWith(metadata: currentMeta);
    setState(() {
      _category = updated;
    });
    ref.read(categoryListProvider.notifier).updateCategory(updated);

    // Sync with planListProvider — 'exam-plan-*' 미러만 갱신해 비미러 시험 일정을 보호하고
    // 기존 미러에 연결된 roomLinks·시간·알림·사진을 유실 없이 보존한다.
    final planNotifier = ref.read(planListProvider.notifier);
    final roomNotifier = ref.read(scheduleRoomsProvider.notifier);
    final authorUid = ref.read(currentUserProfileProvider).uid;
    final allPlanItems = ref.read(planListProvider);

    final existingExamMirrors = allPlanItems
        .where(
          (p) =>
              p.categoryKey == 'exam' &&
              p.categoryInstanceId == _category.id &&
              p.id.startsWith('exam-plan-'),
        )
        .toList();
    final previousById = <String, PlanItem>{
      for (final oldP in existingExamMirrors) oldP.id: oldP,
    };
    for (final oldP in existingExamMirrors) {
      planNotifier.removeItem(oldP.id);
    }

    final activeMirrorIds = <String>{};
    for (final exam in exams) {
      for (final mirror in examMirrors(exam, _category.id)) {
        activeMirrorIds.add(mirror.id);
        final prev = previousById[mirror.id];
        final previousRoomIds = <String>{...?prev?.roomLinks};
        final merged = prev == null
            ? mirror
            : mirror.copyWith(
                roomLinks: exam.roomLinks,
                deadlineTime: prev.deadlineTime,
                endDate: prev.endDate,
                endDeadlineTime: prev.endDeadlineTime,
                isAllDay: prev.isAllDay,
                reminder: prev.reminder,
                photoUrl: prev.photoUrl,
                calendarSync: CalendarSyncFlags(
                  google: exam.syncGoogle,
                  naver: exam.syncNaver,
                  haruchip: true,
                ),
              );
        planNotifier.addItem(merged);
        if (previousRoomIds.isNotEmpty || merged.roomLinks.isNotEmpty) {
          roomNotifier.syncPlanMirrorsForEdit(
            item: merged,
            authorUid: authorUid,
            previousRoomIds: previousRoomIds,
            previousTitle: prev?.title,
            previousDate: prev?.date,
          );
        }
        if (merged.calendarSync.google || merged.calendarSync.naver) {
          _pushToExternalCalendars(merged);
        }
      }
    }
    // 삭제되거나 캘린더 표시 해제된 시험 미러의 모임 연동도 즉시 정리
    for (final oldP in existingExamMirrors) {
      if (!activeMirrorIds.contains(oldP.id) && oldP.roomLinks.isNotEmpty) {
        roomNotifier.removePlanMirrorsFromRooms(
          planId: oldP.id,
          roomIds: oldP.roomLinks.toSet(),
          authorUid: authorUid,
          title: oldP.title,
          date: oldP.date,
        );
      }
    }
    unawaited(syncHomeWidgetsFromWidgetRef(ref));
  }

  Future<void> _openAddExamModal([ExamProfile? existing]) async {
    final result = await showAddExamModal(
      context,
      existingExam: existing,
      allowDelete: existing != null,
      onDelete: existing != null
          ? () {
              final exams = _getExams();
              final updated = exams.where((e) => e.id != existing.id).toList();
              _saveExams(updated);
            }
          : null,
    );

    if (result != null && mounted) {
      final exams = _getExams();
      List<ExamProfile> updated;
      if (existing != null) {
        updated = exams.map((e) => e.id == existing.id ? result : e).toList();
      } else {
        updated = [result, ...exams];
      }
      _saveExams(updated);
    }
  }

  Future<void> _openExamOfficialDbModal() async {
    final result = await showExamOfficialDbModal(context);
    if (result != null && mounted) {
      final exams = _getExams();
      final updated = [result, ...exams];
      _saveExams(updated);
    }
  }

  List<PetProfile> _getPetProfiles() {
    final meta = _category.metadata;
    final petsRaw = meta?['pets'];
    if (petsRaw is List && petsRaw.isNotEmpty) {
      final result = <PetProfile>[];
      for (final e in petsRaw) {
        if (e is! Map) continue;
        try {
          result.add(PetProfile.fromJson(Map<String, dynamic>.from(e)));
        } catch (_) {}
      }
      return result;
    }
    return [];
  }

  PetProfile? _findPetForItem(PlanItem item, List<PetProfile> pets) {
    if (item.categoryInstanceId != null) {
      final match = pets.where((p) => p.id == item.categoryInstanceId).toList();
      if (match.isNotEmpty) return match.first;
    }
    for (final p in pets) {
      if (item.title.contains(p.name)) return p;
    }
    return pets.isNotEmpty ? pets.first : null;
  }

  List<PlanItem> _sortCountDownItems(List<PlanItem> items) {
    final now = DateTime.now();
    final todayOnly = DateTime(now.year, now.month, now.day);

    final futureItems = <PlanItem>[];
    final pastItems = <PlanItem>[];

    for (final item in items) {
      DateTime targetDate = item.date;
      if (_category.categoryKey == 'pet' && (item.title.contains('생일') || item.repeat)) {
        targetDate = nextAnnualOccurrence(todayOnly, item.date);
      }

      final targetOnly = DateTime(targetDate.year, targetDate.month, targetDate.day);

      // 시간 설정 항목 (요구사항 6)
      if (item.deadlineTime != null && !item.isAllDay) {
        final fullTargetTime = DateTime(
          targetDate.year,
          targetDate.month,
          targetDate.day,
          item.deadlineTime!.hour,
          item.deadlineTime!.minute,
        );

        if (fullTargetTime.isBefore(now)) {
          // 시간이 완전히 지나면(경과 시) D+1 같은 경과 표기를 띄우지 않고 자동 숨김 처리
          continue;
        } else {
          futureItems.add(item);
        }
      } else {
        if (targetOnly.isBefore(todayOnly)) {
          pastItems.add(item);
        } else {
          futureItems.add(item);
        }
      }
    }

    futureItems.sort((a, b) {
      DateTime dateA = a.date;
      DateTime dateB = b.date;
      if (_category.categoryKey == 'pet') {
        if (a.title.contains('생일') || a.repeat) {
          dateA = nextAnnualOccurrence(todayOnly, a.date);
        }
        if (b.title.contains('생일') || b.repeat) {
          dateB = nextAnnualOccurrence(todayOnly, b.date);
        }
      }
      final compDate = dateA.compareTo(dateB);
      if (compDate != 0) return compDate;
      if (a.deadlineTime != null && b.deadlineTime != null) {
        final minA = a.deadlineTime!.hour * 60 + a.deadlineTime!.minute;
        final minB = b.deadlineTime!.hour * 60 + b.deadlineTime!.minute;
        return minA.compareTo(minB);
      }
      return 0;
    });

    pastItems.sort((a, b) => b.date.compareTo(a.date));

    return [...futureItems, ...pastItems];
  }

  CategoryThemeTokens get _themeTokens =>
      CategoryThemeTokens.fromCategory(_category);

  @override
  Widget build(BuildContext context) {
    final latestCategories = ref.watch(categoryListProvider);
    final matched = latestCategories.where((c) => c.id == _category.id);
    if (matched.isNotEmpty) {
      _category = matched.first;
    }
    final tokens = _themeTokens;
    final isSessionReady =
        ref.watch(userSessionProvider.select((s) => s.ready));
    final rawItems = ref.watch(
      planItemsForCategoryProvider((
        categoryId: _category.id,
        categoryKey: _category.categoryKey,
      )),
    );

    final countUpItems = rawItems.where((i) => i.displayMode == DdayDisplayMode.daysCount).toList();
    final countDownRaw = rawItems.where((i) => i.displayMode != DdayDisplayMode.daysCount).toList();
    final countDownItems = _sortCountDownItems(countDownRaw);

    final petProfiles = _getPetProfiles();

    // Sync count up order
    if (_customCountUpOrder.length != countUpItems.length) {
      _customCountUpOrder = List.from(countUpItems);
    }

    final bgConfig = _category.background;
    final typoConfig = _category.typography;

    Color? singleColor;
    List<Color>? gradientColors;

    if (bgConfig.type == BackgroundType.singleColor && bgConfig.colorValues.isNotEmpty) {
      singleColor = colorFromHex(bgConfig.colorValues.first);
    } else if (bgConfig.type == BackgroundType.gradient && bgConfig.colorValues.length >= 2) {
      gradientColors = bgConfig.colorValues.map((h) => colorFromHex(h)).toList();
    }

    final textColor = colorFromHex(typoConfig.textColor);
    final hasImage = bgConfig.type == BackgroundType.image && bgConfig.imageUrl != null;

    return Scaffold(
      backgroundColor: AppColors.protoBackground,
      appBar: AppBar(
        leading: IconButton(
          constraints: const BoxConstraints(
            minWidth: AppSpacing.minTouchTarget,
            minHeight: AppSpacing.minTouchTarget,
          ),
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: AppColors.protoHeading),
          onPressed: () {
            if (_isReorderingMode) {
              setState(() => _isReorderingMode = false);
            } else {
              Navigator.of(context).maybePop();
            }
          },
        ),
        backgroundColor: AppColors.protoBackground,
        elevation: 0,
        title: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 34) {
              return Text(
                _category.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.sectionTitle.copyWith(color: AppColors.protoHeading),
              );
            }
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                HaruChipIconViewer(
                  iconKey: _category.icon,
                  size: 20,
                  circular: true,
                ),
                const SizedBox(width: AppSpacing.xs + 2),
                Flexible(
                  child: Text(
                    _category.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.sectionTitle.copyWith(color: AppColors.protoHeading),
                  ),
                ),
              ],
            );
          },
        ),
        actions: [
          // 카테고리별 보조 유틸리티 아이콘 (보이는 아이콘은 컴팩트, 히트 영역은 48x48dp 확보)
          if (_isProfessionalCategory)
            IconButton(
              onPressed: _openProfessionalArchiveModal,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(
                minWidth: AppSpacing.minTouchTarget,
                minHeight: AppSpacing.minTouchTarget,
              ),
              icon: const Icon(
                Icons.inventory_2_outlined,
                size: 20,
                color: AppColors.protoHeading,
              ),
              tooltip: '기록 (보관함)',
            )
          else if (_category.categoryKey == 'exam')
            IconButton(
              onPressed: _openExamOfficialDbModal,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(
                minWidth: AppSpacing.minTouchTarget,
                minHeight: AppSpacing.minTouchTarget,
              ),
              icon: const Icon(
                Icons.menu_book_rounded,
                size: 20,
                color: AppColors.protoHeading,
              ),
              tooltip: '공식 시험 일정',
            )
          else if (_category.categoryKey == 'travel')
            Builder(
              builder: (_) {
                final archivedCount = ref
                    .watch(archivedTripsForCategoryProvider(_category.id))
                    .length;
                return IconButton(
                  key: const Key('travel_archive_appbar_button'),
                  onPressed: () => showTravelArchiveSheet(
                    context,
                    categoryId: _category.id,
                  ),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: AppSpacing.minTouchTarget,
                    minHeight: AppSpacing.minTouchTarget,
                  ),
                  tooltip: '지난 여행 보관함',
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(
                        Icons.inventory_2_outlined,
                        size: 20,
                        color: AppColors.protoHeading,
                      ),
                      if (archivedCount > 0)
                        Positioned(
                          right: -7,
                          top: -6,
                          child: Container(
                            key: const Key('travel_archive_appbar_badge'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4.5,
                              vertical: 1,
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 16,
                              minHeight: 16,
                            ),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: tokens.accentColor,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              archivedCount > 99 ? '99+' : '$archivedCount',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: tokens.onAccentColor,
                                height: 1.0,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),

          // 1) [+] 공통 항목/일정 추가 아이콘 (결혼 준비는 섹션별 [+]로 일원화하여 상단 중복 제거)
          if (_category.categoryKey != 'wedding')
            IconButton(
              key: const Key('category_add_item_button'),
              onPressed: () {
                switch (_category.categoryKey) {
                  case 'goal':
                    _openAddGoalModal();
                    break;
                  case 'plan':
                    _openAddAppointmentModal();
                    break;
                  case 'routine':
                    _openAddRoutineModal();
                    break;
                  case 'birthday':
                    _openAddBirthdayFriend();
                    break;
                  case 'exam':
                    _openAddExamModal();
                    break;
                  case 'travel':
                    AddTripModal.show(context, categoryId: _category.id);
                    break;
                  case 'hobby':
                    AddHobbyModal.show(context, categoryId: _category.id);
                    break;
                  case 'group':
                    AddGroupModal.show(context, categoryId: _category.id);
                    break;
                  case 'military':
                    showMilitaryAddActionSheet(
                      context,
                      ref,
                      categoryId: _category.id,
                    );
                    break;
                  default:
                    showAddEventBottomSheet(
                      context,
                      categoryKey: _category.categoryKey,
                      categoryInstanceId: _category.id,
                    );
                }
              },
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(
                minWidth: AppSpacing.minTouchTarget,
                minHeight: AppSpacing.minTouchTarget,
              ),
              icon: const Icon(
                Icons.add_rounded,
                size: 22,
                color: AppColors.protoHeading,
              ),
              tooltip: '일정 추가',
            ),

          // 2) [👥] 커플·군대·결혼 카테고리 우측 상단 소프트 드롭다운 파트너 공유 아이콘
          if (_category.categoryKey == 'military' ||
              _category.categoryKey == 'wedding')
            PartnerSoftDropdownButton(
              categoryKey: _category.categoryKey,
              categoryName: _category.name,
              categoryId: _category.id,
            ),

          // 3) [🎨] 전 카테고리 공통 꾸미기(단일 스킨 엔진) 아이콘
          IconButton(
            key: const Key('category_decorate_button'),
            onPressed: _openEditModal,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(
              minWidth: AppSpacing.minTouchTarget,
              minHeight: AppSpacing.minTouchTarget,
            ),
            icon: const Icon(
              Icons.palette_outlined,
              size: 20,
              color: AppColors.protoHeading,
            ),
            tooltip: '꾸미기',
          ),

          // 4) [⚙️] 섹션 순서 및 숨김 관리 아이콘 (아기 · 군대 · 결혼 준비)
          if (_category.categoryKey == 'baby' ||
              _category.categoryKey == 'military' ||
              _category.categoryKey == 'wedding')
            IconButton(
              key: const Key('category_section_manage_button'),
              onPressed: () {
                if (_category.categoryKey == 'baby') {
                  _openBabySectionManagementModal();
                } else if (_category.categoryKey == 'military') {
                  showMilitarySectionManagementModal(
                    context,
                    ref,
                    categoryId: _category.id,
                  );
                } else {
                  showWeddingSectionManagementModal(
                    context,
                    ref,
                    categoryId: _category.id,
                  );
                }
              },
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(
                minWidth: AppSpacing.minTouchTarget,
                minHeight: AppSpacing.minTouchTarget,
              ),
              icon: const Icon(
                Icons.tune_rounded,
                size: 20,
                color: AppColors.protoHeading,
              ),
              tooltip: '섹션 관리',
            ),

          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: Stack(
        children: [
          SafeArea(
            child: (!isSessionReady && rawItems.isEmpty)
                ? const DetailPageSkeleton()
                : _isCustomCategory
                ? _buildCustomCategoryBody(
                    countUpItems,
                    countDownItems,
                    petProfiles,
                  )
                : SingleChildScrollView(
                    padding: AppLayoutTokens.detailScreenPadding,
                    child: _category.categoryKey == 'goal'
                  ? GoalCategoryView(
                      categoryId: _category.id,
                      goals: _getGoals(rawItems),
                      onGoalsChanged: (updated) => _saveGoals(updated),
                      onOpenAddModal: () => _openAddGoalModal(),
                    )
                  : _category.categoryKey == 'plan'
                      ? AppointmentCategoryView(
                          categoryId: _category.id,
                          appointments: _getAppointments(rawItems),
                          onAppointmentsChanged: (updated) => _saveAppointments(updated),
                          onOpenAddModal: () => _openAddAppointmentModal(),
                        )
                      : _category.categoryKey == 'routine'
                          ? RoutineCategoryView(
                              categoryId: _category.id,
                              routines: _getRoutines(),
                              onRoutinesChanged: (updated) => _saveRoutines(updated),
                              onOpenAddModal: () => _openAddRoutineModal(),
                            )
                          : _category.categoryKey == 'birthday'
                              ? _buildBirthdayBody()
                              : _category.categoryKey == 'exam'
                                  ? _buildExamBody()
                                  : _category.categoryKey == 'wedding'
                                      ? _buildWeddingBody()
                                      : _category.categoryKey == 'travel'
                                          ? _buildTravelBody()
                                          : _category.categoryKey == 'hobby'
                                              ? _buildHobbyBody()
                                              : _category.categoryKey == 'group'
                                                  ? _buildGroupBody()
                                                  : _category.categoryKey == 'military'
                                                      ? MilitaryCategoryView(categoryId: _category.id)
                                                      : _category.categoryKey == 'fandom'
                                                          ? _buildFandomBody(rawItems)
                                                          : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                  // 1. 상단 카드 영역 (Pet: 패밀리 카드 캐러셀 / 기타: 커스텀 꾸미기 카드)
                  if (_category.categoryKey == 'pet') ...[
                    PetFamilyCardCarouselWidget(
                      pets: petProfiles,
                      onEditPet: (pet) async {
                        final updated = await showPetOnboardingSheet(
                          context,
                          category: _category,
                          ref: ref,
                          editPet: pet,
                        );
                        if (updated == true && mounted) _reloadCategory();
                      },
                      onAddNewPet: () async {
                        final updated = await showPetOnboardingSheet(
                          context,
                          category: _category,
                          ref: ref,
                          isAddingNewPet: true,
                        );
                        if (updated == true && mounted) _reloadCategory();
                      },
                    ),
                    const SizedBox(height: 10),
                  ] else if (_category.categoryKey == 'baby') ...[
                    BabyGrowthCardWidget(
                      profile: _getBabyProfile(),
                      themeTokens: tokens,
                      onTapEdit: () async {
                        final updated = await showBabyOnboardingSheet(
                          context,
                          category: _category,
                          ref: ref,
                          editProfile: _getBabyProfile(),
                        );
                        if (updated == true && mounted) _reloadCategory();
                      },
                    ),
                    const SizedBox(height: 16),
                    for (final secKey in _getBabySectionOrder())
                      if (!_getBabyHiddenSections().contains(secKey)) ...[
                        _buildBabySectionContent(secKey, countUpItems, countDownItems, petProfiles),
                        const SizedBox(height: 16),
                      ],
                    if (_getBabyHiddenSections().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Center(
                        child: TextButton.icon(
                          onPressed: _openBabySectionManagementModal,
                          icon: Icon(Icons.tune_rounded, size: 16, color: tokens.accentTextColor),
                          label: Text(
                            '숨겨진 섹션 ${_getBabyHiddenSections().length}개 관리하기',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: tokens.accentTextColor,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                  ] else if (_category.categoryKey == 'solo') ...[
                    SoloTopCardWidget(
                      profile: _getSoloProfile(),
                      onProfileChanged: (updated) => _saveSoloProfile(updated),
                      onSelectTag: (tag) => _openAddEventWithTag(tag),
                      onAddNewTag: (tag) => _addSoloTag(tag),
                    ),
                    const SizedBox(height: 16),
                  ] else if (_category.showVisualCard) ...[
                    Builder(
                      builder: (context) {
                        final skinTheme = _category.skinTheme;
                        final cardContent = LayoutBuilder(
                          builder: (context, cardConstraints) {
                            final cWidth = cardConstraints.maxWidth;
                            final cHeight = cardConstraints.maxHeight;
                            final activeTextColor = skinTheme != null
                                ? colorFromHex(skinTheme.textColor)
                                : textColor;

                            return Stack(
                              children: [
                                Align(
                                  alignment: typoConfig.position.alignment,
                                  child: Padding(
                                    padding: const EdgeInsets.all(20.0),
                                    child: Opacity(
                                      opacity: typoConfig.opacity,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment: switch (typoConfig.position) {
                                          TextPositionPreset.topLeft || TextPositionPreset.bottomLeft => CrossAxisAlignment.start,
                                          TextPositionPreset.topRight || TextPositionPreset.bottomRight => CrossAxisAlignment.end,
                                          _ => CrossAxisAlignment.center,
                                        },
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              HaruChipIconViewer(
                                                iconKey: skinTheme?.accentEmoji.isNotEmpty == true
                                                    ? skinTheme!.accentEmoji
                                                    : _category.icon,
                                                size: 30,
                                                circular: true,
                                              ),
                                              const SizedBox(width: 8),
                                              Flexible(
                                                child: Text(
                                                  _category.name,
                                                  maxLines: 2,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontFamily: typoConfig.fontFamily,
                                                    color: hasImage ? Colors.white : activeTextColor,
                                                    fontSize: typoConfig.fontSize + 4,
                                                    fontWeight: FontWeight.bold,
                                                    shadows: hasImage
                                                        ? const [Shadow(color: Colors.black54, blurRadius: 4)]
                                                        : null,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(alpha: 0.85),
                                              borderRadius: BorderRadius.circular(999),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  '등록된 디데이: ${rawItems.length}개',
                                                  style: AppTypography.caption.copyWith(
                                                    color: AppColors.protoHeading,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                                if (['military', 'baby', 'solo', 'fandom'].contains(_category.categoryKey)) ...[
                                                  const SizedBox(width: 4),
                                                  Icon(Icons.settings_rounded, size: 12, color: tokens.accentTextColor),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                if (bgConfig.decorations != null)
                                  for (final sticker in bgConfig.decorations!)
                                    Positioned(
                                      left: sticker.x * cWidth,
                                      top: sticker.y * cHeight,
                                      child: Transform.rotate(
                                        angle: sticker.rotation,
                                        child: Transform.scale(
                                          scale: sticker.scale,
                                          child: sticker.isText
                                              ? Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white.withValues(alpha: 0.85),
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    sticker.stickerType,
                                                    style: TextStyle(
                                                      fontSize: sticker.fontSize ?? 12,
                                                      color: sticker.textColor != null ? colorFromHex(sticker.textColor!) : Colors.black87,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                )
                                              : Text(sticker.stickerType, style: const TextStyle(fontSize: 28)),
                                        ),
                                      ),
                                    ),
                              ],
                            );
                          },
                        );

                        if (skinTheme != null) {
                          return SkinThemeCardContainer(
                            theme: skinTheme,
                            width: double.infinity,
                            height: 190,
                            onTap: _openCategorySpecificSettings,
                            child: cardContent,
                          );
                        }

                        final resolvedBgImage = hasImage
                            ? resolveSafeImageProvider(bgConfig.imageUrl)
                            : null;

                        return GestureDetector(
                          onTap: _openCategorySpecificSettings,
                          child: Container(
                            width: double.infinity,
                            height: 190,
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: singleColor ?? AppColors.protoCardBg,
                              gradient: gradientColors != null ? LinearGradient(colors: gradientColors) : null,
                              image: resolvedBgImage != null
                                  ? DecorationImage(
                                      image: resolvedBgImage,
                                      fit: BoxFit.cover,
                                      onError: (_, __) {},
                                      colorFilter: ColorFilter.mode(Colors.black.withValues(alpha: 0.15), BlendMode.darken),
                                    )
                                  : null,
                              borderRadius: BorderRadius.circular(24),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: cardContent,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                  ],

                  if (_category.categoryKey != 'baby') ...[
                    // 구분선
                    const Divider(height: 1, color: AppColors.protoCardBorder),
                    const SizedBox(height: 24),
                    _buildCountUpSection(countUpItems, petProfiles),
                    const SizedBox(height: 28),
                    _buildCountDownSection(countDownItems, petProfiles),
                  ],
                ],
              ),
            ),
          ),

          // Reordering Modal Overlay for Zone A
          if (_isReorderingMode)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.65),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Header Notification
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            children: [
                              const Text(
                                'N일째 항목 순서 변경',
                                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.protoHeading),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '💡 상단 2개 항목만 메인 화면에 우선 표시됩니다.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 13, color: tokens.accentTextColor, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Reorderable list
                        Expanded(
                          child: Theme(
                            data: Theme.of(context).copyWith(
                              canvasColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                            ),
                            child: ReorderableListView(
                              // ignore: deprecated_member_use
                              onReorder: (oldIndex, newIndex) {
                                setState(() {
                                  if (oldIndex < newIndex) newIndex -= 1;
                                  final item = _customCountUpOrder.removeAt(oldIndex);
                                  _customCountUpOrder.insert(newIndex, item);
                                });
                              },
                              children: [
                                for (int i = 0; i < _customCountUpOrder.length; i++)
                                  Container(
                                    key: ValueKey(_customCountUpOrder[i].id),
                                    margin: const EdgeInsets.only(bottom: 10),
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      border: i < 2
                                          ? Border.all(color: tokens.accentColor, width: 2)
                                          : Border.all(color: const Color(0xFFE5E5EA)),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 24,
                                          height: 24,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: i < 2 ? tokens.accentColor : const Color(0xFFE5E5EA),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Text(
                                            '${i + 1}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: i < 2 ? tokens.onAccentColor : const Color(0xFF8E8E93),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            _customCountUpOrder[i].title,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.protoHeading,
                                            ),
                                          ),
                                        ),
                                        const Icon(Icons.drag_handle_rounded, color: Color(0xFF8E8E93)),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: tokens.accentColor,
                            foregroundColor: tokens.onAccentColor,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          onPressed: () {
                            setState(() {
                              _isReorderingMode = false;
                            });
                          },
                          child: const Text('수정 완료', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  bool get _isCustomCategory =>
      _category.categoryKey == 'custom' ||
      _category.categoryKey.startsWith('custom_');

  Widget _buildCustomCategoryBody(
    List<PlanItem> countUpItems,
    List<PlanItem> countDownItems,
    List<PetProfile> petProfiles,
  ) {
    final isEmpty = countDownItems.isEmpty && countUpItems.isEmpty;

    if (isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              AppLayoutTokens.screenHorizontalMargin,
              14,
              AppLayoutTokens.screenHorizontalMargin,
              32,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - 46).clamp(0.0, double.infinity),
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: _themeTokens.borderAndBadgeColor,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        Icons.event_note_rounded,
                        size: 24,
                        color: _themeTokens.accentTextColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '등록된 일정이 없어요',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.protoHeading,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '우측 상단 + 버튼으로 D-Day나 N일째 일정을 추가해보세요',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF8E8E93),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppLayoutTokens.screenHorizontalMargin,
        14,
        AppLayoutTokens.screenHorizontalMargin,
        32,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCountDownSection(countDownItems, petProfiles),
          const SizedBox(height: 18),
          _buildCountUpSection(countUpItems, petProfiles),
        ],
      ),
    );
  }

  Widget _buildBabySectionContent(
    String secKey,
    List<PlanItem> countUpItems,
    List<PlanItem> countDownItems,
    List<PetProfile> petProfiles,
  ) {
    final tokens = _themeTokens;
    switch (secKey) {
      case 'careQuickBar':
        return BabyCareQuickBarWidget(
          profile: _getBabyProfile(),
          themeTokens: tokens,
          onLogQuickCare: _handleQuickCareLog,
          onLogDetailedCare: _handleDetailedCareLog,
          onOpenCareHistory: _handleOpenCareHistory,
        );
      case 'vaccineTimeline':
        return BabyVaccineTimelineWidget(
          profile: _getBabyProfile(),
          themeTokens: tokens,
          onToggleVaccine: _handleToggleVaccine,
          onUpdateVaccine: (v) {},
        );
      case 'healthCheckup':
        return BabyHealthCheckupWidget(
          profile: _getBabyProfile(),
          themeTokens: tokens,
          onToggleCheckup: _handleToggleCheckup,
          onOpenAddGrowthRecord: _handleOpenAddGrowthRecord,
        );
      case 'growthRecords':
        return BabyGrowthRecordsWidget(
          profile: _getBabyProfile(),
          themeTokens: tokens,
          onOpenAddGrowthRecord: _handleOpenAddGrowthRecord,
          onEditGrowthRecord: _handleOpenEditGrowthRecord,
        );
      case 'countUpList':
        return _buildCountUpSection(countUpItems, petProfiles);
      case 'dDayList':
        return _buildCountDownSection(countDownItems, petProfiles);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildCountUpSection(List<PlanItem> countUpItems, List<PetProfile> petProfiles) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                const Icon(Icons.trending_up_rounded, size: 18, color: AppColors.protoHeading),
                const SizedBox(width: 6),
                Text(
                  'N일째 리스트',
                  style: AppTypography.cardLabel.copyWith(
                    color: AppColors.protoHeading,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            if (countUpItems.isNotEmpty)
              TextButton(
                onPressed: () {
                  setState(() {
                    _customCountUpOrder = List.from(countUpItems);
                    _isReorderingMode = true;
                  });
                },
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, 0),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  '편집',
                  style: TextStyle(
                    color: _themeTokens.accentTextColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (countUpItems.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: AppLayoutTokens.luxuryCardShadow,
            ),
            child: const Text('등록된 N일째 항목이 없습니다.', style: TextStyle(color: Colors.grey, fontSize: 12)),
          )
        else
          for (final item in _customCountUpOrder)
            _buildCountUpCard(
              item: item,
              pet: _findPetForItem(item, petProfiles),
              onTap: () => showAddEventBottomSheet(
                context,
                categoryKey: _category.categoryKey,
                categoryInstanceId: _category.id,
                existingItem: item,
              ),
            ),
      ],
    );
  }

  Widget _buildCountDownSection(List<PlanItem> countDownItems, List<PetProfile> petProfiles) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  const Icon(Icons.event_note_rounded, size: 18, color: AppColors.protoHeading),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      '세부 D-Day 리스트',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.cardLabel.copyWith(
                        color: AppColors.protoHeading,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '총 ${countDownItems.length}개',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (countDownItems.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              boxShadow: AppLayoutTokens.luxuryCardShadow,
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.event_available_rounded, size: 18, color: Colors.grey),
                SizedBox(width: 6),
                Text('예정된 D-Day 일정이 없어요', style: TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
          )
        else
          for (final item in countDownItems) ...[
            _buildCountDownCard(
              item: item,
              pet: _findPetForItem(item, petProfiles),
              onTap: () => showAddEventBottomSheet(
                context,
                categoryKey: _category.categoryKey,
                categoryInstanceId: _category.id,
                existingItem: item,
              ),
            ),
            const SizedBox(height: 5),
          ],
      ],
    );
  }

  Widget _buildCountUpCard({
    required PlanItem item,
    PetProfile? pet,
    required VoidCallback onTap,
  }) {
    final dDayText = _calculateDaysCount(item.date);

    Widget? avatarWidget;
    if (_category.categoryKey == 'pet' && pet != null) {
      final imgProvider = getPetAvatarImageProvider(pet.photoUrl);
      if (imgProvider != null) {
        avatarWidget = CircleAvatar(
          radius: 15,
          backgroundImage: imgProvider,
          onBackgroundImageError: (_, __) {},
        );
      } else {
        avatarWidget = Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: _themeTokens.iconBadgeBgColor,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(pet.icon, style: const TextStyle(fontSize: 15)),
        );
      }
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 5),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _themeTokens.borderColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 4,
              offset: const Offset(0, 1.5),
            ),
          ],
        ),
        child: Row(
          children: [
            if (avatarWidget != null) ...[
              avatarWidget,
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (_category.categoryKey == 'pet' && pet != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: _themeTokens.borderAndBadgeColor,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            pet.name,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: _themeTokens.accentTextColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Text(
                          item.title,
                          style: AppTypography.body.copyWith(
                            color: AppColors.protoHeading,
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _formatDate(item.date),
                    style: AppTypography.caption.copyWith(
                      color: AppColors.protoSubtitle,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: _themeTokens.borderAndBadgeColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                dDayText,
                style: TextStyle(
                  color: _themeTokens.accentTextColor,
                  fontWeight: FontWeight.w800,
                  fontSize: 11.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCountDownCard({
    required PlanItem item,
    PetProfile? pet,
    required VoidCallback onTap,
  }) {
    String dDayLabel = _calculateDDayLabel(item.date);
    DateTime displayDate = item.date;
    String? countdownSubText;

    if (item.deadlineTime != null && !item.isAllDay) {
      final now = DateTime.now();
      final todayOnly = DateTime(now.year, now.month, now.day);
      final targetDayOnly = DateTime(item.date.year, item.date.month, item.date.day);
      final fullTargetTime = DateTime(
        item.date.year,
        item.date.month,
        item.date.day,
        item.deadlineTime!.hour,
        item.deadlineTime!.minute,
      );

      if (fullTargetTime.isBefore(now)) {
        dDayLabel = '시간 경과';
      } else if (todayOnly.isAtSameMomentAs(targetDayOnly)) {
        dDayLabel = 'D-Day';
        final diff = fullTargetTime.difference(now);
        final hours = diff.inHours.toString().padLeft(2, '0');
        final mins = (diff.inMinutes % 60).toString().padLeft(2, '0');
        countdownSubText = '$hours:$mins 남음';
      } else {
        final diffDays = targetDayOnly.difference(todayOnly).inDays;
        dDayLabel = diffDays == 0 ? 'D-Day' : (diffDays > 0 ? 'D-$diffDays' : 'D+$diffDays');
      }
    } else if ((_category.categoryKey == 'pet' || _category.categoryKey == 'fandom') &&
        (item.title.contains('생일') || item.title.contains('데뷔') || item.repeat)) {
      final now = DateTime.now();
      final todayOnly = DateTime(now.year, now.month, now.day);
      final nextDate = nextAnnualOccurrence(todayOnly, item.date);
      final diff = nextDate.difference(todayOnly).inDays;
      if (diff == 0) {
        dDayLabel = 'D-Day';
      } else {
        dDayLabel = 'D-$diff';
      }
      displayDate = nextDate;
    }

    final isTicketing = item.title.contains('티켓팅');
    if (isTicketing) {
      final now = DateTime.now();
      final diffDuration = item.date.difference(now);
      if (!diffDuration.isNegative) {
        final hours = diffDuration.inHours;
        final mins = diffDuration.inMinutes % 60;
        final secs = diffDuration.inSeconds % 60;
        if (diffDuration.inDays == 0) {
          dDayLabel = '${hours.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
        } else {
          dDayLabel = 'D-${diffDuration.inDays} ${hours % 24}h';
        }
      }
    }

    final isPast = dDayLabel.startsWith('D+');

    String dateText = _formatDate(displayDate);
    if (item.deadlineTime != null && !item.isAllDay) {
      final hh = item.deadlineTime!.hour.toString().padLeft(2, '0');
      final mm = item.deadlineTime!.minute.toString().padLeft(2, '0');
      dateText = '$dateText $hh:$mm';
    }

    Widget? avatarWidget;
    if (_category.categoryKey == 'pet' && pet != null) {
      final imgProvider = getPetAvatarImageProvider(pet.photoUrl);
      if (imgProvider != null) {
        avatarWidget = CircleAvatar(
          radius: 15,
          backgroundImage: imgProvider,
          onBackgroundImageError: (_, __) {},
        );
      } else {
        avatarWidget = Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: _themeTokens.iconBadgeBgColor,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(pet.icon, style: const TextStyle(fontSize: 15)),
        );
      }
    }

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _themeTokens.borderColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 4,
              offset: const Offset(0, 1.5),
            ),
          ],
        ),
        child: Row(
          children: [
            if (avatarWidget != null) ...[
              avatarWidget,
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (_category.categoryKey == 'pet' && pet != null) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: _themeTokens.borderAndBadgeColor,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            pet.name,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: _themeTokens.accentTextColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Expanded(
                        child: Text(
                          item.title,
                          style: AppTypography.body.copyWith(
                            color: AppColors.protoHeading,
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dateText,
                    style: AppTypography.caption.copyWith(
                      color: AppColors.protoSubtitle,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: isPast
                    ? _themeTokens.subTones.statusDanger.background
                    : (countdownSubText != null
                        ? _themeTokens.cardTintStrongColor
                        : _themeTokens.borderAndBadgeColor),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    dDayLabel,
                    style: TextStyle(
                      color: isPast
                          ? _themeTokens.subTones.statusDanger.foreground
                          : _themeTokens.accentTextColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                    ),
                  ),
                  if (countdownSubText != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      countdownSubText,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: _themeTokens.accentTextColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBirthdayBody() {
    final friends = [..._getBirthdayFriends()]
      ..sort((a, b) => a.dDay().compareTo(b.dDay()));

    if (friends.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            const Text('🎂', style: TextStyle(fontSize: 44)),
            const SizedBox(height: 12),
            Text(
              '등록된 친구 생일이 없습니다',
              style: AppTypography.heading2.copyWith(color: AppColors.protoHeading),
            ),
            const SizedBox(height: 6),
            const Text(
              '소중한 친구, 가족의 생일을 추가해보세요!',
              style: TextStyle(color: Colors.grey, fontSize: 13),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: _openAddBirthdayFriend,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('친구 생일 추가하기'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _themeTokens.accentColor,
                foregroundColor: _themeTokens.onAccentColor,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(Icons.cake_rounded, size: 18, color: _themeTokens.accentTextColor),
                const SizedBox(width: 6),
                Text(
                  '소중한 사람들의 생일',
                  style: AppTypography.cardLabel.copyWith(
                    color: AppColors.protoHeading,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            Text(
              '총 ${friends.length}명',
              style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: friends.length,
          // 폭 비례(childAspectRatio)면 좁은 폰에서 카드가 낮아져 내용이 넘친다 —
          // 사진·여백(140)은 고정, 글자 부분(76)은 폰의 글씨 크기 설정만큼 키운다.
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            mainAxisExtent: 144 + MediaQuery.textScalerOf(context).scale(84),
          ),
          itemBuilder: (context, index) {
            final friend = friends[index];
            return BirthdayGridCardWidget(
              friend: friend,
              onTap: () => _openEditBirthdayFriend(friend),
            );
          },
        ),
      ],
    );
  }

  Widget _buildWeddingBody() {
    return WeddingCategoryView(categoryId: _category.id);
  }

  Widget _buildTravelBody() {
    return TravelCategoryView(categoryId: _category.id);
  }

  Widget _buildHobbyBody() {
    return HobbyCategoryView(categoryId: _category.id);
  }

  Widget _buildGroupBody() {
    return GroupCategoryView(categoryId: _category.id);
  }

  /// 덕질 카테고리 슬림 뷰:
  /// 1) 상단: 컴팩트 미니 포토 앨범 (1~5장 슬라이더)
  /// 2) 중단: 슬림 멤버 프로필 & 생일 D-Day 카드 (검색 + 직접 추가 지원)
  /// 3) 하단: 덕질 일정 컴팩트 리스트 (전 멤버 생일 + 데뷔 N주년 + 직접 추가 일정 자동 연동)
  Widget _buildFandomBody(List<PlanItem> rawItems) {
    final members = _getFandomMembers();
    final artistName = _category.metadata?['starName'] as String? ?? _category.name;
    final fandomName = _category.metadata?['fandomName'] as String? ?? '팬덤';
    final groupId = _category.metadata?['groupId'] as String?;
    final rawDebut = _category.metadata?['debutDate']?.toString();
    final debutDate = rawDebut != null ? DateTime.tryParse(rawDebut) : null;
    final rawStart = _category.metadata?['fandomStartDate']?.toString();
    final fandomStartDate = rawStart != null ? DateTime.tryParse(rawStart) : null;

    final upcomingSchedules = buildFandomUpcomingSchedules(
      categoryId: _category.id,
      members: members,
      debutDate: debutDate,
      rawItems: rawItems,
    );

    final tokens = _themeTokens;
    final lavenderBg = tokens.borderAndBadgeColor;
    final lavenderText = tokens.accentTextColor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 상단: 아티스트 D-Day & 컴팩트 미니 포토 앨범
        FandomMiniAlbumWidget(
          photos: _getFandomAlbumPhotos(),
          artistName: artistName,
          fandomName: fandomName,
          fandomStartDate: fandomStartDate,
          debutDate: debutDate,
          onPhotosChanged: _saveFandomAlbumPhotos,
          onTapSettings: _openCategorySpecificSettings,
          themeTokens: tokens,
        ),
        const SizedBox(height: 10),

        // 2. 중단: 슬림 멤버 프로필 & 생일 D-Day 카드
        FandomMemberListWidget(
          members: members,
          groupId: groupId,
          onMembersChanged: _saveFandomMembers,
          themeTokens: tokens,
        ),
        const SizedBox(height: 10),

        // 3. 하단: 덕질 일정 컴팩트 리스트 (전 멤버 생일 + 데뷔 N주년 + 직접 추가 일정)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.cleanWhiteBg,
            borderRadius: BorderRadius.circular(16),
            boxShadow: AppLayoutTokens.luxuryCardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    '덕질 일정',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.protoHeading,
                    ),
                  ),
                  if (upcomingSchedules.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: lavenderBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${upcomingSchedules.length}건',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: lavenderText,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  InkWell(
                    key: const Key('fandom_add_schedule_btn'),
                    onTap: () => showAddEventBottomSheet(
                      context,
                      categoryKey: 'fandom',
                      categoryInstanceId: _category.id,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
                      decoration: BoxDecoration(
                        color: lavenderBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded, size: 13, color: lavenderText),
                          const SizedBox(width: 2),
                          Text(
                            '일정 추가',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: lavenderText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (upcomingSchedules.isEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Center(
                    child: Text(
                      '멤버 생일, 데뷔 기념일 또는 덕질 일정을 추가해보세요',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.protoSubtitle,
                      ),
                    ),
                  ),
                ),
              ] else ...[
                const SizedBox(height: AppSpacing.sm),
                ...upcomingSchedules.map((ev) {
                  final dateText =
                      '${ev.date.month.toString().padLeft(2, '0')}.${ev.date.day.toString().padLeft(2, '0')}';
                  final dDayText = ev.dDayLabel;

                  final (chipBg, chipBorder, chipFg) = switch (ev.type) {
                    FandomScheduleType.birthday => (
                        tokens.subTones.milkRose.background,
                        tokens.subTones.milkRose.border,
                        tokens.subTones.milkRose.foreground,
                      ),
                    FandomScheduleType.anniversary => (
                        tokens.subTones.milkButter.background,
                        tokens.subTones.milkButter.border,
                        tokens.subTones.milkButter.foreground,
                      ),
                    FandomScheduleType.schedule => (
                        tokens.borderAndBadgeColor,
                        tokens.borderColor,
                        tokens.accentTextColor,
                      ),
                  };

                  VoidCallback? onTapRow;
                  if (ev.planItem != null) {
                    onTapRow = () => showAddEventBottomSheet(
                          context,
                          categoryKey: 'fandom',
                          categoryInstanceId: _category.id,
                          existingItem: ev.planItem,
                        );
                  } else if (ev.member != null) {
                    final targetMember = ev.member!;
                    onTapRow = () => showFandomMemberEditSheet(
                          context,
                          existingMember: targetMember,
                          onSave: (saved) {
                            final next = List<FandomMember>.from(members);
                            final idx = next.indexWhere((m) => m.id == targetMember.id);
                            if (idx != -1) {
                              next[idx] = saved;
                              _saveFandomMembers(next);
                            }
                          },
                          onDelete: () {
                            final next = List<FandomMember>.from(members)
                              ..removeWhere((m) => m.id == targetMember.id);
                            _saveFandomMembers(next);
                          },
                        );
                  } else if (ev.type == FandomScheduleType.anniversary) {
                    onTapRow = _openCategorySpecificSettings;
                  }

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: InkWell(
                      key: Key('fandom_schedule_item_${ev.id}'),
                      onTap: onTapRow,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: AppColors.cleanCanvasBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: chipBg,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: chipBorder, width: 0.7),
                              ),
                              child: Text(
                                ev.badgeLabel,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: chipFg,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(
                                ev.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.protoHeading,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              dateText,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.protoSubtitle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              dDayText,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: chipFg,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ],
    );
  }

  void _toggleHideExam(ExamProfile exam) {
    final exams = _getExams();
    final newHidden = !exam.isHidden;
    final updated = exams.map((e) => e.id == exam.id ? e.copyWith(isHidden: newHidden) : e).toList();
    _saveExams(updated);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(newHidden
            ? '✨ [${exam.title}] 시험이 숨겨졌습니다. (상단 "숨긴 시험"에서 언제든 복원 가능)'
            : '✨ [${exam.title}] 시험이 메인 리스트로 복원되었습니다.'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Widget _buildExamBody() {
    final exams = _getExams();
    final hiddenCount = exams.where((e) => e.isHidden).length;

    List<ExamProfile> displayExams;
    if (_showHiddenExamsOnly) {
      displayExams = exams.where((e) => e.isHidden).toList();
    } else {
      displayExams = exams.where((e) => !e.isHidden).toList();
    }

    // 순서 정렬: 만약 수동 순서 조정이 없으면 임박순 정렬
    final hasManualOrder = displayExams.any((e) => e.sortOrder > 0);
    if (!hasManualOrder && !_isExamEditMode) {
      displayExams = const ExamCategoryController().sortExamsByUrgency(displayExams);
    } else {
      displayExams.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    }

    final tokens = _themeTokens;
    if (exams.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tokens.cardTintColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: tokens.borderColor),
          boxShadow: AppLayoutTokens.luxuryCardShadow,
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: tokens.borderAndBadgeColor,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.event_note_rounded,
                size: 26,
                color: tokens.accentTextColor,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '등록된 시험 일정이 없습니다',
              style: AppTypography.heading2.copyWith(
                color: AppColors.protoHeading,
                fontSize: 15.5,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              '공식 시험 일정을 불러오거나 직접 추가해보세요',
              style: TextStyle(color: AppColors.protoSubtitle, fontSize: 12),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: _openExamOfficialDbModal,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: tokens.accentTextColor,
                    backgroundColor: tokens.borderAndBadgeColor,
                    side: BorderSide(color: tokens.borderColor),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('공식 일정 불러오기', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
                ElevatedButton.icon(
                  onPressed: () => _openAddExamModal(),
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('직접 추가', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: tokens.accentColor,
                    foregroundColor: tokens.onAccentColor,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 시험 리스트 상단 슬림 컨트롤 헤더
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Text(
                _showHiddenExamsOnly ? '숨긴 시험 보관함' : '등록된 시험',
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.protoHeading,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                decoration: BoxDecoration(
                  color: tokens.borderAndBadgeColor,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${displayExams.length}개',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: tokens.accentTextColor,
                  ),
                ),
              ),
              const Spacer(),
              // [숨긴 시험] 필터 토글
              if (hiddenCount > 0 || _showHiddenExamsOnly) ...[
                InkWell(
                  onTap: () {
                    setState(() {
                      _showHiddenExamsOnly = !_showHiddenExamsOnly;
                    });
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4.5),
                    decoration: BoxDecoration(
                      color: _showHiddenExamsOnly ? tokens.borderAndBadgeColor : AppColors.cleanWhiteBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _showHiddenExamsOnly ? tokens.accentColor : AppColors.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _showHiddenExamsOnly ? Icons.visibility_rounded : Icons.visibility_off_outlined,
                          size: 13,
                          color: _showHiddenExamsOnly ? tokens.accentTextColor : AppColors.protoSubtitle,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _showHiddenExamsOnly ? '일반 목록' : '숨김 ($hiddenCount)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _showHiddenExamsOnly ? tokens.accentTextColor : AppColors.protoSubtitle,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              // [편집] 모드 토글 버튼
              InkWell(
                onTap: () {
                  setState(() {
                    _isExamEditMode = !_isExamEditMode;
                  });
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
                  decoration: BoxDecoration(
                    color: _isExamEditMode ? tokens.borderAndBadgeColor : AppColors.cleanWhiteBg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _isExamEditMode ? tokens.accentColor : AppColors.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _isExamEditMode ? Icons.check_rounded : Icons.sort_rounded,
                        size: 13,
                        color: _isExamEditMode ? tokens.accentTextColor : AppColors.protoCardText,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _isExamEditMode ? '완료' : '편집',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _isExamEditMode ? tokens.accentTextColor : AppColors.protoCardText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // 시험 카드 목록
        if (displayExams.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            
boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 8, offset: const Offset(0, 2))],
),
            child: Text(
              _showHiddenExamsOnly ? '숨겨진 시험이 없습니다.' : '표시할 시험이 없습니다.',
              style: const TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
            ),
          )
        else if (_isExamEditMode)
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: displayExams.length,
            // ignore: deprecated_member_use
            onReorder: (oldIndex, newIndex) {
              setState(() {
                if (oldIndex < newIndex) {
                  newIndex -= 1;
                }
                final moved = displayExams.removeAt(oldIndex);
                displayExams.insert(newIndex, moved);

                for (int i = 0; i < displayExams.length; i++) {
                  displayExams[i] = displayExams[i].copyWith(sortOrder: i);
                }

                final otherExams = exams.where((e) => !displayExams.any((d) => d.id == e.id)).toList();
                final updatedAll = [...displayExams, ...otherExams];
                _saveExams(updatedAll);
              });
            },
            itemBuilder: (context, index) {
              final exam = displayExams[index];
              return Container(
                key: ValueKey(exam.id),
                child: ExamCardWidget(
                  exam: exam,
                  isEditMode: true,
                  index: index,
                  onToggleHidden: () => _toggleHideExam(exam),
                  onEdit: () => _openAddExamModal(exam),
                  onDelete: () {
                    final updated = exams.where((e) => e.id != exam.id).toList();
                    _saveExams(updated);
                  },
                  onExamChanged: (updatedExam) {
                    final updated = exams.map((e) => e.id == updatedExam.id ? updatedExam : e).toList();
                    _saveExams(updated);
                  },
                ),
              );
            },
          )
        else
          for (final exam in displayExams) ...[
            ExamCardWidget(
              key: ValueKey(exam.id),
              exam: exam,
              isEditMode: false,
              onToggleHidden: () => _toggleHideExam(exam),
              onEdit: () => _openAddExamModal(exam),
              onDelete: () {
                final updated = exams.where((e) => e.id != exam.id).toList();
                _saveExams(updated);
              },
              onExamChanged: (updatedExam) {
                final updated = exams.map((e) => e.id == updatedExam.id ? updatedExam : e).toList();
                _saveExams(updated);
              },
            ),
          ],

        // 최하단 '통합 임박 일정 타임라인' 신설
        _buildUnifiedExamTimeline(exams),
      ],
    );
  }

  Widget _buildUnifiedExamTimeline(List<ExamProfile> exams) {
    // 내가 등록한 모든 시험의 세부 단계 집계
    final events = <({
      String id,
      String examTitle,
      String examColorHex,
      String stageName,
      ExamStageType? stageType,
      DateTime date,
      DateTime? endDate,
      String? testTime,
      String? location,
      int daysRemaining,
      bool isCompleted,
      bool isEnded,
    })>[];

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    for (final exam in exams) {
      for (final stage in exam.stages) {
        final target = (stage.stageType == ExamStageType.application && stage.endDate != null)
            ? (today.isAfter(DateTime(stage.startDate.year, stage.startDate.month, stage.startDate.day))
                ? stage.endDate!
                : stage.startDate)
            : stage.startDate;
        final targetDate = DateTime(target.year, target.month, target.day);
        final diff = targetDate.difference(today).inDays;
        events.add((
          id: '${exam.id}-${stage.id}',
          examTitle: exam.title,
          examColorHex: exam.colorHex,
          stageName: stage.name,
          stageType: stage.stageType,
          date: stage.startDate,
          endDate: stage.endDate,
          testTime: stage.testTime,
          location: stage.location,
          daysRemaining: diff,
          isCompleted: stage.isCompleted,
          isEnded: stage.isEnded(),
        ));
      }

      for (final sub in exam.subjects) {
        final subDate = DateTime(sub.examDate.year, sub.examDate.month, sub.examDate.day);
        final diff = subDate.difference(today).inDays;
        events.add((
          id: '${exam.id}-${sub.id}',
          examTitle: exam.title,
          examColorHex: exam.colorHex,
          stageName: '[${sub.period}교시] ${sub.subjectName}',
          stageType: ExamStageType.writtenTest,
          date: sub.examDate,
          endDate: null,
          testTime: sub.startTime != null ? '${sub.startTime} ~ ${sub.endTime ?? ''}' : null,
          location: sub.classroom,
          daysRemaining: diff,
          isCompleted: sub.isCompleted,
          isEnded: sub.isEnded(),
        ));
      }
    }

    if (events.isEmpty) return const SizedBox.shrink();

    // 동일 (정리된 타이틀 + 날짜) 중복 제거
    final seenEventKeys = <String>{};
    final dedupedEvents = events.where((ev) {
      final cleanTitle =
          ExamTitleFormatter.formatStageTitle(ev.examTitle, ev.stageName);
      final key =
          '${cleanTitle.toLowerCase()}|${ev.date.year}-${ev.date.month}-${ev.date.day}';
      return seenEventKeys.add(key);
    }).toList();

    // 다가오는 일정 vs 지난/완료 일정 분리
    final upcomingEvents = dedupedEvents
        .where((e) => e.daysRemaining >= 0 && !e.isCompleted)
        .toList()
      ..sort((a, b) => a.daysRemaining.compareTo(b.daysRemaining));
    final pastEvents = dedupedEvents
        .where((e) => e.daysRemaining < 0 || e.isCompleted)
        .toList()
      ..sort((a, b) => b.daysRemaining.compareTo(a.daysRemaining));

    // 임박순 기본 노출: 60일 이내 임박 일정 상위 3~4개만 기본 노출,
    // D-61 / D-100+ 먼 미래 일정 및 초과분은 [+ 먼 일정 N개 더보기] 아코디언으로 접음
    final imminentCandidates =
        upcomingEvents.where((e) => e.daysRemaining <= 60).toList();
    final defaultUpcoming = imminentCandidates.isNotEmpty
        ? imminentCandidates.take(4).toList()
        : upcomingEvents.take(3).toList();
    final defaultIds = defaultUpcoming.map((e) => e.id).toSet();
    final farEvents =
        upcomingEvents.where((e) => !defaultIds.contains(e.id)).toList();

    final visibleUpcoming =
        _showAllTimelineEvents ? upcomingEvents : defaultUpcoming;

    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(15),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '다가오는 시험 일정',
                      style: AppTypography.body.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.protoHeading,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs + 2),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: _themeTokens.borderAndBadgeColor,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${upcomingEvents.length}건',
                        style: AppTypography.micro.copyWith(
                          fontWeight: FontWeight.w700,
                          color: _themeTokens.accentTextColor,
                        ),
                      ),
                    ),
                  ],
                ),
                if (pastEvents.isNotEmpty)
                  InkWell(
                    onTap: () => setState(() => _showPastTimelineEvents = !_showPastTimelineEvents),
                    borderRadius: BorderRadius.circular(6),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Text(
                        _showPastTimelineEvents
                            ? '지난 일정 숨기기'
                            : '지난 일정 보기 (${pastEvents.length})',
                        style: AppTypography.label.copyWith(
                          fontSize: 11,
                          color: AppColors.protoSubtitle,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (visibleUpcoming.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '예정된 시험 일정이 없습니다.',
                style: TextStyle(fontSize: 12, color: AppColors.protoSubtitle),
              ),
            )
          else
            ...visibleUpcoming.map((ev) {
              final isReg = ev.stageType == ExamStageType.application;
              final isExamDay = ev.stageType?.isExamDay ?? false;
              final badgeBg = isReg
                  ? _themeTokens.subTones.statusWarning.background
                  : (isExamDay
                      ? _themeTokens.borderAndBadgeColor
                      : const Color(0xFFF3F4F6));
              final badgeFg = isReg
                  ? _themeTokens.subTones.statusWarning.foreground
                  : (isExamDay
                      ? _themeTokens.accentTextColor
                      : const Color(0xFF4B5563));
              final dDayLabel = ev.daysRemaining == 0 ? 'D-Day' : 'D-${ev.daysRemaining}';

              final mainTitle = ExamTitleFormatter.formatStageTitle(
                ev.examTitle,
                ev.stageName,
              );
              final subTitle = ExamTitleFormatter.formatStageSubtitle(
                examTitle: ev.examTitle,
                date: ev.date,
                endDate: ev.endDate,
                testTime: ev.testTime,
              );

              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7.5),
                decoration: BoxDecoration(
                  color: AppColors.cleanCanvasBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        ev.stageType?.shortLabel ?? '일정',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: badgeFg,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            mainTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.protoHeading,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            subTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.protoSubtitle,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      dDayLabel,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: badgeFg,
                      ),
                    ),
                  ],
                ),
              );
            }),
          if (farEvents.isNotEmpty)
            InkWell(
              onTap: () => setState(() => _showAllTimelineEvents = !_showAllTimelineEvents),
              borderRadius: BorderRadius.circular(9),
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.only(top: 2),
                padding: const EdgeInsets.symmetric(vertical: 7),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.cleanCanvasBg,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _showAllTimelineEvents
                          ? '먼 일정 접기'
                          : '+ 먼 일정 ${farEvents.length}개 더보기',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _themeTokens.accentTextColor,
                      ),
                    ),
                    const SizedBox(width: 3),
                    Icon(
                      _showAllTimelineEvents
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 15,
                      color: _themeTokens.accentTextColor,
                    ),
                  ],
                ),
              ),
            ),
          if (_showPastTimelineEvents && pastEvents.isNotEmpty) ...[
            const SizedBox(height: 6),
            const Divider(height: 1, color: Color(0xFFF3F4F6)),
            const SizedBox(height: 6),
            ...pastEvents.map((ev) {
              final dateStr =
                  '${ev.date.month.toString().padLeft(2, '0')}.${ev.date.day.toString().padLeft(2, '0')}';
              final mainTitle = ExamTitleFormatter.formatStageTitle(
                ev.examTitle,
                ev.stageName,
              );
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle_rounded, size: 13, color: Color(0xFFCBD5E1)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        mainTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Color(0xFF9CA3AF),
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      dateStr,
                      style: const TextStyle(fontSize: 10.5, color: Color(0xFF9CA3AF)),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
