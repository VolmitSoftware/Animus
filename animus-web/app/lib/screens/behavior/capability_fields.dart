import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/argument_choices.dart';
import '../../logic/inspect/behavior_kept.dart';
import '../../logic/inspect/behavior_operands.dart';
import '../../logic/inspect/behavior_steps.dart' show stepName;
import '../../logic/inspect/behavior_words.dart';
import '../../logic/inspect/completion_catalog.dart';
import '../../logic/inspect/schema_fields.dart';
import '../../logic/inspect/typed_values.dart';
import '../../logic/suggest/field_profile.dart';
import '../../logic/suggest/field_profiles.dart';
import '../../logic/suggest/person_names.dart';
import '../../logic/words.dart' show inSentence;
import '../../model/document_kind.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/schema_form.dart';
import '../../parts/form/setting_group.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/value_rows.dart';
import '../../parts/gui/gui_rows.dart' show NameField;
import '../../parts/pick/file_picker.dart';
import '../../parts/pick/person_picker.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/text/expression_field.dart';
import '../../parts/text/guide_field.dart';
import 'operand_field.dart';
import 'step_scope.dart';

/// Arguments that name a player or an NPC by UUID.
const Map<String, PersonKind> _people = <String, PersonKind>{'player': PersonKind.player, 'npc': PersonKind.npc};

/// The kind of file an argument names: the window of Open a window, by the
/// kind beside it, and the shop of Open shop.
DocumentKind? argumentReference(String? capability, String key, JsonMap arguments) => switch ((capability, key)) {
      ('animus:open-gui', 'gui') => switch (asString(arguments['kind']) ?? 'inventory') {
          'inventory' => DocumentKind.inventory,
          'menu' => DocumentKind.menu,
          'shop' => DocumentKind.shop,
          _ => null,
        },
      ('animus:open-shop', 'shop') => DocumentKind.shop,
      _ => null,
    };

/// The settings of the action or check [node] at [path]: one a row, with
/// those that few steps need under "More settings" once there are more than
/// [most].
List<Widget> capabilityRows(StepScope scope, String path, JsonMap node, {int most = 7}) {
  final String? id = asString(node['capability']);
  final CapabilitySpec? spec = scope.catalog.capability(id);
  final JsonMap arguments = asMap(node['arguments']);
  final Set<String> declared = argumentKnownKeys(spec);
  final List<ArgumentChoice> groups = spec == null ? const <ArgumentChoice>[] : argumentChoices(spec);
  final int? chosen = spec == null || groups.isEmpty ? null : chosenArgumentGroup(node, spec);
  final List<FieldSpec> shown = <FieldSpec>[
    for (final FieldSpec argument in spec?.arguments ?? const <FieldSpec>[])
      if (_shows(spec!, argument, chosen, arguments)) argument,
  ];
  final Set<String> needed = <String>{
    for (final FieldSpec argument in shown)
      if (argument.required) argument.key,
    if (spec != null)
      for (final List<String> group in <List<String>>[...spec.oneOfRequired, ...spec.anyOfRequired]) ...group,
  };
  // Which ones come first does not follow from what is filled in, or a row
  // would leave while somebody types into it.
  final List<FieldSpec> first = shown.length <= most
      ? shown
      : <FieldSpec>[
          for (final (int at, FieldSpec argument) in shown.indexed)
            if (needed.contains(argument.key) || at < 3) argument,
        ];
  final List<FieldSpec> rest = <FieldSpec>[for (final FieldSpec argument in shown) if (!first.contains(argument)) argument];
  final JsonMap others = unknownEntries(arguments, declared);
  final Set<String> pointers = <String>{for (final String key in declared) argumentPointer(key)};
  Widget row(FieldSpec argument) => ArgumentRow(scope, path, node, argument, capability: id);
  return <Widget>[
    if (spec != null && groups.isNotEmpty) _GroupRow(scope, path, node, spec, groups, chosen),
    for (final FieldSpec argument in first) row(argument),
    if (rest.isNotEmpty)
      SettingGroup(
        scope.file,
        id: 'more $path',
        label: 'More settings',
        depth: 2,
        paths: <String>[
          for (final FieldSpec argument in rest) ...<String>[
            childPath('$path.arguments', argument.key),
            for (final String slot in slotFields) childPath('$path.$slot', argumentPointer(argument.key)),
          ],
        ],
        also: (scope.inputs, id),
        summary: () {
          final int set = rest.where((FieldSpec argument) => argumentGiven(node, argument.key)).length;
          return set == 0 ? null : 'Set $set';
        },
        rows: () => <Widget>[for (final FieldSpec argument in rest) row(argument)],
      ),
    if (spec == null && (id ?? '').isNotEmpty || others.isNotEmpty)
      SettingPart(
        places: <String>[if (spec == null) '$path.arguments' else for (final String key in others.keys) childPath('$path.arguments', key)],
        child: WorkProperty(
          label: spec == null ? 'Arguments' : 'Other arguments',
          wide: true,
          control: KeyValueRows(
            scope.file,
            '$path.arguments',
            label: spec == null ? 'Arguments' : 'Other arguments',
            keys: spec == null ? null : others.keys.toSet(),
            addLabel: 'Add argument',
            noun: 'argument',
            profileOf: (String key) {
              final FieldProfile known = argumentProfile(id, key);
              return known.isNone ? FieldProfile.behaviorTemplate : known;
            },
          ),
        ),
      ),
    for (final String slot in slotFields)
      for (final String pointer in asMap(node[slot]).keys)
        if (!pointers.contains(pointer)) _SlotRow(scope, path, slot, pointer, known: <String>{...declared, ...arguments.keys}),
  ];
}

