import 'package:flutter/material.dart';

import '../../design_system/app_spacing.dart';
import '../../design_system/colors.dart';
import '../../design_system/layout_tokens.dart';

/// 스켈레톤 베이스/하이라이트 중립 회색 톤 (하루칩 클린 화이트 캔버스 조화)
const Color _kSkeletonBase = Color(0xFFEAEDF1);
const Color _kSkeletonHighlight = Color(0xFFF6F7F9);

/// 화면 내 모든 스켈레톤 블록이 단일 애니메이션 컨트롤러를 공유하도록 하는 스코프.
///
/// 각 블록마다 별도 컨트롤러를 생성하지 않아 프레임 드롭과 배터리 소모를 줄이며,
/// 접근성 '애니메이션 줄이기' 설정 시 정적인 연회색 플레이스홀더로 표시된다.
class AppSkeletonShimmer extends StatefulWidget {
  const AppSkeletonShimmer({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 1250),
  });

  final Widget child;
  final Duration duration;

  @override
  State<AppSkeletonShimmer> createState() => _AppSkeletonShimmerState();
}

class _AppSkeletonShimmerState extends State<AppSkeletonShimmer>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      _controller?.stop();
      _controller?.dispose();
      _controller = null;
    } else {
      _controller ??= AnimationController(
        vsync: this,
        duration: widget.duration,
      )..repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return _SkeletonAnimationScope(
        animation: const AlwaysStoppedAnimation<double>(0.35),
        child: widget.child,
      );
    }
    final curved = CurvedAnimation(
      parent: controller,
      curve: Curves.easeInOut,
    );
    return _SkeletonAnimationScope(
      animation: curved,
      child: widget.child,
    );
  }
}

class _SkeletonAnimationScope extends InheritedWidget {
  const _SkeletonAnimationScope({
    required this.animation,
    required super.child,
  });

  final Animation<double> animation;

  static Animation<double>? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<_SkeletonAnimationScope>()
        ?.animation;
  }

  @override
  bool updateShouldNotify(_SkeletonAnimationScope oldWidget) =>
      animation != oldWidget.animation;
}

/// 기본 둥근 사각형 스켈레톤 블록.
class AppSkeletonBox extends StatelessWidget {
  const AppSkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 8.0,
    this.baseColor = _kSkeletonBase,
    this.highlightColor = _kSkeletonHighlight,
  });

  final double? width;
  final double height;
  final double borderRadius;
  final Color baseColor;
  final Color highlightColor;

  @override
  Widget build(BuildContext context) {
    final animation = _SkeletonAnimationScope.maybeOf(context);
    if (animation == null) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: baseColor,
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      );
    }
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final color = Color.lerp(baseColor, highlightColor, animation.value)!;
        return Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(borderRadius),
          ),
        );
      },
    );
  }
}

/// 원형 아바타/아이콘 스켈레톤 블록.
class AppSkeletonCircle extends StatelessWidget {
  const AppSkeletonCircle({
    super.key,
    required this.size,
    this.baseColor = _kSkeletonBase,
    this.highlightColor = _kSkeletonHighlight,
  });

  final double size;
  final Color baseColor;
  final Color highlightColor;

  @override
  Widget build(BuildContext context) {
    return AppSkeletonBox(
      width: size,
      height: size,
      borderRadius: size / 2,
      baseColor: baseColor,
      highlightColor: highlightColor,
    );
  }
}

/// 텍스트 1줄 스켈레톤 플레이스홀더.
class AppSkeletonLine extends StatelessWidget {
  const AppSkeletonLine({
    super.key,
    this.width,
    this.height = 14.0,
    this.borderRadius = 6.0,
  });

  final double? width;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return AppSkeletonBox(
      width: width,
      height: height,
      borderRadius: borderRadius,
    );
  }
}

/// 대시보드(칩 데이)용 스켈레톤 화면 — 2열 그리드 또는 와이드 리스트 카드 구조 재현.
class DashboardSkeleton extends StatelessWidget {
  const DashboardSkeleton({
    super.key,
    this.isGrid = true,
    this.itemCount = 4,
  });

  final bool isGrid;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return AppSkeletonShimmer(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: AppLayoutTokens.dashboardScreenPadding,
        child: isGrid
            ? GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: AppLayoutTokens.cardVerticalGap,
                  crossAxisSpacing: AppLayoutTokens.cardVerticalGap,
                  mainAxisExtent: 152,
                ),
                itemCount: itemCount,
                itemBuilder: (_, __) => const _DashboardSkeletonCard(),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < itemCount; i++) ...[
                    const _DashboardSkeletonCard(isWide: true),
                    if (i < itemCount - 1)
                      const SizedBox(height: AppLayoutTokens.cardVerticalGap),
                  ],
                ],
              ),
      ),
    );
  }
}

class _DashboardSkeletonCard extends StatelessWidget {
  const _DashboardSkeletonCard({this.isWide = false});

