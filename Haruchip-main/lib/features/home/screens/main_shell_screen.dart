import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/app_spacing.dart';
import '../../../design_system/app_touch_target.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';
import '../../../design_system/typography.dart';
import '../../auth/providers/auth_provider.dart';
import '../../friends/widgets/friend_request_watcher.dart';
import '../../onboarding/screens/nickname_setup_screen.dart';
import '../../calendar/providers/calendar_display_settings_provider.dart';
import '../../calendar/screens/calendar_screen.dart';
import '../../calendar/screens/schedule_room_list_screen.dart';
import '../../calendar/widgets/calendar_display_settings_sheet.dart';
import '../../settings/screens/profile_settings_screen.dart';
import '../providers/dashboard_filter_provider.dart';
import '../providers/main_tab_provider.dart';
import '../widgets/add_category_dashboard_modal.dart';
import '../widgets/dashboard_category_filter_sheet.dart';
import '../widgets/notification_center_modal.dart';
import 'dashboard_screen.dart';

/// 메인 셸 — 홈/대시보드(칩 데이), 캘린더, 모임, 프로필 & 설정 4대 코어 탭을 제공하는 메인 네비게이션 셸.
class MainShellScreen extends ConsumerWidget {
  const MainShellScreen({super.key});

  static const List<_TabSpec> _tabs = [
    _TabSpec(
      icon: Icons.grid_view_rounded,
      activeIcon: Icons.grid_view_rounded,
      label: '칩 데이',
    ),
    _TabSpec(
      icon: Icons.calendar_month_rounded,
      activeIcon: Icons.calendar_month_rounded,
      label: '칩 캘린더',
    ),
    _TabSpec(
      icon: Icons.people_alt_rounded,
      activeIcon: Icons.people_alt_rounded,
      label: '칩 모임',
    ),
    _TabSpec(
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
      label: '프로필 & 설정',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 저장된 로그인으로 바로 들어온 경우에도 닉네임을 먼저 정하게 한다
    if (ref.watch(currentUserProvider)?.nicknameConfirmed == false) {
      return const NicknameSetupScreen();
    }

    final tabIndex = ref.watch(mainTabIndexProvider);

    final isCalendarTab = tabIndex == 1;

    return FriendRequestWatcher(
      child: Scaffold(
        backgroundColor:
            isCalendarTab ? AppColors.cleanWhiteBg : AppColors.protoBackground,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isCalendarTab ? double.infinity : 480,
              ),
              child: Column(
                children: [
                  // [+ 새 카테고리 추가] + [카테고리 필터 📅] + [알림 센터 🔔]은 1번째 탭(칩 데이)에만 단독 노출
                  if (tabIndex == 0)
                    _TopAppBar(
                      hasActiveFilter:
                          ref.watch(dashboardCategoryFilterProvider).isNotEmpty,
                      onAddCategoryTap: () =>
                          showAddCategoryDashboardModal(context),
                      onFilterTap: () =>
                          showDashboardCategoryFilterSheet(context),
                      onNotificationTap: () =>
                          showNotificationCenterModal(context),
                    ),
                  Expanded(
                    child: IndexedStack(
                      index: tabIndex,
                      children: const [
                        DashboardScreen(),
                        CalendarScreen(),
                        ScheduleRoomListScreen(),
                        ProfileSettingsScreen(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: _BottomNavBar(
          selectedIndex: tabIndex,
          tabs: _tabs,
          onSelect: (index) {
            ref.read(mainTabIndexProvider.notifier).select(index);
            if (index == 1) {
              final calSettings = ref.read(calendarDisplaySettingsProvider);
              if (!calSettings.hasSeenOnboarding) {
                ref
                    .read(calendarDisplaySettingsProvider.notifier)
                    .markOnboardingSeen();
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (context.mounted) {
                    showCalendarDisplaySettingsSheet(context,
                        isOnboarding: true);
                  }
                });
              }
            }
          },
        ),
      ),
    );
  }
}

class _TabSpec {
  const _TabSpec({
    required this.icon,
    this.activeIcon,
    required this.label,
  });

  final IconData icon;
  final IconData? activeIcon;
  final String label;
}

class _TopAppBar extends StatelessWidget {
  const _TopAppBar({
    required this.hasActiveFilter,
    required this.onAddCategoryTap,
    required this.onFilterTap,
    required this.onNotificationTap,
  });

  final bool hasActiveFilter;
  final VoidCallback onAddCategoryTap;
  final VoidCallback onFilterTap;
  final VoidCallback onNotificationTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      // 48dp 투명 터치 영역의 좌우 패딩(6dp)을 보정해 시각적 외곽선을 16dp 그리드에 정확히 정렬
      padding: const EdgeInsets.fromLTRB(
        AppLayoutTokens.screenHorizontalMargin,
        AppSpacing.xs,
        AppLayoutTokens.screenHorizontalMargin - 6,
        0,
      ),
      decoration: const BoxDecoration(
        color: AppColors.protoBackground,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          // 새 카테고리 추가 미니멀 [+] 아이콘 (48x48dp 투명 터치 영역 확보)
          AppTouchTarget(
            key: const Key('dashboard_add_category_button'),
            tooltip: '새 카테고리 추가',
            semanticLabel: '새 카테고리 추가',
            onTap: onAddCategoryTap,
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: AppLayoutTokens.luxuryCardShadow,
              ),
              child: const Icon(
                Icons.add_rounded,
                size: 19,
                color: Color(0xFF1F2937),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          // 카테고리 필터 아이콘 (48x48dp 투명 터치 영역 확보)
          AppTouchTarget(
            key: const Key('dashboard_category_filter_button'),
            tooltip: '카테고리 필터',
            semanticLabel: '카테고리 필터',
            onTap: onFilterTap,
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: AppLayoutTokens.luxuryCardShadow,
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 19,
                    color: Color(0xFF1F2937),
                  ),
                  if (hasActiveFilter)
                    Positioned(
                      top: -2,
                      right: -2,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFF4B63),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          _IconButtonBadge(
            icon: Icons.notifications_rounded,
            onTap: onNotificationTap,
          ),
        ],
      ),
    );
  }
}

/// 알림 버튼 전용 — 우측 상단 점(뱃지) 포함 (48x48dp 투명 터치 영역 확보)
class _IconButtonBadge extends StatelessWidget {
  const _IconButtonBadge({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AppTouchTarget(
      tooltip: '알림 센터',
      semanticLabel: '알림 센터',
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.chipYellowBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Icon(icon, size: 20, color: AppColors.chipYellowText),
            Positioned(
              top: -1,
              right: -1,
              child: Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  color: AppColors.chipGoldOutline,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomNavBar extends StatelessWidget {
  const _BottomNavBar({
    required this.selectedIndex,
    required this.tabs,
    required this.onSelect,
  });

  final int selectedIndex;
  final List<_TabSpec> tabs;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('main_bottom_nav_bar'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xs + 2,
      ),
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        border: AppLayoutTokens.navBarTopDivider,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 8,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          // 탭 칸을 균등 분할 — 큰 글씨·좁은 폰에서도 탭 이름이 넘치지 않게.
          children: [
            for (var i = 0; i < tabs.length; i++)
              Expanded(
                child: _NavBarButton(
                  tab: tabs[i],
                  selected: i == selectedIndex,
                  onTap: () => onSelect(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavBarButton extends StatelessWidget {
  const _NavBarButton({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final _TabSpec tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.chipYellowText : AppColors.protoSubtitle;
    final displayIcon = selected ? (tab.activeIcon ?? tab.icon) : tab.icon;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSpacing.minTouchTarget,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            vertical: 2,
            horizontal: AppSpacing.xs,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: selected ? AppColors.chipYellowBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Icon(displayIcon, size: 22, color: color),
              ),
              const SizedBox(height: 3),
              Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.micro.copyWith(
                  fontSize: 11,
                  color: color,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