/// Whether [argument] has a row: not when it belongs to another group than
/// the chosen one, nor when the choice of the group says all of it.
bool _shows(CapabilitySpec spec, FieldSpec argument, int? chosen, JsonMap arguments) {
  final List<List<String>> groups = spec.oneOfRequired;
  if (!groups.any((List<String> group) => group.contains(argument.key))) return true;
  if (chosen == null || !groups[chosen].contains(argument.key)) return false;
  final bool fixed = argument.options.length == 1 && groups[chosen].length == 1;
  return !(fixed && arguments[argument.key] == argument.options.first.value);
}

/// Settings of which a step takes only some, as one choice: Look at the
/// player or at coordinates.
class _GroupRow extends StatelessWidget implements SettingPlace {
  const _GroupRow(this.scope, this.path, this.node, this.spec, this.choices, this.chosen);

  final StepScope scope;
  final String path;
  final JsonMap node;
  final CapabilitySpec spec;
  final List<ArgumentChoice> choices;
  final int? chosen;

  @override
  Iterable<String> get places => <String>['$path.arguments'];

  @override
  Widget build(BuildContext context) {
    final int at = chosen == null ? -1 : choices.indexWhere((ArgumentChoice choice) => choice.stands(chosen!));
    final String label = argumentChoiceField(spec);
    return SettingRow(
      scope.file,
      '$path.arguments',
      label: label,
      own: true,
      beside: <String>[if (chosen == null) for (final List<String> group in spec.oneOfRequired) for (final String key in group) childPath('$path.arguments', key)],
      control: (String id) => ChoiceField<int>(
        id: id,
        label: label,
        value: at < 0 ? null : at,
        options: <Pick<int>>[for (final (int index, ArgumentChoice each) in choices.indexed) Pick<int>(index, each.label)],
        onChanged: (int next) {
          if (next == at) return;
          final JsonMap now = asMap(scope.file.latest.at(path));
          final JsonMap changed = chooseArgumentGroup(now, spec, choices[next].group);
          final String? empty = choices[next].keys.where((String key) => asMap(changed['arguments'])[key] == '').firstOrNull;
          final List<String> gone = droppedArguments(now, changed, scope.catalog);
          scope.replace(path, changed, 'set ${stepName(now)} to ${inSentence(choices[next].label)}', field: empty == null ? null : childPath('.arguments', empty));
          if (gone.isNotEmpty) scope.file.editor.toasts.undoable(goneWords('$label ${inSentence(choices[next].label)}', gone));
        },
      ),
    );
  }
}

