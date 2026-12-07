import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../auth/auth_service.dart';
import 'haruchip_api.dart';

/// 하루칩 파일만 인증 API로 읽는다. 다른 호스트에는 토큰을 보내지 않는다.
ImageProvider<Object> protectedNetworkImage(String url) {
  final api = AuthService.instance.api;
  if (isProtectedFileUrl(url, api?.dio.options.baseUrl)) {
    return ProtectedFileImage(url, api);
  }
  return NetworkImage(url);
}

bool isProtectedFileUrl(String url, String? baseUrl) {
  final uri = Uri.tryParse(url);
  final base = baseUrl == null ? null : Uri.tryParse(baseUrl);
  return uri != null &&
      base != null &&
      (uri.scheme == 'http' || uri.scheme == 'https') &&
      (base.scheme == 'http' || base.scheme == 'https') &&
      uri.origin == base.origin &&
      uri.userInfo.isEmpty &&
      RegExp(r'^/api/files/[0-9a-f-]{36}\.(jpg|png|webp|gif)$')
          .hasMatch(uri.path);
}

/// 영구 디스크 캐시를 쓰지 않고 현재 세션과 권한으로 매번 요청한다.
/// 키에 토큰을 넣지 않으며 provider 객체마다 키를 분리해 계정 간 캐시 재사용을 막는다.
class ProtectedFileImage extends ImageProvider<ProtectedFileImage> {
  ProtectedFileImage(this.url, this.api);
  final String url;
  final HaruchipApi? api;

  @override
  Future<ProtectedFileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<ProtectedFileImage>(this);

  @override
  ImageStreamCompleter loadImage(
          ProtectedFileImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    return decode(await ui.ImmutableBuffer.fromUint8List(
        await fetchProtectedFile(url, api)));
  }
}

Future<Uint8List> fetchProtectedFile(String url, HaruchipApi? client) async {
  if (client == null || !isProtectedFileUrl(url, client.dio.options.baseUrl)) {
    throw StateError('사진을 보려면 로그인이 필요해요.');
  }
  final res = await client.dio.get<List<int>>(
    Uri.parse(url).path,
    options: Options(responseType: ResponseType.bytes, followRedirects: false),
  );
  if (res.statusCode != 200 || res.data == null || res.data!.isEmpty) {
    throw StateError('사진을 불러올 수 없어요.');
  }
  return Uint8List.fromList(res.data!);
}
