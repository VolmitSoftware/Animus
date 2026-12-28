import '../../../model/document_kind.dart';
import '../../motion/place.dart';
import '../gui_json.dart';
import '../holo_piece.dart';
import '../menu_layout.dart';
import 'action_run.dart';
import 'menu_walk.dart';
import 'world_visit.dart';

/// One that was left for another, to go back to.
typedef _Left = ({String id, JsonMap json, Map<String, String> args});

/// A floating menu that somebody tries, as `MenuSession` runs it. The player
/// opens it at the origin and faces south.
final class MenuVisit extends WorldVisit {
  MenuVisit(this._first, this._firstJson, {required super.find, super.animations, super.seed, super.events, super.player, super.tick}) {
    reopen();
    carry(_firstJson);
  }

  static const int _mostHistory = 16;

  final String _first;
  final JsonMap _firstJson;
  final List<_Left> _history = <_Left>[];
  late String _id = _first;
  JsonMap _json = const <String, Object?>{};
  MenuLayout? _layout;

  /// Where the player is.
  MenuWalk walk = MenuWalk();
  int _readAt = 0;

  @override
  Map<String, String> args = const <String, String>{};

  @override
  String get id => _id;
  @override
  JsonMap get json => _json;

  @override
  int get page => _layout?.page ?? 0;

  @override
  int get readAt => _readAt;

  @override
  bool get open => _layout != null;

  /// Opens the first menu again.
  void reopen() {
    walk = MenuWalk();
    _history.clear();
    _open(_first, _firstJson, const <String, String>{});
  }

  bool _open(String id, JsonMap json, Map<String, String> args) {
    final String before = _id;
    final Map<String, String> asked = this.args;
    _id = id;
    this.args = args;
    if (!values.holds(json['show'])) {
      _id = before;
      this.args = asked;
      tell('message', const <String, Object?>{'to': 'player', 'text': '&cYou cannot open that menu.'});
      return false;
    }
    _json = json;
    session
      ..clear()
      ..addAll(<String, String>{for (final MapEntry<String, Object?> each in asMap(json['vars']).entries) each.key: '${each.value}'});
    _layout = MenuLayout(json, feet: walk.feet);
    _timed = null;
    _read();
    return true;
  }

  /// Reads lists, toggles and texts for what the viewer has now.
  void _read() {
    _readAt = tick;
    _layout?.read(values);
  }

  // --- the look of the player --------------------------------------------------

  Place? _eye;
  Place _along = Place.zero;

  /// Looks from [eye] along [along].
  void look(Place eye, Place along) {
    _eye = eye;
    _along = along;
  }

  void lookAway() => _eye = null;

  /// The part under the look.
  MenuPart? get aimed => switch (_eye) {
    final Place eye => _layout?.aim(eye, _along),
    null => null,
  };

  /// The player goes a stretch further from it, [atOnce] without any time
  /// passing.
  void walkAway({bool atOnce = false}) {
    walk.begin();
    while (atOnce && open && walk.goes) {
      if (!walk.pass(_json, _layout!)) close();
    }
  }

  @override
  bool get steps => open;

  @override
  bool get idle => super.idle && !(open && walk.goes);

  @override
  void step() {
    if (!walk.pass(_json, _layout!)) return close();
    if (tick - _readAt >= menuContentTicks) _read();
    _layout?.hover(aimed);
  }

  /// Longer than any hover takes to rise or to show its tooltip.
  static const int _longest = 400;

  /// Takes everything to where the look leads, without time passing.
  void settle() {
    final MenuLayout? layout = _layout;
    if (layout == null) return;
    final MenuPart? looked = aimed;
    for (int at = 0; at < _longest && !layout.rests(looked); at++) {
      layout.hover(looked);
    }
  }

  @override
  Map<String, HoloPiece> get pieces => _layout?.pieces() ?? const <String, HoloPiece>{};

  /// The middle of the menu, or null once it is closed.
  Place? get origin => _layout?.origin;

  /// The planes that take a press.
  List<MenuPlane> get planes => _layout?.planes() ?? const <MenuPlane>[];
  List<MenuPart> get parts => _layout?.parts ?? const <MenuPart>[];

  bool? _timed;

  @override
  bool get timed => open && (_timed ??= followsTime(_json));

  @override
  bool get hovers => open && !_layout!.rests(aimed);

  @override
  Object get stamp => hovers ? tick : (open, readAt, _layout?.feet);

  @override
  bool passTo(int tick) {
    final bool was = open;
    return super.passTo(tick) || open != was;
  }

  // --- clicks ----------------------------------------------------------------

  @override
  void click(GuiClick how) {
    final MenuPart? part = aimed;
    final MenuLayout? layout = _layout;
    if (part == null || layout == null || !values.holds(part.component['show'])) return;
    final JsonMap data = part.data;
    switch (part.type) {
      case 'button':
        run.click(asList(data['actions']), how, () => part.values);
      case 'toggle':
        final bool on = layout.on(part);
        if (run.click(asList(data[on ? 'falseActions' : 'trueActions']), how, () => part.values)) layout.turn(part, !on);
      case 'tabs':
        session[asString(data['var']) ?? 'tab'] = asString(part.tab?['id']) ?? '';
      case 'slider':
        final String name = asString(data['var']) ?? 'value';
        session[name] = menuSlid(data, session[name], right: how == GuiClick.right || how == GuiClick.shiftRight, shift: how.shift);
    }
    _read();
  }

  @override
  void close() {
    if (!open) return;
    _layout = null;
    _history.clear();
    forgetLater();
    tell('close', const <String, Object?>{});
  }

  /// Without a word in its file it goes along.
  @override
  void teleported() {
    if (_json['closeOnTeleport'] == true) close();
  }

  @override
  void inventory(String id, Map<String, String> args) {
    _leave();
    super.inventory(id, args);
  }

  @override
  void shop(String id) {
    _leave();
    super.shop(id);
  }

  /// A window takes the place of the menu.
  void _leave() {
    _layout = null;
    _history.clear();
    forgetLater();
  }

  void _go(String target, {required bool push}) {
    final String full = relative(target);
    final JsonMap? json = find(DocumentKind.menu, full);
    if (json == null) return missing(DocumentKind.menu, full, '&cNo menu named $full.');
    final _Left left = (id: _id, json: _json, args: args);
    if (!_open(full, json, const <String, String>{})) return;
    if (!push) return;
    _history.add(left);
    if (_history.length > _mostHistory) _history.removeAt(0);
  }

  @override
  bool navigate(String mode, String target) {
    switch (mode) {
      case 'page':
        _layout?.turnPage(target);
        _read();
        return true;
      case 'replace':
        _go(target, push: false);
      case 'back':
        if (_history.isEmpty) {
          close();
        } else {
          final _Left last = _history.removeLast();
          _open(last.id, last.json, last.args);
        }
      case 'home':
        if (_history.isNotEmpty) {
          final _Left first = _history.first;
          _history.clear();
          _open(first.id, first.json, first.args);
        }
      case 'close':
        close();
      default:
        _go(target, push: true);
    }
    return false;
  }

  @override
  JsonList named(String name) => asList(asMap(_json['actions'])[name]);
}
