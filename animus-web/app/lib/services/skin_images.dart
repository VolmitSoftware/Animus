/// The skins this page has loaded, as 64x64 pictures: the PNGs a workspace
/// keeps, files and addresses the user gave, and the textures of signed skins
/// (see [SkinImages.textures]). Kept by skin hash, or by NPC when the
/// definition names no skin.
library;

import 'dart:async';
import 'dart:typed_data';

import '../host/app_files.dart' show AppFileFailure;
import '../host/editor_host.dart';
import '../host/pixels.dart';
import '../logic/npc/default_skins.dart';
import '../logic/npc/placeholder_skins.dart';
import 'second_tries.dart';
import 'skin_textures.dart';

final class LoadedSkin {
  const LoadedSkin({required this.textureId, required this.source, required this.pixels, required this.png});

  /// The image id stages bind.
  final String textureId;

  /// Where it came from, for the line that says so.
  final String source;

  /// 64x64, legacy skins widened. A cape is 64x32.
  final Pixels pixels;

  /// [pixels] as the PNG a workspace keeps.
  final Uint8List png;
}

final class SkinImages {
  SkinImages(this._host);

  final EditorHost _host;
  final Map<String, LoadedSkin> _loaded = <String, LoadedSkin>{};
  final Map<String, Uint8List> _tried = <String, Uint8List>{};
  final List<void Function()> _listeners = <void Function()>[];

  /// Signed skins' textures, fetched from their documents' texture URLs and
  /// kept under the skin hash.
  late final SkinTextures textures = SkinTextures((String hash, Uri address) async {
    await keep(hash, await _host.fetchSkin(address), 'textures.minecraft.net', widens: !hash.startsWith(_cape));
  });

  static const String _cape = 'cape:';

  /// The cape at [address]. The first call starts to fetch it; listeners hear
  /// when it is there.
  LoadedSkin? cape(String address) {
    final String key = '$_cape$address';
    if (textures.stateOf(key) == null) unawaited(textures.load(key, address));
    return _loaded[key];
  }

