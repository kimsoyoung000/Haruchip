import 'package:flutter/material.dart';

import 'app_spacing.dart';

/// 하루칩 전역 레이아웃 & 럭셔리 화이트 디자인 토큰.
///
/// 모든 메인 대시보드, 캘린더, 모임, 상세 화면이 동일한 좌우 시작선(16dp),
/// 컴팩트 카드 간격(12dp), 카드 내부 패딩(12dp), 플랫 섀도우를 공유하도록 표준화한다.
class AppLayoutTokens {
  AppLayoutTokens._();

  /// 전 화면 표준 좌우 여백 (16dp — [AppSpacing.lg], 일관된 수직 시작선)
  static const double screenHorizontalMargin = AppSpacing.lg;

  /// 카드와 카드 사이 표준 상하 간격 (12dp — [AppSpacing.md])
  static const double cardVerticalGap = AppSpacing.md;

  /// 카드 내부 표준 패딩 (12dp — [AppSpacing.md])
  static const EdgeInsets cardInternalPadding = AppSpacing.compactCardPadding;

  /// 카테고리 상세 화면 표준 스크롤 뷰 패딩
  static const EdgeInsets detailScreenPadding = EdgeInsets.fromLTRB(
    screenHorizontalMargin,
    AppSpacing.sm,
    screenHorizontalMargin,
    AppSpacing.xl,
  );

  /// 메인 대시보드 표준 스크롤 뷰 패딩
  static const EdgeInsets dashboardScreenPadding = EdgeInsets.fromLTRB(
    screenHorizontalMargin,
    AppSpacing.sm,
    screenHorizontalMargin,
    AppSpacing.xl,
  );

  /// 일반 리스트/설정 화면 표준 스크롤 뷰 패딩
  static const EdgeInsets listScreenPadding = EdgeInsets.fromLTRB(
    screenHorizontalMargin,
    AppSpacing.md,
    screenHorizontalMargin,
    AppSpacing.xl,
  );

  /// 무테두리 카테고리 카드용 초미세 소프트 섀도우 (배경 #F8F9FA 위 입체감)
  static const List<BoxShadow> luxuryCardShadow = [
    BoxShadow(
      color: Color(0x08000000),
      blurRadius: 10,
      offset: Offset(0, 3),
    ),
  ];

  /// 하단 네비게이션바 상단 초경량 디바이더 라인
  static const Border navBarTopDivider = Border(
    top: BorderSide(color: Color(0xFFF0F0F2), width: 0.8),
  );
}
