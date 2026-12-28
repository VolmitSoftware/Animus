import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/argument_choices.dart' show argumentGroupsTip;
import '../../logic/inspect/behavior_edit.dart';
import '../../logic/inspect/behavior_operands.dart';
import '../../logic/inspect/behavior_steps.dart';
import '../../logic/inspect/behavior_words.dart';
import '../../logic/inspect/completion_catalog.dart';
import '../../logic/inspect/schema_fields.dart';
import '../../logic/suggest/field_profile.dart';
import '../../logic/words.dart' show inSentence;
import '../../parts/form/schema_form.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/time_row.dart';
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/pick/pick_field.dart';
import 'add_step.dart';
import 'capability_fields.dart';
import 'operand_field.dart';
import 'step_notes.dart';
import 'step_place.dart';
import 'step_scope.dart';

/// Actions that read something, so what they give is worth keeping.
const Set<String> _reads = <String>{'animus:read-inventory', 'animus:ray-trace', 'animus:read-block'};

/// Fields that a type has a row of its own for.
const Map<String, Set<String>> _own = <String, Set<String>>{
  'action': <String>{'capability', 'arguments', 'bindings', 'expressions', 'templates', 'result'},
  'condition': <String>{'capability', 'arguments', 'bindings', 'expressions', 'templates', 'expression'},
  'while': <String>{'expression'},
  'wait': <String>{'ticks'},
  'repeat': <String>{'count', 'index'},
  'foreach': <String>{'list', 'as', 'index', 'key'},
  'set': <String>{'variable', 'value'},
  'return': <String>{'value'},
  'call': <String>{'routine', 'arguments', 'result', 'player', 'npc'},
};

/// The settings of the step at [at] of [place]: what it is, and what that
/// kind of step needs. The steps in it have lists of their own.
class StepFields extends StatelessWidget {
  const StepFields(this.scope, this.place, this.at, this.node, {required this.notes, super.key});

  final StepScope scope;
  final StepPlace place;
  final int at;
  final JsonMap node;
  final StepNotes notes;

  String get _path => place.at(at);
  String? get _type => asString(node['type']);
  FileContext get _file => scope.file;

