import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:home_widget/home_widget.dart';

import '../icons/haruchip_icon_registry.dart';
import '../models/widget_config_model.dart';
import '../utils/safe_image_widget.dart';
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

  // --- 위젯 크기별 / 개별 appWidgetId별 독립 설정 키 ---
  static String styleConfigKeyForSize(String sizeKey) =>
      'widget_style_config_${WidgetSizeKeys.normalize(sizeKey)}';
  static String pinnedPayloadKeyForSize(String sizeKey) =>
      'pinned_dday_payload_${WidgetSizeKeys.normalize(sizeKey)}';
  static String styleConfigKeyForInstance(String appWidgetId) =>
      'widget_instance_style_$appWidgetId';
  static String pinnedPayloadKeyForInstance(String appWidgetId) =>
      'widget_instance_pinned_$appWidgetId';

  // --- 기존 호환 단건 키 (하위 호환 + 이미지 렌더링 경로) ---
  static const title = 'haruchip_title';
  static const date = 'haruchip_date'; // yyyy-MM-dd — 자정 자동 재계산용
  static const iconPath = 'haruchip_icon_path'; // PNG 또는 사진 파일 절대 경로
  static const iconKey = 'haruchip_icon_key'; // 선택된 아이콘 키/이모지
  static const iconEmoji = 'haruchip_icon_emoji'; // 이모지 텍스트 직접 렌더링용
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
    this.perSizeStyles = const {},
    this.perSizePinnedPayloads = const {},
    this.perInstanceStyles = const {},
    this.perInstancePinnedPayloads = const {},
  });

  final WidgetPinnedPayload pinnedPayload;
  final WidgetUpcomingListPayload upcomingPayload;
  final List<WidgetDdayItem> allDdays;
  final HomeWidgetSnapshot legacySnapshot;
  final WidgetThemeConfig themeConfig;
  final WidgetCalendarPayload? calendarPayload;
  final WidgetStyleConfig? styleConfig;
  final Map<String, WidgetStyleConfig> perSizeStyles;
  final Map<String, WidgetPinnedPayload> perSizePinnedPayloads;
  final Map<String, WidgetStyleConfig> perInstanceStyles;
  final Map<String, WidgetPinnedPayload> perInstancePinnedPayloads;

  WidgetStyleConfig get effectiveStyle =>
      styleConfig ?? WidgetStyleConfig.fromThemeConfig(themeConfig);

  String get allDdaysJson =>
      jsonEncode(allDdays.map((e) => e.toJson()).toList());

  static String? _compactPhotoToken(String? value) {
    if (value == null) return null;
    if (isDataImageUri(value)) {
      return 'data_uri:${value.length}:${value.hashCode}';
    }
    return value;
  }

  static Map<String, dynamic> _compactItemJson(WidgetDdayItem item) {
    final map = item.toJson();
    final photo = map['categoryBgPhotoKey'];
    if (photo is String && isDataImageUri(photo)) {
      map['categoryBgPhotoKey'] = _compactPhotoToken(photo);
    }
    return map;
  }

  static Map<String, dynamic> _compactConfigJson(Map<String, dynamic> map) {
    for (final key in const [
      'backgroundImagePath',
      'categoryBackgroundPhotoPath',
    ]) {
      final v = map[key];
      if (v is String && isDataImageUri(v)) {
        map[key] = _compactPhotoToken(v);
      }
    }
    return map;
  }

  static final Expando<String> _fingerprintCache =
      Expando<String>('HomeWidgetSyncPayload.fingerprint');

  /// 페이로드 내용 지문(중복 전송 방지용 — `updatedAt` 타임스탬프는 제외하고 비교).
  /// 대용량 Base64 Data URI는 길이·해시 요약 토큰으로 치환하고 인스턴스별로 메모이제이션해
  /// UI 스레드 JSON 직렬화 반복 부하를 차단한다.
  String get fingerprint {
    final cached = _fingerprintCache[this];
    if (cached != null) return cached;
    final computed = jsonEncode({
      'pinnedItem': pinnedPayload.item != null
          ? _compactItemJson(pinnedPayload.item!)
          : null,
      'pinnedCustomTitle': pinnedPayload.customTitle,
      'pinnedTheme': _compactConfigJson(pinnedPayload.theme.toJson()),
      'todayLabel': upcomingPayload.todayLabel,
      'upcoming': upcomingPayload.items.map(_compactItemJson).toList(),
      'upcomingTheme': _compactConfigJson(upcomingPayload.theme.toJson()),
      'allDdays': allDdays.map(_compactItemJson).toList(),
      'style': _compactConfigJson(effectiveStyle.toJson()),
      'perSizeStyles': {
        for (final k in (perSizeStyles.keys.toList()..sort()))
          k: _compactConfigJson(perSizeStyles[k]!.toJson()),
      },
      'perSizePinned': {
        for (final k in (perSizePinnedPayloads.keys.toList()..sort()))
          k: {
            'item': perSizePinnedPayloads[k]!.item != null
                ? _compactItemJson(perSizePinnedPayloads[k]!.item!)
                : null,
            'customTitle': perSizePinnedPayloads[k]!.customTitle,
          },
      },
      'perInstanceStyles': {
        for (final k in (perInstanceStyles.keys.toList()..sort()))
          k: _compactConfigJson(perInstanceStyles[k]!.toJson()),
      },
      'perInstancePinned': {
        for (final k in (perInstancePinnedPayloads.keys.toList()..sort()))
          k: {
            'item': perInstancePinnedPayloads[k]!.item != null
                ? _compactItemJson(perInstancePinnedPayloads[k]!.item!)
                : null,
            'customTitle': perInstancePinnedPayloads[k]!.customTitle,
          },
      },
      'calendarToday': calendarPayload?.todayIso,
      'calendarMyOnly': calendarPayload?.myEventsOnly,
      'calendarEvents':
          calendarPayload?.events.map((e) => e.toJson()).toList(),
      'iconKey': legacySnapshot.iconKey,
      'photoKey': _compactPhotoToken(legacySnapshot.photoKey),
    });
    _fingerprintCache[this] = computed;
    return computed;
  }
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

  static const Duration _opTimeout = Duration(seconds: 3);
  static bool _appGroupConfigured = false;
  static final Map<String, String?> _lastSavedValues = <String, String?>{};
  static final Map<String, String> _renderedSvgAssetByKey = <String, String>{};
  static final Map<String, String> _renderedSvgPathByKey = <String, String>{};

  /// `force: true` 동기화 또는 로그아웃 초기화 시 메모리 캐시를 비워 네이티브 저장소 재기록을 보장한다.
  static void clearCache() {
    _lastSavedValues.clear();
  }

  Future<void> _ensureAppGroupConfigured() async {
    if (_appGroupConfigured) return;
    if (!kIsWeb && Platform.isIOS) {
      await HomeWidget.setAppGroupId(HomeWidgetKeys.appGroupId)
          .timeout(_opTimeout);
    }
    _appGroupConfigured = true;
  }

  @override
  Future<void> save(String key, String? value) async {
    await _ensureAppGroupConfigured();
    if (_lastSavedValues.containsKey(key) && _lastSavedValues[key] == value) {
      return;
    }
    // deleteFile: false — 값을 비울 때 이전 경로의 원본 사용자 사진 파일을 지우지 않는다
    await HomeWidget.saveWidgetData<String>(key, value, deleteFile: false)
        .timeout(_opTimeout);
    _lastSavedValues[key] = value;
  }

  @override
  Future<String?> renderSvgIcon(String key, String assetPath) async {
    await _ensureAppGroupConfigured();
    final cachedPath = _renderedSvgPathByKey[key];
    if (_renderedSvgAssetByKey[key] == assetPath &&
        cachedPath != null &&
        await File(cachedPath).exists()) {
      return cachedPath;
    }

    // HomeWidget.renderFlutterWidget() 대신 vector_graphics 직접 디코딩으로
    // implicitView 오프스크린 RenderView/FocusManager 생성 및 GPU 리소스 누수를 방지한다.
    // 96px은 위젯 아이콘(24~36dp)에 충분한 고해상도이면서 GPU readback/PNG 압축 비용을 1/4로 줄인다.
    const int targetPx = 96;
    PictureInfo? pictureInfo;
    ui.Picture? scaledPicture;
    ui.Image? image;
    try {
      pictureInfo = await vg
          .loadPicture(SvgAssetLoader(assetPath), null)
          .timeout(_opTimeout);
      final srcSize = pictureInfo.size;
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      if (srcSize.width > 0 && srcSize.height > 0) {
        final maxDim =
            srcSize.width > srcSize.height ? srcSize.width : srcSize.height;
        final scale = targetPx / maxDim;
        final dx = (targetPx - srcSize.width * scale) / 2.0;
        final dy = (targetPx - srcSize.height * scale) / 2.0;
        canvas.translate(dx, dy);
        canvas.scale(scale, scale);
      }
      canvas.drawPicture(pictureInfo.picture);
      scaledPicture = recorder.endRecording();
      image = await scaledPicture
          .toImage(targetPx, targetPx)
          .timeout(_opTimeout);
      final byteData = await image
          .toByteData(format: ui.ImageByteFormat.png)
          .timeout(_opTimeout);
      if (byteData == null || byteData.lengthInBytes == 0) return null;
      final savedPath = await HomeWidget.saveFile(
        key,
        byteData.buffer.asUint8List(),
        extension: 'png',
      ).timeout(_opTimeout);
      _renderedSvgAssetByKey[key] = assetPath;
      _renderedSvgPathByKey[key] = savedPath;
      _lastSavedValues[key] = savedPath;
      return savedPath;
    } finally {
      image?.dispose();
      scaledPicture?.dispose();
      pictureInfo?.picture.dispose();
    }
  }

  Future<void> _safeUpdate({
    String? qualifiedAndroidName,
    String? iOSName,
  }) async {
    try {
      await HomeWidget.updateWidget(
        qualifiedAndroidName: qualifiedAndroidName,
        iOSName: iOSName,
      ).timeout(_opTimeout);
    } catch (_) {
      // 개별 위젯이 아직 등록/배치되지 않은 경우에도 나머지 위젯 갱신 계속 진행
    }
  }

  @override
  Future<void> updateWidgets() async {
    await _ensureAppGroupConfigured();
    const targets = <({String android, String ios})>[
      (
        android: HomeWidgetKeys.androidDdayWidget,
        ios: HomeWidgetKeys.iosDdayWidget,
      ),
      (
        android: HomeWidgetKeys.androidTodayWidget,
        ios: HomeWidgetKeys.iosTodayWidget,
      ),
      (
        android: HomeWidgetKeys.androidTodayMiniCalWidget,
        ios: HomeWidgetKeys.iosTodayMiniCalWidget,
      ),
      (
        android: HomeWidgetKeys.androidWeekWidget,
        ios: HomeWidgetKeys.iosWeekWidget,
      ),
      (
        android: HomeWidgetKeys.androidMonthWidget,
        ios: HomeWidgetKeys.iosMonthWidget,
      ),
      (
        android: HomeWidgetKeys.androidLockSummaryWidget,
        ios: HomeWidgetKeys.iosLockScreenWidget,
      ),
      (
        android: HomeWidgetKeys.androidListWidget,
        ios: HomeWidgetKeys.iosListWidget,
      ),
    ];
    for (final target in targets) {
      await _safeUpdate(
        qualifiedAndroidName: target.android,
        iOSName: target.ios,
      );
      // 브로드캐스트 간 1프레임 양보해 Android 메인 스레드 ANR 방지
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    // Android: 설치된 모든 홈·잠금화면 위젯 인스턴스를 AppWidgetManager로 즉시 직접 갱신
    if (!kIsWeb && Platform.isAndroid) {
      try {
        await const MethodChannel('com.haruchip.app/widget_nav')
            .invokeMethod<bool>('refreshAllWidgets')
            .timeout(_opTimeout);
      } catch (_) {
        // 테스트 환경이나 채널 미등록 시 무시
      }
    }
  }
}

