import 'dart:async';
import 'dart:typed_data';

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/mc/assets/mc_uv.dart' show mcBlockSheet, mcItemSheet;
import 'package:animus_editor/services/model_pack.dart';
import 'package:block_stage/block_stage.dart';
import 'package:block_stage/web.dart' show StagePainter, putEffects;

/// Brings the textures that figures name onto the graphics card.
final class StageTextures {
  StageTextures(this._painter, this._changed);

  final StagePainter _painter;

  /// Runs when a texture that a stage waits for is here.
  final void Function() _changed;

  /// Kept beside those of the last picture.
  static const int _most = 120;

  /// Drawn for a picture that cannot be read.
  static final Pixels _white = Pixels(1, 1, Uint8List.fromList(const <int>[255, 255, 255, 255]));

  ModelPack? _pack;
  ModelPackData? _data;

  /// The pack whose sky, letters and particles were asked for.
  ModelPack? _around;
  static const Duration _again = Duration(seconds: 5);

  /// The pictures of the stage that has the canvas.
  Pixels? Function(String id)? pictures;

  /// What is on the card, the one used last at the end.
  final Map<String, Pixels> _known = <String, Pixels>{};

  /// Those of the figures shown that could not be read.
  final Set<String> failed = <String>{};

  /// Takes the sheets of [pack] as soon as they are here. What the package
  /// draws around the figures does not wait for them.
  void follow(ModelPack? pack) {
    if (pack != null && !identical(pack, _around)) {
      _around = pack;
      unawaited(_bringAround(pack));
    }
    final ModelPackData? data = pack?.data;
    if (identical(pack, _pack) && identical(data, _data)) return;
    _pack = pack;
    _data = data;
    if (data == null) return;
    _painter.textures
      ..put(mcBlockSheet, TileImage(data.blocks.width, data.blocks.height, data.blocks.rgba))
      ..put(mcItemSheet, TileImage(data.items.width, data.items.height, data.items.rgba));
  }

  Future<void> _bringAround(ModelPack pack) async {
    try {
      await putEffects(_painter.textures, (String file) async {
        final Pixels picture = await pack.effect(file);
        return (picture.width, picture.height, picture.rgba);
      });
    } on Object {
      await Future<void>.delayed(_again);
      if (identical(_around, pack)) _around = null;
    }
    _changed();
  }

  /// Puts what [things] name on the card and reads what is not here yet. True
  /// when nothing is on its way.
  bool ready(Iterable<StageThing> things) {
    bool ready = true;
    for (final StageThing thing in things) {
      if (thing is! Figure) continue;
      for (final FigurePart part in thing.parts) {
        ready = _bring(part.texture) && ready;
      }
    }
    return ready;
  }

  /// The same for a whole stage; what others used goes when there is too much.
  void bring(Stage stage) {
    failed.clear();
    ready(stage.things);
    while (_known.length > _most) {
      final String oldest = _known.keys.first;
      if (_used(stage, oldest)) break;
      _known.remove(oldest);
      _painter.textures.remove(oldest);
    }
  }

  static bool _used(Stage stage, String name) => stage.things.any((StageThing each) => each is Figure && each.parts.any((FigurePart part) => part.texture == name));

  bool _bring(String name) {
    if (name == mcBlockSheet || name == mcItemSheet) return _data != null;
    Pixels? picture = pictures?.call(name) ?? _pack?.texture(name);
    if (picture == null) {
      final ModelPack? pack = _pack;
      final bool reads = pack != null && !pack.broken(name) && pack.has(name);
      if (reads) {
        unawaited(pack.ensure(name));
        return false;
      }
      failed.add(name);
      picture = _white;
    }
    final Pixels? known = _known.remove(name);
    _known[name] = picture;
    if (!identical(known, picture)) _painter.textures.put(name, TileImage.skin(picture.width, picture.height, picture.rgba));
    return true;
  }
}
