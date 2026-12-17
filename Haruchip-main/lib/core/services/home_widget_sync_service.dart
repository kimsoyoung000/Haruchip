import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:home_widget/home_widget.dart';

import '../icons/haruchip_icon_registry.dart';
import '../models/widget_config_model.dart';
import '../../features/widgets/logic/home_widget_data.dart';

/// 네이티브 위젯(Android SharedPreferences / iOS App Group `group.com.haruchip.app`)과
/// 주고받는 표준 저장 키.
/// Android `HaruchipWidgetKeys` 및 iOS `HaruchipWidgetKeys`와 반드시 일치해야 한다.
abstract final class HomeWidgetKeys {
  /// iOS WidgetKit App Group ID
  static const appGroupId = 'group.com.haruchip.app';

  // --- 확장형 JSON 페이로드 키 (Android + iOS 공용) ---
  static const pinnedDdayPayload = 'pinned_dday_payload';
  static const upcomingListPayload = 'upcoming_list_payload';
  static const allDdaysPayload = 'all_ddays_payload';
  static const widgetThemeConfig = 'widget_theme_config';
  static const widgetStyleConfig = 'widget_style_config';
  static const calendarEventsPayload = 'calendar_events_payload';

  // --- 기존 호환 단건 키 (하위 호환 + 이미지 렌더링 경로) ---
  static const title = 'haruchip_title';
  static const date = 'haruchip_date'; // yyyy-MM-dd — 자정 자동 재계산용
  static const iconPath = 'haruchip_icon_path'; // PNG 또는 사진 파일 절대 경로
  static const photoPath = 'haruchip_photo_path'; // 배경 사진 파일 절대 경로
  static const list = 'haruchip_list'; // [{"t":제목,"d":"yyyy-MM-dd"}, ...]

  // --- 네이티브 프로바이더/위젯 식별자 (Android) ---
  static const androidDdayWidget = 'com.haruchip.app.HaruchipDdayWidget';
  static const androidListWidget = 'com.haruchip.app.HaruchipListWidget';
  static const androidTodayWidget = 'com.haruchip.app.HaruchipTodayWidget';
  static const androidTodayMiniCalWidget =
      'com.haruchip.app.HaruchipTodayMiniCalWidget';
  static const androidWeekWidget = 'com.haruchip.app.HaruchipWeekWidget';
  static const androidMonthWidget = 'com.haruchip.app.HaruchipMonthWidget';
  static const androidLockSummaryWidget =
      'com.haruchip.app.HaruchipLockSummaryWidget';

  // --- 네이티브 위젯 식별자 (iOS WidgetKit) ---
  static const iosDdayWidget = 'HaruchipDdayWidget';
  static const iosListWidget = 'HaruchipListWidget';
  static const iosTodayWidget = 'HaruchipTodayWidget';
  static const iosTodayMiniCalWidget = 'HaruchipTodayMiniCalWidget';
  static const iosWeekWidget = 'HaruchipWeekWidget';
  static const iosMonthWidget = 'HaruchipMonthWidget';
  static const iosLockScreenWidget = 'HaruchipLockScreenWidget';
}

/// 전체 위젯 동기화 페이로드 번들 ([HomeWidgetSyncService.syncAll] 입력)
class HomeWidgetSyncPayload {
  const HomeWidgetSyncPayload({
    required this.pinnedPayload,
    required this.upcomingPayload,
    required this.allDdays,
    required this.legacySnapshot,
    required this.themeConfig,
    this.calendarPayload,
    this.styleConfig,
  });

  final WidgetPinnedPayload pinnedPayload;
  final WidgetUpcomingListPayload upcomingPayload;
  final List<WidgetDdayItem> allDdays;
  final HomeWidgetSnapshot legacySnapshot;
  final WidgetThemeConfig themeConfig;
  final WidgetCalendarPayload? calendarPayload;
  final WidgetStyleConfig? styleConfig;

  WidgetStyleConfig get effectiveStyle =>
      styleConfig ?? WidgetStyleConfig.fromThemeConfig(themeConfig);

  String get allDdaysJson =>
      jsonEncode(allDdays.map((e) => e.toJson()).toList());

