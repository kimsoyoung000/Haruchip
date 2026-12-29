import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../services/notification/push_service.dart';
import '../../../services/storage/local_store.dart';
import '../../auth/providers/auth_provider.dart';
import '../providers/friend_system_provider.dart';
import 'friend_management_card.dart';

const String _kSeenKey = 'haruchip.friends.notified.v1';
const Duration _kPollInterval = Duration(seconds: 30);

/// 앱이 켜져 있는 동안 친구 요청을 확인해 배너로 알린다 (시작·복귀·30초마다).
/// 앱이 꺼져 있을 때의 알림은 서버 푸시(FCM/APNs)가 있어야 해서 여기서는 하지 않는다.
class FriendRequestWatcher extends ConsumerStatefulWidget {
  const FriendRequestWatcher({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<FriendRequestWatcher> createState() =>
      _FriendRequestWatcherState();
}

class _FriendRequestWatcherState extends ConsumerState<FriendRequestWatcher>
    with WidgetsBindingObserver {
  Timer? _timer;
  StreamSubscription<void>? _push;

  bool get _online =>
      ref.read(haruchipApiProvider) != null &&
      ref.read(currentUserProvider) != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 앱을 보고 있을 때 푸시가 오면 바로 목록을 새로 받는다
    _push = PushService.instance.foregroundMessages.listen((_) => _check());
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    _timer?.cancel();
    if (!mounted || !_online) return;
    _check();
    _timer = Timer.periodic(_kPollInterval, (_) => _check());
  }

  Future<void> _check() async {
    if (!mounted || !_online) return;
    await ref.read(friendSystemProvider.notifier).refreshFromServer();
    if (mounted) _announceNew();
  }

  /// 처음 받았거나 상대가 '다시 알림'을 누른 요청만 한 번씩 알린다
  void _announceNew() {
    final store = ref.read(localStoreProvider);
    var seen = <String>{};
    try {
      seen = (jsonDecode(store.readString(_kSeenKey) ?? '[]') as List)
          .cast<String>()
          .toSet();
    } catch (_) {}
    final incoming = ref
        .read(friendSystemProvider)
        .relationships
        .where((r) => r.status.name == 'incoming')
        .toList();
    String keyOf(r) =>
        '${r.targetUser.id}|${r.createdAt.toIso8601String()}|${r.remindedAt?.toIso8601String() ?? ''}';
    final keys = incoming.map<String>(keyOf).toSet();
    final fresh = incoming.where((r) => !seen.contains(keyOf(r))).toList();
    store.writeString(_kSeenKey, jsonEncode(keys.toList()));
    if (fresh.isEmpty) return;

    final name = fresh.first.targetUser.fullHandle;
    final more = fresh.length > 1 ? ' 외 ${fresh.length - 1}명' : '';
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text('$name$more님이 친구 요청을 보냈어요.'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: '확인',
          onPressed: () {
            if (mounted) showFriendManagementModal(context);
          },
        ),
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _start();
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _push?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
