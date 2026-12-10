import 'dart:convert';
import 'dart:io';

/// 소셜 콘솔 발급값의 단일 원본을 Android/iOS/Flutter/서버 설정으로 동기화한다.
/// DB/JWT/Apple 서버 전용 비밀은 읽어 모바일 파일에 전송하지 않는다.
/// 실제 키나 토큰은 stdout/stderr에 출력하지 않는다.
void main(List<String> args) {
  try {
    final app = File.fromUri(Platform.script).parent.parent;
    final backend = Directory.fromUri(app.uri.resolve('haruchip-backend/'));
    final source = File.fromUri(app.uri.resolve('env/social-auth.properties'));
    final example = File.fromUri(app.uri.resolve('env/social-auth.properties.example'));
    final flutter = File.fromUri(app.uri.resolve('env/dev.json'));
    final legacyFlutter = File.fromUri(app.uri.resolve('dev.json'));
    final android = File.fromUri(app.uri.resolve('android/social.properties'));
    final ios = File.fromUri(app.uri.resolve('ios/Flutter/Secrets.xcconfig'));
    final server = File.fromUri(backend.uri.resolve('config/application-secrets.properties'));
    final legacyServer = File.fromUri(backend.uri.resolve('.env'));

    if (!source.existsSync()) {
      // 한 번만 이미 등록된 로컬 키를 이관한다.
      final template = _properties(example);
      final sdk = flutter.existsSync()
          ? jsonDecode(flutter.readAsStringSync()) as Map<String, dynamic>
          : <String, dynamic>{};
      final androidValues = _properties(android);
      final iosValues = _properties(ios);
      final serverValues = {
        ..._properties(legacyServer),
        ..._properties(server),
      };
      for (final key in template.keys) {
        final candidates = [
          sdk[key]?.toString(),
          androidValues[key],
          iosValues[key],
          // 서버 키는 이 세 항목 이외에는 절대 원본으로 가져오지 않는다.
          if (key == 'KAKAO_APP_ID' || key == 'NAVER_CLIENT_ID') serverValues[key],
          template[key],
        ];
        template[key] = candidates.firstWhere(
          (value) => value != null && value.trim().isNotEmpty,
          orElse: () => '',
        )!;
      }
      // 콘솔에 등록된 앱 이름과 콜백 스킴을 통일한다.
      template['NAVER_CLIENT_NAME'] = 'Haruchip';
      template['NAVER_URL_SCHEME'] = iosValues['NAVER_URL_SCHEME']?.isNotEmpty == true
          ? iosValues['NAVER_URL_SCHEME']!
          : 'haruchipnaverlogin';
      _writeProperties(source, template,
          header: '# 실제 소셜 로그인 발급값 — 수정 후 동기화. Git 및 채팅 공유 금지.');
      stdout.writeln('Created private social-auth.properties.');
    }

    final values = _properties(source);
    if (args.contains('--import-naver-secret')) {
      // 기존 Android 파일을 편집하던 중이었던 경우에만 한 번 가져온다.
      final secret = _properties(android)['NAVER_CLIENT_SECRET'];
      if (secret == null || secret.isEmpty) {
        stderr.writeln('NAVER_CLIENT_SECRET is not saved in android/social.properties.');
        exitCode = 2;
        return;
      }
      _writeProperties(source, {'NAVER_CLIENT_SECRET': secret});
      values['NAVER_CLIENT_SECRET'] = secret;
    }
    const required = [
      'GOOGLE_SERVER_CLIENT_ID', 'GOOGLE_IOS_CLIENT_ID', 'GOOGLE_ANDROID_CLIENT_ID',
      'KAKAO_NATIVE_APP_KEY', 'KAKAO_APP_ID', 'NAVER_CLIENT_ID',
      'NAVER_CLIENT_SECRET', 'NAVER_CLIENT_NAME', 'NAVER_URL_SCHEME',
    ];
    final missing = required.where((key) => (values[key] ?? '').isEmpty).toList();
    if (missing.isNotEmpty) {
      stderr.writeln('Missing required input: ${missing.join(', ')}. Fill the private source file, then rerun.');
      exitCode = 2;
      return;
    }
    const googleSuffix = '.apps.googleusercontent.com';
    for (final key in ['GOOGLE_SERVER_CLIENT_ID', 'GOOGLE_IOS_CLIENT_ID', 'GOOGLE_ANDROID_CLIENT_ID']) {
      if (!RegExp(r'^[0-9]+-[A-Za-z0-9_-]+\.apps\.googleusercontent\.com$').hasMatch(values[key]!)) {
        throw const FormatException('Invalid Google client ID format');
      }
    }
    if (!RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*$').hasMatch(values['NAVER_URL_SCHEME']!)) {
      throw const FormatException('Invalid iOS URL scheme');
    }
    if (!RegExp(r'^\d+$').hasMatch(values['KAKAO_APP_ID']!)) {
      throw const FormatException('Invalid Kakao app ID');
    }
    final iosClientId = values['GOOGLE_IOS_CLIENT_ID']!;
    final googleScheme = 'com.googleusercontent.apps.${iosClientId.substring(0, iosClientId.length - googleSuffix.length)}';

    // Flutter Dart defines: SDK 식별자만 허용하며 Naver secret/DB/JWT/Apple 키는 포함하지 않는다.
    const sdkKeys = [
      'HARUCHIP_API_BASE_URL', 'GOOGLE_SERVER_CLIENT_ID', 'GOOGLE_IOS_CLIENT_ID',
      'GOOGLE_ANDROID_CLIENT_ID', 'KAKAO_NATIVE_APP_KEY', 'KAKAO_JAVASCRIPT_APP_KEY',
    ];
    final sdk = {for (final key in sdkKeys) key: values[key] ?? ''};
    final data = '${const JsonEncoder.withIndent('  ').convert(sdk)}\n';
    flutter.writeAsStringSync(data);
    if (legacyFlutter.existsSync()) legacyFlutter.writeAsStringSync(data);

    // Naver 네이티브 SDK가 요구하는 클라이언트 시크릿은 네이티브 파일에만 전달한다.
    final native = {
      for (final key in ['KAKAO_NATIVE_APP_KEY', 'NAVER_CLIENT_ID', 'NAVER_CLIENT_SECRET', 'NAVER_CLIENT_NAME'])
        key: values[key]!,
    };
    _writeProperties(android, native, header: '# Generated by tool/sync_social_config.dart; edit env/social-auth.properties instead.');
    _writeProperties(ios, {
      ...native,
      'NAVER_URL_SCHEME': values['NAVER_URL_SCHEME']!,
      'GOOGLE_IOS_REVERSED_CLIENT_ID': googleScheme,
    }, header: '// Generated by tool/sync_social_config.dart; edit env/social-auth.properties instead.');

    // 서버는 제공자 검증에 필요한 ID만 받고 Naver 네이티브 시크릿은 받지 않는다.
    final serverIds = {
      'GOOGLE_CLIENT_IDS': '${values['GOOGLE_SERVER_CLIENT_ID']},$iosClientId',
      'KAKAO_APP_ID': values['KAKAO_APP_ID']!,
      'NAVER_CLIENT_ID': values['NAVER_CLIENT_ID']!,
    };
    if (!server.existsSync()) {
      final serverExample = File.fromUri(backend.uri.resolve('config/application-secrets.properties.example'));
      if (!serverExample.existsSync()) throw const FormatException('Backend setting template not found');
      server.parent.createSync(recursive: true);
      server.writeAsStringSync(serverExample.readAsStringSync());
      // 기존 Mac/Windows의 .env DB 설정은 같은 기기의 서버 파일로만 이관한다.
      final legacy = _properties(legacyServer);
      _writeProperties(server, {
        for (final key in ['DB_URL', 'DB_USERNAME', 'DB_PASSWORD', 'JWT_SECRET',
          'APPLE_CLIENT_ID', 'APPLE_TEAM_ID', 'APPLE_KEY_ID', 'APPLE_PRIVATE_KEY_PATH', 'APPLE_TOKEN_ENCRYPTION_KEY'])
          if (legacy.containsKey(key)) key: legacy[key]!,
      });
    }
    _writeProperties(server, serverIds);
    if (legacyServer.existsSync()) _writeProperties(legacyServer, serverIds);

    stdout.writeln('Synced Flutter, Android, iOS, and backend provider IDs. No secret values printed.');
  } on Object {
    stderr.writeln('Social config sync failed. Check file permissions and configuration format; no values printed.');
    exitCode = 1;
  }
}