/// 앱 내 활성 D-Day 목록, 캘린더 일정, [WidgetStyleConfig]/[WidgetThemeConfig] 설정을
/// Android/iOS 네이티브 위젯 공유 스토리지로 동기화하는 서비스.
class HomeWidgetSyncService {
  HomeWidgetSyncService({
    HomeWidgetBridge? bridge,
    this.resolvePhoto = HaruChipIconSandbox.resolveSafeSandboxFile,
  }) : bridge = bridge ?? const PluginHomeWidgetBridge();

  /// 앱 전역 공유 인스턴스 — 중복 지문 스킵 및 SVG 아이콘 캐시를 전역 유지한다.
  static final HomeWidgetSyncService shared = HomeWidgetSyncService();

  final HomeWidgetBridge bridge;

  /// `file:` 키 → 앱 샌드박스 안의 실제 파일 (경로 조작 차단은 레지스트리가 담당)
  final Future<File?> Function(String key) resolvePhoto;

  HomeWidgetSnapshot? _lastPushed;
  String? _lastSyncedFingerprint;
  final Set<String> _cachedExtraIconKeys = <String>{};
  final List<String> _pendingExtraIconQueue = <String>[];
  bool _extraIconPrewarmRunning = false;

  static WidgetDdayItem _sanitizeItemForNativeStorage(
    WidgetDdayItem item, {
    String? pinnedRawCategoryPhoto,
    String? resolvedCategoryPhotoPath,
  }) {
    final raw = item.categoryBgPhotoKey;
    if (raw == null || !isDataImageUri(raw)) return item;
    final replacement = (pinnedRawCategoryPhoto != null &&
            raw == pinnedRawCategoryPhoto)
        ? resolvedCategoryPhotoPath
        : null;
    return WidgetDdayItem(
      id: item.id,
      categoryId: item.categoryId,
      categoryKey: item.categoryKey,
      categoryName: item.categoryName,
      title: item.title,
      targetDateIso: item.targetDateIso,
      ddayText: item.ddayText,
      isCountUp: item.isCountUp,
      accentColorHex: item.accentColorHex,
      iconKey: item.iconKey,
      localPhotoPath: item.localPhotoPath,
      categoryBgColorHex: item.categoryBgColorHex,
      categoryBorderColorHex: item.categoryBorderColorHex,
      categoryAccentTextColorHex: item.categoryAccentTextColorHex,
      categoryBgPhotoKey: replacement,
      subtitle: item.subtitle,
      progressRatio: item.progressRatio,
    );
  }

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
    if (force && bridge is PluginHomeWidgetBridge) {
      PluginHomeWidgetBridge.clearCache();
    }

