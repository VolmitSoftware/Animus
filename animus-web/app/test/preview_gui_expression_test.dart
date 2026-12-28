import 'package:animus_editor/logic/gui/gui_expr.dart';
import 'package:animus_editor/logic/gui/gui_expression.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/text_animation.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

Object? _value(Object? json) => switch (json) {
  final num number => number.toDouble(),
  final List<Object?> list => <Object?>[for (final Object? item in list) _value(item)],
  final Map<String, Object?> map => <String, Object?>{for (final MapEntry<String, Object?> entry in map.entries) entry.key: _value(entry.value)},
  _ => json,
};

String _type(Object? value) => switch (value) {
  double() => 'number',
  bool() => 'boolean',
  String() => 'text',
  List<Object?>() => 'list',
  _ => 'map',
};

GuiSampleScope _scope(PreviewCase entry) => GuiSampleScope(extra: _value(entry.input['names'] ?? <String, Object?>{})! as Map<String, Object?>);

ExpressionNames _names(PreviewCase entry) =>
    ExpressionNames(locals: <String>{for (final Object? root in entry.input['roots'] as List<Object?>? ?? const <Object?>[]) root! as String});

const Map<String, JsonMap> _animations = <String, JsonMap>{
  'town/fire': <String, Object?>{
    'frames': <Object?>['~'],
  },
};

void main() {
  test('should come to the same value as the plugin for every expression', () {
    final List<PreviewCase> cases = previewCases('gui-expression').where((PreviewCase entry) => entry.input.containsKey('expression')).toList();
    final List<String> wrong = <String>[];
    for (final PreviewCase entry in cases) {
      final String source = entry.input['expression']! as String;
      final String? problem = checkExpression(source, names: _names(entry));
      if (entry.output['fails'] == 'parse') {
        if (problem == null) wrong.add('${entry.name}: taken, but the plugin refuses it');
        continue;
      }
      if (problem != null) {
        wrong.add('${entry.name}: refused with "$problem"');
        continue;
      }
      Object? value;
      Object? failure;
      try {
        value = evalPreviewExpr(parsePreviewExpr(source), _scope(entry));
      } on PExprException catch (thrown) {
        failure = thrown;
      }
      if (entry.output['fails'] == 'evaluate') {
        if (failure == null) wrong.add('${entry.name}: $value, but the plugin fails');
        continue;
      }
      if (failure != null) {
        wrong.add('${entry.name}: failed with $failure');
        continue;
      }
      final String? difference = previewDifference(<String, Object?>{
        'text': previewStringify(value),
        'type': _type(value),
        'test': ?guiFlag(value),
        'number': ?guiNumber(value),
      }, entry.output);
      if (difference != null) wrong.add('${entry.name}$difference');
    }
    if (wrong.isNotEmpty) fail('${wrong.length} of ${cases.length} differ:\n${wrong.join('\n')}');
  });

  test('should fill the holes of a text as the plugin does', () {
    final List<String> wrong = <String>[];
    for (final PreviewCase entry in previewCases('gui-expression').where((PreviewCase entry) => entry.input.containsKey('template'))) {
      final String source = entry.input['template']! as String;
      final List<String> problems = checkTemplate(source, names: _names(entry));
      if (entry.fails) {
        if (problems.isEmpty) wrong.add('${entry.name}: taken, but the plugin refuses it');
        continue;
      }
      if (problems.isNotEmpty) {
        wrong.add('${entry.name}: refused with $problems');
        continue;
      }
      final String text = renderTemplate(renderAnimationTokens(source, 'sign', _animations, 0), scope: _scope(entry));
      if (text != entry.output['text']) wrong.add('${entry.name}: "$text" instead of "${entry.output['text']}"');
    }
    if (wrong.isNotEmpty) fail(wrong.join('\n'));
  });
}
