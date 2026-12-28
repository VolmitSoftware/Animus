import 'dart:math' as math;

import '../../motion/place.dart';
import '../gui_json.dart';
import '../holo_piece.dart';
import '../hologram_layout.dart';
import 'action_run.dart';
import 'world_visit.dart';

/// A hologram that somebody tries, as `HoloService` draws and presses it for
/// one viewer.
final class HologramVisit extends WorldVisit {
  /// [page] is the one it opens with. The conditions of the variants do not
  /// count: [variant] is the one that shows, or none does.
  HologramVisit(
    this.id,
    JsonMap json, {
    required super.find,
    super.animations,
    this._page,
    int? variant,
    this.at = Place.zero,
    super.seed,
    super.events,
    super.player,
    super.tick,
  }) : json = _shows(json, variant) {
    carry(json);
  }

  static JsonMap _shows(JsonMap json, int? variant) => <String, Object?>{
    ...json,
    'variants': <Object?>[
      if (variant != null) <String, Object?>{...asMap(asList(json['variants'])[variant]), 'when': true},
    ],
  };

  @override
  final String id;
  @override
  final JsonMap json;

  /// Its anchor, which goes along with an NPC that carries it.
  Place at;
  String? _page;

  /// Ticks after which its texts are read again.
  late final int every = math.max(1, asInt(asMap(json['refresh'])['contentTicks']) ?? asInt(json['refreshTicks']) ?? 10);

  int _clicked = 0;

  @override
  int get readAt => math.max(tick - tick % every, _clicked);

  @override
  bool get open => true;

  /// Whether the player sees any of it.
  bool get shows => values.holds(json['show']);

  HologramShown get _shown => hologramShown(json, values, page: _page);

  /// The id of the page that shows.
  String? get pageId => _shown.page;

  static String? _idOf(Object? page) => asString(asMap(page)['id']);

  @override
  int get page => math.max(0, asList(json['pages']).indexWhere((Object? page) => _idOf(page) == _page));

  @override
  int get pages => math.max(1, asList(json['pages']).length);

  @override
  Map<String, HoloPiece> get pieces {
    // The page a viewer may read is known only with its conditions.
    _page = _shown.page;
    return hologramPieces(json, _shown, values, at: at).pieces;
  }

  /// Which line of [lines] is drawn at [row] of the text, or in [slot].
  int? lineAt({int? row, String slot = 'text'}) => hologramLineAt(_shown, values, row: row, slot: slot);

  @override
  late final bool timed = followsTime(json);

  /// Whether a press does something.
  bool get presses => asList(json['actions']).isNotEmpty;

  @override
  void click(GuiClick how) {
    run.click(asList(json['actions']), how, () => values);
    _clicked = tick;
  }

  @override
  bool navigate(String mode, String target) {
    if (mode == 'page' && asList(json['pages']).isNotEmpty) _page = hologramTurned(json, values, page: _page, target: target) ?? _page;
    return true;
  }

  @override
  void close() {}

  @override
  JsonList named(String name) => const <Object?>[];
}
