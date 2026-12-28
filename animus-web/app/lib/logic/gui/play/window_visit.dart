/// A chest GUI or a shop that somebody tries: the windows that are open, and
/// what each click does, as `ScreenManager`, `GuiScreen` and `ShopScreen` have
/// it on a server.
library;

import 'dart:math' as math;

import '../../../model/document_kind.dart';
import '../../npc/shop_look.dart';
import '../../offline/stage_event.dart';
import '../gui_expression.dart';
import '../gui_json.dart';
import '../gui_layout.dart';
import '../gui_values.dart';
import '../shop_board.dart' show BoardOffer;
import '../shop_checks.dart' show effectiveShopStyle;
import '../shop_layout.dart';
import '../shop_offers.dart';
import '../shop_texts.dart';
import '../shop_viewer.dart';
import '../shop_visit.dart';
import '../window_item.dart';
import 'action_run.dart';
import 'sample_player.dart';
import 'shop_trade.dart';

/// Reads a file of the workspace; null for one that is not there.
typedef FindDocument = JsonMap? Function(DocumentKind kind, String id);

/// Who opens a window at [tick], with what he has, and where what happens in
/// it is written down.
typedef WindowOpener = ({SamplePlayer player, List<StageEvent> events, int tick});

final class _Open {
  _Open(this.id, this.json, {this.args = const <String, String>{}, this.variant, this.visit});

  final String id;
  final JsonMap json;
  final Map<String, String> args;

  /// The look that was picked; the conditions decide without.
  final int? variant;
  int page = 0;

  /// The shop, when this is one.
  ShopVisit? visit;
}

final class WindowVisit extends ActionHost {
  WindowVisit._(this.find, this.rich, int seed, this._viewer, {ActionHost? from, WindowOpener? opener, this._npc = const <String, Object?>{}})
    : random = math.Random(seed),
      _lent = opener != null,
      super(events: from?.events ?? opener?.events, player: from?.player ?? opener?.player, tick: from?.tick ?? opener?.tick ?? 0);

  /// Opens the chest GUI [json]. [variant] is the look that shows whatever the
  /// conditions say.
  factory WindowVisit.gui(
    String id,
    JsonMap json, {
    required FindDocument find,
    int? variant,
    int seed = 1,
    bool rich = true,
    Map<String, String> args = const <String, String>{},
    JsonMap npc = const <String, Object?>{},
    ActionHost? from,
    WindowOpener? opener,
  }) {
    final WindowVisit visit = WindowVisit._(find, rich, seed, const ShopViewer(), from: from, opener: opener, npc: npc);
    visit
      .._first = (() => visit._gui(id, json, args, variant: variant))
      .._start(<WindowItem>[...takenItems(json, visit._values(null))]);
    return visit;
  }

  /// Opens the shop [json] in the style of `native`, `chest` or its layout.
  /// [npc] is the one it was opened at.
  factory WindowVisit.shop(
    String id,
    JsonMap json, {
    required FindDocument find,
    ShopViewer viewer = const ShopViewer(),
    String? style,
    int seed = 1,
    bool rich = true,
    JsonMap npc = const <String, Object?>{},
    ActionHost? from,
    WindowOpener? opener,
  }) {
    final WindowVisit visit = WindowVisit._(find, rich, seed, viewer, from: from, opener: opener, npc: npc);
    visit
      .._first = (() => visit._shop(id, json, style: style))
      .._start(shopNeeds(json));
    return visit;
  }

  final FindDocument find;

  /// Whether the player has what the actions and offers ask for.
  final bool rich;

  /// He came with what he has.
  final bool _lent;

  @override
  final math.Random random;
  ShopViewer _viewer;
  final JsonMap _npc;
  late _Open? Function() _first;
  late final ActionRun _run = ActionRun(this);

  static const int _mostHistory = 16;
  final List<_Open> _history = <_Open>[];
  _Open? _now;

  /// The offer that lies in the slots of the trading screen.
  String? chosen;

  void _start(List<WindowItem> carries) {
    if (rich) {
      for (final WindowItem item in carries) {
        player.add(item, item.count);
      }
    } else if (!_lent) {
      player
        ..money = 0
        ..levels = 0;
    }
    _now = _first();
  }

