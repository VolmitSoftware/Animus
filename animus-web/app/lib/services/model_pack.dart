/// The Minecraft models and textures the editor draws with
/// (`assets/mc/<version>/`), read once per page. Nothing loads until the first
/// view asks, and entity textures decode on first use. A failed load says so
/// until [ModelPack.retry]. What only did not arrive is asked for again after
/// a while.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:block_stage/block_stage.dart' show GameFont, ParticleSheet;

import '../host/app_files.dart';
import '../host/pixels.dart';
import '../logic/npc/placeholder_skins.dart';
import '../mc/assets/mc_model_resolver.dart';
import '../mc/assets/mc_model_store.dart';
import '../mc/assets/mc_pack_manifest.dart';
import '../mc/assets/mc_uv.dart';
import '../mc/mesh/mc_generated_mesher.dart';
import '../mc/rigs/mc_trims.dart';
import 'second_tries.dart';

/// Why the pack did not load.
enum ModelPackFailure {
  /// The site was built without the extracted Minecraft assets.
  missing,

  /// The files did not arrive, or could not be read.
  network,
}

/// One texture of an atlas as the item mesher reads it.
final class _Tile implements McPixelSource {
  const _Tile(this._atlas, this._entry, this.height);

  final Pixels _atlas;
  final McAtlasEntry _entry;

  @override
  int get width => _entry.width;

  /// Of the first frame.
  @override
  final int height;

  @override
  int alphaAt(int x, int y) => x < 0 || y < 0 || x >= width || y >= height ? 0 : _atlas.rgba[((_entry.y + y) * _atlas.width + _entry.x + x) * 4 + 3];
}

/// What every view shares once the pack is there.
final class ModelPackData {
  const ModelPackData(this.manifest, this.resolver, this.blocks, this.items, {required this.font, required this.particles});

  final McPackManifest manifest;
  final McModelResolver resolver;
  final GameFont font;
  final ParticleSheet particles;

  /// The atlases.
  final Pixels blocks;
  final Pixels items;

  /// Frame 0 of a texture wherever it lives, items first: a generated item's
  /// `block/` layer is copied into the items atlas by the pack.
  McUvRect? uvAny(String textureId) => manifest.items.uv(textureId) ?? manifest.blocks.uv(textureId);

  /// One texture (frame 0), read from the atlas it is in, items first like
  /// [uvAny].
  McPixelSource tile(String textureId) {
    final bool inItems = manifest.items.entries.containsKey(textureId);
    final McAtlasEntry? entry = (inItems ? manifest.items : manifest.blocks).entries[textureId];
    if (entry == null) return const McListPixels(16, 16, <int>[]);
    return _Tile(inItems ? items : blocks, entry, entry.height ~/ entry.frames);
  }
}

final class ModelPack {
  ModelPack(this._files, this._decode);

  final AppFiles _files;
  final Future<Pixels?> Function(Uint8List bytes) _decode;

  Future<ModelPackData>? _loading;
  ModelPackData? _data;
  Object? _error;
  final Map<String, Pixels> _textures = <String, Pixels>{};
  final Map<String, Future<void>> _decoding = <String, Future<void>>{};
  final Set<String> _broken = <String>{};
  final SecondTries _tries = SecondTries();
  final List<void Function()> _listeners = <void Function()>[];

  /// The pack itself among [_tries], which no texture is called.
  static const String _whole = '';

  static String get _folder => mcPackBaseUrl(mcPackVersion);

  /// Files of the editor by the ids stages bind, beside those of the pack.
  static final Map<String, String> _own = <String, String>{
    for (final PlaceholderSkin skin in placeholderSkins) skin.textureId: skin.url,
  };

  /// Null until the pack is there.
  ModelPackData? get data => _data;

  bool get loading => _loading != null && _data == null && _error == null;

  ModelPackFailure? get failure => switch (_error) {
        null => null,
        AppFileFailure(missing: true) => ModelPackFailure.missing,
        _ => ModelPackFailure.network,
      };

