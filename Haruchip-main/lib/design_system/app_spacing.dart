import 'package:flutter/material.dart';

/// 하루칩 공용 컴팩트 4dp 그리드 여백 토큰.
///
/// 과도한 24dp 남발을 피하고, 하루칩 고유의 오밀조밀하고 담백한 밀도를
/// 앱 전역에서 일관되게 유지하기 위한 기준 값이다.
class AppSpacing {
  AppSpacing._();

  /// 4dp — 라벨과 입력칸 사이, 아주 밀접한 보조 텍스트 간격
  static const double xs = 4.0;

  /// 8dp — 같은 묶음 내부 요소 간격, 나란히 붙은 버튼 사이 최소 간격
  static const double sm = 8.0;

  /// 12dp — 컴팩트 카드 내부 패딩, 일반 카드 간 간격
  static const double md = 12.0;

  /// 16dp — 화면 좌우 외곽 여백(수직 시작선 기준), 일반 섹션 간 간격
  static const double lg = 16.0;

  /// 20dp — 큰 카테고리/섹션 전환 시에만 제한적으로 사용
  static const double xl = 20.0;

  /// Material Design 최소 터치 영역 (48x48dp)
  static const double minTouchTarget = 48.0;

  // --- 의미 기반 단축 별칭 ---
  static const double screenHorizontal = lg;
  static const double cardPadding = md;
  static const double cardGap = md;
  static const double sectionGap = lg;
  static const double majorSectionGap = xl;
  static const double buttonGap = sm;
  static const double labelFieldGap = xs;

  // --- 자주 쓰는 EdgeInsets 프리셋 ---
  static const EdgeInsets screenHorizontalPadding = EdgeInsets.symmetric(
    horizontal: lg,
  );

  static const EdgeInsets compactCardPadding = EdgeInsets.all(md);

  static const EdgeInsets sectionCardPadding = EdgeInsets.all(lg);

  static const EdgeInsets sheetPadding = EdgeInsets.fromLTRB(lg, md, lg, xl);
}
