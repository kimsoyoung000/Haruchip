import 'dart:async';

import 'package:haruchip/core/sample_data.dart';

/// 기존 테스트는 예시 데이터가 채워진 화면을 전제로 한다.
/// 실제 앱 상태(예시 없음)는 `test/core/no_sample_data_test.dart` 가 검증한다.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  showSampleData = true;
  await testMain();
}
