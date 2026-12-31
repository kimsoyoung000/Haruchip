import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../services/auth/auth_service.dart';

/// 사진 업로드 흐름 — 갤러리에서 선택(`image_picker`) → 하루칩 서버 업로드(`POST /api/files`)
/// → 돌려받은 URL 을 `photoUrl`/`Category.backgroundImageUrl` 에 저장.
/// (2026-12-01 Firebase Storage 에서 이전)
///
/// 서버가 파일 앞부분으로 실제 이미지인지 확인하고(jpg/png/webp/gif, 10MB 이하),
/// 추측 불가능한 무작위 파일명으로 저장한다 — CLAUDE.md §9. 비로그인 상태면 null(호출부가 스낵바로 안내).
class ImageUploadService {
  ImageUploadService({ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  /// 갤러리에서 이미지 하나를 골라 업로드하고 URL을 돌려준다.
  /// 로그인 상태가 아니거나 사용자가 선택을 취소하면 null.
  ///
  /// [folder]는 업로드 목적 구분용 — 예: 'baby', 'pet', 'category-background' (서버 기록용, 경로에는 안 쓰임).
  Future<String?> pickAndUpload({required String folder}) async {
    final api = AuthService.instance.api;
    if (api == null || !AuthService.instance.isLoggedIn) return null;

    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return null;
    return uploadXFile(picked, folder: folder);
  }

  /// 이미 선택된 [XFile]을 하루칩 서버(`POST /api/files`)에 업로드하고 URL을 반환한다.
  /// 비로그인 상태이거나 업로드 실패 시 null.
  Future<String?> uploadXFile(XFile picked, {required String folder}) async {
    final api = AuthService.instance.api;
    if (api == null || !AuthService.instance.isLoggedIn) return null;

    final safeFolder = folder
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9-]'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    final rawBytes = await picked.readAsBytes();
    final rawName = picked.name.trim().isNotEmpty ? picked.name.trim() : 'upload.jpg';
    final converted = await _convertHeicIfNeeded(rawBytes, rawName, picked.mimeType);
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(converted.bytes, filename: converted.filename),
      if (safeFolder.isNotEmpty)
        'folder': safeFolder.length > 40 ? safeFolder.substring(0, 40) : safeFolder,
    });
    final res = await api.post<Map<String, dynamic>>('/api/files', data: form);
    return res?['url'] as String?;
  }

  /// iOS/Android에서 선택한 HEIC/HEIF 이미지는 백엔드 허용 포맷(jpg/png/webp/gif)으로
  /// 플랫폼 코덱(`dart:ui`)을 통해 디코딩·변환 후 업로드한다.
  Future<({Uint8List bytes, String filename})> _convertHeicIfNeeded(
    Uint8List bytes,
    String filename,
    String? mimeType,
  ) async {
    final lowerName = filename.toLowerCase();
    final lowerMime = (mimeType ?? '').toLowerCase();
    final looksHeic = lowerName.endsWith('.heic') ||
        lowerName.endsWith('.heif') ||
        lowerMime.contains('heic') ||
        lowerMime.contains('heif') ||
        _hasHeicFtypHeader(bytes);
    if (!looksHeic) {
      return (bytes: bytes, filename: filename);
    }
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final pngData = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      if (pngData != null) {
        final base = filename.replaceAll(RegExp(r'\.(heic|heif)$', caseSensitive: false), '');
        return (
          bytes: pngData.buffer.asUint8List(),
          filename: '${base.isEmpty ? 'upload' : base}.png',
        );
      }
    } catch (_) {}
    return (bytes: bytes, filename: filename);
  }

  bool _hasHeicFtypHeader(Uint8List bytes) {
    if (bytes.length < 12) return false;
    if (bytes[4] != 0x66 || bytes[5] != 0x74 || bytes[6] != 0x79 || bytes[7] != 0x70) {
      return false; // 'ftyp'
    }
    final brand = String.fromCharCodes(bytes.sublist(8, 12)).toLowerCase();
    return brand == 'heic' ||
        brand == 'heix' ||
        brand == 'hevc' ||
        brand == 'mif1' ||
        brand == 'msf1';
  }
}

final imageUploadServiceProvider = Provider<ImageUploadService>((ref) {
  return ImageUploadService();
});
