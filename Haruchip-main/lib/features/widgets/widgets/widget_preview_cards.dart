import 'package:flutter/material.dart';

import '../../../core/icons/haruchip_icon_registry.dart';
import '../../../core/icons/haruchip_icon_viewer.dart';
import '../../../core/models/widget_config_model.dart';
import '../../../core/utils/safe_image_widget.dart';
import '../../../design_system/app_spacing.dart';
import '../logic/home_widget_data.dart';

/// 위젯 미리보기 공용 색상/배경 계산기
class WidgetPreviewPalette {
  const WidgetPreviewPalette({
    required this.bgColor,
    required this.fallbackBgColor,
    required this.borderColor,
    required this.textColor,
    required this.mutedColor,
    required this.accentColor,
    required this.chipBgColor,
    required this.isGlass,
    required this.isTranslucent,
    required this.isDark,
    required this.onPhoto,
    required this.photoProvider,
    required this.photoScrimAlpha,
    required this.isLightPhotoOverlay,
  });

  final Color bgColor;
  final Color fallbackBgColor;
  final Color borderColor;
  final Color textColor;
  final Color mutedColor;
  final Color accentColor;
  final Color chipBgColor;
  final bool isGlass;
  final bool isTranslucent;
  final bool isDark;
  final bool onPhoto;
  final ImageProvider<Object>? photoProvider;
  final double photoScrimAlpha;
  final bool isLightPhotoOverlay;

  static Color parseHex(String hex, Color fallback) {
    try {
      final cleaned = hex.trim().replaceFirst('#', '');
      if (cleaned.length == 8) {
        return Color(int.parse(cleaned, radix: 16));
      }
      if (cleaned.length == 6) {
        return Color(int.parse('FF$cleaned', radix: 16));
      }
    } catch (_) {}
    return fallback;
  }

  static ImageProvider<Object>? _resolvePhotoProvider(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final trimmed = raw.trim();
    if (trimmed.startsWith(HaruChipIconRegistry.filePrefix)) {
      final file = HaruChipIconSandbox.resolveSafeSandboxFileSync(trimmed);
      return file != null ? FileImage(file) : null;
    }
    return resolveSafeImageProvider(trimmed);
  }

  factory WidgetPreviewPalette.resolve({
    required WidgetStyleConfig style,
    required String? photoKey,
    String? itemAccentHex,
  }) {
    final ImageProvider<Object>? photo = switch (style.themePreset) {
      WidgetThemePresetKeys.photo =>
        _resolvePhotoProvider(photoKey ?? style.backgroundImagePath),
      WidgetThemePresetKeys.categoryPhoto =>
        _resolvePhotoProvider(style.categoryBackgroundPhotoPath),
      _ => null,
    };
    final onPhoto = photo != null;
    final isLightOverlay = style.isLightPhotoOverlay;
    final isGlass = !onPhoto && style.themePreset == WidgetThemePresetKeys.glass;
    final isBlack = !onPhoto && style.themePreset == WidgetThemePresetKeys.black;
    final isCustomSolid =
        !onPhoto && style.themePreset == WidgetThemePresetKeys.customColor;
    final isCategoryBg = !onPhoto &&
        (style.themePreset == WidgetThemePresetKeys.categoryColor ||
            style.themePreset == WidgetThemePresetKeys.categoryPhoto ||
            (style.themePreset == WidgetThemePresetKeys.photo &&
                style.categoryBackgroundColorHex != null));
    final alpha = style.opacity.clamp(0.0, 1.0);
    final isTranslucent = !onPhoto && (isGlass || alpha < 0.99);

    final fallbackBgColor = style.categoryBackgroundColorHex != null
        ? parseHex(style.effectiveCategoryColorHex, Colors.white)
        : Colors.white;

    final Color bgColor;
    if (onPhoto) {
      bgColor = isLightOverlay ? Colors.white : const Color(0xFF181A20);
    } else if (isGlass) {
      bgColor = Colors.white.withValues(alpha: alpha);
    } else if (isBlack) {
      bgColor = const Color(0xFF181A20).withValues(alpha: alpha);
    } else if (isCustomSolid) {
      final base = parseHex(
        style.effectiveCustomBackgroundColorHex,
        const Color(0xFFF2F4F8),
      );
      bgColor = base.withValues(alpha: alpha);
    } else if (isCategoryBg) {
      final base =
          parseHex(style.effectiveCategoryColorHex, const Color(0xFFF7E4E6));
      bgColor = base.withValues(alpha: alpha);
    } else {
      bgColor = Colors.white.withValues(alpha: alpha);
    }

    final isDarkSurface = onPhoto
        ? !isLightOverlay
        : (isBlack
            ? true
            : (isCustomSolid
                ? (alpha < 0.35 ||
                    isDarkWidgetHexColor(
                      style.effectiveCustomBackgroundColorHex,
                    ))
                : (isCategoryBg
                    ? (alpha < 0.35 ||
                        isDarkWidgetHexColor(style.effectiveCategoryColorHex))
                    : (alpha < 0.35))));

    final Color borderColor;
    if (onPhoto) {
      borderColor = isLightOverlay
          ? Colors.black.withValues(alpha: 0.10)
          : Colors.white.withValues(alpha: 0.24);
    } else if (isGlass) {
      borderColor = Colors.white.withValues(alpha: alpha <= 0.05 ? 0.30 : 0.75);
    } else if (isBlack) {
      borderColor = const Color(0xFF2D313A);
    } else if (isCategoryBg && style.categoryBorderColorHex != null) {
      borderColor = parseHex(
        style.categoryBorderColorHex!,
        const Color(0xFFE5E8EB),
      ).withValues(alpha: alpha.clamp(0.35, 1.0));
    } else if (isCustomSolid || isCategoryBg) {
      borderColor = isDarkSurface
          ? Colors.white.withValues(alpha: 0.18)
          : Colors.black.withValues(alpha: 0.08);
    } else {
      borderColor =
          const Color(0xFFE5E8EB).withValues(alpha: alpha.clamp(0.25, 1.0));
    }

    final Color textColor;
    final Color mutedColor;
    if (style.textColorMode == WidgetTextColorModes.auto) {
      textColor = isDarkSurface ? Colors.white : const Color(0xFF191F28);
      mutedColor = isDarkSurface
          ? Colors.white.withValues(alpha: 0.82)
          : const Color(0xFF5B6472);
    } else {
      textColor = parseHex(
        style.resolvedTextColorHex(),
        isDarkSurface ? Colors.white : const Color(0xFF191F28),
      );
      mutedColor = parseHex(
        style.resolvedMutedTextColorHex(),
        isDarkSurface
            ? Colors.white.withValues(alpha: 0.80)
            : const Color(0xFF5B6472),
      );
    }

    Color accentColor;
    if (style.textColorMode == WidgetTextColorModes.accent) {
      accentColor = parseHex(style.customTextColorHex, const Color(0xFF1E293B));
    } else if (style.textColorMode == WidgetTextColorModes.white) {
      accentColor = Colors.white;
    } else if (style.textColorMode == WidgetTextColorModes.black) {
      accentColor = const Color(0xFF191F28);
    } else if (isDarkSurface) {
      accentColor = isBlack ? const Color(0xFF93C5FD) : Colors.white;
    } else if (isCategoryBg && style.categoryAccentTextColorHex != null) {
      accentColor = parseHex(
        style.categoryAccentTextColorHex!,
        const Color(0xFF1E293B),
      );
    } else {
      accentColor = parseHex(
        itemAccentHex ??
            style.categoryAccentTextColorHex ??
            style.accentColorHex,
        const Color(0xFF1E293B),
      );
    }

    final chipBg = onPhoto
        ? (isLightOverlay
            ? Colors.black.withValues(alpha: 0.07)
            : Colors.white.withValues(alpha: 0.18))
        : (isDarkSurface
            ? Colors.white.withValues(alpha: 0.12)
            : (isGlass
                ? Colors.white.withValues(alpha: 0.52)
                : Colors.black.withValues(alpha: 0.05)));

    return WidgetPreviewPalette(
      bgColor: bgColor,
      fallbackBgColor: fallbackBgColor,
      borderColor: borderColor,
      textColor: textColor,
      mutedColor: mutedColor,
      accentColor: accentColor,
      chipBgColor: chipBg,
      isGlass: isGlass,
      isTranslucent: isTranslucent,
      isDark: isDarkSurface,
      onPhoto: onPhoto,
      photoProvider: photo,
      photoScrimAlpha: style.opacity.clamp(0.0, 0.90),
      isLightPhotoOverlay: isLightOverlay,
    );
  }
}

