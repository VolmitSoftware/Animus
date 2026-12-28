import 'dart:math' as math;

import '../gui/gui_json.dart';
import '../gui/shop_texts.dart' show shopPrice;
import '../gui/window_item.dart';
import '../minecraft_ids.dart';
import '../motion/speech.dart';
import 'quest_journal.dart';
import 'quest_marks.dart';
import 'quest_model.dart';

/// What a player does with a quest.
sealed class QuestMove {
  const QuestMove();

  /// Answers the offer.
  const factory QuestMove.accept() = _Accept;
  const factory QuestMove.decline() = _Decline;

  /// Does an objective of the stage that runs, counted from 0: all of it, or
  /// [amount] more.
  const factory QuestMove.done(int objective, {int? amount}) = _Done;

  /// Comes back to the NPC of `turnIn`.
  const factory QuestMove.turnIn() = _TurnIn;

  /// A behavior writes the stage, counted from 0. After the last comes the way
  /// back, where there is one, and then the end.
  const factory QuestMove.stage(int stage) = QuestStageMove;

  /// A behavior ends it, wherever the player is on it.
  const factory QuestMove.end({bool pays}) = _End;
}

final class _Accept extends QuestMove {
  const _Accept();
}

final class _Decline extends QuestMove {
  const _Decline();
}

final class _Done extends QuestMove {
  const _Done(this.objective, {this.amount});

  final int objective;
  final int? amount;
}

final class _TurnIn extends QuestMove {
  const _TurnIn();
}

final class QuestStageMove extends QuestMove {
  const QuestStageMove(this.stage);

  final int stage;
}

final class _End extends QuestMove {
  const _End({this.pays = true});

  final bool pays;
}

/// Where a line of a quest shows. A note says what no line of the game does.
enum QuestSays { chat, actionBar, note }

/// [item] is what the player gets.
typedef QuestLine = ({QuestSays kind, String text, WindowItem? item});

/// A quest on the way that the moves of a player take through it, with the
/// lines that `QuestPlay` on the server writes.
final class QuestVisit {
  QuestVisit(this.quest, List<QuestMove> moves, {required this.nameOf, required this.player}) {
    if (moves.firstOrNull is! QuestStageMove) _offer();
    moves.forEach(_go);
  }

  final JsonMap quest;

  /// The name of an NPC by its id.
  final String Function(String id) nameOf;
  final String player;

  final List<QuestLine> lines = <QuestLine>[];

  /// Null while the player is not on it.
  QuestPoint? get point => _point;
  QuestPoint? _point;

  static const String _header = '&6Quest &8» &r';

  String get _title => asString(quest['title']) ?? '';
  String? get _giver => asString(asList(quest['givers']).firstOrNull);
  String? get _turnIn => asString(quest['turnIn']);
  JsonList get _stages => asList(quest['stages']);
  JsonList get _objectives => switch (_point) {
    QuestAtStage(:final int stage) => asList(asMap(_stages[stage])['objectives']),
    _ => const <Object?>[],
  };

  /// How far each objective of the stage is.
  List<int> get counts => switch (_point) {
    QuestAtStage(:final List<int> counts) => <int>[for (int at = 0; at < _objectives.length; at++) at < counts.length ? counts[at] : 0],
    _ => const <int>[],
  };

  /// The objectives that count now.
  List<int> get open => switch (_point) {
    QuestAtStage(:final int stage) => openObjectives(asMap(_stages[stage]), QuestProgress(stage, counts: counts)),
    _ => const <int>[],
  };

  void _write(String text, {QuestSays kind = QuestSays.chat, WindowItem? item}) => lines.add((kind: kind, text: text, item: item));

  void _tell(String text) => _write('$_header$text');

  void _says(String npc, String text) => _write(speechLine(nameOf(npc), fillQuest(text, quest, player: player)));

  String? _message(String key) => asString(asMap(quest['messages'])[key]);

  void _offer() {
    final String? giver = _giver;
    if (giver == null) return;
    _tell(_title);
    _says(giver, offerLine(quest, player: player));
  }