  /// [listener] runs when the pack or a texture arrives or fails.
  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _changed() {
    for (final void Function() listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  Future<ModelPackData> load() => _loading ??= _load().then(
        (ModelPackData data) {
          _data = data;
          _tries.settled(_whole);
          _changed();
          return data;
        },
        onError: (Object error, StackTrace trace) {
          _error = error;
          if (failure == ModelPackFailure.network) _tries.later(_whole, () => unawaited(retry().then<void>((ModelPackData _) {}, onError: (Object _) {})));
          _changed();
          Error.throwWithStackTrace(error, trace);
        },
      );

  /// Forgets a failed load and starts again.
  Future<ModelPackData> retry() {
    if (_error != null) {
      _error = null;
      _loading = null;
      final Future<ModelPackData> again = load();
      _changed();
      return again;
    }
    return load();
  }

  Future<ModelPackData> _load() async {
    final McPackManifest manifest = McPackManifest.fromJson(await _json('pack.json'));
    final Future<List<Map<String, Object?>>> files = Future.wait(<Future<Map<String, Object?>>>[_json(manifest.modelsPath), _json('effects/font.json'), _json('effects/particles.json')]);
    final Future<List<Pixels>> atlases = Future.wait(<Future<Pixels>>[_picture(manifest.blocks.image), _picture(manifest.items.image)]);
    await Future.wait<Object>(<Future<Object>>[files, atlases]);
    final <Map<String, Object?>>[Map<String, Object?> models, Map<String, Object?> font, Map<String, Object?> particles] = await files;
    final <Pixels>[Pixels blocks, Pixels items] = await atlases;
    return ModelPackData(manifest, McModelResolver(McJsonModelStore.fromJson(models)), blocks, items, font: GameFont.fromJson(font), particles: ParticleSheet.fromJson(particles));
  }

  /// The picture [file] of what the stage draws beside figures, such as
  /// `sky.png`.
  Future<Pixels> effect(String file) => _picture('effects/$file');

  Future<Map<String, Object?>> _json(String name) async => (await _files.json('$_folder/$name'))! as Map<String, Object?>;

  Future<Pixels> _picture(String name) async {
    final Pixels? decoded = await _decode(await _files.read('$_folder/$name'));
    if (decoded == null) throw FormatException('$name is not a picture');
    return decoded;
  }

  /// Tells the listeners that something made from the pack is there, such as
  /// the states of the blocks.
  void arrived() => _changed();

  /// Every state of every block, or null from a pack that has only the
  /// default ones. Fails when the file did not arrive.
  Future<Map<String, Object?>?> blockStates() async {
    try {
      return await _json('blockstates.json');
    } on AppFileFailure catch (failure) {
      if (failure.missing) return null;
      rethrow;
    }
  }

  /// A decoded texture by its id (`entity/horse/horse_brown`,
  /// `placeholder:guard`); null until [ensure] has read it.
  Pixels? texture(String id) => _textures[id];

  /// True once reading [id] failed.
  bool broken(String id) => _broken.contains(id);

  /// True for a [broken] texture that only did not arrive, and is asked for
  /// again.
  bool late(String id) => _tries.has(id);

  /// True when the pack or the editor has a texture called [id].
  bool has(String id) => switch (mcTrimPictures(id)) {
        final McTrimPictures trim => has(trim.pattern) && has(trim.from) && has(trim.to),
        null => _own.containsKey(id) || (_data?.manifest.entityTextures.containsKey(id) ?? false),
      };

  /// Reads the texture [id] if that was not tried yet. Does nothing for a
  /// texture of the pack while the pack is not there.
  Future<void> ensure(String id) {
    if (_textures.containsKey(id) || _broken.contains(id) || (_data == null && !_own.containsKey(id))) return Future<void>.value();
    return _decoding.putIfAbsent(id, () => _read(id));
  }

  Future<Pixels?> _fetch(String id) async {
    if (mcTrimPictures(id) case final McTrimPictures trim) {
      final List<Pixels?> pictures = await Future.wait(<Future<Pixels?>>[_fetch(trim.pattern), _fetch(trim.from), _fetch(trim.to)]);
      return switch (pictures) {
        <Pixels?>[final Pixels pattern, final Pixels from, final Pixels to] => mcRecoloured(pattern, from: from, to: to),
        _ => null,
      };
    }
    final String? inPack = _data?.manifest.entityTextures[id];
    final String? path = _own[id] ?? (inPack == null ? null : '$_folder/$inPack');
    return path == null ? null : _decode(await _files.read(path));
  }

  Future<void> _read(String id) async {
    try {
      final Pixels? decoded = await _fetch(id);
      _tries.settled(id);
      if (decoded == null) {
        _broken.add(id);
      } else {
        _broken.remove(id);
        _textures[id] = decoded;
      }
    } on Object catch (error) {
      _broken.add(id);
      if (error is AppFileFailure && !error.missing) {
        _tries.later(id, () => unawaited(_decoding.putIfAbsent(id, () => _read(id))));
      } else {
        _tries.settled(id);
      }
    } finally {
      unawaited(_decoding.remove(id));
      _changed();
    }
  }
}