  /// 페이로드 내용 지문(중복 전송 방지용 — `updatedAt` 타임스탬프는 제외하고 비교)
  String get fingerprint => jsonEncode({
        'pinnedItem': pinnedPayload.item?.toJson(),
        'pinnedCustomTitle': pinnedPayload.customTitle,
        'pinnedTheme': pinnedPayload.theme.toJson(),
        'todayLabel': upcomingPayload.todayLabel,
        'upcoming': upcomingPayload.items.map((e) => e.toJson()).toList(),
        'upcomingTheme': upcomingPayload.theme.toJson(),
        'allDdays': allDdays.map((e) => e.toJson()).toList(),
        'style': effectiveStyle.toJson(),
        'calendarToday': calendarPayload?.todayIso,
        'calendarMyOnly': calendarPayload?.myEventsOnly,
        'calendarEvents':
            calendarPayload?.events.map((e) => e.toJson()).toList(),
        'iconKey': legacySnapshot.iconKey,
        'photoKey': legacySnapshot.photoKey,
      });
}

/// 플러그인 호출 계층 (테스트에서 가짜 구현체로 교체 가능)
abstract class HomeWidgetBridge {
  Future<void> save(String key, String? value);

  /// SVG 아이콘을 위젯이 그릴 수 있는 PNG로 렌더링해 [key]에 경로를 저장하고 그 경로를 돌려준다.
  Future<String?> renderSvgIcon(String key, String assetPath);

  Future<void> updateWidgets();
}

class PluginHomeWidgetBridge implements HomeWidgetBridge {
  const PluginHomeWidgetBridge();

  static bool _appGroupConfigured = false;

  Future<void> _ensureAppGroupConfigured() async {
    if (_appGroupConfigured) return;
    if (!kIsWeb && Platform.isIOS) {
      await HomeWidget.setAppGroupId(HomeWidgetKeys.appGroupId);
    }
    _appGroupConfigured = true;
  }

  @override
  Future<void> save(String key, String? value) async {
    await _ensureAppGroupConfigured();
    // deleteFile: false — 값을 비울 때 이전 경로의 원본 사용자 사진 파일을 지우지 않는다
    await HomeWidget.saveWidgetData<String>(key, value, deleteFile: false);
  }

  @override
  Future<String?> renderSvgIcon(String key, String assetPath) async {
    await _ensureAppGroupConfigured();
    return HomeWidget.renderFlutterWidget(
      SizedBox(
        width: 96,
        height: 96,
        child: SvgPicture.asset(assetPath, fit: BoxFit.contain),
      ),
      key: key,
      logicalSize: const Size(96, 96),
      pixelRatio: 2,
    );
  }

  Future<void> _safeUpdate({
    String? qualifiedAndroidName,
    String? iOSName,
  }) async {
    try {
      await HomeWidget.updateWidget(
        qualifiedAndroidName: qualifiedAndroidName,
        iOSName: iOSName,
      );
    } catch (_) {
      // 개별 위젯이 아직 등록/배치되지 않은 경우에도 나머지 위젯 갱신 계속 진행
    }
  }

  @override
  Future<void> updateWidgets() async {
    await _ensureAppGroupConfigured();
    await _safeUpdate(
      qualifiedAndroidName: HomeWidgetKeys.androidDdayWidget,
      iOSName: HomeWidgetKeys.iosDdayWidget,
    );
    await _safeUpdate(
      qualifiedAndroidName: HomeWidgetKeys.androidTodayWidget,
      iOSName: HomeWidgetKeys.iosTodayWidget,
    );
    await _safeUpdate(
      qualifiedAndroidName: HomeWidgetKeys.androidTodayMiniCalWidget,
      iOSName: HomeWidgetKeys.iosTodayMiniCalWidget,
    );
    await _safeUpdate(
      qualifiedAndroidName: HomeWidgetKeys.androidWeekWidget,
      iOSName: HomeWidgetKeys.iosWeekWidget,
    );
    await _safeUpdate(
      qualifiedAndroidName: HomeWidgetKeys.androidMonthWidget,
      iOSName: HomeWidgetKeys.iosMonthWidget,
    );
    await _safeUpdate(
      qualifiedAndroidName: HomeWidgetKeys.androidLockSummaryWidget,
      iOSName: HomeWidgetKeys.iosLockScreenWidget,
    );
    await _safeUpdate(
      qualifiedAndroidName: HomeWidgetKeys.androidListWidget,
      iOSName: HomeWidgetKeys.iosListWidget,
    );
  }
}

