import '../../../services/api/protected_image.dart';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/category_theme_repository.dart';
import '../../../core/theme/category_theme_tokens.dart';
import '../../../design_system/colors.dart';
import '../../../design_system/layout_tokens.dart';

/// 덕질 전역 테마 토큰 동적 게터
CategoryThemeTokens get _fandomTokens =>
    CategoryThemeRegistry.instance.activeTokensForKey('fandom');
Color get _kLavenderText => _fandomTokens.accentTextColor;
Color get _kSoftGoldBg => _fandomTokens.borderAndBadgeColor;
Color get _kSoftGoldText => _fandomTokens.accentTextColor;

/// 아티스트 D-Day & 컴팩트 미니 포토 앨범 (1~5장 슬라이더)
///
/// 복잡한 탑꾸/스티커/오버플로우 유발 레이아웃을 제거하고,
/// 사진 본연의 매력과 핵심 D-Day 블러 칩만 담백하게 노출하는 슬림 카드.
class FandomMiniAlbumWidget extends StatefulWidget {
  const FandomMiniAlbumWidget({
    super.key,
    required this.photos,
    required this.artistName,
    required this.fandomName,
    required this.onPhotosChanged,
    this.fandomStartDate,
    this.debutDate,
    this.onTapSettings,
  });

  static const int maxPhotos = 5;

  final List<String> photos;
  final String artistName;
  final String fandomName;
  final DateTime? fandomStartDate;
  final DateTime? debutDate;
  final ValueChanged<List<String>> onPhotosChanged;
  final VoidCallback? onTapSettings;

  @override
  State<FandomMiniAlbumWidget> createState() => _FandomMiniAlbumWidgetState();
}

