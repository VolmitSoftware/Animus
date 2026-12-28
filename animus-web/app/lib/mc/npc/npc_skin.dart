/// Skin documents (`skins/<sha256>.json`, read by `SkinDocuments`): the
/// signed Mojang `textures` property, kept opaque by the server. The preview
/// reads only the skin model (classic or slim) and the texture URL from it.
/// The PNG comes from that URL (Mojang's texture host allows cross-origin
/// reads, see `SkinTextures`), from a PNG the workspace keeps, or from one the
/// user loads. The server keeps no decoded textures.
library;

import 'dart:convert';

import '../rigs/mc_rigs.dart' show mcAlexTexture, mcSteveTexture;

/// The skin a player body wears: a pack texture id or the id of a picture the
/// stage was given, the arm model and the cape.
final class NpcSkinChoice {
  const NpcSkinChoice({required this.textureId, required this.slim, this.cape});

  static const NpcSkinChoice steve = NpcSkinChoice(textureId: mcSteveTexture, slim: false);
  static const NpcSkinChoice alex = NpcSkinChoice(textureId: mcAlexTexture, slim: true);

  final String textureId;
  final bool slim;

  /// Texture of the cape, or null without one.
  final String? cape;
}

final class NpcSkinInfo {
  const NpcSkinInfo({required this.slim, this.textureUrl, this.capeUrl, this.signed = false});

  /// Null when [document] is not a readable skin document.
  static NpcSkinInfo? fromDocument(Object? document) {
    if (document is! Map<String, Object?>) return null;
    final Object? raw = document['textureRaw'];
    if (raw is! String || raw.isEmpty) return null;
    Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(base64.decode(base64.normalize(raw))));
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, Object?>) return null;
    final Object? textures = decoded['textures'];
    final Object? skin = textures is Map<String, Object?> ? textures['SKIN'] : null, cape = textures is Map<String, Object?> ? textures['CAPE'] : null;
    final String? capeUrl = cape is Map<String, Object?> && cape['url'] is String ? cape['url']! as String : null;
    if (skin is! Map<String, Object?>) return NpcSkinInfo(slim: false, capeUrl: capeUrl, signed: document['signature'] is String);
    final Object? metadata = skin['metadata'];
    final bool slim = metadata is Map<String, Object?> && metadata['model'] == 'slim';
    return NpcSkinInfo(
      slim: slim,
      textureUrl: skin['url'] is String ? skin['url']! as String : null,
      capeUrl: capeUrl,
      signed: document['signature'] is String,
    );
  }

  final bool slim;
  final String? textureUrl, capeUrl;
  final bool signed;
}