/// 앱 내 활성 D-Day 목록, 캘린더 일정, [WidgetStyleConfig]/[WidgetThemeConfig] 설정을
/// Android/iOS 네이티브 위젯 공유 스토리지로 동기화하는 서비스.
class HomeWidgetSyncService {
  HomeWidgetSyncService({
    HomeWidgetBridge? bridge,
    this.resolvePhoto = HaruChipIconSandbox.resolveSafeSandboxFile,
  }) : bridge = bridge ?? const PluginHomeWidgetBridge();

  final HomeWidgetBridge bridge;

  /// `file:` 키 → 앱 샌드박스 안의 실제 파일 (경로 조작 차단은 레지스트리가 담당)
  final Future<File?> Function(String key) resolvePhoto;

  HomeWidgetSnapshot? _lastPushed;
  String? _lastSyncedFingerprint;

  /// 기존 단건 스냅샷 푸시 (하위 호환 유지)
  Future<void> push(HomeWidgetSnapshot snapshot) async {
    if (snapshot == _lastPushed) return;
    try {
      final main = snapshot.main;
      await bridge.save(HomeWidgetKeys.title, main?.title);
      await bridge.save(HomeWidgetKeys.date, main?.isoDate);
      await bridge.save(HomeWidgetKeys.list, snapshot.upcomingJson);
      await bridge.save(
        HomeWidgetKeys.photoPath,
        await _filePath(snapshot.photoKey),
      );

      if (snapshot.iconKey.startsWith(HaruChipIconRegistry.filePrefix)) {
        await bridge.save(
          HomeWidgetKeys.iconPath,
          await _filePath(snapshot.iconKey),
        );
      } else {
        await bridge.renderSvgIcon(
          HomeWidgetKeys.iconPath,
          HaruChipIconRegistry.getAssetPath(snapshot.iconKey),
        );
      }

      await bridge.updateWidgets();
      _lastPushed = snapshot;
    } catch (e) {
      developer.log(
        'home widget update skipped: $e',
        name: 'Haruchip.HomeWidget',
      );
    }
  }

