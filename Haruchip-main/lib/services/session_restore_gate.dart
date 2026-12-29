/// 앱 시작 때 돌린 세션 복원을 스플래시가 잠깐 기다릴 수 있게 보관한다.
/// (로그인 서비스 코드를 건드리지 않기 위해 분리)
Future<void> sessionRestore = Future<void>.value();