    try {
      final resolvedUserPhotoPath = await _resolveThemePhotoPath(
        payload.effectiveStyle.backgroundImagePath ??
            payload.legacySnapshot.photoKey,
      );
      final resolvedCategoryPhotoPath = await _resolveThemePhotoPath(
        payload.effectiveStyle.categoryBackgroundPhotoPath ??
            payload.pinnedPayload.item?.categoryBgPhotoKey,
      );

      final isCategoryPhotoPreset = payload.effectiveStyle.themePreset ==
          WidgetThemePresetKeys.categoryPhoto;
      final isUserPhotoPreset =
          payload.effectiveStyle.themePreset == WidgetThemePresetKeys.photo;

      final hasCategoryTintFallback =
          payload.effectiveStyle.categoryBackgroundColorHex != null &&
              payload.effectiveStyle.categoryBackgroundColorHex!
                  .trim()
                  .isNotEmpty;

      // 사진 파일이 삭제되었거나 유실된 경우 크래시 없이 카테고리 틴트색 또는 화이트로 안전 폴백
      final resolvedPreset = isUserPhotoPreset && resolvedUserPhotoPath == null
          ? (hasCategoryTintFallback
              ? WidgetThemePresetKeys.categoryColor
              : WidgetThemePresetKeys.white)
          : (isCategoryPhotoPreset && resolvedCategoryPhotoPath == null
              ? (hasCategoryTintFallback
                  ? WidgetThemePresetKeys.categoryColor
                  : WidgetThemePresetKeys.white)
              : payload.effectiveStyle.themePreset);

      final activePhotoPath = isCategoryPhotoPreset
          ? resolvedCategoryPhotoPath
          : (isUserPhotoPreset ? resolvedUserPhotoPath : null);

      final resolvedStyle = payload.effectiveStyle.copyWith(
        themePreset: resolvedPreset,
        backgroundImagePath: resolvedUserPhotoPath,
        clearBackgroundImagePath: resolvedUserPhotoPath == null,
        categoryBackgroundPhotoPath: resolvedCategoryPhotoPath,
        clearCategoryBackgroundPhotoPath: resolvedCategoryPhotoPath == null,
      );

      final resolvedTheme = payload.themeConfig.copyWith(
        backgroundImagePath: activePhotoPath,
        clearBackgroundImagePath: activePhotoPath == null,
        backgroundType: switch (resolvedStyle.themePreset) {
          WidgetThemePresetKeys.photo =>
            resolvedUserPhotoPath != null
                ? WidgetBackgroundTypes.photo
                : WidgetBackgroundTypes.solid,
          WidgetThemePresetKeys.categoryPhoto =>
            resolvedCategoryPhotoPath != null
                ? WidgetBackgroundTypes.categoryPhoto
                : WidgetBackgroundTypes.categoryColor,
          WidgetThemePresetKeys.categoryColor =>
            WidgetBackgroundTypes.categoryColor,
          WidgetThemePresetKeys.glass => WidgetBackgroundTypes.glass,
          WidgetThemePresetKeys.customColor => WidgetBackgroundTypes.solid,
          _ => WidgetBackgroundTypes.solid,
        },
        backgroundColorHex: resolvedStyle.resolvedBackgroundColorHex(),
        textColorHex: resolvedStyle.resolvedTextColorHex(),
        borderColorHex: resolvedStyle.resolvedBorderColorHex(),
        opacity: resolvedStyle.opacity,
        textColorMode: resolvedStyle.textColorMode,
        customTextColorHex: resolvedStyle.customTextColorHex,
        myEventsOnly: resolvedStyle.myEventsOnly,
        customTitle: resolvedStyle.customTitle,
        clearCustomTitle: resolvedStyle.customTitle == null,
      );

      final pinnedRawCatPhoto = payload.pinnedPayload.item?.categoryBgPhotoKey;
      final resolvedPinnedItem = payload.pinnedPayload.item == null
          ? null
          : _sanitizeItemForNativeStorage(
              payload.pinnedPayload.item!.copyWith(
                localPhotoPath: activePhotoPath ??
                    payload.pinnedPayload.item?.localPhotoPath,
              ),
              pinnedRawCategoryPhoto: pinnedRawCatPhoto,
              resolvedCategoryPhotoPath: resolvedCategoryPhotoPath,
            );

      final sanitizedUpcomingItems = payload.upcomingPayload.items
          .map(
            (item) => _sanitizeItemForNativeStorage(
              item,
              pinnedRawCategoryPhoto: pinnedRawCatPhoto,
              resolvedCategoryPhotoPath: resolvedCategoryPhotoPath,
            ),
          )
          .toList();
      final sanitizedAllDdays = payload.allDdays
          .map(
            (item) => _sanitizeItemForNativeStorage(
              item,
              pinnedRawCategoryPhoto: pinnedRawCatPhoto,
              resolvedCategoryPhotoPath: resolvedCategoryPhotoPath,
            ),
          )
          .toList();

      final resolvedPinned = WidgetPinnedPayload(
        item: resolvedPinnedItem,
        theme: resolvedTheme,
        customTitle: payload.pinnedPayload.customTitle ?? resolvedStyle.customTitle,
        updatedAtIso: payload.pinnedPayload.updatedAtIso,
      );
      final resolvedUpcoming = WidgetUpcomingListPayload(
        todayLabel: payload.upcomingPayload.todayLabel,
        items: sanitizedUpcomingItems,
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
        jsonEncode(sanitizedAllDdays.map((e) => e.toJson()).toList()),
      );
      await bridge.save(
        HomeWidgetKeys.widgetThemeConfig,
        resolvedTheme.toJsonString(),
      );
      await bridge.save(
        HomeWidgetKeys.widgetStyleConfig,
        resolvedStyle.toJsonString(),
      );

      // 1-b. 위젯 크기별 / 개별 appWidgetId별 독립 스타일·고정 페이로드 저장
      Future<void> saveSlotEntries({
        required Map<String, WidgetStyleConfig> stylesMap,
        required Map<String, WidgetPinnedPayload> pinnedMap,
        required String Function(String key) styleKeyOf,
        required String Function(String key) pinnedKeyOf,
      }) async {
        for (final entry in stylesMap.entries) {
          final slotStyle = entry.value;
          final slotPinned = pinnedMap[entry.key];
          final slotUserPhoto = await _resolveThemePhotoPath(
            slotStyle.backgroundImagePath,
          );
          final slotCatPhoto = await _resolveThemePhotoPath(
            slotStyle.categoryBackgroundPhotoPath ??
                slotPinned?.item?.categoryBgPhotoKey,
          );
          final isSlotCatPhoto =
              slotStyle.themePreset == WidgetThemePresetKeys.categoryPhoto;
          final isSlotUserPhoto =
              slotStyle.themePreset == WidgetThemePresetKeys.photo;
          final hasSlotCatTint =
              slotStyle.categoryBackgroundColorHex != null &&
                  slotStyle.categoryBackgroundColorHex!.trim().isNotEmpty;
          final slotPreset = isSlotUserPhoto && slotUserPhoto == null
              ? (hasSlotCatTint
                  ? WidgetThemePresetKeys.categoryColor
                  : WidgetThemePresetKeys.white)
              : (isSlotCatPhoto && slotCatPhoto == null
                  ? (hasSlotCatTint
                      ? WidgetThemePresetKeys.categoryColor
                      : WidgetThemePresetKeys.white)
                  : slotStyle.themePreset);
          final slotActivePhoto = isSlotCatPhoto
              ? slotCatPhoto
              : (isSlotUserPhoto ? slotUserPhoto : null);
          final resolvedSlotStyle = slotStyle.copyWith(
            themePreset: slotPreset,
            backgroundImagePath: slotUserPhoto,
            clearBackgroundImagePath: slotUserPhoto == null,
            categoryBackgroundPhotoPath: slotCatPhoto,
            clearCategoryBackgroundPhotoPath: slotCatPhoto == null,
          );
          await bridge.save(
            styleKeyOf(entry.key),
            resolvedSlotStyle.toJsonString(),
          );
          if (slotPinned != null) {
            final rawSlotCatPhoto = slotPinned.item?.categoryBgPhotoKey;
            final resolvedSlotItem = slotPinned.item == null
                ? null
                : _sanitizeItemForNativeStorage(
                    slotPinned.item!.copyWith(
                      localPhotoPath:
                          slotActivePhoto ?? slotPinned.item?.localPhotoPath,
                    ),
                    pinnedRawCategoryPhoto: rawSlotCatPhoto,
                    resolvedCategoryPhotoPath: slotCatPhoto,
                  );
            final resolvedSlotPinned = WidgetPinnedPayload(
              item: resolvedSlotItem,
              theme: resolvedSlotStyle.toThemeConfig(
                pinnedItemId: resolvedSlotItem?.id,
                pinnedCategoryId: resolvedSlotStyle.selectedCategoryId ??
                    resolvedSlotItem?.categoryId,
              ),
              customTitle:
                  slotPinned.customTitle ?? resolvedSlotStyle.customTitle,
              updatedAtIso: slotPinned.updatedAtIso,
            );
            await bridge.save(
              pinnedKeyOf(entry.key),
              resolvedSlotPinned.toJsonString(),
            );
          }
        }
      }

      await saveSlotEntries(
        stylesMap: payload.perSizeStyles,
        pinnedMap: payload.perSizePinnedPayloads,
        styleKeyOf: HomeWidgetKeys.styleConfigKeyForSize,
        pinnedKeyOf: HomeWidgetKeys.pinnedPayloadKeyForSize,
      );
      await saveSlotEntries(
        stylesMap: payload.perInstanceStyles,
        pinnedMap: payload.perInstancePinnedPayloads,
        styleKeyOf: HomeWidgetKeys.styleConfigKeyForInstance,
        pinnedKeyOf: HomeWidgetKeys.pinnedPayloadKeyForInstance,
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
      await bridge.save(HomeWidgetKeys.photoPath, activePhotoPath);

      final iconKey = payload.legacySnapshot.iconKey;
      await bridge.save(HomeWidgetKeys.iconKey, iconKey);
      if (iconKey.startsWith(HaruChipIconRegistry.filePrefix)) {
        await bridge.save(HomeWidgetKeys.iconEmoji, null);
        await bridge.save(HomeWidgetKeys.iconPath, await _filePath(iconKey));
      } else if (HaruChipIconRegistry.isSafeRegistryKey(iconKey)) {
        await bridge.save(HomeWidgetKeys.iconEmoji, null);
        await bridge.renderSvgIcon(
          HomeWidgetKeys.iconPath,
          HaruChipIconRegistry.getAssetPath(iconKey),
        );
      } else if (!HaruChipIconRegistry.isAssetKeyAttempt(iconKey) &&
          iconKey.trim().isNotEmpty) {
        // 이모지 직접 표시 (네이티브에서 이모지 텍스트/비트맵으로 렌더링)
        await bridge.save(HomeWidgetKeys.iconEmoji, iconKey.trim());
        await bridge.save(HomeWidgetKeys.iconPath, null);
      } else {
        await bridge.save(HomeWidgetKeys.iconEmoji, null);
        await bridge.renderSvgIcon(
          HomeWidgetKeys.iconPath,
          HaruChipIconRegistry.getAssetPath(HaruChipIconRegistry.defaultIconKey),
        );
      }

      // 3. Android & iOS 네이티브 위젯 갱신 트리거
      await bridge.updateWidgets();
      _lastSyncedFingerprint = fp;
      _lastPushed = payload.legacySnapshot;

      // Android 개별 위젯 선택 시 쓸 추가 아이콘은 syncAll을 블로킹하지 않고
      // 천천히(150ms 간격) 백그라운드 프리워밍한다.
      final uniqueItemIcons = <String>[];
      for (final item in payload.allDdays) {
        final k = item.iconKey?.trim();
        if (k != null &&
            k.isNotEmpty &&
            k != iconKey &&
            HaruChipIconRegistry.isSafeRegistryKey(k) &&
            !_cachedExtraIconKeys.contains(k) &&
            !uniqueItemIcons.contains(k)) {
          uniqueItemIcons.add(k);
          if (uniqueItemIcons.length >= 12) break;
        }
      }
      if (uniqueItemIcons.isNotEmpty) {
        _scheduleExtraIconPrewarm(uniqueItemIcons);
      }
    } catch (e) {
      developer.log(
        'home widget syncAll skipped: $e',
        name: 'Haruchip.HomeWidget',
      );
    }
  }

