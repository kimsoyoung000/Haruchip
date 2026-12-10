import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/calendar/screens/settlement_screen.dart';
import 'package:haruchip/features/calendar/screens/settlement_transfer_screen.dart';

class _Rooms extends ScheduleRoomListNotifier {
  @override
  List<ScheduleRoom> build() => const [ScheduleRoom(
    id: 'room', name: '테스트 모임', inviteCode: 'test', dates: {},
    members: [RoomMember(uid: 'sender', name: '보내는 사람', isHost: true), RoomMember(uid: 'receiver', name: '받는 사람', payoutBankName: '테스트은행', payoutAccountNumber: '000-000', payoutAccountHolder: '받는 사람')],
    rounds: [SettlementRound(id: 'round', roundNumber: 1, title: '식당', totalAmount: 54000, payerUid: 'receiver', attendeeUids: ['sender', 'receiver'])],
  )];
}

void main() {
  testWidgets('registered account is shown and provider text opens preview', (tester) async {
    final member = RoomMember.fromJson({'uid': 'receiver', 'name': '테스트', 'payout': {'bankName': '테스트은행', 'accountNumber': '000-000', 'accountHolder': '테스트'}});
    await tester.pumpWidget(MaterialApp(home: SettlementTransferScreen(recipient: member, amount: 27000)));
    expect(find.text('000-000'), findsOneWidget);
    expect(find.text('27000원'), findsOneWidget);
    await tester.tap(find.text('토스로 송금하기'));
    await tester.pumpAndSettle();
    expect(find.text('토스 송금 연결 준비 중'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('카카오로 송금하기'));
    await tester.pumpAndSettle();
    expect(find.text('카카오 송금 연결 준비 중'), findsOneWidget);
  });
  testWidgets('missing account is never substituted with mock account', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SettlementTransferScreen(recipient: RoomMember(uid: 'u', name: '멤버'), amount: 1000)));
    expect(find.text('등록된 계좌 정보가 없습니다.'), findsOneWidget);
    expect(find.text('계좌번호 복사'), findsNothing);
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
    expect(find.text('27000원'), findsOneWidget);
    expect(container.read(scheduleRoomsProvider).single.settlementConfirmedAt, isNull);
  });
}
