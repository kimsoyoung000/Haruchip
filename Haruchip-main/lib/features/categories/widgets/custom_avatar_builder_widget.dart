import 'package:flutter/material.dart';

import '../../../design_system/colors.dart';
import '../models/birthday_profile.dart';

/// 하루칩 파스텔 로즈/소프트 핑크 톤 토큰
const Color _kPastelRoseAccent = Color(0xFFF472B6);
const Color _kPastelRoseBg = Color(0xFFFDF2F8);
const Color _kPastelRoseText = Color(0xFF9D174D);

/// 2D 플랫/라인 벡터 커스텀 아바타 실시간 렌더러 위젯
class CustomAvatarRendererWidget extends StatelessWidget {
  const CustomAvatarRendererWidget({
    super.key,
    required this.config,
    this.size = 80,
    this.showBorder = true,
  });

  final CustomAvatarConfig config;
  final double size;
  final bool showBorder;

  Color _parseColor(String hex, Color fallback) {
    try {
      final clean = hex.replaceAll('#', '');
      if (clean.length == 6) {
        return Color(int.parse('0xFF$clean'));
      }
      return fallback;
    } catch (_) {
      return fallback;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _parseColor(config.bgColor, const Color(0xFFFFE4E6));
    final skinColor = _parseColor(config.skinColor, const Color(0xFFFFE0BD));
    final hairColor = _parseColor(config.hairColor, const Color(0xFF2C1D11));

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bgColor,
        shape: BoxShape.circle,
        border: showBorder
            ? Border.all(color: Colors.white, width: size > 70 ? 2.5 : 1.8)
            : null,
        boxShadow: showBorder
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: ClipOval(
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 1. 헤어 뒷부분
            if (config.hairStyle == 'long' || config.hairStyle == 'wave')
              Positioned(
                top: size * 0.22,
                child: Container(
                  width: size * 0.76,
                  height: size * 0.72,
                  decoration: BoxDecoration(
                    color: hairColor,
                    borderRadius: BorderRadius.circular(size * 0.35),
                  ),
                ),
              ),
            if (config.hairStyle == 'ponytail')
              Positioned(
                top: size * 0.08,
                right: size * 0.12,
                child: Container(
                  width: size * 0.36,
                  height: size * 0.40,
                  decoration: BoxDecoration(
                    color: hairColor,
                    borderRadius: BorderRadius.circular(size * 0.2),
                  ),
                ),
              ),
            if (config.hairStyle == 'bun')
              Positioned(
                top: size * 0.05,
                child: Container(
                  width: size * 0.32,
                  height: size * 0.32,
                  decoration: BoxDecoration(
                    color: hairColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ),

            // 2. 얼굴 베이스
            Positioned(
              top: size * 0.25,
              child: Container(
                width: size * 0.54,
                height: size * 0.52,
                decoration: BoxDecoration(
                  color: skinColor,
                  borderRadius: switch (config.faceShape) {
                    'egg' => BorderRadius.vertical(
                        top: Radius.circular(size * 0.28),
                        bottom: Radius.circular(size * 0.22),
                      ),
                    'square' => BorderRadius.circular(size * 0.16),
                    _ => BorderRadius.circular(size * 0.26),
                  },
                ),
              ),
            ),

            // 3. 소프트 볼터치
            Positioned(
              top: size * 0.49,
              left: size * 0.24,
              child: Container(
                width: size * 0.11,
                height: size * 0.055,
                decoration: BoxDecoration(
                  color: _kPastelRoseAccent.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(size * 0.04),
                ),
              ),
            ),
            Positioned(
              top: size * 0.49,
              right: size * 0.24,
              child: Container(
                width: size * 0.11,
                height: size * 0.055,
                decoration: BoxDecoration(
                  color: _kPastelRoseAccent.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(size * 0.04),
                ),
              ),
            ),

            // 4. 플랫 벡터 표정
            Positioned(
              top: size * 0.40,
              child: _buildFaceExpression(config.expression, size),
            ),

            // 5. 헤어 앞부분
            Positioned(
              top: size * 0.15,
              child: _buildHairFront(config.hairStyle, hairColor, size),
            ),

            // 6. 플랫 벡터 악세사리 (OS 이모지 완전 제거)
            if (config.accessory != 'none')
              Positioned(
                top: _getAccessoryTop(config.accessory, size),
                child: _buildVectorAccessory(config.accessory, size),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildFaceExpression(String expression, double size) {
    const ink = Color(0xFF2C1D11);
    switch (expression) {
      case 'wink':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: size * 0.08,
                  height: size * 0.025,
                  decoration: BoxDecoration(
                    color: ink,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                SizedBox(width: size * 0.15),
                Container(
                  width: size * 0.065,
                  height: size * 0.065,
                  decoration: const BoxDecoration(color: ink, shape: BoxShape.circle),
                ),
              ],
            ),
            SizedBox(height: size * 0.045),
            Container(
              width: size * 0.08,
              height: size * 0.04,
              decoration: BoxDecoration(
                border: const Border(bottom: BorderSide(color: ink, width: 1.6)),
                borderRadius: BorderRadius.circular(size * 0.04),
              ),
            ),
          ],
        );
      case 'sparkle':
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star_rounded, size: size * 0.13, color: const Color(0xFFF59E0B)),
            SizedBox(width: size * 0.09),
            Icon(Icons.star_rounded, size: size * 0.13, color: const Color(0xFFF59E0B)),
          ],
        );
      case 'cool':
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size * 0.085,
              height: size * 0.032,
              decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(2)),
            ),
            SizedBox(width: size * 0.14),
            Container(
              width: size * 0.085,
              height: size * 0.032,
              decoration: BoxDecoration(color: ink, borderRadius: BorderRadius.circular(2)),
            ),
          ],
        );
      case 'peace':
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size * 0.075,
              height: size * 0.04,
              decoration: BoxDecoration(
                border: const Border(bottom: BorderSide(color: ink, width: 1.6)),
                borderRadius: BorderRadius.circular(size * 0.04),
              ),
            ),
            SizedBox(width: size * 0.14),
            Container(
              width: size * 0.075,
              height: size * 0.04,
              decoration: BoxDecoration(
                border: const Border(bottom: BorderSide(color: ink, width: 1.6)),
                borderRadius: BorderRadius.circular(size * 0.04),
              ),
            ),
          ],
        );
      case 'blush':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: size * 0.06,
                  height: size * 0.06,
                  decoration: const BoxDecoration(color: ink, shape: BoxShape.circle),
                ),
                SizedBox(width: size * 0.16),
                Container(
                  width: size * 0.06,
                  height: size * 0.06,
                  decoration: const BoxDecoration(color: ink, shape: BoxShape.circle),
                ),
              ],
            ),
            SizedBox(height: size * 0.04),
            Container(
              width: size * 0.055,
              height: size * 0.055,
              decoration: BoxDecoration(
                color: _kPastelRoseAccent.withValues(alpha: 0.75),
                shape: BoxShape.circle,
              ),
            ),
          ],
        );
      case 'smile':
      default:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: size * 0.065,
                  height: size * 0.065,
                  decoration: const BoxDecoration(color: ink, shape: BoxShape.circle),
                ),
                SizedBox(width: size * 0.16),
                Container(
                  width: size * 0.065,
                  height: size * 0.065,
                  decoration: const BoxDecoration(color: ink, shape: BoxShape.circle),
                ),
              ],
            ),
            SizedBox(height: size * 0.04),
            Container(
              width: size * 0.09,
              height: size * 0.045,
              decoration: BoxDecoration(
                border: const Border(bottom: BorderSide(color: ink, width: 1.6)),
                borderRadius: BorderRadius.circular(size * 0.04),
              ),
            ),
          ],
        );
    }
  }

  Widget _buildHairFront(String style, Color color, double size) {
    switch (style) {
      case 'long':
      case 'wave':
        return Container(
          width: size * 0.60,
          height: size * 0.31,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(size * 0.3),
              bottom: Radius.circular(size * 0.08),
            ),
          ),
        );
      case 'bun':
      case 'ponytail':
        return Container(
          width: size * 0.58,
          height: size * 0.27,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(size * 0.28),
              bottom: Radius.circular(size * 0.08),
            ),
          ),
        );
      case 'bangs':
        return Container(
          width: size * 0.56,
          height: size * 0.25,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(size * 0.28),
              bottom: Radius.circular(size * 0.04),
            ),
          ),
        );
      case 'curly':
        return Container(
          width: size * 0.62,
          height: size * 0.31,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(size * 0.2),
          ),
        );
      case 'dandy':
        return Container(
          width: size * 0.56,
          height: size * 0.24,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(size * 0.28),
              topRight: Radius.circular(size * 0.28),
              bottomRight: Radius.circular(size * 0.16),
            ),
          ),
        );
      case 'short':
      default:
        return Container(
          width: size * 0.56,
          height: size * 0.27,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(size * 0.28),
              bottom: Radius.circular(size * 0.1),
            ),
          ),
        );
    }
  }

  double _getAccessoryTop(String accessory, double size) {
    return switch (accessory) {
      'glasses_round' || 'glasses_square' => size * 0.36,
      'ribbon' => size * 0.09,
      'beret' => size * 0.06,
      'party_hat' => size * 0.04,
      'star' || 'heart' => size * 0.10,
      _ => size * 0.2,
    };
  }

  Widget _buildVectorAccessory(String accessory, double size) {
    switch (accessory) {
      case 'glasses_round':
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size * 0.17,
              height: size * 0.17,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF334155), width: 1.5),
              ),
            ),
            Container(width: size * 0.05, height: 1.4, color: const Color(0xFF334155)),
            Container(
              width: size * 0.17,
              height: size * 0.17,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF334155), width: 1.5),
              ),
            ),
          ],
        );
      case 'glasses_square':
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size * 0.17,
              height: size * 0.13,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: const Color(0xFF1E293B), width: 1.6),
              ),
            ),
            Container(width: size * 0.05, height: 1.4, color: const Color(0xFF1E293B)),
            Container(
              width: size * 0.17,
              height: size * 0.13,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                border: Border.all(color: const Color(0xFF1E293B), width: 1.6),
              ),
            ),
          ],
        );
      case 'ribbon':
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size * 0.11,
              height: size * 0.08,
              decoration: BoxDecoration(
                color: _kPastelRoseAccent,
                borderRadius: BorderRadius.circular(size * 0.04),
              ),
            ),
            Container(
              width: size * 0.05,
              height: size * 0.05,
              decoration: const BoxDecoration(
                color: Color(0xFFEC4899),
                shape: BoxShape.circle,
              ),
            ),
            Container(
              width: size * 0.11,
              height: size * 0.08,
              decoration: BoxDecoration(
                color: _kPastelRoseAccent,
                borderRadius: BorderRadius.circular(size * 0.04),
              ),
            ),
          ],
        );
      case 'beret':
        return Container(
          width: size * 0.44,
          height: size * 0.16,
          decoration: BoxDecoration(
            color: const Color(0xFFF9A8D4),
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(size * 0.14),
              bottom: Radius.circular(size * 0.04),
            ),
          ),
        );
      case 'party_hat':
        return Icon(
          Icons.celebration_rounded,
          size: size * 0.22,
          color: const Color(0xFFF59E0B),
        );
      case 'star':
        return Icon(
          Icons.star_rounded,
          size: size * 0.20,
          color: const Color(0xFFFBBF24),
        );
      case 'heart':
        return Icon(
          Icons.favorite_rounded,
          size: size * 0.19,
          color: _kPastelRoseAccent,
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

/// 아바타 인터랙티브 커스터마이저 위젯 (4개 핵심 탭 + 플랫/라인 벡터 스타일)
class CustomAvatarBuilderWidget extends StatefulWidget {
  const CustomAvatarBuilderWidget({
    super.key,
    required this.initialConfig,
    required this.onChanged,
  });

  final CustomAvatarConfig initialConfig;
  final ValueChanged<CustomAvatarConfig> onChanged;

  @override
  State<CustomAvatarBuilderWidget> createState() =>
      _CustomAvatarBuilderWidgetState();
}

class _CustomAvatarBuilderWidgetState extends State<CustomAvatarBuilderWidget>
    with SingleTickerProviderStateMixin {
  late CustomAvatarConfig _config;
  late TabController _tabController;

  static const List<({String key, String label})> _tabs = [
    (key: 'hair', label: '헤어'),
    (key: 'expression', label: '표정'),
    (key: 'accessory', label: '소품/악세사리'),
    (key: 'bg', label: '배경색'),
  ];

  @override
  void initState() {
    super.initState();
    _config = widget.initialConfig;
    _tabController = TabController(length: _tabs.length, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _update(CustomAvatarConfig newConfig) {
    setState(() => _config = newConfig);
    widget.onChanged(newConfig);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // 중앙 아바타 프리뷰 (컴팩트 직경 80dp)
        Center(
          child: CustomAvatarRendererWidget(
            config: _config,
            size: 80,
            showBorder: true,
          ),
        ),
        const SizedBox(height: 10),

        // 4개 핵심 탭 바 ([헤어] - [표정] - [소품/악세사리] - [배경색])
        Container(
          height: 34,
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(10),
          ),
          child: TabBar(
            controller: _tabController,
            indicatorSize: TabBarIndicatorSize.tab,
            dividerColor: Colors.transparent,
            indicator: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 3,
                ),
              ],
            ),
            labelColor: _kPastelRoseText,
            unselectedLabelColor: AppColors.protoSubtitle,
            labelPadding: EdgeInsets.zero,
            labelStyle:
                const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
            unselectedLabelStyle: const TextStyle(fontSize: 11.5),
            tabs: _tabs.map((t) => Tab(text: t.label)).toList(),
          ),
        ),
        const SizedBox(height: 8),

        // 슬림 탭 컨텐츠 영역
        SizedBox(
          height: 92,
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildHairTab(),
              _buildExpressionTab(),
              _buildAccessoryTab(),
              _buildBgColorTab(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHairTab() {
    const styles = [
      (key: 'short', label: '단발', icon: Icons.face_3_outlined),
      (key: 'long', label: '긴머리', icon: Icons.face_4_outlined),
      (key: 'wave', label: '웨이브', icon: Icons.waves_rounded),
      (key: 'ponytail', label: '포니테일', icon: Icons.face_2_outlined),
      (key: 'bun', label: '똥머리', icon: Icons.blur_circular_rounded),
      (key: 'bangs', label: '앞머리', icon: Icons.face_outlined),
      (key: 'curly', label: '뽀글이', icon: Icons.cloud_outlined),
      (key: 'dandy', label: '댄디', icon: Icons.face_6_outlined),
    ];
    const hairColors = [
      '#2C1D11',
      '#5C3A21',
      '#8B5A2B',
      '#C68B59',
      '#E5A65D',
      '#D47B95',
      '#7B889B',
    ];

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: styles.map((s) {
              final isSelected = _config.hairStyle == s.key;
              return _buildOptionCard(
                label: s.label,
                icon: s.icon,
                isSelected: isSelected,
                onTap: () => _update(_config.copyWith(hairStyle: s.key)),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: hairColors.map((hex) {
            final isSel = _config.hairColor.toLowerCase() == hex.toLowerCase();
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: InkWell(
                onTap: () => _update(_config.copyWith(hairColor: hex)),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: Color(int.parse('0xFF${hex.replaceAll('#', '')}')),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSel ? _kPastelRoseAccent : Colors.white,
                      width: isSel ? 2.2 : 1.2,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildExpressionTab() {
    const expressions = [
      (key: 'smile', label: '미소', icon: Icons.sentiment_satisfied_outlined),
      (key: 'wink', label: '윙크', icon: Icons.sentiment_very_satisfied_outlined),
      (key: 'sparkle', label: '초롱', icon: Icons.auto_awesome_outlined),
      (key: 'blush', label: '발그레', icon: Icons.favorite_border_rounded),
      (key: 'cool', label: '시크', icon: Icons.sentiment_neutral_outlined),
      (key: 'peace', label: '뿌듯', icon: Icons.mood_outlined),
    ];

    return Center(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: expressions.map((e) {
            return _buildOptionCard(
              label: e.label,
              icon: e.icon,
              isSelected: _config.expression == e.key,
              onTap: () => _update(_config.copyWith(expression: e.key)),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildAccessoryTab() {
    const accessories = [
      (key: 'none', label: '없음', icon: Icons.block_rounded),
      (key: 'glasses_round', label: '동글안경', icon: Icons.visibility_outlined),
      (key: 'glasses_square', label: '뿔테안경', icon: Icons.crop_landscape_rounded),
      (key: 'ribbon', label: '리본핀', icon: Icons.redeem_outlined),
      (key: 'beret', label: '베레모', icon: Icons.umbrella_outlined),
      (key: 'party_hat', label: '고깔', icon: Icons.celebration_outlined),
      (key: 'star', label: '별핀', icon: Icons.star_outline_rounded),
      (key: 'heart', label: '하트핀', icon: Icons.favorite_border_rounded),
    ];

    return Center(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: accessories.map((a) {
            return _buildOptionCard(
              label: a.label,
              icon: a.icon,
              isSelected: _config.accessory == a.key,
              onTap: () => _update(_config.copyWith(accessory: a.key)),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildBgColorTab() {
    const bgColors = [
      (hex: '#FFE4E6', label: '로즈'),
      (hex: '#FEF3C7', label: '레몬'),
      (hex: '#E0E7FF', label: '인디고'),
      (hex: '#DCFCE7', label: '민트'),
      (hex: '#EDE9FE', label: '라벤더'),
      (hex: '#FFEDD5', label: '피치'),
      (hex: '#F3F4F6', label: '실버'),
    ];
    const skins = ['#FFE0BD', '#F5D0A9', '#E8B887', '#C68642'];

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: bgColors.map((b) {
              final isSelected =
                  _config.bgColor.toLowerCase() == b.hex.toLowerCase();
              return Padding(
                padding: const EdgeInsets.only(right: 6),
                child: InkWell(
                  onTap: () => _update(_config.copyWith(bgColor: b.hex)),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 50,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: isSelected ? _kPastelRoseBg : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isSelected ? _kPastelRoseAccent : AppColors.border,
                        width: isSelected ? 1.5 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: Color(
                              int.parse('0xFF${b.hex.replaceAll('#', '')}'),
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          b.label,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected
                                ? _kPastelRoseText
                                : AppColors.protoCardText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 7),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text(
              '피부톤',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: AppColors.protoSubtitle,
              ),
            ),
            const SizedBox(width: 8),
            ...skins.map((hex) {
              final isSel = _config.skinColor.toLowerCase() == hex.toLowerCase();
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: InkWell(
                  onTap: () => _update(_config.copyWith(skinColor: hex)),
                  borderRadius: BorderRadius.circular(999),
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: Color(int.parse('0xFF${hex.replaceAll('#', '')}')),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSel ? _kPastelRoseAccent : Colors.white,
                        width: isSel ? 2 : 1.2,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ],
        ),
      ],
    );
  }

  Widget _buildOptionCard({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 54,
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: isSelected ? _kPastelRoseBg : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? _kPastelRoseAccent : AppColors.border,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: isSelected ? _kPastelRoseText : AppColors.protoCardText,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected ? _kPastelRoseText : AppColors.protoHeading,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
