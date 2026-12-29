import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/input_sanitizer.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/typography.dart';
import '../../../models/user/app_user.dart';
import '../../../services/api/haruchip_api.dart';
import '../../../services/auth/auth_service.dart';
import '../../auth/providers/auth_provider.dart';

/// 소셜 로그인 뒤 닉네임을 정하는 화면. 정하기 전에는 뒤로 갈 수 없다(로그아웃만 가능).
/// 친구는 여기서 정한 닉네임(`#닉네임` 검색)으로 나를 찾는다.
class NicknameSetupScreen extends ConsumerStatefulWidget {
  const NicknameSetupScreen({super.key});

  @override
  ConsumerState<NicknameSetupScreen> createState() =>
      _NicknameSetupScreenState();
}

class _NicknameSetupScreenState extends ConsumerState<NicknameSetupScreen> {
  late final TextEditingController _controller = TextEditingController(
      text: AuthService.instance.currentUser?.nickname ?? '');
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final nickname = HaruInputSanitizer.sanitizeText(_controller.text);
    final invalid = HaruInputSanitizer.validateNickname(nickname);
    if (invalid != null) {
      setState(() => _error = invalid);
      return;
    }
    final api = ref.read(haruchipApiProvider);
    if (api == null) {
      setState(() => _error = '서버에 연결할 수 없어요.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    // 로그인 화면에서 띄운 경우에만 닫는다 (홈에서는 상태가 바뀌면 화면이 알아서 바뀐다)
    final navigator = Navigator.of(context);
    final pushed = ModalRoute.of(context)?.isFirst == false;
    try {
      final res = await api.patch<Map<String, dynamic>>(
        '/api/users/me',
        data: {'nickname': nickname},
      );
      AuthService.instance.updateCurrentUser(AppUser.fromJson(res!));
      if (pushed && mounted) navigator.pop();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = '저장하지 못했어요. 다시 시도해주세요.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _signOut() async {
    final navigator = Navigator.of(context);
    final pushed = ModalRoute.of(context)?.isFirst == false;
    await AuthService.instance.signOut();
    if (pushed && mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '닉네임을 정해주세요',
                      style: AppTypography.heading2
                          .copyWith(color: AppColors.protoHeading),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '친구가 #닉네임으로 검색해서 나를 찾아요.',
                      style: AppTypography.caption
                          .copyWith(color: AppColors.protoSubtitle),
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      key: const Key('nickname_setup_input'),
                      controller: _controller,
                      maxLength: 10,
                      autofocus: true,
                      onSubmitted: (_) => _save(),
                      decoration: InputDecoration(
                        hintText: '닉네임 (2~10자)',
                        errorText: _error,
                        errorMaxLines: 3,
                        filled: true,
                        fillColor: AppColors.cleanCanvasBg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      key: const Key('nickname_setup_save'),
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.protoButtonBg,
                        foregroundColor: AppColors.protoButtonText,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(_saving ? '저장 중…' : '시작하기'),
                    ),
                    TextButton(
                      onPressed: _saving ? null : _signOut,
                      child: const Text('다른 계정으로 로그인',
                          style: TextStyle(color: AppColors.protoSubtitle)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