/// 6종 위젯을 현재 스타일 프리셋과 실제 데이터로 렌더링하는 통합 라이브 미리보기 카드
class WidgetLivePreviewStage extends StatelessWidget {
  const WidgetLivePreviewStage({
    super.key,
    required this.widgetType,
    required this.pinnedItem,
    required this.calendarPayload,
    required this.snapshot,
    required this.style,
    required this.now,
  });

  final String widgetType;
  final WidgetDdayItem? pinnedItem;
  final WidgetCalendarPayload? calendarPayload;
  final HomeWidgetSnapshot snapshot;
  final WidgetStyleConfig style;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final palette = WidgetPreviewPalette.resolve(
      style: style,
      photoKey: snapshot.photoKey,
      itemAccentHex: pinnedItem?.accentColorHex,
    );

    final events = calendarPayload?.filteredEvents() ?? const [];

    Widget content;
    switch (widgetType) {
      case WidgetTypes.todaySchedule:
        content = _TodaySchedulePreview(
          now: now,
          events: events,
          palette: palette,
          style: style,
        );
        break;
      case WidgetTypes.todayMiniCalendar:
        content = _TodayMiniCalendarPreview(
          now: now,
          events: events,
          palette: palette,
          style: style,
        );
        break;
      case WidgetTypes.weeklyCalendar:
        content = _WeeklyCalendarPreview(
          now: now,
          events: events,
          palette: palette,
          style: style,
        );
        break;
      case WidgetTypes.monthlyCalendar:
        content = _MonthlyCalendarPreview(
          now: now,
          events: events,
          palette: palette,
          style: style,
        );
        break;
      case WidgetTypes.lockScreenDday:
        content = _LockScreenPreview(
          pinnedItem: pinnedItem,
          snapshot: snapshot,
          style: style,
          now: now,
        );
        break;
      case WidgetTypes.pinnedDday:
      default:
        content = _PinnedDdayPreviewCard(
          pinnedItem: pinnedItem,
          snapshot: snapshot,
          style: style,
          palette: palette,
        );
        break;
    }

    if (palette.isTranslucent && widgetType != WidgetTypes.lockScreenDday) {
      return Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF9FB4CC), Color(0xFFC9BCD4), Color(0xFFDDC9BE)],
          ),
        ),
        child: content,
      );
    }
    return content;
  }
}

/// 고정 높이 위젯 프리뷰 카드 내부 텍스트 최대 배율 (큰 글씨 1.3x+ 오버플로 방어)
const double _kWidgetPreviewMaxTextScale = 1.15;

/// 카드 공통 컨테이너 (화이트 / 블랙 / 글래스 / 카테고리 테마색 / 사용자 단색 / 사진 배경 + 어두운·밝은 오버레이)
///
/// 사진 배경이 깨지거나 파일이 삭제된 경우에도 [Image.errorBuilder]로 안전하게
/// `cardTintColor` 또는 화이트 배경으로 폴백된다.
class _PreviewSurface extends StatelessWidget {
  const _PreviewSurface({
    super.key,
    required this.palette,
    required this.radius,
    required this.child,
    this.width,
    this.height,
    this.constraints,
    this.padding = const EdgeInsets.all(14),
  });

