import 'package:flutter/material.dart';

import 'home_widget_settings_screen.dart';

/// 모바일 OS 표준 위젯 규격(`1×1`, `2×1`, `2×2`, `4×1`, `4×2`) 실데이터 실시간 시뮬레이터 & 꾸미기 화면.
///
/// 기존 고정 더미 UI(`커플 위젯`, `D+79일`, `다음 1000일 기념일까지`)를 완전히 제거하고,
/// 사용자가 실제 등록한 카테고리(`category_id`)·D-Day·일정·테마 색상·배경 사진을
/// [HomeWidgetSettingsScreen]의 실데이터 폰 배경 프레임 위에서 실시간 미리보기 및 적용할 수 있다.
class WidgetSimulatorScreen extends StatelessWidget {
  const WidgetSimulatorScreen({
    super.key,
    this.initialSizeKey,
    this.targetAppWidgetId,
  });

  final String? initialSizeKey;
  final int? targetAppWidgetId;

  @override
  Widget build(BuildContext context) {
    return HomeWidgetSettingsScreen(
      screenTitle: '모바일 위젯 시뮬레이터',
      initialSizeKey: initialSizeKey,
      targetAppWidgetId: targetAppWidgetId,
    );
  }
}
