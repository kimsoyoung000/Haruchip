import 'package:flutter/foundation.dart';

import '../models/fandom_catalog_spec.dart';
import 'fandom_catalog_repository.dart';

/// 레거시 호환용 멤버 프리셋 모델 ([FandomMemberSpec] 어댑터)
@immutable
class KpopMemberPreset {
  const KpopMemberPreset({
    required this.name,
    required this.birthDate,
    required this.position,
    this.emoji = '🎤',
  });

  factory KpopMemberPreset.fromSpec(FandomMemberSpec spec) {
    return KpopMemberPreset(
      name: spec.displayName,
      birthDate: spec.birthDate ?? DateTime(2000, 1, 1),
      position: spec.position,
      emoji: spec.emoji,
    );
  }

  final String name;
  final DateTime birthDate;
  final String position;
  final String emoji;
}

/// 레거시 호환용 아티스트 프리셋 모델 ([FandomGroupSpec] 어댑터)
@immutable
class KpopArtistPreset {
  const KpopArtistPreset({
    required this.id,
    required this.groupName,
    required this.fandomName,
    required this.debutDate,
    required this.officialColorHex,
    required this.members,
    this.emoji = '✨',
  });

  factory KpopArtistPreset.fromSpec(FandomGroupSpec spec) {
    return KpopArtistPreset(
      id: spec.id,
      groupName: spec.displayName,
      fandomName: spec.fandomName,
      debutDate: spec.debutDate ?? DateTime(2000, 1, 1),
      officialColorHex: spec.officialColorHex,
      emoji: spec.emoji,
      members: spec.members
          .map(KpopMemberPreset.fromSpec)
          .toList(growable: false),
    );
  }

  final String id;
  final String groupName;
  final String fandomName;
  final DateTime debutDate;
  final String officialColorHex;
  final List<KpopMemberPreset> members;
  final String emoji;
}

/// 레거시 정적 파사드 — 내부 데이터는 [FandomCatalogRegistry] / [FandomCatalogRepository]에 위임한다.
class KpopArtistDatabase {
  static List<KpopArtistPreset> get presets => FandomCatalogRegistry
      .instance.groups
      .map(KpopArtistPreset.fromSpec)
      .toList(growable: false);

  static KpopArtistPreset? findById(String id) {
    final spec = FandomCatalogRegistry.instance.findGroupById(id);
    return spec != null ? KpopArtistPreset.fromSpec(spec) : null;
  }

  static List<KpopArtistPreset> search(String query) {
    return FandomCatalogRegistry.instance
        .searchGroups(query)
        .map(KpopArtistPreset.fromSpec)
        .toList(growable: false);
  }
}
