/// The quests of the player who walks through the town, as `QuestPlay` on the
/// server runs them.
library;

import '../../logic/gui/gui_json.dart';
import '../../logic/gui/window_item.dart';
import '../../logic/minecraft_ids.dart';
import '../../logic/motion/place.dart';
import '../../logic/offline/behavior_memory.dart';
import '../../logic/quest/quest_journal.dart';
import '../../logic/quest/quest_marks.dart';
import '../../logic/quest/quest_model.dart';
import '../../logic/quest/quest_visit.dart';
import 'town_player.dart';

/// Something to do for the quest [quest] now: its objective by place, its type
/// and in words.
typedef QuestJob = ({String quest, int objective, String type, String line});

/// A quest the player is on, with what of it he has read.
final class _Running {
  _Running(this.quest, this.moves, this.visit);

  /// Given by the NPC he took it from, or by nobody.
  final JsonMap quest;
  final List<QuestMove> moves;
  QuestVisit visit;
}

final class TownQuests {
  TownQuests(this.quests, {required this.player, required this.memory, required this.nameOf, required this.tell, this.holds = _always});

  static bool _always(String condition) => true;

  /// Those of the workspace by id.
  Map<String, JsonMap> quests;
  final TownPlayer player;
  final BehaviorMemory memory;

  /// The name of an NPC by its local id.
  final String Function(String npc) nameOf;

  /// Hears what the player reads and gets: `message`, `actionbar`,
  /// `give-item`, and `note` for what no line of the game says.
  final void Function(String kind, JsonMap values) tell;

  /// Whether a condition written as an expression holds.
  final bool Function(String condition) holds;

  final Map<String, _Running> _running = <String, _Running>{};
  final Map<String, DateTime> _finished = <String, DateTime>{};

  /// The stage that is written in the memory of behaviors.
  final Map<String, int> _mirror = <String, int>{};
  ({String quest, String npc})? _offer;

  DateTime get _now => DateTime.fromMillisecondsSinceEpoch(memory.now.toInt(), isUtc: true);

  QuestLog get _log => QuestLog(
    active: <String, QuestProgress>{
      for (final MapEntry<String, _Running> each in _running.entries)
        each.key: switch (each.value.visit.point) {
          QuestAtStage(:final int stage) => QuestProgress(stage, counts: each.value.visit.counts),
          _ => QuestProgress(asList(each.value.quest['stages']).length, ready: true),
        },
    },
    finished: <String, DateTime>{for (final String each in player.finished) each: DateTime.fromMillisecondsSinceEpoch(0, isUtc: true), ..._finished},
  );

  String? _refusal(String id, JsonMap quest) =>
      questRefusal(id, quest, _log, _now, permitted: player.permitted, titleOf: (String before) => asString(quests[before]?['title']) ?? before, holds: holds);

  /// What floats over whom.
  Map<String, QuestMark> get marks => questMarks(quests, _log, takes: (String id, JsonMap quest) => _refusal(id, quest) == null);

  /// The quest whose offer waits for an answer.
  String? get offered => _offer?.quest;

  /// `active`, `ready`, `finished` or `none`.
  String statusOf(String id) => switch (_running[id]?.visit.point) {
    null => _finished.containsKey(id) || player.finished.contains(id) ? 'finished' : 'none',
    QuestReady() => 'ready',
    _ => 'active',
  };

  /// What the player can do for his quests by himself.
  List<QuestJob> get jobs => <QuestJob>[
    for (final MapEntry<String, _Running> each in _running.entries)
      for (final int at in each.value.visit.open)
        if (_objective(each.value, at) case final JsonMap objective when !questTalkTypes.contains(objective['type']))
          (
            quest: each.key,
            objective: at,
            type: '${objective['type']}',
            line: '${objectiveLine(objective, npcName: nameOf)}${questCount(objective, each.value.visit.counts[at])}',
          ),
  ];

  static JsonMap _objective(_Running running, int at) => switch (running.visit.point) {
    QuestAtStage(:final int stage) => asMap(asList(asMap(asList(running.quest['stages'])[stage])['objectives'])[at]),
    _ => const <String, Object?>{},
  };

  QuestVisit _visit(JsonMap quest, List<QuestMove> moves) => QuestVisit(quest, moves, nameOf: nameOf, player: TownPlayer.name);

  static JsonMap _givenBy(JsonMap quest, String? npc) => <String, Object?>{
    ...quest,
    'givers': <Object?>[?npc],
  };