class _FandomMiniAlbumWidgetState extends State<FandomMiniAlbumWidget> {
  final PageController _pageController = PageController();
  final ImagePicker _picker = ImagePicker();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _addPhoto() async {
    if (widget.photos.length >= FandomMiniAlbumWidget.maxPhotos) return;
    try {
      final XFile? file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (file == null || !mounted) return;

      final updated = [...widget.photos, file.path];
      widget.onPhotosChanged(updated);

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pageController.hasClients) {
          _pageController.animateToPage(
            updated.length - 1,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (_) {}
  }

  void _removeCurrentPhoto() {
    if (widget.photos.isEmpty) return;
    final removeIdx = _currentPage.clamp(0, widget.photos.length - 1);
    final updated = List<String>.from(widget.photos)..removeAt(removeIdx);
    final nextIdx = updated.isEmpty
        ? 0
        : removeIdx.clamp(0, updated.length - 1);
    setState(() => _currentPage = nextIdx);
    widget.onPhotosChanged(updated);
    if (updated.isNotEmpty && _pageController.hasClients) {
      _pageController.jumpToPage(nextIdx);
    }
  }

  String? _buildFandomStartLabel() {
    final start = widget.fandomStartDate;
    if (start == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startDay = DateTime(start.year, start.month, start.day);
    final days = today.difference(startDay).inDays + 1;
    final safeDays = days < 1 ? 1 : days;
    return '처음 반한 날로부터 D+$safeDays일';
  }

  String? _buildDebutAnniversaryLabel() {
    final debut = widget.debutDate;
    if (debut == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    int targetYear = today.year;
    var nextAnniv = DateTime(targetYear, debut.month, debut.day);
    if (nextAnniv.isBefore(today)) {
      targetYear += 1;
      nextAnniv = DateTime(targetYear, debut.month, debut.day);
    }
    final anniversaryCount = targetYear - debut.year;
    if (anniversaryCount <= 0) {
      final daysToDebut = nextAnniv.difference(today).inDays;
      return daysToDebut == 0 ? '오늘 데뷔 D-Day' : '데뷔 D-$daysToDebut';
    }
    final daysLeft = nextAnniv.difference(today).inDays;
    final dDayStr = daysLeft == 0 ? 'D-Day' : 'D-$daysLeft';
    return '데뷔 $anniversaryCount주년 ($dDayStr)';
  }

  Widget _buildPhotoView(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return Image(
        image: protectedNetworkImage(path),
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => _buildFallbackSurface(),
      );
    }
    final file = File(path);
    if (!file.existsSync()) {
      return _buildFallbackSurface();
    }
    return Image.file(
      file,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, __, ___) => _buildFallbackSurface(),
    );
  }

  Widget _buildFallbackSurface() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            _fandomTokens.cardTintColor,
            _fandomTokens.cardTintStrongColor,
            _fandomTokens.borderAndBadgeColor,
          ],
        ),
      ),
    );
  }

  Widget _buildBlurChip(
    String text, {
    required bool onPhoto,
    bool isAccent = false,
  }) {
    final bgColor = onPhoto
        ? Colors.black.withValues(alpha: 0.36)
        : (isAccent
            ? _kSoftGoldBg.withValues(alpha: 0.92)
            : Colors.white.withValues(alpha: 0.85));
    final fgColor = onPhoto
        ? Colors.white
        : (isAccent ? _kSoftGoldText : _kLavenderText);

    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: onPhoto
                  ? Colors.white.withValues(alpha: 0.22)
                  : _fandomTokens.borderColor,
              width: 0.8,
            ),
          ),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fgColor,
              height: 1.15,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPhotos = widget.photos.isNotEmpty;
    final safePage = hasPhotos
        ? _currentPage.clamp(0, widget.photos.length - 1)
        : 0;
    final startLabel = _buildFandomStartLabel();
    final debutLabel = _buildDebutAnniversaryLabel();
    final artistFandomText = widget.fandomName.trim().isNotEmpty
        ? '${widget.artistName} · ${widget.fandomName}'
        : widget.artistName;

    return Container(
      width: double.infinity,
      height: 184,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.cleanWhiteBg,
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppLayoutTokens.luxuryCardShadow,
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. 배경: 사진 슬라이더 (1~5장) 또는 파스텔 라벤더-골드 빈 상태
          if (hasPhotos)
            PageView.builder(
              controller: _pageController,
              itemCount: widget.photos.length,
              onPageChanged: (idx) => setState(() => _currentPage = idx),
              itemBuilder: (ctx, idx) => _buildPhotoView(widget.photos[idx]),
            )
          else
            _buildFallbackSurface(),

          // 사진 위 가독성용 하단 서브틀 그라데이션
          if (hasPhotos)
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.14),
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.42),
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
            ),

          // 사진이 없을 때 중앙 추가 버튼
          if (!hasPhotos)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: InkWell(
                  key: const Key('fandom_album_empty_add_btn'),
                  onTap: _addPhoto,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _fandomTokens.borderColor,
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 16,
                          color: _kLavenderText,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '최애 사진 추가 (최대 5장)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _kLavenderText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // 2. 좌측 상단: 아티스트명 · 팬덤명 블러 칩
          Positioned(
            top: 10,
            left: 10,
            right: 94,
            child: Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onTap: widget.onTapSettings,
                child: _buildBlurChip(artistFandomText, onPhoto: hasPhotos),
              ),
            ),
          ),

          // 3. 우측 상단: 사진 추가(+) & 삭제 버튼
          Positioned(
            top: 8,
            right: 8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.photos.length < FandomMiniAlbumWidget.maxPhotos)
                  _buildFrostedIconButton(
                    key: const Key('fandom_album_add_btn'),
                    icon: Icons.add_photo_alternate_outlined,
                    tooltip: '사진 추가 (${widget.photos.length}/5)',
                    onPhoto: hasPhotos,
                    onTap: _addPhoto,
                  ),
                if (hasPhotos) ...[
                  const SizedBox(width: 5),
                  _buildFrostedIconButton(
                    key: const Key('fandom_album_delete_btn'),
                    icon: Icons.delete_outline_rounded,
                    tooltip: '현재 사진 삭제',
                    onPhoto: true,
                    onTap: _removeCurrentPhoto,
                  ),
                ],
              ],
            ),
          ),

          // 4. 하단 좌측: D-Day 블러 칩 ("처음 반한 날로부터 D+N일", "데뷔 N주년 (D-XX)")
          Positioned(
            left: 10,
            right: hasPhotos && widget.photos.length > 1 ? 66 : 10,
            bottom: 10,
            child: Wrap(
              spacing: 5,
              runSpacing: 4,
              children: [
                if (startLabel != null)
                  _buildBlurChip(
                    startLabel,
                    onPhoto: hasPhotos,
                    isAccent: true,
                  ),
                if (debutLabel != null)
                  _buildBlurChip(
                    debutLabel,
                    onPhoto: hasPhotos,
                  ),
              ],
            ),
          ),

          // 5. 하단 우측: 슬라이더 페이지 인디케이터 (2장 이상일 때)
          if (hasPhotos && widget.photos.length > 1)
            Positioned(
              right: 10,
              bottom: 13,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.36),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(widget.photos.length, (idx) {
                    final isActive = idx == safePage;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      width: isActive ? 12 : 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: isActive
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(999),
                      ),
                    );
                  }),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFrostedIconButton({
    Key? key,
    required IconData icon,
    required String tooltip,
    required bool onPhoto,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: onPhoto
                    ? Colors.black.withValues(alpha: 0.38)
                    : Colors.white.withValues(alpha: 0.85),
                shape: BoxShape.circle,
                border: Border.all(
                  color: onPhoto
                      ? Colors.white.withValues(alpha: 0.25)
                      : _fandomTokens.borderColor,
                  width: 0.8,
                ),
              ),
              child: Icon(
                icon,
                size: 15,
                color: onPhoto ? Colors.white : _kLavenderText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