  @override
  bool get open => _now != null;

  /// Opens the first window again after it was closed. What the player has
  /// stays.
  void reopen() {
    session.clear();
    _history.clear();
    chosen = null;
    _now = _first();
  }

  // --- what shows ------------------------------------------------------------

  static final RegExp _own = RegExp(r'\b(session|args|page|pages)\b');

  GuiValues _values(_Open? of) {
    final Map<String, Object?> extra = <String, Object?>{
      for (final MapEntry<String, String> each in session.entries) 'session.${each.key}': each.value,
      if (of != null) ...<String, Object?>{for (final MapEntry<String, String> each in of.args.entries) 'args.${each.key}': each.value},
      'viewer.level': player.levels.toDouble(),
      'player.level': player.levels.toDouble(),
    };
    return GuiValues(GuiSampleScope(extra: extra), assumes: true, decided: _own);
  }

  /// Whether the trading screen shows and not a chest.
  bool get trades => _now?.visit?.trades ?? false;

  /// The kind and the id of the file whose window shows.
  (DocumentKind, String)? get shown => switch (_now) {
    final _Open now => (now.visit == null ? DocumentKind.inventory : DocumentKind.shop, now.id),
    null => null,
  };

  bool get asks => _now?.visit?.asked != null;

  /// The chest window as it stands; null while none is open.
  ChestLayout? get chest {
    final _Open? now = _now;
    if (now == null || trades) return null;
    if (now.visit case final ShopVisit visit) return visit.chest;
    final GuiValues values = _values(now);
    return layoutChest(now.json, variant: now.variant ?? chestVariant(now.json, values), values: values, page: now.page);
  }

  List<ShopOffer> get offers => _now?.visit == null ? const <ShopOffer>[] : nativeShopOffers(_now!.json, viewer: _viewer);
  String get tradeTitle => _now?.visit == null ? '' : shopTradeTitle(_now!.json, villager: shopLookOf(_npc, _now!.id).villager);

  // --- opening ---------------------------------------------------------------

  void _say(String text) => tell('message', <String, Object?>{'to': 'player', 'text': text});

  _Open? _gui(String id, JsonMap? json, Map<String, String> args, {int? variant}) {
    if (json == null) return _missing(DocumentKind.inventory, id);
    final _Open made = _Open(id, json, args: args, variant: variant);
    if (_values(made).holds(json['show'])) return made;
    _say(shopText('shopPermission'));
    return null;
  }

  _Open? _shop(String id, JsonMap? json, {String? style}) {
    if (json == null) return _missing(DocumentKind.shop, id);
    final String? layout = asString(json['layout']);
    final String look = effectiveShopStyle(json, override: style ?? shopLookOf(_npc, id).style);
    final ShopVisit visit = ShopVisit(
      json,
      viewer: _viewer,
      native: look == 'native',
      gui: layout == null || look == 'native' ? null : find(DocumentKind.inventory, layout),
      values: _values(null),
    );
    if (visit.refusal case final String words) {
      _say(words);
      return null;
    }
    return _Open(id, json, visit: visit);
  }

  _Open? _missing(DocumentKind kind, String id) {
    tell('missing', <String, Object?>{'kind': kind.name, 'id': id});
    _say(shopText('shopMissing', <String, String>{'shop': id}));
    return null;
  }

  String _relative(String id) {
    final String from = _now?.id ?? '';
    final int colon = from.indexOf(':');
    return id.contains(':') || colon < 0 ? id : '${from.substring(0, colon)}:$id';
  }

  void _push(_Open? next) {
    if (next == null || _now == null) return;
    _history.add(_now!);
    if (_history.length > _mostHistory) _history.removeAt(0);
    _now = next;
    chosen = null;
  }

  @override
  void inventory(String id, Map<String, String> args) {
    final String full = _relative(id);
    _push(_gui(full, find(DocumentKind.inventory, full), args));
  }

  @override
  void shop(String id) {
    final String full = _relative(id);
    _push(_shop(full, find(DocumentKind.shop, full)));
  }

  @override
  void close() {
    if (_now == null) return;
    _now = null;
    _history.clear();
    chosen = null;
    forgetLater();
    tell('close', const <String, Object?>{});
  }

