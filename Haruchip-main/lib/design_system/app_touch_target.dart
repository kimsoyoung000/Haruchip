import 'package:flutter/material.dart';

import 'app_spacing.dart';

/// Material Design 최소 터치 영역(48x48dp)을 보이지 않는 히트 박스로 보장하는 래퍼.
///
/// 보이는 아이콘·배지·버튼 UI는 하루칩 특유의 작고 단정한 크기를 그대로 유지하고,
/// 주변의 투명 히트 영역만 최소 `48x48dp`로 확장하여 오터치를 줄인다.
class AppTouchTarget extends StatelessWidget {
  const AppTouchTarget({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.tooltip,
    this.semanticLabel,
    this.borderRadius,
    this.minWidth = AppSpacing.minTouchTarget,
    this.minHeight = AppSpacing.minTouchTarget,
    this.alignment = Alignment.center,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final String? tooltip;
  final String? semanticLabel;
  final BorderRadius? borderRadius;
  final double minWidth;
  final double minHeight;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    Widget content = ConstrainedBox(
      constraints: BoxConstraints(
        minWidth: minWidth,
        minHeight: minHeight,
      ),
      child: Align(
        alignment: alignment,
        widthFactor: 1.0,
        heightFactor: 1.0,
        child: child,
      ),
    );

    if (onTap != null || onLongPress != null) {
      content = Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: borderRadius ?? BorderRadius.circular(12),
          child: content,
        ),
      );
    }

    if (tooltip != null && tooltip!.isNotEmpty) {
      content = Tooltip(message: tooltip!, child: content);
    }

    if (semanticLabel != null && semanticLabel!.isNotEmpty) {
      content = Semantics(
        button: onTap != null || onLongPress != null,
        label: semanticLabel,
        child: content,
      );
    }

    return content;
  }
}
