import 'package:flutter/material.dart';

import 'colors.dart';

/// 하루칩 공용 모바일 컴팩트 타이포그래피 계층 토큰.
///
/// 화면 코드에서 TextStyle 직접 생성을 줄이고, 아래 6단계 컴팩트 스케일을
/// 기준으로 일관된 위계와 줄높이를 유지한다.
///
/// - [screenTitle]: 20sp / 줄높이 28 / 자간 -0.02em (-0.4px) / Medium~SemiBold
/// - [sectionTitle]: 18sp / 줄높이 24 / 자간 -0.01em (-0.18px) / SemiBold
/// - [cardTitle]: 16sp / 줄높이 22 / 자간 0 / Medium~SemiBold
/// - [body]: 14sp / 줄높이 20 / 자간 0 / Regular
/// - [label] / [caption]: 12sp / 줄높이 16 / 자간 0~0.01em (0.06px) / Medium
/// - [micro] / [calendarTag]: 10sp / 줄높이 14 / 자간 0 / Regular~Medium
class AppTypography {
  AppTypography._();

  // TODO(design): 브랜드 폰트(예: Pretendard) 확정 시 pubspec.yaml에
  // asset으로 등록하고 여기 지정한다. 현재는 플랫폼 기본 폰트를 사용한다.
  static const String? fontFamily = null;

  // =========================================================================
  // 하루칩 모바일 컴팩트 6단계 계층 토큰 (신규 표준)
  // =========================================================================

  /// 화면 제목 — 20sp, 줄높이 28 (1.4), 자간 -0.02em (-0.4), SemiBold
  static const TextStyle screenTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    height: 28 / 20,
    letterSpacing: -0.4,
    fontWeight: FontWeight.w600,
    color: AppColors.protoHeading,
  );

  /// 화면 제목(Medium 변형) — 20sp, 줄높이 28, 자간 -0.02em
  static const TextStyle screenTitleMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    height: 28 / 20,
    letterSpacing: -0.4,
    fontWeight: FontWeight.w500,
    color: AppColors.protoHeading,
  );

  /// 섹션 제목 — 18sp, 줄높이 24 (1.333), 자간 -0.01em (-0.18), SemiBold
  static const TextStyle sectionTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    height: 24 / 18,
    letterSpacing: -0.18,
    fontWeight: FontWeight.w600,
    color: AppColors.protoHeading,
  );

  /// 카드 제목 / 강조 숫자 — 16sp, 줄높이 22 (1.375), 자간 0, SemiBold
  static const TextStyle cardTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    height: 22 / 16,
    letterSpacing: 0.0,
    fontWeight: FontWeight.w600,
    color: AppColors.protoHeading,
  );

  /// 카드 제목(Medium 변형) — 16sp, 줄높이 22, 자간 0, Medium
  static const TextStyle cardTitleMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    height: 22 / 16,
    letterSpacing: 0.0,
    fontWeight: FontWeight.w500,
    color: AppColors.protoHeading,
  );

  /// 기본 본문 — 14sp, 줄높이 20 (1.428), 자간 0, Regular
  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 20 / 14,
    letterSpacing: 0.0,
    fontWeight: FontWeight.w400,
    color: AppColors.textPrimary,
  );

  /// 보조 본문 — 14sp, 줄높이 20, 자간 0, Regular (보조 색상)
  static const TextStyle bodyMuted = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 20 / 14,
    letterSpacing: 0.0,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  /// 보조 설명 / 라벨 / 버튼·필터 텍스트 — 12sp, 줄높이 16 (1.333), 자간 0.005em (0.06), Medium
  static const TextStyle label = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    height: 16 / 12,
    letterSpacing: 0.06,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  /// 보조 캡션 ([label]과 동일 계층) — 12sp, 줄높이 16, Medium
  static const TextStyle caption = label;

  /// 캘린더 셀 태그 / 초소형 캡션 — 10sp, 줄높이 14 (1.4), 자간 0, Medium
  static const TextStyle micro = TextStyle(
    fontFamily: fontFamily,
    fontSize: 10,
    height: 14 / 10,
    letterSpacing: 0.0,
    fontWeight: FontWeight.w500,
    color: AppColors.textSecondary,
  );

  /// 캘린더 셀 태그(Regular 변형) — 10sp, 줄높이 14, 자간 0, Regular
  static const TextStyle microRegular = TextStyle(
    fontFamily: fontFamily,
    fontSize: 10,
    height: 14 / 10,
    letterSpacing: 0.0,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondary,
  );

  /// 캘린더 셀 태그 별칭 ([micro])
  static const TextStyle calendarTag = micro;

  // =========================================================================
  // 기존 코드 호환용 별칭 (컴팩트 스케일 정합)
  // =========================================================================

  /// 화면 대제목 (기존 호출부 호환 — 20sp 컴팩트 계층 기준)
  static const TextStyle heading1 = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    height: 28 / 20,
    letterSpacing: -0.4,
    fontWeight: FontWeight.w700,
    color: AppColors.textPrimary,
  );

  /// 섹션 제목 (기존 호출부 호환 — 18sp 컴팩트 계층 기준)
  static const TextStyle heading2 = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    height: 24 / 18,
    letterSpacing: -0.18,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  /// 주요 CTA 버튼 텍스트 — 14sp~16sp 컴팩트 균형 (기존 호출부 호환)
  static const TextStyle button = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 20 / 14,
    letterSpacing: 0.0,
    fontWeight: FontWeight.w600,
  );

  /// 컴팩트 카드 라벨 — 14sp, 줄높이 20, SemiBold
  static const TextStyle cardLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    height: 20 / 14,
    letterSpacing: 0.0,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );
}