  @override
  void teleported() {
    if (_now?.visit != null || _now?.json['closeOnTeleport'] != false) close();
  }

  @override
  JsonList named(String name) {
    final _Open? now = _now;
    final JsonMap json = now?.visit?.gui ?? now?.json ?? const <String, Object?>{};
    return asList(asMap(json['actions'])[name]);
  }

  @override
  bool navigate(String mode, String target) {
    final _Open now = _now!;
    switch (mode) {
      case 'page':
        if (now.visit case final ShopVisit visit) {
          now.visit = visit.turned(target);
        } else {
          now.page = chestTurned(target, page: now.page, pages: chest!.pages);
        }
        return true;
      case 'replace':
        final String full = _relative(target);
        final _Open? next = _gui(full, find(DocumentKind.inventory, full), const <String, String>{});
        if (next != null) _now = next;
      case 'back':
        if (_history.isEmpty) {
          close();
        } else {
          _now = _history.removeLast();
        }
      case 'home':
        if (_history.isNotEmpty) {
          _now = _history.first;
          _history.clear();
        }
      case 'close':
        close();
      default:
        inventory(target, const <String, String>{});
    }
    return false;
  }

  // --- clicks ----------------------------------------------------------------

  /// A click on [slot] of the chest window.
  void click(int slot, GuiClick how) {
    final _Open? now = _now;
    final ChestLayout? window = chest;
    if (now == null || window == null || slot < 0 || slot >= window.cells.length) return;
    final ChestCell cell = window.cells[slot];
    if (now.visit case final ShopVisit visit) {
      if (visit.asked == null && visit.gui != null && offerAtCell(cell) == null) return _press(now, visit.gui!, cell, window, how);
      return _shopped(now, visit, visit.clicked(slot), how);
    }
    _press(now, now.json, cell, window, how);
  }

  void _press(_Open now, JsonMap json, ChestCell cell, ChestLayout window, GuiClick how) {
    final List<JsonStep>? place = cell.definition;
    if (place == null || cell.hidden) return;
    final Object? component = readIn(json, place);
    if (component is! JsonMap) return;
    Object? entry;
    final JsonMap list = asMap(json['list']);
    if (cell.source == ChestCellSource.list) {
      final List<Object?> entries = _values(now).list(asString(list['source']) ?? '[]') ?? const <Object?>[];
      final int size = asInt(list['pageSize']) ?? window.cells.where((ChestCell each) => each.maskChar == list['area']).length;
      entry = entries.elementAtOrNull(window.page * size + (int.tryParse(cell.label ?? '') ?? 1) - 1);
    }
    GuiValues values() {
      final GuiValues read = _values(now).withLocal('page', window.page + 1.0).withLocal('pages', window.pages.toDouble());
      return cell.source == ChestCellSource.list ? read.withLocal(asString(list['var']) ?? 'entry', entry) : read;
    }

    _run.click(pressedActions(component, values()), how, values);
  }

  /// A press on an offer of the trading screen lays its goods into the slots.
  void choose(String key) => chosen = key;

  /// A press on the goods that the chosen offer gives.
  void takeResult(GuiClick how) {
    final _Open? now = _now;
    final ShopVisit? visit = now?.visit;
    if (now == null || visit == null || !trades) return;
    final int index = visit.offers.indexWhere((BoardOffer offer) => offer.ref.key == chosen);
    if (index >= 0) _shopped(now, visit, visit.clicked(index), how);
  }

  bool _full = false;

  void _shopped(_Open now, ShopVisit before, ShopVisit? after, GuiClick how) {
    if (after == null) return close();
    if (after.asked != null && before.asked == null) _full = how.shift;
    now.visit = after;
    if (after.taken == null || identical(after, before)) return;
    final ShopTrade trade = ShopTrade.of(now.json, after.taken!, player, _viewer, fullStack: before.asked == null ? how.shift : _full, tick: tick);
    _say(trade.says);
    events.addAll(trade.events);
    _viewer = trade.viewer;
    now.visit = after.seenBy(_viewer);
    if (trade.done) tell('trade', <String, Object?>{'offer': after.taken!.ref.key});
    if (trade.closes) close();
  }
}