  void _go(QuestMove move) {
    switch (move) {
      case _Accept():
        _tell('&aStarted &r$_title');
        _at(0);
        if ((_giver, _message('accept')) case (final String giver, final String text)) _says(giver, text);
      case _Decline():
        if (_giver case final String giver) _says(giver, _message('decline') ?? 'Perhaps another time.');
      case _Done(:final int objective, :final int? amount):
        _done(objective, amount);
      case _TurnIn():
        if (_point is QuestReady) _complete();
      case QuestStageMove(:final int stage) when stage < _stages.length:
        _enter(stage);
      case QuestStageMove(:final int stage):
        stage == _stages.length ? _last(null) : _complete();
      case _End(:final bool pays):
        _complete(pays: pays);
    }
  }

  void _enter(int stage) {
    _tell('$_title &8(&7stage ${stage + 1}/${_stages.length}&8)');
    _at(stage);
  }

  void _at(int stage) {
    if (stage >= _stages.length) return _last(null);
    _point = QuestAtStage(stage);
    final String? about = asString(asMap(_stages[stage])['description']);
    if (about != null && about.trim().isNotEmpty) _write('&7$about');
    for (final Object? objective in _objectives) {
      _write('  ${questLine(asMap(objective), 0, npcName: nameOf)}');
    }
  }

  void _done(int index, int? more) {
    if (!open.contains(index)) return;
    final int stage = (_point! as QuestAtStage).stage;
    final JsonMap objective = asMap(_objectives[index]);
    final int amount = objectiveAmount(objective), counted = more == null ? amount : math.min(amount, counts[index] + more);
    _point = QuestAtStage(stage, counts: <int>[for (final (int at, int count) in counts.indexed) at == index ? counted : count]);
    _write('${counted >= amount ? '&a$questTick ' : '&e'}${objectiveLine(objective, npcName: nameOf)}${questCount(objective, counted)}', kind: QuestSays.actionBar);
    if (open.isNotEmpty) return;
    if (stage + 1 < _stages.length) return _enter(stage + 1);
    _last(questTalkTypes.contains(objective['type']) ? asString(objective['npc']) : null);
  }

  /// All stages are done. A player who stands [at] the NPC to go back to is
  /// paid at once.
  void _last(String? at) {
    final String? back = _turnIn;
    if (back == null || back == at) return _complete();
    _point = const QuestReady();
    _tell('$_title&8: &7return to &f${nameOf(back)}&7.');
  }

  void _complete({bool pays = true}) {
    _point = const QuestFinished();
    _tell('&aCompleted &r$_title');
    if (_message('complete') case final String text) {
      _turnIn == null ? _write(fillQuest(text, quest, player: player)) : _says(_turnIn!, text);
    }
    if (pays) _pay(asMap(quest['rewards']));
  }

  void _pay(JsonMap rewards) {
    void note(String text, {WindowItem? item}) => _write(text, kind: QuestSays.note, item: item);
    for (final JsonMap goods in asList(rewards['items']).map(asMap)) {
      final JsonMap item = asMap(goods['item']);
      final String id = asString(item['id']) ?? '';
      note('Gives ${asInt(goods['amount']) ?? asInt(item['count']) ?? 1} ${questItem(id)}', item: WindowItem(normalizeMinecraftId(id), components: asString(item['components'])));
    }
    if (asDouble(rewards['money']) case final double money) _tell('&7You received &f${shopPrice(money)}&7.');
    if (asInt(rewards['experience']) case final int points) note('Gives $points experience');
    for (final JsonMap command in asList(rewards['commands']).map(asMap)) {
      note('Runs /${(asString(command['command']) ?? '').replaceAll('{player}', player)}${command['as'] == 'player' ? ' as the player' : ''}');
    }
    for (final JsonMap flag in asList(rewards['flags']).map(asMap)) {
      note('Sets ${flag['scope'] == 'global' ? 'global flag' : 'flag'} ${flag['name'] ?? ''}${flag['value'] == null ? '' : ' to ${flag['value']}'}');
    }
  }
}