  /// 확장형 전체 위젯 데이터(`pinned_dday_payload`, `upcoming_list_payload`,
  /// `all_ddays_payload`, `widget_theme_config`, `widget_style_config`,
  /// `calendar_events_payload`) + 기존 호환 키를 일괄 동기화한다.
  Future<void> syncAll(
    HomeWidgetSyncPayload payload, {
    bool force = false,
  }) async {
    final fp = payload.fingerprint;
    if (!force && fp == _lastSyncedFingerprint) return;

    try {
      final resolvedPhotoPath = await _resolveThemePhotoPath(
        payload.effectiveStyle.backgroundImagePath ??
            payload.themeConfig.backgroundImagePath ??
            payload.legacySnapshot.photoKey,
      );

      final resolvedStyle = payload.effectiveStyle.copyWith(
        backgroundImagePath: resolvedPhotoPath,
        clearBackgroundImagePath: resolvedPhotoPath == null,
        themePreset: resolvedPhotoPath != null &&
                payload.effectiveStyle.themePreset == WidgetThemePresetKeys.photo
            ? WidgetThemePresetKeys.photo
            : (payload.effectiveStyle.themePreset ==
                        WidgetThemePresetKeys.photo &&
                    resolvedPhotoPath == null
                ? WidgetThemePresetKeys.white
                : payload.effectiveStyle.themePreset),
      );

      final resolvedTheme = payload.themeConfig.copyWith(
        backgroundImagePath: resolvedPhotoPath,
        clearBackgroundImagePath: resolvedPhotoPath == null,
        backgroundType: resolvedPhotoPath != null &&
                resolvedStyle.themePreset == WidgetThemePresetKeys.photo
            ? WidgetBackgroundTypes.photo
            : (payload.themeConfig.backgroundType == WidgetBackgroundTypes.photo
                ? WidgetBackgroundTypes.solid
                : payload.themeConfig.backgroundType),
        opacity: resolvedStyle.opacity,
        textColorMode: resolvedStyle.textColorMode,
        customTextColorHex: resolvedStyle.customTextColorHex,
        myEventsOnly: resolvedStyle.myEventsOnly,
        customTitle: resolvedStyle.customTitle,
        clearCustomTitle: resolvedStyle.customTitle == null,
      );

      final resolvedPinnedItem = payload.pinnedPayload.item?.copyWith(
        localPhotoPath: resolvedPhotoPath ??
            payload.pinnedPayload.item?.localPhotoPath,
      );

      final resolvedPinned = WidgetPinnedPayload(
        item: resolvedPinnedItem,
        theme: resolvedTheme,
        customTitle: payload.pinnedPayload.customTitle ?? resolvedStyle.customTitle,
        updatedAtIso: payload.pinnedPayload.updatedAtIso,
      );
      final resolvedUpcoming = WidgetUpcomingListPayload(
        todayLabel: payload.upcomingPayload.todayLabel,
        items: payload.upcomingPayload.items,
        theme: resolvedTheme.copyWith(widgetType: WidgetTypes.upcomingList),
        updatedAtIso: payload.upcomingPayload.updatedAtIso,
      );

      // 1. 확장형 JSON 페이로드 + 스타일 설정 + 캘린더 일정 페이로드 저장
      await bridge.save(
        HomeWidgetKeys.pinnedDdayPayload,
        resolvedPinned.toJsonString(),
      );
      await bridge.save(
        HomeWidgetKeys.upcomingListPayload,
        resolvedUpcoming.toJsonString(),
      );
      await bridge.save(
        HomeWidgetKeys.allDdaysPayload,
        payload.allDdaysJson,
      );
      await bridge.save(
        HomeWidgetKeys.widgetThemeConfig,
        resolvedTheme.toJsonString(),
      );
      await bridge.save(
        HomeWidgetKeys.widgetStyleConfig,
        resolvedStyle.toJsonString(),
      );
      if (payload.calendarPayload != null) {
        final resolvedCalendar = WidgetCalendarPayload(
          todayIso: payload.calendarPayload!.todayIso,
          todayLabel: payload.calendarPayload!.todayLabel,
          monthLabel: payload.calendarPayload!.monthLabel,
          weekRangeLabel: payload.calendarPayload!.weekRangeLabel,
          myEventsOnly: resolvedStyle.myEventsOnly,
          events: payload.calendarPayload!.events,
          style: resolvedStyle,
          updatedAtIso: payload.calendarPayload!.updatedAtIso,
        );
        await bridge.save(
          HomeWidgetKeys.calendarEventsPayload,
          resolvedCalendar.toJsonString(),
        );
      }

      // 2. 기존 호환 키 + 렌더링 아이콘/사진 경로 저장
      final main = payload.legacySnapshot.main;
      await bridge.save(
        HomeWidgetKeys.title,
        resolvedPinned.customTitle ?? resolvedPinnedItem?.title ?? main?.title,
      );
      await bridge.save(
        HomeWidgetKeys.date,
        resolvedPinnedItem?.targetDateIso ?? main?.isoDate,
      );
      await bridge.save(
        HomeWidgetKeys.list,
        payload.legacySnapshot.upcomingJson,
      );
      await bridge.save(HomeWidgetKeys.photoPath, resolvedPhotoPath);

      final iconKey = payload.legacySnapshot.iconKey;
      if (iconKey.startsWith(HaruChipIconRegistry.filePrefix)) {
        await bridge.save(HomeWidgetKeys.iconPath, await _filePath(iconKey));
      } else {
        await bridge.renderSvgIcon(
          HomeWidgetKeys.iconPath,
          HaruChipIconRegistry.getAssetPath(iconKey),
        );
      }

      // 3. Android & iOS 네이티브 위젯 갱신 트리거
      await bridge.updateWidgets();
      _lastSyncedFingerprint = fp;
      _lastPushed = payload.legacySnapshot;
    } catch (e) {
      developer.log(
        'home widget syncAll skipped: $e',
        name: 'Haruchip.HomeWidget',
      );
    }
  }

  Future<String?> _resolveThemePhotoPath(String? rawKeyOrPath) async {
    if (rawKeyOrPath == null || rawKeyOrPath.trim().isEmpty) return null;
    if (rawKeyOrPath.startsWith(HaruChipIconRegistry.filePrefix)) {
      return _filePath(rawKeyOrPath);
    }
    return null;
  }

  Future<String?> _filePath(String? key) async {
    if (key == null) return null;
    final file = await resolvePhoto(key);
    return file?.path;
  }
}
