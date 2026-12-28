import 'dart:async';

import 'package:block_stage/block_stage.dart' show GameFont;

import '../host/app_files.dart';
import '../host/editor_host.dart';
import '../host/pixels.dart';
import '../mc/assets/mc_pack_manifest.dart';
import '../mc/gui/screen/screen_art.dart';
import '../mc/gui/screen/screen_font.dart';
import 'second_tries.dart';

/// Why the windows have no pictures.
enum ScreenFailure {
  /// The site was built without them.
  missing,

  /// They did not arrive.
  network,
}

/// The pictures and letters that windows of the game are drawn from, read once
/// for the page when the first window asks. What did not arrive is asked for
/// again after a while.
final class ScreenPack {
  ScreenPack._(this._host);

  static final Expando<ScreenPack> _kept = Expando<ScreenPack>('screen pack');

  static ScreenPack of(EditorHost host) => _kept[host] ??= ScreenPack._(host);

  final EditorHost _host;
  final SecondTries _tries = SecondTries();
  final Set<void Function()> _listeners = <void Function()>{};
  Future<void>? _loading;

  /// Null until the pack is there.
  ScreenArt? art;

  /// The letters, or empty ones of about their width until they are there.
  ScreenFont get font => art?.font ?? _blank;
  static final ScreenFont _blank = ScreenFont.blank();

  ScreenFailure? failure;

  /// Runs when the pack has come or failed.
  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  Future<void> load() => _loading ??= _load();

  Future<void> retry() {
    if (art == null) _loading = null;
    return load();
  }

  Future<void> _load() async {
    final String folder = mcPackBaseUrl(mcPackVersion);
    try {
      final Object? sprites = await _host.files.json('$folder/screen/sprites.json'), letters = await _host.files.json('$folder/effects/font.json');
      final Pixels? sheet = await _picture('$folder/screen/sprites.png'), ink = await _picture('$folder/effects/font.png');
      _tries.settled(folder);
      if (sheet == null || ink == null) {
        failure = ScreenFailure.missing;
      } else {
        art = ScreenArt(sheet, ScreenArt.spritesOf(sprites! as Map<String, Object?>), ScreenFont(GameFont.fromJson(letters! as Map<String, Object?>), ink));
        failure = null;
      }
    } on AppFileFailure catch (error) {
      failure = error.missing ? ScreenFailure.missing : ScreenFailure.network;
      if (error.missing) {
        _tries.settled(folder);
      } else {
        _tries.later(folder, () => unawaited(retry()));
      }
    }
    for (final void Function() listener in _listeners.toList()) {
      listener();
    }
  }

  Future<Pixels?> _picture(String path) async => _host.decodeImage(await _host.files.read(path));
}