  final bool isWide;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: AppLayoutTokens.cardInternalPadding,
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE5E8EB)),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const AppSkeletonCircle(size: 26),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: AppSkeletonLine(
                  width: isWide ? 110 : 72,
                  height: 15,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const AppSkeletonLine(width: double.infinity, height: 12),
          const SizedBox(height: AppSpacing.sm),
          AppSkeletonLine(width: isWide ? 180 : 96, height: 12),
          if (!isWide) const Spacer() else const SizedBox(height: AppSpacing.md),
          const AppSkeletonBox(width: 64, height: 20, borderRadius: 999),
        ],
      ),
    );
  }
}

/// 칩 캘린더용 스켈레톤 화면 — 상단 월 헤더 + 요일 바 + 5주 그리드 + 하단 일정 줄.
class CalendarSkeleton extends StatelessWidget {
  const CalendarSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return AppSkeletonShimmer(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 상단 월 숫자 + 뷰 모드 세그먼트 + 액션 아이콘 자리
            const Row(
              children: [
                AppSkeletonBox(width: 72, height: 28, borderRadius: 8),
                Spacer(),
                AppSkeletonBox(width: 112, height: 28, borderRadius: 8),
                SizedBox(width: AppSpacing.sm),
                AppSkeletonCircle(size: 28),
                SizedBox(width: AppSpacing.sm),
                AppSkeletonCircle(size: 28),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            // 요일 헤더 7칸
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  const Expanded(
                    child: Center(
                      child: AppSkeletonLine(width: 18, height: 11),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            // 5주 캘린더 그리드
            Expanded(
              child: Column(
                children: [
                  for (var week = 0; week < 5; week++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            for (var day = 0; day < 7; day++)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const AppSkeletonLine(
                                        width: 16,
                                        height: 11,
                                      ),
                                      const SizedBox(height: AppSpacing.xs),
                                      if ((week + day) % 3 == 0)
                                        const AppSkeletonBox(
                                          width: double.infinity,
                                          height: 11,
                                          borderRadius: 4,
                                        ),
                                    ],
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
            const SizedBox(height: AppSpacing.sm),
            // 하단 선택일 헤더 + 일정 바 1개
            const Row(
              children: [
                AppSkeletonBox(width: 82, height: 24, borderRadius: 999),
                SizedBox(width: AppSpacing.sm),
                AppSkeletonLine(width: 132, height: 16),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            const AppSkeletonBox(
              width: double.infinity,
              height: 44,
              borderRadius: 10,
            ),
          ],
        ),
      ),
    );
  }
}

/// 칩 모임 목록용 스켈레톤 카드 리스트 (헤더/CTA 아래 카드 영역).
class RoomListSkeleton extends StatelessWidget {
  const RoomListSkeleton({
    super.key,
    this.itemCount = 3,
  });

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return AppSkeletonShimmer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < itemCount; i++) ...[
            Container(
              padding: AppLayoutTokens.cardInternalPadding,
              decoration: BoxDecoration(
                color: AppColors.cleanWhiteBg,
                borderRadius: BorderRadius.circular(16),
                boxShadow: AppLayoutTokens.luxuryCardShadow,
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      AppSkeletonBox(width: 48, height: 20, borderRadius: 6),
                      AppSkeletonBox(width: 68, height: 20, borderRadius: 999),
                    ],
                  ),
                  SizedBox(height: AppSpacing.sm),
                  AppSkeletonLine(width: 148, height: 16),
                  SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      AppSkeletonBox(width: 64, height: 22, borderRadius: 8),
                      SizedBox(width: AppSpacing.xs),
                      AppSkeletonBox(width: 64, height: 22, borderRadius: 8),
                      SizedBox(width: AppSpacing.xs),
                      AppSkeletonBox(width: 56, height: 22, borderRadius: 8),
                    ],
                  ),
                  SizedBox(height: AppSpacing.sm),
                  AppSkeletonBox(
                    width: double.infinity,
                    height: 36,
                    borderRadius: 10,
                  ),
                ],
              ),
            ),
            if (i < itemCount - 1) const SizedBox(height: AppSpacing.md),
          ],
        ],
      ),
    );
  }
}

/// 모임 상세 화면(캘린더/일정 조율/공지/정산 탭)용 스켈레톤.
class RoomDetailSkeleton extends StatelessWidget {
  const RoomDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return AppSkeletonShimmer(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: AppLayoutTokens.detailScreenPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: AppLayoutTokens.cardInternalPadding,
              decoration: BoxDecoration(
                color: AppColors.cleanWhiteBg,
                borderRadius: BorderRadius.circular(16),
                boxShadow: AppLayoutTokens.luxuryCardShadow,
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      AppSkeletonLine(width: 96, height: 18),
                      AppSkeletonBox(width: 72, height: 24, borderRadius: 8),
                    ],
                  ),
                  SizedBox(height: AppSpacing.md),
                  AppSkeletonBox(
                    width: double.infinity,
                    height: 180,
                    borderRadius: 12,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const AppSkeletonLine(width: 120, height: 16),
            const SizedBox(height: AppSpacing.sm),
            for (var i = 0; i < 3; i++) ...[
              Container(
                padding: AppLayoutTokens.cardInternalPadding,
                decoration: BoxDecoration(
                  color: AppColors.cleanWhiteBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(
                  children: [
                    AppSkeletonCircle(size: 32),
                    SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppSkeletonLine(width: 140, height: 14),
                          SizedBox(height: AppSpacing.xs),
                          AppSkeletonLine(width: 90, height: 11),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (i < 2) const SizedBox(height: AppSpacing.sm),
            ],
          ],
        ),
      ),
    );
  }
}

