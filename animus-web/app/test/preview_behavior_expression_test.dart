import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/inspect/behavior_eval.dart';
import 'package:animus_editor/logic/inspect/behavior_facts.dart';
import 'package:animus_editor/logic/inspect/behavior_language.dart';
import 'package:test/test.dart';

import 'fixtures.dart';
import 'support/draws.dart';
import 'support/preview.dart';

final ExpressionLanguage _language = ExpressionLanguage.fromJson(asMap(asMap(readJson('generated/completions.json'))['language'])['expressions']);

Map<String, JsonMap> _known(Object? json) => <String, JsonMap>{
  for (final MapEntry<String, Object?> entry in asMap(json).entries) entry.key: asMap(entry.value),
};

Map<String, double> _times(Object? json) => <String, double>{
  for (final MapEntry<String, Object?> entry in asMap(json).entries) entry.key: (entry.value! as num).toDouble(),
};

BehaviorEvalScope _scope(PreviewCase entry) {
  final JsonMap world = asMap(entry.input['world']), variables = asMap(entry.input['variables']);
  final JsonMap flags = asMap(world['flags']), quests = asMap(world['quests']);
  return BehaviorEvalScope(
    read: (String name) => variables[name],
    flag: (String scope, String name) => flags['$scope/$name'],
    quest: (String scope, String name) => asInt(quests['$scope/$name']) ?? 0,
    random: Draws.of(entry.input['draws']),
    context: asMap(entry.input['context']),
    facts: FactBook(
      player: asString(world['player']),
      npc: asString(world['npc']),
      players: _known(world['players']),
      npcs: _known(world['npcs']),
      server: asMap(world['server']),
      worlds: <String, String>{for (final MapEntry<String, Object?> entry in asMap(world['worlds']).entries) entry.key: entry.value! as String},
      now: (world['now'] as num? ?? 0).toDouble(),
      playerFlags: asMap(world['playerFlags']),
      npcFlags: asMap(world['npcFlags']),
      expiries: _times(world['expiries']),
      playerExpiries: _times(world['playerExpiries']),
    ),
  );
}

Map<String, Object?> _answer(PreviewCase entry) {
  final ExpressionScope names = ExpressionScope(
    language: _language,
    variables: <String, String>{for (final String name in asMap(entry.input['variables']).keys) name: 'any'},
  );
  final String? expression = asString(entry.input['expression']), template = asString(entry.input['template']);
  if (expression != null) {
    if (checkBehaviorExpression(expression, names) != null) return const <String, Object?>{'fails': 'parse'};
    try {
      final Object? value = evaluateBehaviorExpression(expression, _scope(entry));
      return <String, Object?>{'value': value, 'text': expressionText(value)};
    } on BehaviorEvalFailure {
      return const <String, Object?>{'fails': 'evaluate'};
    }
  }
  if (template != null) {
    if (checkBehaviorTemplate(template, names) != null) return const <String, Object?>{'fails': 'parse'};
    try {
      return <String, Object?>{'text': renderBehaviorTemplate(template, _scope(entry))};
    } on BehaviorEvalFailure {
      return const <String, Object?>{'fails': 'evaluate'};
    }
  }
  final (Object? value, String? problem) = convertForType(expressionValue(entry.input['convert']), asString(entry.input['type']));
  return problem != null ? const <String, Object?>{'fails': 'convert'} : <String, Object?>{'type': _jsonType(value), 'value': value};
}

String _jsonType(Object? value) => switch (value) {
  bool() => 'boolean',
  int() => 'integer',
  double() => 'decimal',
  String() => 'string',
  List<Object?>() => 'list',
  _ => 'map',
};

void main() {
  test('should come to the same value, text or refusal as the plugin', () {
    final List<PreviewCase> cases = previewCases('behavior-expression');
    final List<String> wrong = <String>[];
    for (final PreviewCase entry in cases) {
      String? difference;
      try {
        difference = previewDifference(_answer(entry), entry.output);
      } on Object catch (thrown) {
        difference = ': threw $thrown';
      }
      if (difference != null) wrong.add('${entry.name}$difference');
    }
    if (wrong.isNotEmpty) fail('${wrong.length} of ${cases.length} differ:\n${wrong.join('\n')}');
  });
}