Map<String, String> _properties(File file) {
  if (!file.existsSync()) return {};
  final values = <String, String>{};
  for (final line in file.readAsLinesSync()) {
    final match = RegExp(r'^\s*([A-Z_]+)\s*=(.*)$').firstMatch(line);
    if (match != null) values[match.group(1)!] = match.group(2)!.trim();
  }
  return values;
}

/// 다른 설정과 주석은 보존한다. 비밀값을 예외나 출력으로 내보내지 않는다.
void _writeProperties(File file, Map<String, String> updates, {String? header}) {
  final lines = file.existsSync() ? file.readAsLinesSync() : <String>[];
  final pending = Map<String, String>.from(updates);
  final output = <String>[];
  for (final line in lines) {
    final match = RegExp(r'^\s*([A-Z_]+)\s*=').firstMatch(line);
    final key = match?.group(1);
    if (key != null && updates.containsKey(key)) {
      if (pending.containsKey(key)) output.add('$key=${pending.remove(key)}');
    } else {
      output.add(line);
    }
  }
  if (header != null && !output.contains(header)) output.insert(0, header);
  for (final entry in pending.entries) {
    output.add('${entry.key}=${entry.value}');
  }
  file.parent.createSync(recursive: true);
  file.writeAsStringSync('${output.join('\n')}\n');
}