  void _scheduleExtraIconPrewarm(List<String> keys) {
    for (final key in keys) {
      if (!_cachedExtraIconKeys.contains(key) &&
          !_pendingExtraIconQueue.contains(key)) {
        _pendingExtraIconQueue.add(key);
      }
    }
    if (_extraIconPrewarmRunning) return;
    _extraIconPrewarmRunning = true;
    unawaited(_drainExtraIconPrewarmQueue());
  }

  Future<void> _drainExtraIconPrewarmQueue() async {
    try {
      while (_pendingExtraIconQueue.isNotEmpty) {
        final nextKey = _pendingExtraIconQueue.removeAt(0);
        if (!_cachedExtraIconKeys.add(nextKey)) continue;
        // GPU/메인 스레드 점유를 막기 위해 아이콘당 150ms 간격으로 분산 렌더링
        await Future<void>.delayed(const Duration(milliseconds: 150));
        try {
          await bridge.renderSvgIcon(
            'haruchip_icon_$nextKey',
            HaruChipIconRegistry.getAssetPath(nextKey),
          );
        } catch (_) {
          _cachedExtraIconKeys.remove(nextKey);
        }
      }
    } finally {
      _extraIconPrewarmRunning = false;
    }
  }

  /// 배경 사진 키/URI(`file:`, `data:image/...;base64,`, 로컬 파일)를
  /// 위젯이 저메모리로 읽을 수 있는 리사이징·캐시된 로컬 파일 경로로 변환한다.
  Future<String?> _resolveThemePhotoPath(String? rawKeyOrPath) async {
    if (rawKeyOrPath == null || rawKeyOrPath.trim().isEmpty) return null;
    final trimmed = rawKeyOrPath.trim();
    try {
      if (trimmed.startsWith(HaruChipIconRegistry.filePrefix)) {
        return _filePath(trimmed);
      }
      if (isDataImageUri(trimmed)) {
        return await _cacheDataUriImage(trimmed);
      }
      if (!kIsWeb &&
          !trimmed.contains('..') &&
          !trimmed.startsWith('http://') &&
          !trimmed.startsWith('https://')) {
        final f = File(trimmed);
        if (await f.exists()) return f.path;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// Base64 Data URI(카테고리 꾸미기 사진)를 최대 420px 저용량 PNG로 리사이징 후 로컬 캐싱한다.
  Future<String?> _cacheDataUriImage(String dataUri) async {
    if (kIsWeb) return null;
    try {
      final bytes = decodeDataImageUri(dataUri);
      if (bytes == null || bytes.isEmpty) return null;
      final hash = Object.hash(dataUri.length, dataUri.hashCode).abs();
      final cacheFile = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}haruchip_widget_cat_bg_$hash.png',
      );
      if (await cacheFile.exists() && (await cacheFile.length()) > 0) {
        return cacheFile.path;
      }

      // 가능하면 dart:ui로 최대 420px로 저용량 리사이징, 실패 시 원본 바이트 안전 폴백
      ui.Codec? codec;
      ui.FrameInfo? frame;
      try {
        codec = await ui
            .instantiateImageCodec(bytes, targetWidth: 420)
            .timeout(const Duration(seconds: 3));
        frame = await codec.getNextFrame().timeout(const Duration(seconds: 3));
        final byteData = await frame.image
            .toByteData(format: ui.ImageByteFormat.png)
            .timeout(const Duration(seconds: 3));
        if (byteData != null && byteData.lengthInBytes > 0) {
          await cacheFile.writeAsBytes(
            byteData.buffer.asUint8List(),
            flush: true,
          );
          return cacheFile.path;
        }
      } catch (_) {
        // 헤드리스 테스트 환경 등 코덱 불가 시 원본 크기 안전 제한(2MB 이하) 후 저장
        if (bytes.length <= 2 * 1024 * 1024) {
          await cacheFile.writeAsBytes(bytes, flush: true);
          return cacheFile.path;
        }
      } finally {
        frame?.image.dispose();
        codec?.dispose();
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  /// Android 특정 위젯 인스턴스에 네이티브 설정 창에서 임시 지정했던 단순 배경 오버라이드(`화이트`/`투명`)를 해제한다.
  /// (앱 시뮬레이터에서 해당 위젯을 직접 꾸미고 `[위젯에 적용]`을 누를 때 즉시 반영되도록 보장)
  Future<void> clearNativeInstanceStyleOverride(int appWidgetId) async {
    if (kIsWeb || !Platform.isAndroid || appWidgetId <= 0) return;
    if (bridge is PluginHomeWidgetBridge) {
      PluginHomeWidgetBridge.clearCache();
    }
    try {
      await const MethodChannel('com.haruchip.app/widget_nav')
          .invokeMethod<bool>('clearWidgetStyleOverride', {
            'appWidgetId': appWidgetId,
          })
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      // 테스트 환경이나 채널 미등록 시 무시
    }
  }

  /// 로그아웃/회원 탈퇴 시 네이티브 홈·잠금화면 위젯 공유 저장소를 모두 비우고 즉시 갱신한다.
  Future<void> clearAllNativeData() async {
    _lastSyncedFingerprint = null;
    _lastPushed = null;
    if (bridge is PluginHomeWidgetBridge) {
      PluginHomeWidgetBridge.clearCache();
    }
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      const staticKeys = <String>[
        HomeWidgetKeys.pinnedDdayPayload,
        HomeWidgetKeys.upcomingListPayload,
        HomeWidgetKeys.allDdaysPayload,
        HomeWidgetKeys.widgetThemeConfig,
        HomeWidgetKeys.widgetStyleConfig,
        HomeWidgetKeys.calendarEventsPayload,
        HomeWidgetKeys.title,
        HomeWidgetKeys.date,
        HomeWidgetKeys.iconPath,
        HomeWidgetKeys.iconKey,
        HomeWidgetKeys.iconEmoji,
        HomeWidgetKeys.photoPath,
        HomeWidgetKeys.list,
      ];
      for (final key in staticKeys) {
        await bridge.save(key, null);
      }
      for (final sizeKey in WidgetSizeKeys.ordered) {
        await bridge.save(HomeWidgetKeys.styleConfigKeyForSize(sizeKey), null);
        await bridge.save(HomeWidgetKeys.pinnedPayloadKeyForSize(sizeKey), null);
      }
      if (Platform.isAndroid) {
        try {
          await const MethodChannel('com.haruchip.app/widget_nav')
              .invokeMethod<bool>('clearAllWidgetInstanceData')
              .timeout(const Duration(seconds: 2));
        } catch (_) {}
      }
      await bridge.updateWidgets();
    } catch (_) {
      // 테스트·미지원 환경 무시
    }
  }

  Future<String?> _filePath(String? key) async {
    if (key == null) return null;
    final file = await resolvePhoto(key);
    return file?.path;
  }
}