  final WidgetPreviewPalette palette;
  final double radius;
  final Widget child;
  final double? width;
  final double? height;
  final BoxConstraints? constraints;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scrimColor =
        palette.isLightPhotoOverlay ? Colors.white : Colors.black;

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _kWidgetPreviewMaxTextScale,
      child: Container(
        width: width,
        height: height,
        constraints: constraints,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: palette.bgColor,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: palette.borderColor, width: 1),
          boxShadow: palette.isTranslucent
              ? null
              : const [
                  BoxShadow(
                    color: Color(0x12000000),
                    blurRadius: 14,
                    offset: Offset(0, 4),
                  ),
                ],
        ),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            if (palette.onPhoto && palette.photoProvider != null)
              Positioned.fill(
                child: Image(
                  image: palette.photoProvider!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      ColoredBox(color: palette.fallbackBgColor),
                ),
              ),
            if (palette.onPhoto)
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        scrimColor.withValues(
                          alpha:
                              (palette.photoScrimAlpha * 0.45).clamp(0.0, 0.92),
                        ),
                        scrimColor.withValues(
                          alpha:
                              (palette.photoScrimAlpha * 0.72).clamp(0.0, 0.92),
                        ),
                        scrimColor.withValues(
                          alpha:
                              (palette.photoScrimAlpha * 0.95).clamp(0.0, 0.95),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            Padding(
              padding: padding,
              child: child,
            ),
          ],
        ),
      ),
    );
  }
}

/// 1) 고정 D-Day (컴팩트 2x1 / 2x2)
class _PinnedDdayPreviewCard extends StatelessWidget {
  const _PinnedDdayPreviewCard({
    required this.pinnedItem,
    required this.snapshot,
    required this.style,
    required this.palette,
  });

  final WidgetDdayItem? pinnedItem;
  final HomeWidgetSnapshot snapshot;
  final WidgetStyleConfig style;
  final WidgetPreviewPalette palette;

  @override
  Widget build(BuildContext context) {
    final custom = style.customTitle?.trim();
    final displayTitle = (custom != null && custom.isNotEmpty)
        ? custom
        : (pinnedItem?.title ?? snapshot.main?.title ?? '등록된 D-Day가 없어요');
    final displayDday = pinnedItem?.ddayText ?? homeWidgetLabel(snapshot.main);
    final displayDate = pinnedItem != null && pinnedItem!.targetDateIso.isNotEmpty
        ? pinnedItem!.formattedDateWithWeekday
        : (snapshot.main != null
            ? formatWidgetTargetDateWithWeekday(snapshot.main!.isoDate)
            : '');

    return _PreviewSurface(
      key: const Key('widget-preview'),
      palette: palette,
      radius: style.cardRadius,
      width: 148,
      height: 112,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              HaruChipIconViewer(
                iconKey: snapshot.iconKey,
                size: 20,
                borderRadius: BorderRadius.circular(6),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  displayTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          if (displayDday.isNotEmpty)
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                displayDday,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 25,
                  height: 1.05,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  color: palette.accentColor,
                ),
              ),
            ),
          if (style.showDate && displayDate.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              displayDate,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w500,
                color: palette.mutedColor,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 2) 오늘 일정 (2x2)
class _TodaySchedulePreview extends StatelessWidget {
  const _TodaySchedulePreview({
    required this.now,
    required this.events,
    required this.palette,
    required this.style,
  });

  final DateTime now;
  final List<WidgetCalendarEventItem> events;
  final WidgetPreviewPalette palette;
  final WidgetStyleConfig style;

  @override
  Widget build(BuildContext context) {
    const weekdays = ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'];
    final weekday = weekdays[(now.weekday - 1).clamp(0, 6)];
    final todayIso = formatIsoDate(now);
    final todayEvents =
        events.where((e) => e.occursOnIso(todayIso)).take(2).toList();

    return _PreviewSurface(
      key: const Key('widget-today-preview'),
      palette: palette,
      radius: style.cardRadius,
      width: 162,
      height: 162,
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  weekday,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: palette.mutedColor,
                  ),
                ),
              ),
              if (style.myEventsOnly)
                Text(
                  '내 일정',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: palette.accentColor,
                  ),
                ),
            ],
          ),
          Text(
            '${now.day}',
            style: TextStyle(
              fontSize: 26,
              height: 1.05,
              fontWeight: FontWeight.w800,
              color: palette.textColor,
            ),
          ),
          const SizedBox(height: 8),
          if (todayEvents.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  '오늘 일정이 없어요',
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.mutedColor,
                  ),
                ),
              ),
            )
          else
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  for (final ev in todayEvents) ...[
                    _EventPillRow(
                      event: ev,
                      palette: palette,
                      compact: true,
                    ),
                    const SizedBox(height: 5),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 3) 오늘 일정 + 미니 달력 (4x2)
class _TodayMiniCalendarPreview extends StatelessWidget {
  const _TodayMiniCalendarPreview({
    required this.now,
    required this.events,
    required this.palette,
    required this.style,
  });

  final DateTime now;
  final List<WidgetCalendarEventItem> events;
  final WidgetPreviewPalette palette;
  final WidgetStyleConfig style;

