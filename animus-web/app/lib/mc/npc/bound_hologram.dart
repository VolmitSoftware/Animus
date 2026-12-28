import 'package:block_stage/block_stage.dart' show Vector3;

import '../../logic/gui/gui_json.dart';
import '../../logic/gui/holo_piece.dart';
import '../../logic/gui/play/hologram_visit.dart';
import '../../logic/gui/play/window_visit.dart' show FindDocument;
import '../../logic/motion/place.dart';
import '../gui/holo_things.dart';
import '../scene/figure_models.dart';
import 'npc_picture.dart' show placeOf;

/// A hologram that hangs over an NPC and goes where it goes, as `HoloService`
/// places it.
final class BoundHologram {
  BoundHologram(String id, JsonMap json, {required FindDocument find, Map<String, JsonMap> animations = const <String, JsonMap>{}, this.offset})
    : _visit = HologramVisit(id, json, find: find, animations: animations);

  final HologramVisit _visit;

  /// From its feet; above its head without one.
  final Place? offset;
  Map<String, HoloPiece>? _pieces;
  Object? _stamp;

  static const double _over = .6;

  /// How it shows at [time] over a body [height] high with its feet at [feet].
  HoloPicture at(
    double time, {
    required Vector3 feet,
    required double height,
    required String key,
    FigureModels? models,
    String? Function(String player)? headSkin,
  }) {
    final Place at = placeOf(feet) + (offset ?? Place(0, height + _over, 0));
    _visit.passTo(time.floor());
    final bool moved = at != _visit.at;
    _visit.at = at;
    if (_pieces == null || moved || _visit.stamp != _stamp) {
      _stamp = _visit.stamp;
      _pieces = _visit.shows ? _visit.pieces : const <String, HoloPiece>{};
    }
    return holoPicture(_pieces!, key: key, models: models, time: time, headSkin: headSkin);
  }
}
