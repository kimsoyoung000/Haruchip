import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// 바텀시트 취소/닫기(X 버튼·드래그·바깥 터치) 시 안전하게 닫는 경량 헬퍼.
///
/// - 저장·검증·DB·위젯 동기화 없이 포커스(키보드) 해제와 잔여 스낵바 정리만 수행한다.
/// - 연타·중복 pop으로 부모 라우트가 함께 닫히거나 예외가 나지 않도록 `canPop`을 확인한다.
void dismissBottomSheetSafely<T>(
  BuildContext context, {
  T? result,
  bool clearSnackBars = true,
}) {
  FocusManager.instance.primaryFocus?.unfocus();
  if (clearSnackBars) {
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
  }
  final navigator = Navigator.maybeOf(context);
  if (navigator != null && navigator.canPop()) {
    navigator.pop<T>(result);
  }
}

/// 전 앱 공통 바텀시트 오프너.
///
/// 기존 `showModalBottomSheet`의 모든 파라미터를 그대로 지원하면서 아래 3가지를 일괄 보장한다:
/// 1. `isScrollControlled: true`, `enableDrag: true`, `isDismissible: true` 기본 활성화
/// 2. 전역 `BouncingScrollPhysics(AlwaysScrollableScrollPhysics)`와의 드래그 충돌을 막기 위해
///    시트 내부 스크롤에 `ClampingScrollPhysics`를 적용하고, 최상단(pixels == 0)에서 아래로
///    쓸어내릴 때 GPU 레이어 이동(`Transform.translate`)으로 부드럽게 닫히도록 핸드오프
/// 3. X 버튼·드래그·바깥 터치·시스템 뒤로가기 어느 경로로 닫혀도 키보드 포커스를 즉시 해제하고
///    저장 없이 닫힐 때 무거운 연산/예외 없이 안전하게 종료
Future<T?> showAppModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor = Colors.transparent,
  String? barrierLabel,
  double? elevation,
  ShapeBorder? shape,
  Clip? clipBehavior,
  BoxConstraints? constraints,
  Color? barrierColor,
  bool isScrollControlled = true,
  double scrollControlDisabledMaxHeightRatio = 9.0 / 16.0,
  bool useRootNavigator = false,
  bool isDismissible = true,
  bool enableDrag = true,
  bool? showDragHandle,
  bool useSafeArea = false,
  RouteSettings? routeSettings,
  AnimationController? transitionAnimationController,
  Offset? anchorPoint,
  AnimationStyle? sheetAnimationStyle,
  bool enableOverscrollDismiss = true,
}) {
  // 시트를 열 때 이전 화면에 남아 있던 포커스가 닫기 애니메이션과 충돌하지 않도록 해제
  FocusManager.instance.primaryFocus?.unfocus();

  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: backgroundColor,
    barrierLabel: barrierLabel,
    elevation: elevation,
    shape: shape,
    clipBehavior: clipBehavior,
    constraints: constraints,
    barrierColor: barrierColor,
    isScrollControlled: isScrollControlled,
    scrollControlDisabledMaxHeightRatio: scrollControlDisabledMaxHeightRatio,
    useRootNavigator: useRootNavigator,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    showDragHandle: showDragHandle,
    useSafeArea: useSafeArea,
    routeSettings: routeSettings,
    transitionAnimationController: transitionAnimationController,
    anchorPoint: anchorPoint,
    sheetAnimationStyle: sheetAnimationStyle,
    builder: (sheetContext) => _SmoothModalSheetHost(
      enableDrag: enableDrag,
      enableOverscrollDismiss: enableDrag && enableOverscrollDismiss,
      child: builder(sheetContext),
    ),
  );
}

/// 모달 시트 내부 전용 ScrollBehavior.
///
/// 앱 전역 `HaruAppScrollBehavior`가 `BouncingScrollPhysics(AlwaysScrollableScrollPhysics)`를
/// 강제하기 때문에, 시트 내부 스크롤뷰가 세로 드래그를 독점해 시트가 내려가지 않는 충돌을 차단한다.
class _ModalSheetScrollBehavior extends MaterialScrollBehavior {
  const _ModalSheetScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    // AlwaysScrollableScrollPhysics 없이 ClampingScrollPhysics를 사용하면
    // 1) 콘텐츠가 짧을 때는 스크롤뷰가 드래그를 가로채지 않고 BottomSheet로 즉시 전달되고
    // 2) 콘텐츠가 길 때는 최상단(pixels == 0)에서 깔끔한 OverscrollNotification을 방출한다.
    return const ClampingScrollPhysics();
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

class _SmoothModalSheetHost extends StatefulWidget {
  const _SmoothModalSheetHost({
    required this.enableDrag,
    required this.enableOverscrollDismiss,
    required this.child,
  });