  @override
  Widget build(BuildContext context) {
    const weekdays = ['월요일', '화요일', '수요일', '목요일', '금요일', '토요일', '일요일'];
    final weekday = weekdays[(now.weekday - 1).clamp(0, 6)];
    final todayIso = formatIsoDate(now);
    final todayEvents =
        events.where((e) => e.occursOnIso(todayIso)).take(2).toList();

    final firstDay = DateTime(now.year, now.month, 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday % 7; // 일=0 .. 토=6
    final eventDays = <int>{};
    for (int d = 1; d <= daysInMonth; d++) {
      final iso = formatIsoDate(DateTime(now.year, now.month, d));
      if (events.any((e) => e.occursOnIso(iso))) eventDays.add(d);
    }

    return _PreviewSurface(
      key: const Key('widget-today-minical-preview'),
      palette: palette,
      radius: style.cardRadius,
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 332),
      padding: const EdgeInsets.all(13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 좌측: 오늘 일정
          Expanded(
            flex: 11,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  weekday,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: palette.mutedColor,
                  ),
                ),
                Text(
                  '${now.day}',
                  style: TextStyle(
                    fontSize: 24,
                    height: 1.05,
                    fontWeight: FontWeight.w800,
                    color: palette.textColor,
                  ),
                ),
                const SizedBox(height: 8),
                if (todayEvents.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      '오늘 예정된 일정이 없어요',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: palette.mutedColor,
                      ),
                    ),
                  )
                else
                  for (final ev in todayEvents) ...[
                    _EventPillRow(
                      event: ev,
                      palette: palette,
                      compact: true,
                    ),
                    const SizedBox(height: 5),
                  ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          // 우측: 이번 달 미니 달력
          Expanded(
            flex: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${now.month}월',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: palette.textColor,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    for (final entry in const [
                      ('일', Color(0xFFE11D48)),
                      ('월', null),
                      ('화', null),
                      ('수', null),
                      ('목', null),
                      ('금', null),
                      ('토', Color(0xFF2563EB)),
                    ])
                      Expanded(
                        child: Center(
                          child: Text(
                            entry.$1,
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                              color: entry.$2 ?? palette.mutedColor,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                for (int row = 0; row < 6; row++)
                  if (row * 7 - leadingBlanks < daysInMonth)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Row(
                        children: [
                          for (int col = 0; col < 7; col++)
                            Expanded(
                              child: _buildMiniDayCell(
                                dayNum: row * 7 + col - leadingBlanks + 1,
                                daysInMonth: daysInMonth,
                                isToday:
                                    (row * 7 + col - leadingBlanks + 1) ==
                                        now.day,
                                hasEvent: eventDays
                                    .contains(row * 7 + col - leadingBlanks + 1),
                                col: col,
                                palette: palette,
                              ),
                            ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniDayCell({
    required int dayNum,
    required int daysInMonth,
    required bool isToday,
    required bool hasEvent,
    required int col,
    required WidgetPreviewPalette palette,
  }) {
    if (dayNum < 1 || dayNum > daysInMonth) {
      return const SizedBox(height: 15);
    }
    final defaultColor = col == 0
        ? const Color(0xFFE11D48)
        : (col == 6 ? const Color(0xFF2563EB) : palette.textColor);
    return SizedBox(
      height: 15,
      child: Center(
        child: Container(
          width: 14,
          height: 14,
          alignment: Alignment.center,
          decoration: isToday
              ? BoxDecoration(
                  color: palette.textColor,
                  shape: BoxShape.circle,
                )
              : (hasEvent
                  ? BoxDecoration(
                      color: palette.accentColor.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    )
                  : null),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$dayNum',
              maxLines: 1,
              style: TextStyle(
                fontSize: 8,
                fontWeight:
                    isToday || hasEvent ? FontWeight.w800 : FontWeight.w500,
                color: isToday
                    ? (palette.isDark ? const Color(0xFF181A20) : Colors.white)
                    : defaultColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 4) 이번 주 캘린더 (4x2)
class _WeeklyCalendarPreview extends StatelessWidget {
  const _WeeklyCalendarPreview({
    required this.now,
    required this.events,
    required this.palette,
    required this.style,
  });

  final DateTime now;
  final List<WidgetCalendarEventItem> events;
  final WidgetPreviewPalette palette;
  final WidgetStyleConfig style;

  @override
  Widget build(BuildContext context) {
    final today = DateTime(now.year, now.month, now.day);
    final start = today.subtract(Duration(days: today.weekday % 7));
    final weekDays = List.generate(7, (i) => start.add(Duration(days: i)));
    const dow = ['일', '월', '화', '수', '목', '금', '토'];

    return _PreviewSurface(
      key: const Key('widget-week-preview'),
      palette: palette,
      radius: style.cardRadius,
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 332),
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  formatWidgetWeekRangeLabel(now),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textColor,
                  ),
                ),
              ),
              if (style.myEventsOnly)
                Text(
                  '내 일정만',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: palette.accentColor,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (int i = 0; i < 7; i++)
                Expanded(
                  child: _buildWeekCol(
                    date: weekDays[i],
                    label: dow[i],
                    isToday: weekDays[i] == today,
                    dayEvents: events
                        .where((e) => e.occursOnIso(formatIsoDate(weekDays[i])))
                        .take(3)
                        .toList(),
                    palette: palette,
                    col: i,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWeekCol({
    required DateTime date,
    required String label,
    required bool isToday,
    required List<WidgetCalendarEventItem> dayEvents,
    required WidgetPreviewPalette palette,
    required int col,
  }) {
    final headerColor = col == 0
        ? const Color(0xFFE11D48)
        : (col == 6 ? const Color(0xFF2563EB) : palette.mutedColor);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: headerColor,
            ),
          ),
          const SizedBox(height: 3),
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: isToday
                ? BoxDecoration(
                    color: palette.textColor,
                    shape: BoxShape.circle,
                  )
                : null,
            child: Text(
              '${date.day}',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                color: isToday
                    ? (palette.isDark ? const Color(0xFF181A20) : Colors.white)
                    : palette.textColor,
              ),
            ),
          ),
          const SizedBox(height: 5),
          for (final ev in dayEvents)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 3),
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
              decoration: BoxDecoration(
                color: WidgetPreviewPalette.parseHex(
                  ev.accentColorHex,
                  palette.accentColor,
                ).withValues(alpha: palette.isDark ? 0.34 : 0.16),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                ev.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w600,
                  color: palette.textColor,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 5) 이번 달 캘린더 (4x4 / Large)
class _MonthlyCalendarPreview extends StatelessWidget {
  const _MonthlyCalendarPreview({
    required this.now,
    required this.events,
    required this.palette,
    required this.style,
  });

  final DateTime now;
  final List<WidgetCalendarEventItem> events;
  final WidgetPreviewPalette palette;
  final WidgetStyleConfig style;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(now.year, now.month, 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final leading = first.weekday % 7;
    final totalCells = leading + daysInMonth;
    final rowCount = ((totalCells + 6) ~/ 7).clamp(4, 6);
    const dow = ['일', '월', '화', '수', '목', '금', '토'];

    return _PreviewSurface(
      key: const Key('widget-month-preview'),
      palette: palette,
      radius: style.cardRadius,
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 332),
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${now.year}년 ${now.month}월',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: palette.textColor,
                  ),
                ),
              ),
              if (style.myEventsOnly)
                Text(
                  '내 일정만',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: palette.accentColor,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (int i = 0; i < 7; i++)
                Expanded(
                  child: Center(
                    child: Text(
                      dow[i],
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: i == 0
                            ? const Color(0xFFE11D48)
                            : (i == 6
                                ? const Color(0xFF2563EB)
                                : palette.mutedColor),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (int r = 0; r < rowCount; r++)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (int c = 0; c < 7; c++)
                    Expanded(
                      child: _buildMonthCell(
                        dayNum: r * 7 + c - leading + 1,
                        daysInMonth: daysInMonth,
                        col: c,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMonthCell({
    required int dayNum,
    required int daysInMonth,
    required int col,
  }) {
    if (dayNum < 1 || dayNum > daysInMonth) {
      return const SizedBox(height: 30);
    }
    final iso = formatIsoDate(DateTime(now.year, now.month, dayNum));
    final dayEvents = events.where((e) => e.occursOnIso(iso)).take(1).toList();
    final isToday = dayNum == now.day;
    final dayColor = col == 0
        ? const Color(0xFFE11D48)
        : (col == 6 ? const Color(0xFF2563EB) : palette.textColor);

    return SizedBox(
      height: 30,
      child: Column(
        children: [
          Container(
            width: 15,
            height: 15,
            alignment: Alignment.center,
            decoration: isToday
                ? BoxDecoration(
                    color: palette.textColor,
                    shape: BoxShape.circle,
                  )
                : null,
            child: Text(
              '$dayNum',
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
                color: isToday
                    ? (palette.isDark ? const Color(0xFF181A20) : Colors.white)
                    : dayColor,
              ),
            ),
          ),
          if (dayEvents.isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 1, left: 1, right: 1),
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
              decoration: BoxDecoration(
                color: WidgetPreviewPalette.parseHex(
                  dayEvents.first.accentColorHex,
                  palette.accentColor,
                ).withValues(alpha: palette.isDark ? 0.36 : 0.16),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(
                dayEvents.first.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 7.2,
                  fontWeight: FontWeight.w600,
                  color: palette.textColor,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 6) 잠금화면 디데이 / 요약 미리보기
class _LockScreenPreview extends StatelessWidget {
  const _LockScreenPreview({
    required this.pinnedItem,
    required this.snapshot,
    required this.style,
    required this.now,
  });

  final WidgetDdayItem? pinnedItem;
  final HomeWidgetSnapshot snapshot;
  final WidgetStyleConfig style;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final custom = style.customTitle?.trim();
    final title = (custom != null && custom.isNotEmpty)
        ? custom
        : (pinnedItem?.title ?? snapshot.main?.title ?? '함께한 날');
    final dday = pinnedItem?.ddayText ??
        (snapshot.main != null ? homeWidgetLabel(snapshot.main) : 'D-day');
    final targetDateLabel =
        pinnedItem != null && pinnedItem!.targetDateIso.isNotEmpty
            ? pinnedItem!.formattedDateWithWeekday
            : (snapshot.main != null
                ? formatWidgetTargetDateWithWeekday(snapshot.main!.isoDate)
                : '');
    final compactNum = dday
        .replaceAll('D-', '')
        .replaceAll('D+', '+')
        .replaceAll('일', '');

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _kWidgetPreviewMaxTextScale,
      child: Container(
        key: const Key('widget-lockscreen-preview'),
        width: double.infinity,
        constraints: const BoxConstraints(maxWidth: 332),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2B2D36), Color(0xFF1A1C23)],
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            Text(
              formatWidgetTodayLabel(now),
              style: const TextStyle(
                color: Color(0xFFD1D5DB),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              '09:41',
              style: TextStyle(
                color: Colors.white,
                fontSize: 34,
                fontWeight: FontWeight.w300,
                letterSpacing: -1,
                height: 1.05,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                // iOS accessoryRectangular 스타일
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          dday,
                          maxLines: 1,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (style.showDate && targetDateLabel.isNotEmpty)
                          Text(
                            targetDateLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFFD1D5DB),
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                // iOS accessoryCircular 스타일
                Container(
                  width: 58,
                  height: 58,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          pinnedItem?.categoryName ?? 'D-Day',
                          style: const TextStyle(
                            color: Color(0xFFD1D5DB),
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          compactNum.isEmpty ? '-' : compactNum,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EventPillRow extends StatelessWidget {
  const _EventPillRow({
    required this.event,
    required this.palette,
    this.compact = false,
  });

  final WidgetCalendarEventItem event;
  final WidgetPreviewPalette palette;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final accent = WidgetPreviewPalette.parseHex(
      event.accentColorHex,
      palette.accentColor,
    );
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: palette.isDark ? 0.28 : 0.13),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: compact ? 20 : 24,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 10 : 11,
                    fontWeight: FontWeight.w700,
                    color: palette.textColor,
                  ),
                ),
                if (event.timeLabel != null)
                  Text(
                    event.timeLabel!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 8.5 : 9.5,
                      color: palette.mutedColor,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 실제 스마트폰 홈/잠금화면 비율을 재현한 실시간 위젯 프리뷰 프레임.
///
/// - 밝은 배경 / 어두운 배경 전환 토글 제공 (투명도·글자 가독성 사전 검증)
/// - 5가지 크기 규격(`1×1`, `2×1`, `2×2`, `4×1`, `4×2`)을 실제 등록 데이터로 실시간 렌더링
class WidgetPhonePreviewFrame extends StatelessWidget {
  const WidgetPhonePreviewFrame({
    super.key,
    required this.sizeKey,
    required this.displayMode,
    required this.pinnedItem,
    required this.upcomingItems,
    required this.calendarPayload,
    required this.snapshot,
    required this.style,
    required this.now,
    required this.isDarkWallpaper,
    required this.onWallpaperChanged,
    this.selectedCategoryName,
  });

  final String sizeKey;
  final String displayMode;
  final WidgetDdayItem? pinnedItem;
  final List<WidgetDdayItem> upcomingItems;
  final WidgetCalendarPayload? calendarPayload;
  final HomeWidgetSnapshot snapshot;
  final WidgetStyleConfig style;
  final DateTime now;
  final bool isDarkWallpaper;
  final ValueChanged<bool> onWallpaperChanged;
  final String? selectedCategoryName;

  @override
  Widget build(BuildContext context) {
    final normalizedSize = WidgetSizeKeys.normalize(sizeKey);
    final palette = WidgetPreviewPalette.resolve(
      style: style,
      photoKey: snapshot.photoKey,
      itemAccentHex: pinnedItem?.accentColorHex,
    );
    final filteredEvents = calendarPayload?.filteredEvents(
          filterCategoryId: displayMode == WidgetDisplayModes.calendar
              ? style.selectedCategoryId
              : null,
        ) ??
        const <WidgetCalendarEventItem>[];

    final statusFg = isDarkWallpaper
        ? Colors.white.withValues(alpha: 0.90)
        : const Color(0xFF1F2937);
    final wallpaperColors = isDarkWallpaper
        ? const [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF312E81)]
        : const [Color(0xFFE0ECFF), Color(0xFFF3E8FF), Color(0xFFFDE8E8)];

    final Widget widgetCard = switch (normalizedSize) {
      WidgetSizeKeys.size1x1 => _Size1x1PreviewCard(
          pinnedItem: pinnedItem,
          snapshot: snapshot,
          style: style,
          palette: palette,
        ),
      WidgetSizeKeys.size2x1 => _Size2x1PreviewCard(
          pinnedItem: pinnedItem,
          snapshot: snapshot,
          style: style,
          palette: palette,
        ),
      WidgetSizeKeys.size4x1 => _Size4x1WideListPreviewCard(
          displayMode: displayMode,
          pinnedItem: pinnedItem,
          upcomingItems: upcomingItems,
          snapshot: snapshot,
          style: style,
          palette: palette,
          selectedCategoryName: selectedCategoryName,
        ),
      WidgetSizeKeys.size4x2 => _Size4x2CalendarSummaryPreviewCard(
          now: now,
          displayMode: displayMode,
          events: filteredEvents,
          upcomingItems: upcomingItems,
          pinnedItem: pinnedItem,
          style: style,
          palette: palette,
          selectedCategoryName: selectedCategoryName,
        ),
      WidgetSizeKeys.size2x2 || _ => _Size2x2AestheticPreviewCard(
          pinnedItem: pinnedItem,
          snapshot: snapshot,
          style: style,
          palette: palette,
        ),
    };

    return Container(
      key: const Key('widget-phone-preview-frame'),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFE5E8EB)),
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 프리뷰 상단 헤더: 크기 배지 + 밝은/어두운 폰 배경 전환 토글
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${WidgetSizeKeys.labelFor(normalizedSize)} ${WidgetSizeKeys.subtitleFor(normalizedSize)}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF191F28),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2F4F6),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        '실데이터 미리보기',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF4E5968),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              _WallpaperToneToggle(
                isDark: isDarkWallpaper,
                onChanged: onWallpaperChanged,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // 실제 폰 홈 화면 비율 프레임
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: wallpaperColors,
              ),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: isDarkWallpaper
                    ? Colors.white.withValues(alpha: 0.14)
                    : Colors.black.withValues(alpha: 0.08),
                width: 1.5,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                // 상태바 시뮬레이션
                Row(
                  children: [
                    Text(
                      '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: statusFg,
                      ),
                    ),
                    const Spacer(),
                    Icon(Icons.signal_cellular_alt_rounded,
                        size: 13, color: statusFg),
                    const SizedBox(width: 4),
                    Icon(Icons.wifi_rounded, size: 13, color: statusFg),
                    const SizedBox(width: 4),
                    Icon(Icons.battery_full_rounded, size: 14, color: statusFg),
                  ],
                ),
                const SizedBox(height: 14),

                // 실제 비율 위젯 렌더링 영역
                Center(
                  child: KeyedSubtree(
                    key: const Key('widget-preview'),
                    child: widgetCard,
                  ),
                ),
                const SizedBox(height: 14),

                // 하단 홈 화면 앱 아이콘 실루엣 (크기 비율 체감용)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: List.generate(
                    4,
                    (_) => Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: isDarkWallpaper
                            ? Colors.white.withValues(alpha: 0.14)
                            : Colors.white.withValues(alpha: 0.60),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  width: 72,
                  height: 3.5,
                  decoration: BoxDecoration(
                    color: statusFg.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WallpaperToneToggle extends StatelessWidget {
  const _WallpaperToneToggle({
    required this.isDark,
    required this.onChanged,
  });

  final bool isDark;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F4F6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _toneButton(
            key: const Key('preview-wallpaper-light'),
            icon: Icons.light_mode_rounded,
            label: '밝게',
            selected: !isDark,
            onTap: () => onChanged(false),
          ),
          _toneButton(
            key: const Key('preview-wallpaper-dark'),
            icon: Icons.dark_mode_rounded,
            label: '어둡게',
            selected: isDark,
            onTap: () => onChanged(true),
          ),
        ],
      ),
    );
  }

  Widget _toneButton({
    required Key key,
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      key: key,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF191F28) : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 12,
              color: selected ? Colors.white : const Color(0xFF6B7684),
            ),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF6B7684),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _resolveDisplayTitle(
  WidgetStyleConfig style,
  WidgetDdayItem? pinnedItem,
  HomeWidgetSnapshot snapshot,
) {
  final custom = style.customTitle?.trim();
  if (custom != null && custom.isNotEmpty) return custom;
  return pinnedItem?.title ?? snapshot.main?.title ?? '등록된 D-Day가 없어요';
}

String _resolveDisplayDday(
  WidgetDdayItem? pinnedItem,
  HomeWidgetSnapshot snapshot,
) {
  if (pinnedItem != null && pinnedItem.ddayText.isNotEmpty) {
    return pinnedItem.ddayText;
  }
  final fallback = homeWidgetLabel(snapshot.main);
  return fallback.isNotEmpty ? fallback : 'D-Day';
}

String _resolveDisplayDate(
  WidgetDdayItem? pinnedItem,
  HomeWidgetSnapshot snapshot,
) {
  if (pinnedItem != null && pinnedItem.targetDateIso.isNotEmpty) {
    return pinnedItem.formattedDateWithWeekday;
  }
  if (snapshot.main != null) {
    return formatWidgetTargetDateWithWeekday(snapshot.main!.isoDate);
  }
  return '';
}

/// 1) 1×1 잠금화면 / 초소형 (핵심 D-Day 숫자 + 아이콘)
class _Size1x1PreviewCard extends StatelessWidget {
  const _Size1x1PreviewCard({
    required this.pinnedItem,
    required this.snapshot,
    required this.style,
    required this.palette,
  });

  final WidgetDdayItem? pinnedItem;
  final HomeWidgetSnapshot snapshot;
  final WidgetStyleConfig style;
  final WidgetPreviewPalette palette;

  @override
  Widget build(BuildContext context) {
    final title = _resolveDisplayTitle(style, pinnedItem, snapshot);
    final dday = _resolveDisplayDday(pinnedItem, snapshot);
    return _PreviewSurface(
      key: const Key('widget-size-preview-1x1'),
      palette: palette,
      radius: style.cardRadius,
      width: 112,
      height: 112,
      padding: const EdgeInsets.all(11),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              HaruChipIconViewer(
                iconKey: snapshot.iconKey,
                size: 20,
                borderRadius: BorderRadius.circular(6),
              ),
              const Spacer(),
              if (pinnedItem != null)
                Flexible(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: palette.chipBgColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      pinnedItem!.categoryName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w700,
                        color: palette.textColor,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              dday,
              maxLines: 1,
              style: TextStyle(
                fontSize: 25,
                height: 1.05,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.6,
                color: palette.accentColor,
              ),
            ),
          ),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: palette.mutedColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// 2) 2×1 미니 가로형 (카테고리 제목 + D-Day + 한 줄 요약)
class _Size2x1PreviewCard extends StatelessWidget {
  const _Size2x1PreviewCard({
    required this.pinnedItem,
    required this.snapshot,
    required this.style,
    required this.palette,
  });

  final WidgetDdayItem? pinnedItem;
  final HomeWidgetSnapshot snapshot;
  final WidgetStyleConfig style;
  final WidgetPreviewPalette palette;

  @override
  Widget build(BuildContext context) {
    final title = _resolveDisplayTitle(style, pinnedItem, snapshot);
    final dday = _resolveDisplayDday(pinnedItem, snapshot);
    final date = _resolveDisplayDate(pinnedItem, snapshot);
    final summary = pinnedItem?.subtitle?.trim().isNotEmpty == true
        ? pinnedItem!.subtitle!
        : (style.showDate && date.isNotEmpty
            ? date
            : (pinnedItem?.categoryName ?? '하루칩'));

    return _PreviewSurface(
      key: const Key('widget-size-preview-2x1'),
      palette: palette,
      radius: style.cardRadius,
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 236, minHeight: 84),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      child: Row(
        children: [
          HaruChipIconViewer(
            iconKey: snapshot.iconKey,
            size: 28,
            borderRadius: BorderRadius.circular(8),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: palette.mutedColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 76),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                dday,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                  color: palette.accentColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 3) 2×2 정사각 감성형 (카테고리 아이콘/배지 + D-Day + 다음 기념일/진행률 바)
class _Size2x2AestheticPreviewCard extends StatelessWidget {
  const _Size2x2AestheticPreviewCard({
    required this.pinnedItem,
    required this.snapshot,
    required this.style,
    required this.palette,
  });

  final WidgetDdayItem? pinnedItem;
  final HomeWidgetSnapshot snapshot;
  final WidgetStyleConfig style;
  final WidgetPreviewPalette palette;

  @override
  Widget build(BuildContext context) {
    final title = _resolveDisplayTitle(style, pinnedItem, snapshot);
    final dday = _resolveDisplayDday(pinnedItem, snapshot);
    final date = _resolveDisplayDate(pinnedItem, snapshot);
    final subtitle = pinnedItem?.subtitle;
    final progress = pinnedItem?.progressRatio;

    return _PreviewSurface(
      key: const Key('widget-size-preview-2x2'),
      palette: palette,
      radius: style.cardRadius,
      width: 174,
      height: 174,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              HaruChipIconViewer(
                iconKey: snapshot.iconKey,
                size: 24,
                borderRadius: BorderRadius.circular(7),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: palette.chipBgColor,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      pinnedItem?.categoryName ?? 'D-Day',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: palette.textColor,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: palette.textColor,
                ),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  dday,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 30,
                    height: 1.05,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: palette.accentColor,
                  ),
                ),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (progress != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0),
                    minHeight: 5,
                    backgroundColor: palette.isDark
                        ? Colors.white.withValues(alpha: 0.22)
                        : Colors.black.withValues(alpha: 0.08),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      palette.accentColor,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
              ],
              Text(
                subtitle != null && subtitle.isNotEmpty
                    ? subtitle
                    : (style.showDate && date.isNotEmpty
                        ? date
                        : '일정을 추가해 보세요'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: palette.mutedColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 4) 4×1 와이드 리스트형 (다가오는 D-Day 2~3개 가로 요약 또는 선택 카테고리 핵심 수치)
class _Size4x1WideListPreviewCard extends StatelessWidget {
  const _Size4x1WideListPreviewCard({
    required this.displayMode,
    required this.pinnedItem,
    required this.upcomingItems,
    required this.snapshot,
    required this.style,
    required this.palette,
    this.selectedCategoryName,
  });

  final String displayMode;
  final WidgetDdayItem? pinnedItem;
  final List<WidgetDdayItem> upcomingItems;
  final HomeWidgetSnapshot snapshot;
  final WidgetStyleConfig style;
  final WidgetPreviewPalette palette;
  final String? selectedCategoryName;

  @override
  Widget build(BuildContext context) {
    final displayList = <WidgetDdayItem>[];
    if (pinnedItem != null) {
      displayList.add(pinnedItem!);
    }
    for (final item in upcomingItems) {
      if (displayList.length >= 3) break;
      if (displayList.any((e) => e.id == item.id)) continue;
      displayList.add(item);
    }

    return _PreviewSurface(
      key: const Key('widget-size-preview-4x1'),
      palette: palette,
      radius: style.cardRadius,
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 320, minHeight: 88),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      child: displayList.isEmpty
          ? Center(
              child: Text(
                '등록된 D-Day가 없어요',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: palette.mutedColor,
                ),
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    HaruChipIconViewer(
                      iconKey: snapshot.iconKey,
                      size: 16,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        displayMode == WidgetDisplayModes.category &&
                                selectedCategoryName != null
                            ? '$selectedCategoryName 핵심 D-Day'
                            : '다가오는 D-Day',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: palette.mutedColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (int i = 0; i < displayList.length; i++) ...[
                      if (i > 0) const SizedBox(width: 7),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: palette.chipBgColor,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                displayList[i].title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: palette.textColor,
                                ),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  displayList[i].ddayText,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                    color: i == 0
                                        ? palette.accentColor
                                        : palette.textColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
    );
  }
}

/// 5) 4×2 캘린더 / 종합형 (월간 미니 캘린더 + 선택 카테고리·전체 다가오는 D-Day 목록)
class _Size4x2CalendarSummaryPreviewCard extends StatelessWidget {
  const _Size4x2CalendarSummaryPreviewCard({
    required this.now,
    required this.displayMode,
    required this.events,
    required this.upcomingItems,
    required this.pinnedItem,
    required this.style,
    required this.palette,
    this.selectedCategoryName,
  });

  final DateTime now;
  final String displayMode;
  final List<WidgetCalendarEventItem> events;
  final List<WidgetDdayItem> upcomingItems;
  final WidgetDdayItem? pinnedItem;
  final WidgetStyleConfig style;
  final WidgetPreviewPalette palette;
  final String? selectedCategoryName;

  @override
  Widget build(BuildContext context) {
    final firstDay = DateTime(now.year, now.month, 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday % 7;
    final eventDays = <int>{};
    for (int d = 1; d <= daysInMonth; d++) {
      final iso = formatIsoDate(DateTime(now.year, now.month, d));
      if (events.any((e) => e.occursOnIso(iso))) eventDays.add(d);
    }

    final rightItems = <WidgetDdayItem>[];
    if (pinnedItem != null && displayMode == WidgetDisplayModes.category) {
      rightItems.add(pinnedItem!);
    }
    for (final item in upcomingItems) {
      if (rightItems.length >= 3) break;
      if (rightItems.any((e) => e.id == item.id)) continue;
      rightItems.add(item);
    }

    return _PreviewSurface(
      key: const Key('widget-size-preview-4x2'),
      palette: palette,
      radius: style.cardRadius,
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 320, minHeight: 164),
      padding: const EdgeInsets.all(13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 좌측: 실제 월간 미니 캘린더
          Expanded(
            flex: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${now.year}.${now.month.toString().padLeft(2, '0')}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: palette.textColor,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    for (final entry in const [
                      ('일', Color(0xFFE11D48)),
                      ('월', null),
                      ('화', null),
                      ('수', null),
                      ('목', null),
                      ('금', null),
                      ('토', Color(0xFF2563EB)),
                    ])
                      Expanded(
                        child: Center(
                          child: Text(
                            entry.$1,
                            style: TextStyle(
                              fontSize: 8.5,
                              fontWeight: FontWeight.w700,
                              color: entry.$2 ?? palette.mutedColor,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                for (int row = 0; row < 6; row++)
                  if (row * 7 - leadingBlanks < daysInMonth)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Row(
                        children: [
                          for (int col = 0; col < 7; col++)
                            Expanded(
                              child: _buildDayCell(
                                dayNum: row * 7 + col - leadingBlanks + 1,
                                daysInMonth: daysInMonth,
                                isToday:
                                    (row * 7 + col - leadingBlanks + 1) ==
                                        now.day,
                                hasEvent: eventDays.contains(
                                  row * 7 + col - leadingBlanks + 1,
                                ),
                                col: col,
                              ),
                            ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 1,
            height: 136,
            color: palette.borderColor.withValues(alpha: 0.7),
          ),
          const SizedBox(width: 10),
          // 우측: 선택 카테고리 또는 전체 다가오는 D-Day 목록
          Expanded(
            flex: 11,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  selectedCategoryName != null
                      ? '$selectedCategoryName 일정'
                      : '다가오는 D-Day',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: palette.mutedColor,
                  ),
                ),
                const SizedBox(height: 7),
                if (rightItems.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: Text(
                      '등록된 일정이 없어요',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: palette.mutedColor,
                      ),
                    ),
                  )
                else
                  for (final item in rightItems) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: palette.chipBgColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 5,
                            height: 5,
                            decoration: BoxDecoration(
                              color: WidgetPreviewPalette.parseHex(
                                item.accentColorHex,
                                palette.accentColor,
                              ),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: palette.textColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 44),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                item.ddayText,
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: palette.accentColor,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayCell({
    required int dayNum,
    required int daysInMonth,
    required bool isToday,
    required bool hasEvent,
    required int col,
  }) {
    if (dayNum < 1 || dayNum > daysInMonth) {
      return const SizedBox(height: 15);
    }
    final defaultColor = col == 0
        ? const Color(0xFFE11D48)
        : (col == 6 ? const Color(0xFF2563EB) : palette.textColor);
    return SizedBox(
      height: 15,
      child: Center(
        child: Container(
          width: 14,
          height: 14,
          alignment: Alignment.center,
          decoration: isToday
              ? BoxDecoration(
                  color: palette.accentColor,
                  shape: BoxShape.circle,
                )
              : (hasEvent
                  ? BoxDecoration(
                      color: palette.accentColor.withValues(alpha: 0.18),
                      shape: BoxShape.circle,
                    )
                  : null),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$dayNum',
              maxLines: 1,
              style: TextStyle(
                fontSize: 8,
                fontWeight:
                    isToday || hasEvent ? FontWeight.w800 : FontWeight.w500,
                color: isToday
                    ? (palette.isDark ? const Color(0xFF181A20) : Colors.white)
                    : defaultColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
