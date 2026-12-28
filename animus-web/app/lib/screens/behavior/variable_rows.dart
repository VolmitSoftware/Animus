import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_edit.dart';
import '../../logic/inspect/behavior_operands.dart' show literalFor;
import '../../logic/inspect/behavior_words.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/json_field.dart' show FaultLine;
import '../../parts/form/ordered_rows.dart' show OrderedItem;
import '../../parts/form/setting_row.dart';
import '../../parts/form/value_rows.dart';
import '../../parts/gui/named_rows.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/row_fact.dart';
import 'operand_field.dart';
import 'step_scope.dart';

/// The values that the steps of a behavior keep and read.
class VariableRows extends StatelessWidget implements SettingPlace {
  const VariableRows(this.scope, {super.key});

  final StepScope scope;

  static const String _path = r'$.variables';

  FileContext get _file => scope.file;

  @override
  Iterable<String> get places => const <String>[_path];

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        NamedRows(
          _file,
          _path,
          label: 'Variables',
          noun: 'variable',
          nothing: 'No variables yet',
          also: scope.inputs,
          refuses: (String to) => variableNameProblem(to, const <String>[]),
          renamed: (String name, String to) => scope.change('rename variable $name to $to', (JsonMap latest) => renameVariable(latest, name, to, scope.catalog)),
          removed: (String name, Object? _) => 'Removed $name',
          item: _item,
        ),
        GroupActs(<Widget>[
          PickField<String>(
            label: 'Add variable',
            adds: true,
            picks: () => <Pick<String>>[for (final String type in scope.catalog.variableTypes) Pick<String>(type, variableTypeWords[type] ?? type)],
            onPicked: _add,
          ),
        ]),
      ]);

  void _add(String type) {
    final JsonMap now = asMap(_file.latest.at(_path));
    final String name = uniqueName(variableBase(type), now.keys);
    _file.state.open[_file.state.lists.next(_path)] = true;
    _file.expect(childPath(_path, name));
    _file.edit(_path, <String, Object?>{...now, name: <String, Object?>{'type': type, 'initial': literalFor(type)}}, step: 'add variable $name');
  }

  OrderedItem _item(String name, Object? value) {
    final JsonMap variable = asMap(value);
    final String type = asString(variable['type']) ?? 'string';
    final String shared = asString(variable['scope']) ?? 'execution';
    final String kind = variableTypeWords[type] ?? type;
    return OrderedItem(
      name,
      marks: <Widget>[RowFact(shared == 'execution' ? kind : '$kind, ${variableScopeWords[shared] ?? shared}')],
      body: () => WorkProperties(depth: 1, children: _settings(name, variable, type, shared)),
    );
  }

  List<Widget> _settings(String name, JsonMap variable, String type, String shared) {
    final String path = childPath(_path, name);
    final List<String> scopes = scopesFor(scope.catalog.variableScopes, server: scope.server);
    return <Widget>[
      if (variableNameNote(name) case final String note) SettingPart(places: const <String>[], inset: true, child: FaultLine(note, tone: WorkTone.warning)),
      ChoiceRow<String>(
        _file,
        '$path.type',
        label: 'Type',
        beside: false,
        options: <Pick<String>>[for (final String each in scope.catalog.variableTypes) Pick<String>(each, variableTypeWords[each] ?? each)],
        onChanged: (String next) {
          final JsonMap now = asMap(_file.latest.at(path));
          if (now['type'] == next) return;
          _file.edit(path, <String, Object?>{...now, 'type': next, 'initial': literalFor(next)}, step: 'change type of $name');
        },
      ),
      ValueRow(_file, '$path.initial', type: type, label: 'Starts as'),
      ChoiceRow<String>(
        _file,
        '$path.scope',
        label: 'Shared by',
        beside: false,
        standard: 'execution',
        tip: scope.server ? 'Who shares the value. A server behavior has no NPC to share it with.' : 'Who shares the value: one run, the NPC, each player, or each NPC and player.',
        options: <Pick<String>>[
          for (final String each in <String>{'execution', ...scopes, if (variable['scope'] is String) shared}) Pick<String>(each, variableScopeWords[each] ?? each),
        ],
        onChanged: (String next) {
          final JsonMap changed = <String, Object?>{...asMap(_file.latest.at(path))};
          // Every way to share it needs to say how long it is kept, and one
          // run must not.
          if (next == 'execution') {
            changed
              ..remove('scope')
              ..remove('lifetime');
          } else {
            changed['scope'] = next;
            changed.putIfAbsent('lifetime', () => 'transient');
          }
          _file.edit(path, changed, step: 'change who shares $name');
        },
      ),
      if (shared != 'execution')
        ChoiceRow<String>(
          _file,
          '$path.lifetime',
          label: 'Kept',
          tip: 'Until restart ends when the server stops. Saved outlives it.',
          keepsStandard: true,
          options: <Pick<String>>[for (final String each in scope.catalog.variableLifetimes) Pick<String>(each, variableLifetimeWords[each] ?? each)],
        ),
      for (final Set<String> other in <Set<String>>[<String>{for (final String key in variable.keys) if (!_known.contains(key)) key}])
        if (other.isNotEmpty) SettingPart(places: <String>[for (final String key in other) childPath(path, key)], inset: true, child: MutedLine('Kept as written: ${other.join(', ')}')),
    ];
  }

  static const Set<String> _known = <String>{'type', 'initial', 'scope', 'lifetime'};
}