  final bool enableDrag;
  final bool enableOverscrollDismiss;
  final Widget child;

  @override
  State<_SmoothModalSheetHost> createState() => _SmoothModalSheetHostState();
}

class _SmoothModalSheetHostState extends State<_SmoothModalSheetHost>
    with SingleTickerProviderStateMixin {
  static const double _dismissThresholdPx = 72.0;
  static const double _maxVisualDragPx = 280.0;

  final ValueNotifier<double> _dragOffset = ValueNotifier<double>(0.0);
  late final AnimationController _snapBackController;
  Animation<double>? _snapBackAnim;

  bool _isDismissing = false;
  bool _usesDraggableScrollable = false;
  double _lastDragDelta = 0.0;

  @override
  void initState() {
    super.initState();
    _snapBackController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
    )..addListener(_onSnapBackTick);
  }

  @override
  void dispose() {
    _snapBackController
      ..removeListener(_onSnapBackTick)
      ..dispose();
    _dragOffset.dispose();
    super.dispose();
  }

  void _onSnapBackTick() {
    final anim = _snapBackAnim;
    if (anim != null) {
      _dragOffset.value = anim.value;
    }
  }

  void _animateBackToZero() {
    final current = _dragOffset.value;
    if (current <= 0.0) return;
    _snapBackController.stop();
    _snapBackAnim = Tween<double>(begin: current, end: 0.0).animate(
      CurvedAnimation(
        parent: _snapBackController,
        curve: Curves.easeOutCubic,
      ),
    );
    _snapBackController.forward(from: 0.0);
  }

  void _triggerDismiss() {
    if (_isDismissing || !mounted) return;
    _isDismissing = true;
    dismissBottomSheetSafely(context);
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (!widget.enableOverscrollDismiss ||
        _usesDraggableScrollable ||
        _isDismissing) {
      return false;
    }
    if (notification.metrics.axis != Axis.vertical) {
      return false;
    }

    if (notification is OverscrollNotification) {
      // 최상단(pixels <= 0.5)에서 아래로 끌어내릴 때만(overscroll < 0) 시트 이동
      if (notification.overscroll < 0 &&
          notification.dragDetails != null &&
          notification.metrics.pixels <= 0.5) {
        if (_dragOffset.value == 0.0) {
          FocusManager.instance.primaryFocus?.unfocus();
        }
        _snapBackController.stop();
        final delta = -notification.overscroll;
        _lastDragDelta = delta;
        _dragOffset.value =
            (_dragOffset.value + delta).clamp(0.0, _maxVisualDragPx);
      } else if (_dragOffset.value > 0.0 && notification.overscroll > 0) {
        // 다시 위로 밀어 올리면 오프셋 감소
        _dragOffset.value =
            (_dragOffset.value - notification.overscroll).clamp(0.0, _maxVisualDragPx);
      }
    } else if (notification is ScrollUpdateNotification) {
      if (_dragOffset.value > 0.0 &&
          notification.scrollDelta != null &&
          notification.scrollDelta! > 0) {
        _dragOffset.value =
            (_dragOffset.value - notification.scrollDelta!).clamp(0.0, _maxVisualDragPx);
      }
    } else if (notification is ScrollEndNotification) {
      _finishDragIfNeeded();
    }
    return false;
  }

  void _finishDragIfNeeded() {
    if (_isDismissing || _dragOffset.value <= 0.0) return;
    final shouldDismiss = _dragOffset.value >= _dismissThresholdPx ||
        (_dragOffset.value >= 28.0 && _lastDragDelta >= 12.0);
    _lastDragDelta = 0.0;
    if (shouldDismiss) {
      _triggerDismiss();
    } else {
      _animateBackToZero();
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget content = ScrollConfiguration(
      behavior: const _ModalSheetScrollBehavior(),
      child: widget.child,
    );

    if (widget.enableOverscrollDismiss) {
      content = NotificationListener<DraggableScrollableNotification>(
        onNotification: (_) {
          _usesDraggableScrollable = true;
          return false;
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: _handleScrollNotification,
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerUp: (_) => _finishDragIfNeeded(),
            onPointerCancel: (_) => _finishDragIfNeeded(),
            child: ValueListenableBuilder<double>(
              valueListenable: _dragOffset,
              builder: (context, offset, child) {
                if (offset == 0.0) return child!;
                return Transform.translate(
                  offset: Offset(0, offset),
                  child: child,
                );
              },
              child: RepaintBoundary(child: content),
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          FocusManager.instance.primaryFocus?.unfocus();
        }
      },
      child: content,
    );
  }
}
