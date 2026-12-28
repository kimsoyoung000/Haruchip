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
  });

  final Color bgColor;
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
    final isGlass = !onPhoto && style.themePreset == WidgetThemePresetKeys.glass;
    final isBlack = !onPhoto && style.themePreset == WidgetThemePresetKeys.black;
    final isCategoryBg = !onPhoto &&
        (style.themePreset == WidgetThemePresetKeys.categoryColor ||
            style.themePreset == WidgetThemePresetKeys.categoryPhoto);
    final alpha = style.opacity.clamp(0.0, 1.0);
    final isTranslucent = !onPhoto && (isGlass || alpha < 0.99);

    final Color bgColor;
    if (onPhoto) {
      bgColor = const Color(0xFF181A20);
    } else if (isGlass) {
      bgColor = Colors.white.withValues(alpha: alpha);
    } else if (isBlack) {
      bgColor = const Color(0xFF181A20).withValues(alpha: alpha);
    } else if (isCategoryBg) {
      final base = parseHex(style.effectiveCategoryColorHex, const Color(0xFFF7E4E6));
      bgColor = base.withValues(alpha: alpha);
    } else {
      bgColor = Colors.white.withValues(alpha: alpha);
    }

    final isDarkSurface = onPhoto ||
        style.isDarkEffectiveBackground ||
        (isCategoryBg && isDarkWidgetHexColor(style.effectiveCategoryColorHex));

    final borderColor = onPhoto
        ? Colors.white.withValues(alpha: 0.22)
        : (isGlass
            ? Colors.white.withValues(alpha: alpha <= 0.05 ? 0.28 : 0.72)
            : (isBlack
                ? const Color(0xFF2D313A)
                : (isCategoryBg
                    ? (isDarkSurface
                        ? Colors.white.withValues(alpha: 0.18)
                        : Colors.black.withValues(alpha: 0.08))
                    : const Color(0xFFE5E8EB)
                        .withValues(alpha: alpha.clamp(0.25, 1.0)))));

    final textColor = parseHex(
      style.resolvedTextColorHex(),
      isDarkSurface ? Colors.white : const Color(0xFF191F28),
    );
    final mutedColor = parseHex(
      style.resolvedMutedTextColorHex(),
      isDarkSurface
          ? Colors.white.withValues(alpha: 0.80)
          : const Color(0xFF5B6472),
    );

    Color accentColor;
    if (style.textColorMode == WidgetTextColorModes.accent) {
      accentColor = parseHex(style.customTextColorHex, const Color(0xFF1E293B));
    } else if (style.textColorMode == WidgetTextColorModes.white) {
      accentColor = Colors.white;
    } else if (style.textColorMode == WidgetTextColorModes.black) {
      accentColor = const Color(0xFF191F28);
    } else if (onPhoto || isDarkSurface) {
      accentColor = isBlack ? const Color(0xFF93C5FD) : Colors.white;
    } else {
      accentColor = parseHex(
        itemAccentHex ?? style.accentColorHex,
        const Color(0xFF1E293B),
      );
    }

    final chipBg = onPhoto
        ? Colors.white.withValues(alpha: 0.18)
        : (isDarkSurface
            ? Colors.white.withValues(alpha: 0.12)
            : (isGlass
                ? Colors.white.withValues(alpha: 0.52)
                : Colors.black.withValues(alpha: 0.05)));

    return WidgetPreviewPalette(
      bgColor: bgColor,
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
      photoScrimAlpha: style.opacity.clamp(0.0, 0.85),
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

/// 카드 공통 컨테이너 (화이트 / 블랙 / 글래스 / 사진 배경 + 투명도 오버레이)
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
    return Container(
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
                  color: Color(0x0D000000),
                  blurRadius: 12,
                  offset: Offset(0, 3),
                ),
              ],
        image: palette.onPhoto && palette.photoProvider != null
            ? DecorationImage(
                image: palette.photoProvider!,
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: Container(
        decoration: palette.onPhoto
            ? BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: palette.photoScrimAlpha * 0.4),
                    Colors.black.withValues(alpha: palette.photoScrimAlpha * 0.72),
                    Colors.black.withValues(
                      alpha: (palette.photoScrimAlpha + 0.18).clamp(0.25, 0.92),
                    ),
                  ],
                ),
              )
            : null,
        padding: padding,
        child: child,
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
          child: Text(
            '$dayNum',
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

    return Container(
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
