import 'dart:typed_data';

import '../parts/gui/screen_controller.dart';
import '../parts/stage/stage_controller.dart';
import '../services/model_pack.dart';

/// Pictures of what the editor draws, as PNG files.
abstract interface class PagePictures {
  /// The largest stage, window or map on the page as it is now. Null when none
  /// shows.
  Future<PagePicture?> shown();

  /// [stage] in its own size and view, while the page keeps what it shows. Null
  /// in a browser that cannot draw it.
  Future<PagePicture?> stage(StageController stage);

  /// The window of the game that [screen] draws, in the room it was placed in.
  /// Its items are drawn from [models].
  Future<PagePicture?> screen(ScreenController screen, ModelPack models);
}

final class PagePicture {
  const PagePicture(this.png, this.width, this.height, {this.missing = const <String>{}});

  final Uint8List png;
  final int width, height;

  /// Textures and items that did not come in time and are not in the picture.
  final Set<String> missing;
}
