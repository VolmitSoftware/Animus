import 'dart:typed_data';

import 'package:animus_editor/host/page_pictures.dart';
import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/mc/gui/screen/screen_sheet.dart';
import 'package:animus_editor/parts/gui/screen_controller.dart';
import 'package:animus_editor/parts/stage/stage_controller.dart' show StageController;
import 'package:animus_editor/services/model_pack.dart';
import 'package:block_stage/block_stage.dart';

/// Pictures without a browser: it keeps what would have been drawn.
final class TestPictures implements PagePictures {
  /// What shows on the page.
  PagePicture? onPage;

  /// Whether the browser can draw a stage.
  bool draws = true;

  /// What does not arrive in time.
  Set<String> missing = const <String>{};
  final List<DrawnStage> stages = <DrawnStage>[];
  final List<({ScreenSheet sheet, double width, double height})> screens = <({ScreenSheet sheet, double width, double height})>[];

  static final Uint8List png = Uint8List.fromList(const <int>[137, 80, 78, 71]);

  @override
  Future<PagePicture?> shown() async => onPage;

  @override
  Future<PagePicture?> stage(StageController stage) async {
    if (!draws) return null;
    stages.add(DrawnStage(stage.frame, stage.pictures));
    return PagePicture(png, stage.widthPx.round(), stage.heightPx.round(), missing: missing);
  }

  @override
  Future<PagePicture?> screen(ScreenController screen, ModelPack models) async {
    screens.add((sheet: screen.sheet(), width: screen.place.boxWidth, height: screen.place.boxHeight));
    return PagePicture(png, screen.place.boxWidth.round(), screen.place.boxHeight.round(), missing: missing);
  }
}

final class DrawnStage {
  DrawnStage(this.frame, Pixels? Function(String id)? pictures)
      : eye = frame.eye,
        dayTime = frame.stage.sky?.dayTime,
        things = <String, StageThing>{for (final StageThing each in frame.stage.things) each.key: each} {
    for (final Figure each in things.values.whereType<Figure>()) {
      for (final FigurePart part in each.parts) {
        textures[part.texture] = pictures?.call(part.texture);
      }
    }
  }

  final StageFrame frame;
  final Eye eye;
  final double? dayTime;

  /// By their keys.
  final Map<String, StageThing> things;

  /// Every texture of a figure, with the picture that is not from the game.
  final Map<String, Pixels?> textures = <String, Pixels?>{};
}