/// "Changed Give item to Take item. Name and Glint are gone".
String goneWords(String done, List<String> keys) {
  final List<String> names = <String>[for (final String key in keys) argumentLabel(key)];
  final String all = names.length == 1 ? names.single : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  return '$done. $all ${names.length == 1 ? 'is' : 'are'} gone';
}

/// One argument: written as it is, or filled while the step runs from a
/// variable, an expression or a template.
class ArgumentRow extends StatelessWidget implements SettingPlace {
  const ArgumentRow(this.scope, this.path, this.node, this.argument, {required this.capability, super.key});

  final StepScope scope;

  /// Where the step stands.
  final String path;
  final JsonMap node;
  final FieldSpec argument;
  final String? capability;

  FileContext get _file => scope.file;
  String get _key => argument.key;
  String get _value => childPath('$path.arguments', _key);
  String _slot(String field) => childPath('$path.$field', argumentPointer(_key));
  String get _label => argumentLabel(_key);

  @override
  Iterable<String> get places => <String>[_value, for (final String field in slotFields) _slot(field)];

  /// Text that players read, or a command: `{{ }}` in it makes it a template
  /// while it is typed, so there is no source of that name to pick.
  bool get _spoken => argument.kind == FieldKind.string && argumentProfile(capability, _key).holes == ExpressionSyntax.behavior;

  @override
  Widget build(BuildContext context) {
    final ArgumentSource stored = argumentSource(node, _key);
    final String here = stored.field == null ? _value : _slot(stored.field!);
    final ArgumentSource source = _spoken && stored == ArgumentSource.template ? ArgumentSource.literal : stored;
    final List<ArgumentSource> sources = <ArgumentSource>[
      for (final ArgumentSource each in ArgumentSource.values)
        if (!(_spoken && each == ArgumentSource.template)) each,
    ];
    final JsonMap arguments = asMap(node['arguments']);
    final bool empty = stored == ArgumentSource.literal && arguments.containsKey(_key) && arguments[_key] == null;
    final String text = argumentSlotText(node, _key);
    final bool any = argument.kind == FieldKind.any;
    final Object? value = arguments[_key];
    final SchemaView view = _file.editor.names.schemas.behavior;
    final bool wide = source == ArgumentSource.literal && !empty && !_spoken && isWide(argument, value, view);
    final bool clean = _file.problemsAt(here).isEmpty;
    return SettingRow(
      _file,
      here,
      beside: <String>[for (final String place in places) if (place != here) place],
      label: _label,
      tip: fieldTip(argument, advanced: _file.advanced),
      warning: source == ArgumentSource.literal && !_spoken && !empty ? argument.check(value) ?? _missing(value) : (scope.plain && value is String && value.contains('{{') ? 'Sent as it is written, with {{ }}' : null),
      note: source == ArgumentSource.expression && clean ? givesNote(text, scope.namesAt(path).scope) : (source == ArgumentSource.literal && !empty && (value == null || value == '') ? argumentHint(_key, null) : null),
      own: wide,
      named: !wide,
      wide: wide || _file.phone && (_spoken || source == ArgumentSource.expression || source == ArgumentSource.template),
      tools: <Widget>[
        if (any && source == ArgumentSource.literal && !empty) KindMenu(_file, _value, label: _label),
        if (!scope.plain && (_file.advanced || source != ArgumentSource.literal))
          SourceMenu(
            label: _label,
            sources: <String>[for (final ArgumentSource each in sources) each.label],
            picked: sources.indexOf(source),
            onPicked: (int next) => _pick(sources[next]),
          ),
      ],
      control: (String id) => switch (source) {
        ArgumentSource.literal when empty => Button(id: id, label: 'Set a value', variant: ButtonVariant.outline, size: ButtonSize.sm, onPressed: () => _pick(ArgumentSource.literal)),
        ArgumentSource.literal => _literal(id, stored == ArgumentSource.template ? text : value, view),
        ArgumentSource.binding => VariableField(scope, '$here.variable', id: id, label: _label, names: scope.variables.keys.toList(), type: _variableType),
        ArgumentSource.expression => ExpressionField(id: id, label: _label, value: text, onChanged: _fill),
        ArgumentSource.template => GuideField(id: id, label: _label, value: text, profile: FieldProfile.behaviorTemplate, placeholder: 'Hello {{ player.name }}', onChanged: _fill),
      },
    );
  }