/// 정산 화면용 스켈레톤 — 총 지출 요약 카드 + 차수 카드 + 정산 내역 줄.
class SettlementSkeleton extends StatelessWidget {
  const SettlementSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return AppSkeletonShimmer(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: AppLayoutTokens.detailScreenPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: AppColors.cleanWhiteBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      AppSkeletonLine(width: 88, height: 13),
                      AppSkeletonBox(width: 64, height: 22, borderRadius: 8),
                    ],
                  ),
                  SizedBox(height: AppSpacing.sm),
                  AppSkeletonLine(width: 160, height: 26),
                  SizedBox(height: AppSpacing.md),
                  Divider(height: 1, color: AppColors.border),
                  SizedBox(height: AppSpacing.md),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      AppSkeletonLine(width: 100, height: 13),
                      AppSkeletonLine(width: 72, height: 13),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const AppSkeletonLine(width: 108, height: 16),
            const SizedBox(height: AppSpacing.sm),
            for (var i = 0; i < 2; i++) ...[
              Container(
                padding: AppLayoutTokens.cardInternalPadding,
                decoration: BoxDecoration(
                  color: AppColors.cleanWhiteBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        AppSkeletonLine(width: 120, height: 15),
                        AppSkeletonLine(width: 74, height: 15),
                      ],
                    ),
                    SizedBox(height: AppSpacing.sm),
                    AppSkeletonLine(width: 180, height: 12),
                  ],
                ),
              ),
              if (i == 0) const SizedBox(height: AppSpacing.md),
            ],
          ],
        ),
      ),
    );
  }
}

/// 카테고리 상세 화면용 스켈레톤 — 상단 히어로 요약 카드 + 섹션 헤더 + 일정 리스트 줄.
class DetailPageSkeleton extends StatelessWidget {
  const DetailPageSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return AppSkeletonShimmer(
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: AppLayoutTokens.detailScreenPadding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: AppColors.cleanWhiteBg,
                borderRadius: BorderRadius.circular(20),
                boxShadow: AppLayoutTokens.luxuryCardShadow,
              ),
              child: const Row(
                children: [
                  AppSkeletonCircle(size: 56),
                  SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppSkeletonLine(width: 120, height: 18),
                        SizedBox(height: AppSpacing.sm),
                        AppSkeletonLine(width: 84, height: 13),
                        SizedBox(height: AppSpacing.sm),
                        AppSkeletonBox(width: 96, height: 22, borderRadius: 999),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const AppSkeletonLine(width: 112, height: 16),
            const SizedBox(height: AppSpacing.sm),
            for (var i = 0; i < 4; i++) ...[
              Container(
                padding: AppLayoutTokens.cardInternalPadding,
                decoration: BoxDecoration(
                  color: AppColors.cleanWhiteBg,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: AppLayoutTokens.luxuryCardShadow,
                ),
                child: const Row(
                  children: [
                    AppSkeletonCircle(size: 32),
                    SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppSkeletonLine(width: 136, height: 14),
                          SizedBox(height: AppSpacing.xs),
                          AppSkeletonLine(width: 84, height: 11),
                        ],
                      ),
                    ),
                    AppSkeletonBox(width: 48, height: 22, borderRadius: 999),
                  ],
                ),
              ),
              if (i < 3) const SizedBox(height: AppSpacing.sm),
            ],
          ],
        ),
      ),
    );
  }
}

/// 친구 검색 / 유저 초대 바텀시트용 리스트 스켈레톤.
class FriendSearchListSkeleton extends StatelessWidget {
  const FriendSearchListSkeleton({
    super.key,
    this.itemCount = 3,
  });

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return AppSkeletonShimmer(
      child: Column(
        children: [
          for (var i = 0; i < itemCount; i++) ...[
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm + 2,
              ),
              decoration: BoxDecoration(
                color: AppColors.cleanCanvasBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  AppSkeletonCircle(size: 36),
                  SizedBox(width: AppSpacing.sm + 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppSkeletonLine(width: 108, height: 14),
                        SizedBox(height: AppSpacing.xs),
                        AppSkeletonLine(width: 64, height: 11),
                      ],
                    ),
                  ),
                  AppSkeletonBox(width: 72, height: 30, borderRadius: 10),
                ],
              ),
            ),
            if (i < itemCount - 1) const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}
