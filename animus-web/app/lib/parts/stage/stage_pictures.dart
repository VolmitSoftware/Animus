import 'dart:async';
import 'dart:typed_data';

import '../../frame/editor_scope.dart';
import '../../host/pixels.dart';
import '../../state/workspace_repository.dart';
import 'stage_notes.dart' show stageFilePrefix;

/// The pictures of a stage that the models of the game do not have: skins,
/// and the textures of a rig, which the workspace keeps as PNG files.
final class StagePictures {
  StagePictures(this._editor, this._changed, {this.files});

  static const String _skin = 'skin:';

  final Editor _editor;

  /// Runs when a picture was decoded.
  final void Function() _changed;

  /// Where files are read. The open workspace when it is null.
  WorkspaceSnapshot? files;

  final Map<String, (Uint8List, Pixels?)> _decoded = <String, (Uint8List, Pixels?)>{};

  /// Stands in for a file until it is decoded, so nothing flashes white.
  static final Pixels _clear = Pixels(1, 1, Uint8List(4));

  /// How a scene names the PNG at [path] of the workspace.
  static String nameOf(String path) => '$stageFilePrefix$path';

  /// The picture a scene names by [id]; null when it is not one of these, or
  /// cannot be read.
  Pixels? of(String id) {
    if (!id.startsWith(stageFilePrefix)) return _editor.skins.forKey(id.startsWith(_skin) ? id.substring(_skin.length) : id)?.pixels;
    final Uint8List? bytes = (files ?? _editor.store.workspace)?.resources[id.substring(stageFilePrefix.length)];
    if (bytes == null) return null;
    final (Uint8List, Pixels?)? known = _decoded[id];
    if (known != null && identical(known.$1, bytes)) return known.$2;
    // The old picture stays until the new one is decoded.
    final Pixels meanwhile = known?.$2 ?? _clear;
    _decoded[id] = (bytes, meanwhile);
    unawaited(_decode(id, bytes));
    return meanwhile;
  }

  Future<void> _decode(String id, Uint8List bytes) async {
    final Pixels? pixels = await _editor.host.decodeImage(bytes);
    if (!identical(_decoded[id]?.$1, bytes)) return;
    _decoded[id] = (bytes, pixels);
    _changed();
  }
}