  /// [listener] runs when a skin arrives.
  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _changed() {
    for (final void Function() listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  LoadedSkin? forKey(String key) => _loaded[key];

  final Set<String> _missed = <String>{};

  /// Whether the picture under [key] could not be read.
  bool missed(String key) => _missed.contains(key) && !_loaded.containsKey(key);

  void _miss(String key) {
    _missed.add(key);
    _changed();
  }

  /// The skin under [key]. The first call with the [png] a workspace keeps
  /// (see `skinImagePath`) starts reading it; listeners hear when it is there.
  LoadedSkin? forKeyOrWorkspace(String key, Uint8List? png) {
    final LoadedSkin? loaded = _loaded[key];
    if (loaded != null || png == null || png.isEmpty || identical(_tried[key], png)) return loaded;
    _tried[key] = png;
    unawaited(keep(key, png, 'the PNG kept in this workspace').then<void>((LoadedSkin _) {}, onError: (Object _) => _miss(key)));
    return null;
  }

  /// Keeps [skin] under another key too (a skin made before its hash was
  /// known).
  void alias(String key, LoadedSkin skin) {
    _loaded[key] = skin;
    _changed();
  }

  /// Fetches a PNG from [address] (it must allow cross-origin reads) and keeps
  /// it under [key].
  Future<LoadedSkin> fetchUrl(String key, String address) async {
    final Uri uri = Uri.parse(address.trim());
    if (uri.scheme != 'https' && uri.scheme != 'http') throw const FormatException('Use an http or https address.');
    final Uint8List bytes;
    try {
      bytes = await _host.fetchSkin(uri);
    } on SkinTextureRefused catch (refused) {
      throw StateError('HTTP ${refused.status}');
    }
    return keep(key, bytes, uri.toString());
  }

  /// Keeps one of the editor's own skins under [key].
  Future<LoadedSkin> builtIn(String key, PlaceholderSkin skin) async => keep(key, await _host.files.read(skin.url), 'the built-in ${skin.label} skin');

  final Set<String> _asked = <String>{};
  final SecondTries _tries = SecondTries();

  /// The game's own [skin]. The first call starts reading it; listeners hear
  /// when it is there.
  LoadedSkin? standard(DefaultSkin skin) {
    final LoadedSkin? loaded = _loaded[skin.texture];
    if (loaded == null && _asked.add(skin.texture)) unawaited(_readStandard(skin));
    return loaded;
  }

  Future<void> _readStandard(DefaultSkin skin) async {
    try {
      await keep(skin.texture, await _host.files.read(skin.url), 'the ${skin.label} skin of the game');
      _tries.settled(skin.texture);
    } on Object catch (error) {
      if (error is AppFileFailure && !error.missing) _tries.later(skin.texture, () => unawaited(_readStandard(skin)));
      // The stage says what is missing.
      _miss(skin.texture);
    }
  }

  /// The skin [hash]: the PNG the workspace keeps, or the signed texture at
  /// [address], which the first call starts to fetch.
  LoadedSkin? face(String hash, {Uint8List? png, String? address}) {
    final LoadedSkin? loaded = forKeyOrWorkspace(hash, png);
    if (loaded == null && png == null && address != null && textures.stateOf(hash) == null) unawaited(textures.load(hash, address));
    return loaded;
  }

  /// Decodes [bytes], checks that it is a 64x64 or legacy 64x32 skin, widens a
  /// legacy skin the way the client does, and keeps it under [key]. A cape is
  /// 64x32 and stays so.
  Future<LoadedSkin> keep(String key, Uint8List bytes, String source, {bool widens = true}) async {
    final Pixels? decoded = await _host.decodeImage(bytes);
    if (decoded == null) throw StateError('$source is not a picture.');
    final int w = decoded.width, h = decoded.height;
    if (w != 64 || (h != 64 && h != 32)) throw FormatException('A skin is 64x64 or 64x32 pixels; this image is ${w}x$h.');
    final Pixels pixels = h == 32 && widens ? widenLegacySkin(decoded) : decoded;
    final LoadedSkin skin = LoadedSkin(textureId: 'skin:$key', source: source, pixels: pixels, png: await _host.encodeImage(pixels));
    _loaded[key] = skin;
    _changed();
    return skin;
  }
}

/// Each face of the left leg and arm: where its right counterpart lies, how
/// far away it goes, and its size.
const List<(int, int, int, int, int, int)> _legacyFaces = <(int, int, int, int, int, int)>[
  (4, 16, 16, 32, 4, 4),
  (8, 16, 16, 32, 4, 4),
  (0, 20, 24, 32, 4, 12),
  (4, 20, 16, 32, 4, 12),
  (8, 20, 8, 32, 4, 12),
  (12, 20, 16, 32, 4, 12),
  (44, 16, -8, 32, 4, 4),
  (48, 16, -8, 32, 4, 4),
  (40, 20, 0, 32, 4, 12),
  (44, 20, -8, 32, 4, 12),
  (48, 20, -16, 32, 4, 12),
  (52, 20, -8, 32, 4, 12),
];

/// `SkinTextureDownloader.processLegacySkin`: a 64x32 skin as 64x64, where the
/// left leg and arm copy the right ones, each face mirrored.
Pixels widenLegacySkin(Pixels legacy) {
  final Uint8List wide = Uint8List(64 * 64 * 4)..setRange(0, 64 * 32 * 4, legacy.rgba);
  for (final (int x, int y, int dx, int dy, int w, int h) in _legacyFaces) {
    for (int row = 0; row < h; row++) {
      for (int column = 0; column < w; column++) {
        final int from = ((y + row) * 64 + x + column) * 4;
        final int to = ((y + dy + row) * 64 + x + dx + w - 1 - column) * 4;
        wide.setRange(to, to + 4, wide, from);
      }
    }
  }
  return Pixels(64, 64, wide);
}
