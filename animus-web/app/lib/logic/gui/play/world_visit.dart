/// What a hologram and a floating menu have in common while somebody tries
/// them: the values they read, and the windows that their actions open.
library;

import 'dart:math' as math;

import '../../../model/document_kind.dart';
import '../gui_expr.dart';
import '../gui_expression.dart';
import '../gui_json.dart';
import '../gui_values.dart';
import '../holo_piece.dart';
import '../shop_texts.dart';
import '../text_animation.dart';
import '../window_item.dart';
import 'action_run.dart';
import 'window_visit.dart';

abstract class WorldVisit extends ActionHost {
  WorldVisit({required this.find, this.animations = const <String, JsonMap>{}, int seed = 1, super.events, super.player, super.tick})
    : random = math.Random(seed);

  final FindDocument find;

  /// The text animations of the workspace, by id.
  final Map<String, JsonMap> animations;

  @override
  final math.Random random;

  late final ActionRun run = ActionRun(this);

  /// The file that shows.
  String get id;
  JsonMap get json;
  Map<String, String> get args => const <String, String>{};

  /// Counted from 0.
  int get page;
  int get pages => 1;

  /// Everything it shows now, by slot.
  Map<String, HoloPiece> get pieces;

  /// Whether something it shows follows the time, whatever the player does.
  bool get timed;

  /// Something is still on its way after the player looked elsewhere.
  bool get hovers => false;

  /// The pieces stay the same for as long as this does, but for what [passTo]
  /// and [click] do.
  Object get stamp => readAt;

  /// A press on what the player looks at.
  void click(GuiClick how);

  /// The tick at which texts and conditions were read last.
  int get readAt;

  static final RegExp _own = RegExp(r'\b(session|args|page|pages)\b');

  /// What the viewer has now. It stays right while the visit goes on.
  late final GuiValues values = GuiValues(
    _LiveScope(this),
    assumes: true,
    decided: _own,
    animated: (String raw) => renderAnimationTokens(raw, id, animations, readAt * 50),
  );

  /// What gives the player something to pay with.
  void carry(Object? json) {
    for (final WindowItem item in takenItems(json, values)) {
      player.add(item, math.max(0, item.count - player.count(item)));
    }
  }

  String relative(String id) {
    final int colon = this.id.indexOf(':');
    return id.contains(':') || colon < 0 ? id : '${this.id.substring(0, colon)}:$id';
  }

  /// Whether [json] has something in it that follows the time.
  bool followsTime(Object? json) => switch (json) {
    final String text => _time.hasMatch(text) || animationReferences(text, id).any((String each) => asList(animations[each]?['frames']).length > 1),
    final List<Object?> list => list.any(followsTime),
    final JsonMap map => map.values.any(followsTime),
    _ => false,
  };

  static final RegExp _time = RegExp(r'\btime\.');

  WindowVisit? _window;

  /// The window over the picture, while one is open.
  WindowVisit? get window => (_window?.open ?? false) ? _window : null;

  @override
  void inventory(String id, Map<String, String> args) =>
      _openWindow(DocumentKind.inventory, id, (String full, JsonMap json) => WindowVisit.gui(full, json, find: find, args: args, from: this));

  @override
  void shop(String id) => _openWindow(DocumentKind.shop, id, (String full, JsonMap json) => WindowVisit.shop(full, json, find: find, from: this));

  void _openWindow(DocumentKind kind, String id, WindowVisit Function(String full, JsonMap json) open) {
    final String full = relative(id);
    final JsonMap? json = find(kind, full);
    if (json == null) return missing(kind, full, shopText('shopMissing', <String, String>{'shop': full}));
    _window = open(full, json);
  }

  void missing(DocumentKind kind, String id, String words) {
    tell('missing', <String, Object?>{'kind': kind.name, 'id': id});
    tell('message', <String, Object?>{'to': 'player', 'text': words});
  }

  @override
  bool passTo(int tick) {
    final bool did = super.passTo(tick);
    return (window?.passTo(tick) ?? false) || did;
  }

  @override
  bool get idle => super.idle && (window?.idle ?? true);
}

/// The sample viewer with the session, the page and the time of a visit.
final class _LiveScope implements PExprScope {
  _LiveScope(this.visit);

  final WorldVisit visit;
  final GuiSampleScope _sample = GuiSampleScope();

  @override
  Object? variable(String dottedName) {
    final int dot = dottedName.indexOf('.');
    final String root = dot < 0 ? dottedName : dottedName.substring(0, dot), property = dot < 0 ? '' : dottedName.substring(dot + 1);
    return switch (root) {
      'session' => visit.session[property],
      'args' => visit.args[property],
      'page' => visit.page + 1.0,
      'pages' => visit.pages.toDouble(),
      'viewer' || 'player' when property == 'level' => visit.player.levels.toDouble(),
      'time' => _time(property, _sample.variable(dottedName)),
      _ => _sample.variable(dottedName),
    };
  }

  Object? _time(String property, Object? noon) => switch (property) {
    'ms' || 'millis' || 'epochMs' => (noon! as double) + visit.tick * 50,
    'ticks' => (noon! as double) + visit.tick,
    'seconds' => (noon! as double) + visit.tick / 20,
    'second' => (visit.tick ~/ 20 % 60).toDouble(),
    'minute' => (visit.tick ~/ 1200 % 60).toDouble(),
    _ => noon,
  };

  @override
  Object? call(String name, List<Object?> args) => _sample.call(name, args);
}
