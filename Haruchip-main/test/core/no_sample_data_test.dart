import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:haruchip/core/sample_data.dart';
import 'package:haruchip/features/calendar/models/schedule_room.dart';
import 'package:haruchip/features/calendar/providers/schedule_room_provider.dart';
import 'package:haruchip/features/couple/providers/couple_provider.dart';
import 'package:haruchip/features/home/providers/notification_provider.dart';
import 'package:haruchip/features/military/providers/military_provider.dart';
import 'package:haruchip/features/plan/providers/plan_provider.dart';
import 'package:haruchip/features/travel/data/travel_default_data.dart';
import 'package:haruchip/features/trash/providers/trash_provider.dart';
import 'package:haruchip/features/wedding/providers/wedding_extras_provider.dart';
import 'package:haruchip/services/storage/local_store.dart';

/// 처음 설치한 앱(저장값 없음)에는 예시 데이터가 하나도 없어야 한다.
void main() {
  setUp(() => showSampleData = false);
  tearDown(() => showSampleData = true);

  test('첫 실행에는 예시 항목이 없다', () {
    final c = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(InMemoryLocalStore({}))],
    );
    addTearDown(c.dispose);

    expect(c.read(planListProvider), isEmpty);
    expect(c.read(notificationListProvider), isEmpty);
    expect(c.read(scheduleRoomsProvider), isEmpty);
    expect(c.read(trashBinProvider), isEmpty);
    expect(c.read(weddingExtrasProvider).meetings, isEmpty);
    expect(getInitialMockTrips(), isEmpty);
    expect(getInitialMockInterPlans(), isEmpty);
  });

  test('커플·군대는 남의 값이 아니라 오늘 기준 중립값으로 시작한다', () {
    final c = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(InMemoryLocalStore({}))],
    );
    addTearDown(c.dispose);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    expect(c.read(coupleProvider).partnerName, '상대방');
    expect(c.read(coupleProvider).startDate, today);
    expect(c.read(militaryServiceProvider).enlistDate, today);
  });

  test('id 만 있는 빈 방을 만들 수 있다 (없는 방 화면용)', () {
    expect(ScheduleRoom.fromJson({'id': 'x'}).members, isEmpty);
  });
}
