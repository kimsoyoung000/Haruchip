import 'dart:developer' as developer;
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:home_widget/home_widget.dart';

import '../../../core/icons/haruchip_icon_registry.dart';
import '../logic/home_widget_data.dart';

/// 네이티브 위젯(Android `HaruchipDdayWidget`/`HaruchipListWidget`)과 주고받는 저장 키.
/// Kotlin 쪽 `HaruchipWidgetKeys` 와 반드시 같아야 한다.
abstract final class HomeWidgetKeys {
  static const title = 'haruchip_title';
  static const date = 'haruchip_date'; // yyyy-MM-dd — 위젯이 날짜가 바뀌면 직접 D-Day 재계산
  static const iconPath = 'haruchip_icon_path'; // PNG 또는 사진 파일 절대 경로
  static const photoPath = 'haruchip_photo_path'; // 2x2 배경 사진 파일 절대 경로
  static const list = 'haruchip_list'; // [{"t":제목,"d":"yyyy-MM-dd"}, ...] 최대 4개

  static const androidDdayWidget = 'com.haruchip.app.HaruchipDdayWidget';
  static const androidListWidget = 'com.haruchip.app.HaruchipListWidget';
}

/// 플러그인 호출 계층 (테스트에서 가짜로 교체)
abstract class HomeWidgetBridge {
  Future<void> save(String key, String? value);

  /// SVG 아이콘을 위젯이 그릴 수 있는 PNG 로 렌더링해 [key] 에 경로를 저장하고 그 경로를 돌려준다.
  Future<String?> renderSvgIcon(String key, String assetPath);

  Future<void> updateWidgets();
}

class PluginHomeWidgetBridge implements HomeWidgetBridge {
  const PluginHomeWidgetBridge();

  @override
  Future<void> save(String key, String? value) async {
    // deleteFile: false — 값을 비울 때 이전 경로의 파일을 지우지 않는다 (사용자 사진 원본 보호)
    await HomeWidget.saveWidgetData<String>(key, value, deleteFile: false);
  }

  @override
  Future<String?> renderSvgIcon(String key, String assetPath) => HomeWidget.renderFlutterWidget(
        SizedBox(width: 96, height: 96, child: SvgPicture.asset(assetPath, fit: BoxFit.contain)),
        key: key,
        logicalSize: const Size(96, 96),
        pixelRatio: 2,
      );

  @override
  Future<void> updateWidgets() async {
    await HomeWidget.updateWidget(qualifiedAndroidName: HomeWidgetKeys.androidDdayWidget);
    await HomeWidget.updateWidget(qualifiedAndroidName: HomeWidgetKeys.androidListWidget);
  }
}

/// 위젯 내용([HomeWidgetSnapshot])을 네이티브 위젯 저장소에 써 넣고 위젯을 다시 그리게 한다.
/// 같은 내용은 다시 보내지 않는다. 실패해도 앱 동작에는 영향이 없다 (위젯만 이전 내용 유지).
class HomeWidgetSyncService {
  HomeWidgetSyncService({HomeWidgetBridge? bridge, this.resolvePhoto = HaruChipIconSandbox.resolveSafeSandboxFile})
      : bridge = bridge ?? const PluginHomeWidgetBridge();

  final HomeWidgetBridge bridge;

  /// `file:` 키 → 샌드박스 안의 실제 파일 (경로 조작 차단은 레지스트리가 담당)
  final Future<File?> Function(String key) resolvePhoto;

  HomeWidgetSnapshot? _lastPushed;

  Future<void> push(HomeWidgetSnapshot snapshot) async {
    if (snapshot == _lastPushed) return;
    try {
      final main = snapshot.main;
      await bridge.save(HomeWidgetKeys.title, main?.title);
      await bridge.save(HomeWidgetKeys.date, main?.isoDate);
      await bridge.save(HomeWidgetKeys.list, snapshot.upcomingJson);
      await bridge.save(HomeWidgetKeys.photoPath, await _filePath(snapshot.photoKey));

      if (snapshot.iconKey.startsWith(HaruChipIconRegistry.filePrefix)) {
        await bridge.save(HomeWidgetKeys.iconPath, await _filePath(snapshot.iconKey));
      } else {
        await bridge.renderSvgIcon(HomeWidgetKeys.iconPath, HaruChipIconRegistry.getAssetPath(snapshot.iconKey));
      }

      await bridge.updateWidgets();
      _lastPushed = snapshot;
    } catch (e) {
      // 데스크톱·웹·테스트(플러그인 없음) 또는 위젯 미설치 — 다음 변경 때 다시 시도
      developer.log('home widget update skipped: $e', name: 'Haruchip.HomeWidget');
    }
  }

  Future<String?> _filePath(String? key) async {
    if (key == null) return null;
    final file = await resolvePhoto(key);
    return file?.path;
  }
}