  void _tell(Iterable<QuestLine> lines) {
    for (final QuestLine line in lines) {
      switch (line) {
        case (kind: QuestSays.note, text: _, item: final WindowItem item):
          final int amount = int.tryParse(RegExp(r'\d+').firstMatch(line.text)?.group(0) ?? '') ?? 1;
          player.goods.add(item, amount);
          tell('give-item', <String, Object?>{'player': TownPlayer.uuid, 'item': item.id, 'amount': amount});
        case (kind: QuestSays.note, :final String text, item: _):
          tell('note', <String, Object?>{'text': text});
        case (kind: final QuestSays kind, :final String text, item: _):
          tell(kind == QuestSays.chat ? 'message' : 'actionbar', <String, Object?>{'to': 'player', 'player': TownPlayer.uuid, 'text': text});
      }
    }
  }

  /// Does [move] in the quest [id].
  void _move(String id, QuestMove move, {bool pays = true}) {
    final _Running running = _running[id]!;
    final int told = running.visit.lines.length;
    running
      ..moves.add(move)
      ..visit = _visit(running.quest, running.moves);
    _tell(running.visit.lines.skip(told));
    _moved(id, pays: pays);
  }

  void _moved(String id, {bool pays = true}) {
    final _Running running = _running[id]!;
    final int stages = asList(running.quest['stages']).length;
    switch (running.visit.point) {
      case QuestAtStage(:final int stage):
        _write(id, stage + 1);
      case QuestFinished():
        _running.remove(id);
        _finished[id] = _now;
        if (pays) _pay(id, asMap(running.quest['rewards']));
        _write(id, stages + 1);
      case QuestReady() || null:
        break;
    }
  }

  void _pay(String id, JsonMap rewards) {
    player.goods.money += asDouble(rewards['money']) ?? 0;
    for (final JsonMap flag in asList(rewards['flags']).map(asMap)) {
      final String scope = flag['scope'] == 'global' ? 'global' : 'player';
      memory.write(BehaviorMemory.key(BehaviorMemory.flags(id), scope, '${flag['name']}', (npc: '', player: TownPlayer.uuid)), flag['value'] ?? true);
    }
  }

  static String _key(String id) =>
      BehaviorMemory.key(BehaviorMemory.quests(id), 'player', id.contains(':') ? id.substring(id.indexOf(':') + 1) : id, (npc: '', player: TownPlayer.uuid));

  void _write(String id, int stage) {
    _mirror[id] = stage;
    memory.write(_key(id), stage);
  }

  void _begin(String id, JsonMap quest, List<QuestMove> moves, {int read = 0}) {
    _running[id] = _Running(quest, moves, _visit(quest, moves));
    _finished.remove(id);
    _tell(_running[id]!.visit.lines.skip(read));
    _moved(id);
  }

  // --- the NPCs ------------------------------------------------------------------

  /// A right click on [npc]. True when a quest takes it.
  bool clicked(String npc) {
    bool used = false;
    for (final String id in _running.keys.toList()) {
      final _Running running = _running[id]!;
      for (final int at in running.visit.open) {
        final JsonMap objective = _objective(running, at);
        if (objective['npc'] != npc || !questTalkTypes.contains(objective['type'])) continue;
        used = true;
        final QuestPoint? point = running.visit.point;
        if (objective['type'] == 'talk' || _brings(objective)) _move(id, QuestMove.done(at));
        if (!_sameStage(point, running.visit.point)) break;
      }
      if (_running[id]?.visit.point is QuestReady && running.quest['turnIn'] == npc) {
        _move(id, const QuestMove.turnIn());
        used = true;
      }
    }
    if (used) return true;
    for (final String id in quests.keys.toList()..sort()) {
      final JsonMap quest = quests[id]!;
      if (!asList(quest['givers']).contains(npc) || _refusal(id, quest) != null) continue;
      _offer = (quest: id, npc: npc);
      _tell(_visit(_givenBy(quest, npc), const <QuestMove>[]).lines);
      return true;
    }
    return false;
  }

  bool _brings(JsonMap objective) {
    final String item = normalizeMinecraftId(asString(asMap(objective['item'])['id']));
    final int amount = objectiveAmount(objective);
    if (player.gives(WindowItem(item), amount)) return true;
    tell('message', <String, Object?>{
      'to': 'player',
      'player': TownPlayer.uuid,
      'text': '&6Quest &8» &r&7You still need to bring &f$amount ${questItem(item)}&7.',
    });
    return false;
  }

