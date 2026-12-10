import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../services/auth/auth_service.dart';

/// 사진 업로드 흐름 — 갤러리에서 선택(`image_picker`) → 하루칩 서버 업로드(`POST /api/files`)
/// → 돌려받은 URL 을 `photoUrl`/`Category.backgroundImageUrl` 에 저장.
/// (2026-12-01 Firebase Storage 에서 이전)
///
/// 서버가 파일 앞부분으로 실제 이미지인지 확인하고(jpg/png/webp/gif/heic, 10MB 이하),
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

    final bytes = await picked.readAsBytes();
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(bytes, filename: picked.name),
      'folder': folder,
    });
    final res = await api.post<Map<String, dynamic>>('/api/files', data: form);
    return res?['url'] as String?;
  }
}

final imageUploadServiceProvider = Provider<ImageUploadService>((ref) {
  return ImageUploadService();
});