  String? _missing(Object? value) => value is! String || argument.kind != FieldKind.string || _people[_key] != null
      ? null
      : switch (argumentReference(capability, _key, asMap(node['arguments']))) {
          null => null,
          final DocumentKind kind => missingFile(_file.editor, <DocumentKind>[kind], value),
        };

  /// The type of a variable that is made for it.
  String get _variableType => switch (argument.kind) {
        FieldKind.boolean => 'boolean',
        FieldKind.integer => 'integer',
        FieldKind.number => 'decimal',
        FieldKind.string || FieldKind.choice => 'string',
        FieldKind.array => 'list',
        FieldKind.object => 'map',
        FieldKind.any => 'any',
      };

  JsonMap get _now => asMap(_file.latest.at(path));

  void _put(JsonMap next, {bool typing = false}) => _file.edit(path, next, step: changeStep(_label), coalesce: typing ? _value : null);

  void _fill(String text) => _put(setArgumentSlotText(_now, _key, text), typing: true);

  void _pick(ArgumentSource source) {
    final JsonMap now = _now;
    final ArgumentSource from = argumentSource(now, _key);
    final Object? value = asMap(now['arguments'])[_key];
    final String text = switch (source) {
      ArgumentSource.binding => scope.latest.variables.keys.firstOrNull ?? '',
      ArgumentSource.literal => '',
      _ when from == ArgumentSource.literal => value is String ? value : (value == null ? '' : '$value'),
      _ => argumentSlotText(now, _key),
    };
    _file.whole.expect(source.field == null ? _value : _slot(source.field!));
    _put(setArgumentSource(now, _key, source, text: text, literal: _fresh));
  }

  Object get _fresh => switch (argument.kind) {
        FieldKind.boolean => false,
        FieldKind.integer || FieldKind.number => argument.minimum ?? 0,
        FieldKind.choice => argument.options.firstOrNull?.value ?? '',
        FieldKind.array => <Object?>[],
        FieldKind.object => <String, Object?>{},
        _ => '',
      };