  /// Answers the offer.
  void answer({required bool accepts}) {
    final ({String quest, String npc})? offer = _offer;
    _offer = null;
    final JsonMap? quest = quests[offer?.quest];
    if (offer == null || quest == null) return;
    final JsonMap given = _givenBy(quest, offer.npc);
    final int read = _visit(given, const <QuestMove>[]).lines.length;
    if (accepts) return _begin(offer.quest, given, <QuestMove>[const QuestMove.accept()], read: read);
    _tell(_visit(given, const <QuestMove>[QuestMove.decline()]).lines.skip(read));
  }

  // --- the player ----------------------------------------------------------------

  void does(QuestJob job) {
    if (_running.containsKey(job.quest)) _move(job.quest, QuestMove.done(job.objective));
  }

  /// He stands at [feet] in [world].
  void walked(Place feet, String world) => _each('reach', (JsonMap objective) {
    final Place at = Place(asDouble(objective['x']) ?? 0, asDouble(objective['y']) ?? 0, asDouble(objective['z']) ?? 0);
    return objective['world'] == world && at.distance(feet) <= (asDouble(objective['radius']) ?? 0);
  });

  /// He has killed the NPC [npc].
  void killed(String npc) => _each('kill', (JsonMap objective) => objective['npc'] == npc);

  void _each(String type, bool Function(JsonMap objective) counts) {
    for (final String id in _running.keys.toList()) {
      final _Running running = _running[id]!;
      final QuestPoint? point = running.visit.point;
      for (final int at in running.visit.open) {
        final JsonMap objective = _objective(running, at);
        if (objective['type'] != type || !counts(objective)) continue;
        _move(id, QuestMove.done(at, amount: 1));
        if (!_sameStage(point, running.visit.point)) break;
      }
    }
  }

  static bool _sameStage(QuestPoint? before, QuestPoint? now) => before is QuestAtStage && now is QuestAtStage && before.stage == now.stage;

  // --- behaviors -----------------------------------------------------------------

  /// Takes over the stage that a behavior wrote.
  void adopt() {
    for (final MapEntry<String, JsonMap>(key: String id, value: JsonMap quest) in quests.entries) {
      final int? stage = asInt(memory.read(_key(id)));
      if (stage == null || stage == (_mirror[id] ?? 0)) continue;
      _mirror[id] = stage;
      final int stages = asList(quest['stages']).length;
      final _Running? running = _running[id];
      if (stage <= 0) {
        _running.remove(id);
      } else if (running != null) {
        stage > stages ? _move(id, const QuestMove.end()) : _quietly(id, running.quest, stage);
      } else if (stage <= stages) {
        _quietly(id, _givenBy(quest, null), stage);
      } else {
        _finished.putIfAbsent(id, () => _now);
      }
    }
  }

  /// The player reads nothing about a stage that a behavior writes.
  void _quietly(String id, JsonMap quest, int stage) {
    final List<QuestMove> moves = <QuestMove>[QuestMove.stage(stage - 1)];
    _running[id] = _Running(quest, moves, _visit(quest, moves));
  }

  /// Why the server refuses to start [id]; null when it runs.
  String? start(String id, {required bool force}) {
    final JsonMap? quest = quests[id];
    if (quest == null) return 'quest-unknown';
    if (_running.containsKey(id)) return 'quest-active';
    if (!force && _refusal(id, quest) != null) return 'quest-refused';
    _begin(id, _givenBy(quest, null), <QuestMove>[const QuestMove.accept()]);
    return null;
  }

  String? advance(String id, int? stage) {
    final _Running? running = _running[id];
    if (running == null) return 'quest-not-active';
    final int next = stage == null ? asInt(_mirror[id]) ?? 1 : stage - 1;
    _move(id, next >= asList(running.quest['stages']).length ? const QuestMove.end() : QuestMove.stage(next));
    return null;
  }

  String? ends(String id, {required bool rewards}) {
    if (!_running.containsKey(id)) return 'quest-not-active';
    _move(id, QuestMove.end(pays: rewards), pays: rewards);
    return null;
  }

  String? counts(String id, String objective, int amount) {
    final _Running? running = _running[id];
    if (running == null) return 'quest-not-active';
    for (final int at in running.visit.open) {
      final JsonMap each = _objective(running, at);
      if (each['type'] != 'custom' || each['id'] != objective) continue;
      _move(id, QuestMove.done(at, amount: amount));
      return null;
    }
    return 'objective-unknown';
  }
}
