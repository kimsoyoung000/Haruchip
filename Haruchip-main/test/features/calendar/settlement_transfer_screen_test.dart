import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/calendar/screens/settlement_screen.dart';
import 'package:haruchip/features/calendar/screens/settlement_transfer_screen.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// 실제 앱을 열지 않고 어떤 링크를 열려고 했는지만 기록한다.
class _FakeLauncher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final launched = <String>[];
  bool result = true;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => result;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    launched.add(url);
    return result;
  }
}

class _Rooms extends ScheduleRoomListNotifier {
  @override
  List<ScheduleRoom> build() => const [ScheduleRoom(
    id: 'room', name: '테스트 모임', inviteCode: 'test', dates: {},
    members: [RoomMember(uid: 'sender', name: '보내는 사람', isHost: true), RoomMember(uid: 'receiver', name: '받는 사람', payoutBankName: '테스트은행', payoutAccountNumber: '000-000', payoutAccountHolder: '받는 사람')],
    rounds: [SettlementRound(id: 'round', roundNumber: 1, title: '식당', totalAmount: 54000, payerUid: 'receiver', attendeeUids: ['sender', 'receiver'])],
  )];
}

void main() {
  late _FakeLauncher launcher;
  setUp(() {
    launcher = _FakeLauncher();
    UrlLauncherPlatform.instance = launcher;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('registered account: Toss opens prefilled send link, KakaoPay opens 송금코드 link', (tester) async {
    final member = RoomMember.fromJson({'uid': 'receiver', 'name': '테스트', 'payout': {
      'bankName': '테스트은행', 'accountNumber': '000-000', 'accountHolder': '테스트',
      'kakaoPayLink': 'https://qr.kakaopay.com/abc123',
    }});
    await tester.pumpWidget(MaterialApp(home: SettlementTransferScreen(recipient: member, amount: 27000)));
    expect(find.text('000-000'), findsOneWidget);
    expect(find.text('27,000원'), findsOneWidget);

    await tester.tap(find.text('토스로 송금하기'));
    await tester.pumpAndSettle();
    final toss = Uri.parse(launcher.launched.single);
    expect(toss.scheme, 'supertoss');
    expect(toss.queryParameters, {'amount': '27000', 'bank': '테스트은행', 'accountNo': '000000'});

    await tester.ensureVisible(find.text('카카오페이로 송금하기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('카카오페이로 송금하기'));
    await tester.pumpAndSettle();
    expect(launcher.launched.last, 'https://qr.kakaopay.com/abc123');
  });

  testWidgets('missing account is never substituted with mock account and nothing is launched', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SettlementTransferScreen(recipient: RoomMember(uid: 'u', name: '멤버'), amount: 1000)));
    expect(find.text('등록된 계좌가 없어요.'), findsOneWidget);
    expect(find.text('계좌번호 복사'), findsNothing);
    await tester.ensureVisible(find.text('카카오페이로 송금하기'));
    await tester.tap(find.text('토스로 송금하기'), warnIfMissed: false);
    await tester.tap(find.text('카카오페이로 송금하기'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(launcher.launched, isEmpty);
  });

  testWidgets('sender opens correct recipient and share without confirming payment', (tester) async {
    final container = ProviderContainer(overrides: [
      scheduleRoomsProvider.overrideWith(_Rooms.new),
      currentUserProfileProvider.overrideWithValue(const CurrentUserProfile(uid: 'sender', name: '보내는 사람', icon: '👤', colorHex: '#FFFFFF')),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const MaterialApp(home: SettlementScreen(roomId: 'room'))));
    await tester.scrollUntilVisible(find.text('송금하기'), 300);
    await tester.tap(find.text('송금하기'));
    await tester.pumpAndSettle();
    expect(find.text('받는 분: 받는 사람'), findsOneWidget);
    expect(find.text('27,000원'), findsOneWidget);
    expect(container.read(scheduleRoomsProvider).single.settlementConfirmedAt, isNull);
  });
}