  Widget _literal(String id, Object? value, SchemaView view) {
    void write(Object? next, {bool typing = false}) => _file.edit(_value, next, step: changeStep(_label), coalesce: typing ? _value : null);
    final FieldProfile profile = argumentProfile(capability, _key);
    if (_spoken && (value == null || value is String)) {
      if (scope.plain) {
        return GuideField(
          id: id,
          label: _label,
          value: value as String? ?? '',
          profile: _filled(profile),
          onChanged: (String next) => write(next.isEmpty && !argument.required ? null : next, typing: true),
        );
      }
      return GuideField(id: id, label: _label, value: value as String? ?? '', profile: profile, onChanged: (String next) => _put(setArgumentText(_now, _key, next.isEmpty && !argument.required ? null : next), typing: true));
    }
    // One field for no value and a text, so that the first letter keeps the focus.
    if (argument.kind == FieldKind.any && (value == null || value is String)) return GuideField(id: id, label: _label, value: value as String? ?? '', profile: FieldProfile.richText, onChanged: (String next) => write(next, typing: true));
    if (argument.kind == FieldKind.string && (value == null || value is String)) {
      if (_people[_key] case final PersonKind person) {
        return PersonPicker(id: id, kind: person, value: value as String?, label: _label, required: argument.required, onChanged: write);
      }
      if (argumentReference(capability, _key, asMap(node['arguments'])) case final DocumentKind kind) {
        return FilePicker(id: id, kind: kind, value: value == '' ? null : value as String?, label: _label, required: argument.required, onChanged: write);
      }
    }
    // Who shares a flag reads like who shares a variable.
    if (_key == 'scope' && argument.options.isNotEmpty && argument.options.every((FieldOption each) => flagScopeWords.containsKey(each.value))) {
      return ChoiceField<String>(
        id: id,
        label: _label,
        value: asString(value) ?? 'player',
        options: <Pick<String>>[for (final FieldOption each in argument.options) Pick<String>('${each.value}', flagScopeWords[each.value]!)],
        onChanged: (String next) => write(next == 'player' ? null : next),
      );
    }
    return SchemaControl(_file, _value, id: id, field: argument, view: view, label: _label, profileOf: (String _, FieldSpec _) => profile, depth: 2);
  }
}

/// What a text suggests that is never filled while a step runs.
FieldProfile _filled(FieldProfile profile) =>
    FieldProfile(placeholders: profile.placeholders, miniMessage: profile.miniMessage, papi: profile.papi, command: profile.command, values: profile.values, options: profile.options);

/// A place inside of the arguments that is filled while the step runs, by its
/// JSON pointer: one that no row above stands for.
class _SlotRow extends StatelessWidget implements SettingPlace {
  const _SlotRow(this.scope, this.path, this.slot, this.pointer, {required this.known});

  final StepScope scope;
  final String path, slot, pointer;
  final Set<String> known;

  String get _place => childPath('$path.$slot', pointer);

  @override
  Iterable<String> get places => <String>[_place];

  JsonMap get _slots => asMap(scope.file.latest.at('$path.$slot'));

  @override
  Widget build(BuildContext context) {
    final FileContext file = scope.file;
    final Object? value = file.at(_place);
    final String kind = switch (slot) { 'bindings' => 'Variable', 'expressions' => 'Expression', _ => 'Template' };
    final String label = '$kind for $pointer';
    void put(String next) => file.edit(_place, next, step: changeStep(label), coalesce: _place);
    return SettingRow(
      file,
      _place,
      label: label,
      wide: true,
      named: false,
      tools: <Widget>[
        IconButton(
          icon: ArcaneIcon.x(size: IconSize.sm),
          tooltip: 'Remove $pointer',
          size: ButtonSize.iconSm,
          onPressed: () {
            final JsonMap rest = <String, Object?>{..._slots}..remove(pointer);
            file.edit('$path.$slot', rest.isEmpty ? null : rest, step: 'remove $pointer');
          },
        ),
      ],
      control: (String id) => StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        NameField(
          name: pointer,
          label: 'Place of $label',
          refuses: (String next) => !next.startsWith('/') ? 'It starts with /, such as /${known.firstOrNull ?? 'text'}' : (_slots.containsKey(next) ? 'Another one is there already' : null),
          onRename: (String next) => file.edit('$path.$slot', renameKey(_slots, pointer, next), step: 'move $pointer'),
        ),
        switch (slot) {
          'bindings' => VariableField(scope, '$_place.variable', label: label, names: scope.variables.keys.toList()),
          'expressions' => ExpressionField(label: label, value: asString(value) ?? '', onChanged: put),
          _ => GuideField(label: label, value: asString(value) ?? '', profile: FieldProfile.behaviorTemplate, onChanged: put),
        },
      ]),
    );
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(6), minWidth: Length.zero);
}