  static const BoxStyle _box = BoxStyle(padding: Insets.only(left: Length.px(20), bottom: Length.px(6)), minWidth: Length.zero);
  static const BoxStyle _tight = BoxStyle(padding: Insets.only(left: Length.px(8), bottom: Length.px(6)), minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => StyledBox(
        styles: <BoxStyle>[_file.phone ? _tight : _box],
        children: <Widget>[WorkProperties(depth: 1, children: <Widget>[_step(), ..._rows()])],
      );

  Widget _step() {
    final bool action = _type == 'action';
    final String? id = asString(node['capability']);
    final CapabilitySpec? spec = action ? scope.catalog.capability(id) : null;
    final NodeSpec? type = scope.catalog.nodes[_type];
    final String place = action ? '$_path.capability' : '$_path.type';
    return SettingRow(
      _file,
      place,
      beside: <String>[_path],
      own: true,
      label: 'Step',
      docs: Docs.behaviorNodes,
      tip: action ? _aboutCapability(spec) : _aboutType(type),
      note: action ? notes.text : (type == null && _type != null ? 'Unknown, kept as written' : null),
      control: (String control) => PickField<String>(
        id: control,
        label: 'Step',
        value: action ? id : '$stepPrefix${_type ?? ''}',
        shown: action ? (spec == null ? (id == null || id.isEmpty ? null : id) : capabilityChoiceLabel(spec)) : (_type == null ? null : nodeLabel(_type)),
        placeholder: 'Pick what it does',
        picks: () => stepPicks(scope),
        typed: typedCapability,
        onPicked: (String picked) => picked.startsWith(stepPrefix) ? _change(type: picked.substring(stepPrefix.length)) : _change(type: 'action', capability: picked),
      ),
    );
  }

  static String _aboutCapability(CapabilitySpec? spec) => spec == null
      ? 'An action of a module, written namespace:name, such as animus:say.'
      : <String>[spec.description, argumentGroupsTip(spec), 'Written as ${spec.id}.'].where((String part) => part.isNotEmpty).join(' ');

  String? _aboutType(NodeSpec? spec) {
    if (_type == null) return null;
    final String about = nodeWords[_type]?.line ?? spec?.description ?? '';
    return '$about Written as $_type.'.trim();
  }

  void _change({required String type, String? capability}) {
    final StepScope now = scope.latest;
    final JsonMap old = asMap(now.file.at(_path));
    JsonMap next = old;
    JsonMap declares = const <String, Object?>{};
    if (old['type'] != type) {
      next = changeNodeType(old, type, now.catalog, routine: now.entry ?? now.routines.firstOrNull, variables: now.variables, server: now.server);
      declares = variablesForNewNode(type, now.variables);
    }
    if (capability != null && next['capability'] != capability) next = changeCapability(next, capability, now.catalog);
    if (identical(next, old)) return;
    _replace(old, next, declares: declares);
  }

  void _replace(JsonMap old, JsonMap next, {JsonMap declares = const <String, Object?>{}}) {
    // The new settings that need a value take the focus, and are no problem
    // until they are left.
    final String? empty = asMap(next['arguments']).entries.where((MapEntry<String, Object?> each) => each.value == '').firstOrNull?.key;
    final String from = stepName(old), to = stepName(next);
    scope.replace(_path, next, 'change $from to $to', field: empty == null ? null : childPath('.arguments', empty), declares: declares);
    if (old['type'] == next['type']) {
      final List<String> gone = droppedArguments(old, next, scope.catalog);
      if (gone.isNotEmpty) scope.file.editor.toasts.undoable(goneWords('Changed $from to $to', gone));
    } else if (typeChangeLoss(old, next, scope.catalog) case final String loss) {
      final bool steps = RegExp(r'^\d+ steps?$').hasMatch(loss);
      scope.file.editor.toasts.undoable('Changed $from to $to. ${steps ? '$loss ${loss.startsWith('1 ') ? 'is' : 'are'} gone' : '"$loss" is gone'}');
    }
  }

  List<Widget> _rows() {
    final NodeSpec? spec = scope.catalog.nodes[_type];
    final Set<String> own = _own[_type] ?? const <String>{};
    final List<String> kept = unknownKeys(node, spec?.fields.map((FieldSpec field) => field.key) ?? const <String>[]);
    return <Widget>[
      ...switch (_type) {
        'action' => <Widget>[
            ...capabilityRows(scope, _path, node),
            if (node.containsKey('result') || _reads.contains(node['capability'])) _variable('result', _of(const <String>{'map', 'any'}), type: 'map', fresh: resultVariableName(asString(node['capability'])), optional: true),
          ],
        'condition' => <Widget>[
            _checks(),
            if (node.containsKey('expression')) ExpressionRow(scope, '$_path.expression', label: 'Expression', tip: _tip('expression')) else ...capabilityRows(scope, _path, node),
          ],
        'while' => <Widget>[ExpressionRow(scope, '$_path.expression', label: 'While', tip: _tip('expression'))],
        'wait' => <Widget>[
            _operand('ticks', 'Time', type: 'integer', literal: (List<Widget> tools) => TimeRow(_file, '$_path.ticks', label: 'Time', tip: _tip('ticks'), tools: tools, value: node['ticks'], onChanged: (int? next) => _file.edit('$_path.ticks', next, step: 'change time', coalesce: '$_path.ticks'))),
          ],
        'repeat' => <Widget>[
            _operand('count', 'Times', type: 'integer', literal: (List<Widget> tools) => NumberRow(_file, '$_path.count', label: 'Times', tip: _tip('count'), tools: tools, min: 0, max: 128, whole: true, required: true)),
            _variable('index', _loop(const <String>['integer', 'decimal', 'any']), type: 'integer', fresh: 'index', optional: true),
          ],
        'foreach' => <Widget>[
            _operand('list', 'List or map', literal: (List<Widget> tools) => ValueRow(_file, '$_path.list', type: null, label: 'List or map', tip: _tip('list'), tools: tools)),
            _variable('as', _loop(const <String>[]), type: 'any', fresh: 'item'),
            _variable('index', _loop(const <String>['integer', 'decimal', 'any']), type: 'integer', fresh: 'index', optional: true),
            _variable('key', _loop(const <String>['string', 'any']), type: 'string', fresh: 'key', optional: true),
          ],
        'set' => <Widget>[
            _variable('variable', scope.variables.keys.toList(), type: 'any'),
            _operand('value', 'Value', type: asString(asMap(scope.variables[node['variable']])['type']) ?? 'any'),
          ],
        'return' => <Widget>[
            if (node.containsKey('value'))
              OperandRow(scope, '$_path.value', label: 'Value', tip: _tip('value'), tools: <Widget>[
                IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Return nothing', size: ButtonSize.iconSm, onPressed: () => _file.edit('$_path.value', null, step: 'return nothing')),
              ])
            else
              SettingRow(
                _file,
                '$_path.value',
                label: 'Value',
                tip: _tip('value'),
                control: (String id) => Button(
                  id: id,
                  label: 'Return a value',
                  variant: ButtonVariant.outline,
                  size: ButtonSize.sm,
                  onPressed: () {
                    _file.whole.expect('$_path.value');
                    _file.edit('$_path.value', 0, step: 'return a value');
                  },
                ),
              ),
          ],
        'call' => _call(),
        _ => const <Widget>[],
      },
      for (final FieldSpec field in spec?.fields ?? const <FieldSpec>[])
        if (field.key != 'type' && !own.contains(field.key) && fieldType(field) != nodeListType && fieldType(field) != nodeType)
          SchemaForm.row(_file, childPath(_path, field.key), field: field, view: _file.editor.names.schemas.behavior, profileOf: (String _, FieldSpec each) => fieldType(each) == 'expression' ? FieldProfile.behaviorExpression : FieldProfile.none, depth: 2),
      if (kept.isNotEmpty) SettingPart(places: <String>[for (final String key in kept) childPath(_path, key)], inset: true, child: MutedLine('Kept as written: ${kept.join(', ')}')),
    ];
  }

  String? _tip(String key) => scope.catalog.nodes[_type]?.field(key)?.description;

  List<String> _of(Set<String> types) => <String>[
        for (final MapEntry<String, Object?> each in scope.variables.entries)
          if (types.contains(asString(asMap(each.value)['type']))) each.key,
      ];

  List<String> _loop(List<String> types) => executionVariables(scope.variables, types: types);

  Widget _variable(String key, List<String> names, {required String type, String? fresh, String? placeholder, bool optional = false}) {
    final String place = childPath(_path, key), label = humanizeKey(key);
    return SettingRow(
      _file,
      place,
      label: label,
      tip: _tip(key),
      control: (String id) => VariableField(scope, place, id: id, label: label, names: names, type: type, fresh: fresh, optional: optional, placeholder: placeholder ?? (optional ? 'Not set' : 'Pick a variable')),
    );
  }

  Widget _operand(String key, String label, {String? type, Widget Function(List<Widget> tools)? literal, bool optional = false}) =>
      OperandRow(scope, childPath(_path, key), label: label, type: type, tip: _tip(key), literal: literal, optional: optional);

  /// What an If asks: something in the game, or an expression.
  Widget _checks() {
    final bool expression = node.containsKey('expression');
    final String? id = asString(node['capability']);
    final CapabilitySpec? spec = scope.catalog.capability(id);
    return SettingRow(
      _file,
      '$_path.capability',
      own: true,
      label: 'Checks',
      docs: Docs.behaviorNodes,
      tip: expression ? 'True or false, worked out from variables and the game.' : _aboutCapability(spec),
      note: expression ? null : notes.text,
      control: (String control) => PickField<String>(
        id: control,
        label: 'Checks',
        value: expression ? '${stepPrefix}expression' : id,
        shown: expression ? 'An expression' : (spec == null ? (id == null || id.isEmpty ? null : id) : capabilityChoiceLabel(spec)),
        placeholder: 'Pick what it checks',
        picks: () => checkPicks(scope),
        typed: typedCapability,
        onPicked: _check,
      ),
    );
  }

  void _check(String picked) {
    final StepScope now = scope.latest;
    final JsonMap old = asMap(now.file.at(_path));
    final bool expression = picked == '${stepPrefix}expression';
    if (expression ? old.containsKey('expression') : old['capability'] == picked) return;
    JsonMap next = <String, Object?>{...old};
    if (expression) {
      const <String>['capability', 'arguments', 'bindings', 'expressions', 'templates'].forEach(next.remove);
      next['expression'] = 'true';
    } else {
      if (next.remove('expression') != null || next['capability'] == null) {
        final JsonMap fresh = defaultNode('condition', now.catalog, server: now.server);
        next['capability'] = fresh['capability'];
        next['arguments'] = fresh['arguments'];
      }
      next = changeCapability(next, picked, now.catalog);
    }
    final String to = expression ? 'an expression' : capabilityLabel(now.catalog, picked);
    final String? empty = asMap(next['arguments']).entries.where((MapEntry<String, Object?> each) => each.value == '').firstOrNull?.key;
    scope.replace(_path, next, 'check ${inSentence(to)}', field: expression ? '.expression' : (empty == null ? null : childPath('.arguments', empty)));
    final Object? written = old['expression'];
    if (written is String && written.trim().isNotEmpty && written != 'true') {
      scope.file.editor.toasts.undoable('Checks ${inSentence(to)} now. "$written" is gone');
    } else if (droppedArguments(old, next, scope.catalog) case final List<String> gone when gone.isNotEmpty) {
      scope.file.editor.toasts.undoable(goneWords('Checks ${inSentence(to)} now', gone));
    }
  }

  List<Widget> _call() {
    final String? routine = asString(node['routine']);
    final JsonMap arguments = asMap(node['arguments']);
    final String place = '$_path.arguments';
    final List<String> free = <String>[for (final String name in scope.variables.keys) if (!arguments.containsKey(name)) name];
    return <Widget>[
      SettingRow(
        _file,
        '$_path.routine',
        label: 'Routine',
        tip: _tip('routine'),
        warning: routine != null && routine.isNotEmpty && !scope.routines.contains(routine) ? 'No routine $routine in this behavior' : null,
        control: (String id) => PickField<String>(
          id: id,
          label: 'Routine',
          value: routine,
          shown: routine == null || routine.isEmpty ? null : behaviorTitle(routine),
          placeholder: 'Pick a routine',
          picks: () => <Pick<String>>[for (final String name in scope.routines) Pick<String>(name, behaviorTitle(name), words: <String>[name])],
          onPicked: (String next) => _file.edit('$_path.routine', next, step: 'change routine'),
        ),
      ),
      for (final String name in arguments.keys)
        OperandRow(
          scope,
          childPath(place, name),
          label: name,
          type: asString(asMap(scope.variables[name])['type']) ?? 'any',
          tools: <Widget>[
            IconButton(
              icon: ArcaneIcon.x(size: IconSize.sm),
              tooltip: 'Remove $name',
              size: ButtonSize.iconSm,
              onPressed: () {
                final JsonMap rest = <String, Object?>{...asMap(_file.latest.at(place))}..remove(name);
                _file.edit(place, rest.isEmpty ? null : rest, step: 'remove argument $name');
              },
            ),
          ],
        ),
      SettingPart(
        places: <String>[place],
        inset: true,
        child: PickField<String>(
          label: 'Add argument',
          adds: true,
          nothing: scope.variables.isEmpty ? 'No variables yet' : 'All variables are arguments',
          picks: () => <Pick<String>>[for (final String name in free) Pick<String>(name, name, detail: variableTypeWords[asString(asMap(scope.variables[name])['type'])] ?? 'Anything')],
          onPicked: (String name) {
            final StepScope now = scope.latest;
            _file.whole.expect(childPath(place, name));
            _file.edit(place, <String, Object?>{...asMap(now.file.at(place)), name: literalFor(asString(asMap(now.variables[name])['type']))}, step: 'add argument $name');
          },
        ),
      ),
      _variable('result', scope.variables.keys.toList(), type: 'any', fresh: 'result', optional: true),
      _operand('player', 'For player', type: 'string', optional: true),
      _operand('npc', 'For NPC', type: 'string', optional: true),
    ];
  }
}

/// What the action or check [id] is called.
String capabilityLabel(CompletionCatalog catalog, String id) {
  final CapabilitySpec? spec = catalog.capability(id);
  return spec == null ? id : capabilityChoiceLabel(spec);
}
