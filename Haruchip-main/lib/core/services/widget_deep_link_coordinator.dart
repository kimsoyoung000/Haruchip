import 'package:flutter/material.dart';

import '../../features/widgets/screens/widget_simulator_screen.dart';
import '../../services/auth/auth_service.dart';

/// 홈 화면 위젯 설정(`앱에서 더 꾸미기` / `haruchip://widget-studio`) 딥링크 요청 정보.
@immutable
class WidgetStudioLaunchRequest {
  const WidgetStudioLaunchRequest({
    this.appWidgetId,
    this.sizeKey,
  });

  final int? appWidgetId;
  final String? sizeKey;

  factory WidgetStudioLaunchRequest.fromUri(Uri uri) {
    final rawId = uri.queryParameters['appWidgetId'];
    final parsedId = rawId != null ? int.tryParse(rawId.trim()) : null;
    final rawSize = uri.queryParameters['sizeKey']?.trim();
    return WidgetStudioLaunchRequest(
      appWidgetId: (parsedId != null && parsedId > 0) ? parsedId : null,
      sizeKey: (rawSize != null && rawSize.isNotEmpty) ? rawSize : null,
    );
  }

  factory WidgetStudioLaunchRequest.fromChannelArgs(Object? args) {
    if (args is Map) {
      final rawId = args['appWidgetId'];
      int? parsedId;
      if (rawId is int && rawId > 0) {
        parsedId = rawId;
      } else if (rawId is String) {
        final v = int.tryParse(rawId.trim());
        if (v != null && v > 0) parsedId = v;
      }
      final rawSize = args['sizeKey']?.toString().trim();
      return WidgetStudioLaunchRequest(
        appWidgetId: parsedId,
        sizeKey: (rawSize != null && rawSize.isNotEmpty) ? rawSize : null,
      );
    }
    return const WidgetStudioLaunchRequest();
  }

  bool sameTargetAs(WidgetStudioLaunchRequest? other) =>
      other != null &&
      other.appWidgetId == appWidgetId &&
      other.sizeKey == sizeKey;
}

/// 위젯 설정 딥링크와 [SplashScreen] 초기화 전환 사이의 레이스 컨디션 및 비로그인 우회를 방지하는 단일 조정자.
///
/// - 스플래시 완료 전 도착한 요청은 대기열에 보관했다가 로그인 세션이 확인된 뒤에만 연다.
/// - 비로그인 상태(`!AuthService.instance.isLoggedIn`)에서는 위젯 시뮬레이터 진입을 차단한다.
/// - `pushReplacement` 시 이전 화면 `dispose`가 새 화면 상태를 지우지 않도록 인스턴스 토큰 집합으로 관리한다.
class WidgetDeepLinkCoordinator {
  WidgetDeepLinkCoordinator._();

  static final WidgetDeepLinkCoordinator instance =
      WidgetDeepLinkCoordinator._();

  static const String widgetStudioRouteName = '/widget-studio';

  GlobalKey<NavigatorState>? _navigatorKey;
  bool _splashCompleted = false;
  final Set<Object> _openTokens = <Object>{};
  WidgetStudioLaunchRequest? _activeRequest;
  WidgetStudioLaunchRequest? _pendingRequest;
  DateTime? _lastRequestedAt;
  WidgetStudioLaunchRequest? _lastRequestedPayload;

  bool get isWidgetStudioOpen => _openTokens.isNotEmpty;

  void attachNavigator(GlobalKey<NavigatorState> navigatorKey) {
    _navigatorKey = navigatorKey;
  }

  /// 앱 시작 시(또는 테스트) 초기 상태 설정.
  void resetForBoot() {
    _splashCompleted = false;
    _openTokens.clear();
    _activeRequest = null;
    _pendingRequest = null;
  }

  /// 로그아웃/탈퇴 시 대기 중인 딥링크 요청과 열린 상태를 초기화한다.
  void resetOnSignOut() {
    _pendingRequest = null;
    _activeRequest = null;
    _lastRequestedAt = null;
    _lastRequestedPayload = null;
  }

  bool get hasPendingRequest => _pendingRequest != null;

  void markWidgetStudioOpened(Object token, WidgetStudioLaunchRequest request) {
    _openTokens.add(token);
    _activeRequest = request;
  }

  void markWidgetStudioClosed(Object token) {
    _openTokens.remove(token);
    if (_openTokens.isEmpty) {
      _activeRequest = null;
    }
  }

  /// 딥링크/MethodChannel에서 위젯 시뮬레이터 오픈 요청을 수신한다.
  void requestOpenWidgetStudio(WidgetStudioLaunchRequest request) {
    final now = DateTime.now();
    // 동일 인텐트가 HomeWidget.widgetClicked + MethodChannel 양쪽에서 연속 도착하는 경우 중복 무시
    if (_lastRequestedAt != null &&
        now.difference(_lastRequestedAt!) < const Duration(milliseconds: 1200) &&
        request.sameTargetAs(_lastRequestedPayload)) {
      return;
    }
    _lastRequestedAt = now;
    _lastRequestedPayload = request;

    if (!_splashCompleted) {
      _pendingRequest = request;
      return;
    }

    // 비로그인 상태에서는 딥링크로 시뮬레이터 진입을 절대 허용하지 않는다.
    if (!AuthService.instance.isLoggedIn) {
      _pendingRequest = null;
      return;
    }

    _pushOrFocusWidgetStudio(request);
  }

  /// [SplashScreen]이 [MainShellScreen] 또는 [LoginScreen]으로 전환을 마친 직후 호출한다.
  void onSplashCompleted({
    required NavigatorState navigator,
    required bool loggedIn,
  }) {
    _splashCompleted = true;
    final pending = _pendingRequest;
    _pendingRequest = null;
    if (pending == null || !loggedIn || !AuthService.instance.isLoggedIn) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pushWithNavigator(navigator, pending);
    });
  }

  void _pushOrFocusWidgetStudio(WidgetStudioLaunchRequest request) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!AuthService.instance.isLoggedIn) return;
      final nav = _navigatorKey?.currentState;
      if (nav == null) {
        _pendingRequest = request;
        return;
      }
      _pushWithNavigator(nav, request);
    });
  }

  void _pushWithNavigator(
    NavigatorState nav,
    WidgetStudioLaunchRequest request,
  ) {
    if (!nav.mounted || !AuthService.instance.isLoggedIn) return;
    if (isWidgetStudioOpen) {
      if (request.sameTargetAs(_activeRequest)) {
        // 이미 동일한 대상의 모바일 위젯 시뮬레이터가 열려 있으면 그대로 유지한다.
        return;
      }
      nav.pushReplacement(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: widgetStudioRouteName),
          builder: (_) => WidgetSimulatorScreen(
            initialSizeKey: request.sizeKey,
            targetAppWidgetId: request.appWidgetId,
          ),
        ),
      );
      return;
    }

    nav.push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: widgetStudioRouteName),
        builder: (_) => WidgetSimulatorScreen(
          initialSizeKey: request.sizeKey,
          targetAppWidgetId: request.appWidgetId,
        ),
      ),
    );
  }
}
