/// Lines for what the stage could not draw.
library;

import 'dart:async';

import '../../logic/held_notes.dart';
import '../../logic/item_ids.dart' show itemName;
import '../../mc/assets/mc_ids.dart';
import '../../mc/assets/mc_pack_manifest.dart' show mcPackVersion;
import 'stage_controller.dart';

/// Begins the texture id of a PNG that the workspace keeps.
const String stageFilePrefix = 'file:';

/// For a texture that could not be read: a loaded picture ([runtime]), or one
/// of the asset pack, which may not have it ([inPack]).
String stageTextureNote(String id, {required bool runtime, required bool inPack}) => id.startsWith(stageFilePrefix)
    ? 'The picture ${id.substring(stageFilePrefix.length)} is not in this workspace or is no PNG, so it is drawn white.'
    : runtime
    ? 'An image failed to load and is drawn white. Load the PNG again.'
    : inPack
        ? 'Texture $id failed to load and is drawn white. Reload to retry.'
        : 'Texture $id is not in the asset pack and is drawn white. Extract the pack again from a $mcPackVersion client jar.';

/// For an item without a model, from the resolver's [reason].
String stageItemNote(String item, String reason) {
  final String name = itemName(item.contains(':') ? item : 'minecraft:${mcStrip(item)}');
  if (reason.startsWith('no item definition')) return '$name is not drawn: Minecraft $mcPackVersion has no such item.';
  return '$name is not drawn: it has no model the preview can draw.';
}

/// Puts the notes of each frame on the controller: a note already shown stays
/// while it holds, a new one waits until typing pauses.
final class StageNotes {
  StageNotes(this._controller, {required this.pause});

  final StageController _controller;
  final Duration pause;
  List<String> _latest = const <String>[];
  Timer? _waiting;

  void frame(List<String> notes) {
    if (notes.join('\n') == _latest.join('\n')) return;
    _latest = notes;
    _waiting?.cancel();
    final List<String> kept = keptNotes(_controller.notes, notes);
    _controller.notes = kept;
    if (kept.length < notes.length) _waiting = Timer(pause, () => _controller.notes = _latest);
  }

  void dispose() => _waiting?.cancel();
}
