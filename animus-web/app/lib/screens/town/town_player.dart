/// The player who walks through the town: what he may, has and has done.
library;

import '../../logic/gui/gui_json.dart';
import '../../logic/gui/play/sample_player.dart';
import '../../logic/gui/window_item.dart';
import '../../logic/inspect/behavior_facts.dart' show samplePlayerName, samplePlayerUuid;
import '../../logic/motion/viewers.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';

final class TownPlayer {
  static const String uuid = samplePlayerUuid;
  static const String name = samplePlayerName;

  SamplePlayer goods = SamplePlayer();

  /// What he begins with.
  double _money = SamplePlayer().money;
  int _levels = SamplePlayer().levels;

  /// Gives him [money] and [levels], now and whenever he begins anew.
  void owns({double? money, int? levels}) {
    goods
      ..money = _money = money ?? goods.money
      ..levels = _levels = levels ?? goods.levels;
  }

  /// He begins again with what he had at first.
  void anew() => goods = SamplePlayer(money: _money, levels: _levels);

  /// Whether he has every item that somebody asks him for.
  bool carries = true;

  /// The permissions that the workspace asks about, and whether he has them.
  Map<String, bool> nodes = <String, bool>{};

  /// Quests he has finished before.
  final Set<String> finished = <String>{};

  bool permitted(String node) => nodes[node] ?? true;

  /// Those he lacks.
  Set<String> get refused => <String>{
    for (final MapEntry<String, bool> each in nodes.entries)
      if (!each.value) each.key,
  };

  SeenBy get seen => SeenBy(
    uuid,
    nodes: <String>{
      for (final MapEntry<String, bool> each in nodes.entries)
        if (each.value) each.key,
    },
  );

  /// Reads the permissions out of [files]. He has all of them, but not those
  /// that hide an NPC.
  void knows(Iterable<AnimusDocument> files) {
    final Map<String, bool> found = <String, bool>{};
    for (final AnimusDocument each in files) {
      final JsonMap viewers = each.kind == DocumentKind.npc || each.kind == DocumentKind.group ? asMap(asMap(each.json)['viewers']) : const <String, Object?>{};
      final bool shows = viewers['mode'] == 'allow';
      for (final String node in <String>[...jsonStrings(viewers['permissions']), for (final String group in jsonStrings(viewers['groups'])) 'group.$group']) {
        found[node] = shows;
      }
      _ask(each.json, found);
    }
    nodes = <String, bool>{for (final String node in found.keys.toList()..sort()) node: nodes[node] ?? found[node]!};
  }

  static void _ask(Object? json, Map<String, bool> found) {
    if (json is List<Object?>) {
      for (final Object? each in json) {
        _ask(each, found);
      }
    }
    if (json is! JsonMap) return;
    // A command gets its permissions for as long as it runs.
    if (json['capability'] == 'animus:command') return;
    for (final MapEntry<String, Object?>(key: String key, value: Object? value) in json.entries) {
      if (value is String && (key == 'permission' || key == 'attackerPermission')) {
        if (value.isNotEmpty) found.putIfAbsent(value, () => true);
      } else if (key == 'permissions') {
        for (final String node in jsonStrings(value)) {
          found.putIfAbsent(node, () => true);
        }
      } else {
        _ask(value, found);
      }
    }
  }

  static WindowItem _item(JsonMap part) => WindowItem('${part['item']}');

  /// Whether he can pay [cost], as `stepCost` writes it.
  bool affords(JsonMap cost) =>
      goods.money >= (asDouble(cost['money']) ?? 0) &&
      goods.levels >= (asInt(cost['levels']) ?? 0) &&
      (carries || asList(cost['items']).map(asMap).every((JsonMap each) => has(_item(each), asInt(each['amount']) ?? 1)));

  bool has(WindowItem item, int amount) => goods.count(item, strict: false) >= amount;

  /// Takes [amount] of [item] from him; what he only is said to have costs
  /// nothing.
  bool gives(WindowItem item, int amount) => goods.remove(item, amount, strict: false) || carries;

  /// Takes [cost] from him, or nothing when he has too little.
  bool pays(JsonMap cost) {
    if (!affords(cost)) return false;
    goods
      ..money -= asDouble(cost['money']) ?? 0
      ..levels -= asInt(cost['levels']) ?? 0;
    for (final JsonMap each in asList(cost['items']).map(asMap)) {
      gives(_item(each), asInt(each['amount']) ?? 1);
    }
    return true;
  }
}
