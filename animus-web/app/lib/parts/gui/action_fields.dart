import 'package:arcane_ui/arcane_ui.dart';

import '../../config/docs_links.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/action_targets.dart';
import '../../logic/gui/gui_catalog.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/suggest/completion_sources.dart' show RegistryKind;
import '../../logic/suggest/field_profile.dart';
import '../../logic/words.dart' show inSentence;
import '../../model/document_kind.dart';
import '../form/choice_field.dart';
import '../form/json_field.dart' show FaultLine;
import '../form/ordered_rows.dart';
import '../form/setting_row.dart';
import '../form/value_rows.dart';
import '../pick/file_picker.dart';
import '../pick/name_picker.dart';
import '../pick/pick_field.dart';
import '../text/guide_field.dart';
import 'action_rows.dart';
import 'action_words.dart';
import 'gui_rows.dart';
import 'gui_scope.dart';
import 'gui_text_field.dart';
import 'icon_rows.dart';
import 'named_rows.dart';

/// The kinds that can be picked, under their headings.
List<Pick<String>> actionPicks(Map<String, String> unavailable) => <Pick<String>>[
      for (final MapEntry<String, List<String>> group in actionGroups.entries)
        for (final String type in group.value)
          if (GuiActionLists.instance.isOffered(type) && !unavailable.containsKey(type)) Pick<String>(type, actionLabel(type), group: group.key, words: <String>[type]),
    ];

/// The settings of the action at [path]. A [step] of a timed sequence can
/// start at a tick of its own.
List<Widget> actionFieldRows(FileContext file, String path, GuiScope scope, {bool step = false}) {
  final JsonMap action = asMap(file.at(path));
  final String type = asString(action['type']) ?? '';
  final bool known = GuiActionLists.instance.isOffered(type);
  final String? because = scope.unavailable[type];
  return <Widget>[
    SettingRow(
      file,
      childPath(path, 'type'),
      label: 'Does',
      docs: Docs.guiActions,
      control: (String id) => PickField<String>(
        id: id,
        label: 'Does',
        value: type,
        shown: known ? '${actionLabel(type)}${because == null ? '' : ' (not available here)'}' : (type.isEmpty ? null : '$type (unknown)'),
        picks: () => actionPicks(scope.unavailable),
        onPicked: (String next) => changeActionKind(file, path, next),
      ),
    ),
    if (because != null) SettingPart(places: <String>[path], child: GuiNotice(because)),
    // The check of the file says it at the field above.
    if (!known && type.isNotEmpty && file.problemsAt(childPath(path, 'type')).isEmpty) SettingPart(places: <String>[path], child: GuiNotice("'$type' is not available in Animus. Pick another action or remove it.")),
    if (step) NumberRow(file, childPath(path, 'atTicks'), label: 'At', unit: 'ticks', whole: true, min: 0, placeholder: 'After the one before'),
    if (known)
      for (final GuiField field in actionFields[type] ?? const <GuiField>[]) _field(file, path, action, type, field, scope),
    if (type == 'sequence')
      for (final String refused in refusedSequenceFields)
        if (action.containsKey(refused))
          SettingPart(
            places: <String>[childPath(path, refused)],
            child: GuiNotice("'$refused' is not available in Animus", acts: <Widget>[GuiAct('Remove $refused', () => file.latest.edit(childPath(path, refused), null, step: 'remove $refused'))]),
          ),
    partGroup(
      file,
      'Click and condition',
      <String>[for (final GuiField field in commonActionFields) if (type != 'if' || field.name != 'when') childPath(path, field.name)],
      () => <Widget>[
        for (final GuiField field in commonActionFields)
          if (type != 'if' || field.name != 'when') _field(file, path, asMap(file.at(path)), type, field, scope),
      ],
      also: scope,
      summary: () => _clickWords(asMap(file.at(path)), type),
    ),
  ];
}

String _clickWords(JsonMap action, String type) => switch (<String>[
      if (asString(action['trigger']) case final String trigger) triggerLabels[trigger] ?? trigger,
      if (type != 'if' && action['when'] != null) '${action['when']}',
      if (action['cooldownTicks'] != null) 'every ${action['cooldownTicks']} ticks',
    ]) {
      final List<String> words when words.isEmpty => 'Any click',
      final List<String> words => words.join(', '),
    };

/// Turns the action at [path] into another kind at once. A toast says which
/// lists of actions the new kind has no place for, with the way back.
void changeActionKind(FileContext file, String path, String next) {
  final FileContext now = file.latest;
  final JsonMap action = asMap(now.at(path));
  if (asString(action['type']) == next) return;
  final (JsonMap changed, List<String> dropped) = changeActionType(action, next);
  now.edit(path, changed, step: 'change the action to ${inSentence(actionLabel(next))}');
  if (dropped.isNotEmpty) file.editor.toasts.undoable('Changed to "${actionLabel(next)}", without the actions under ${droppedWords(dropped)}');
}

const Set<String> _tickFields = <String>{'ticks', 'fadeInTicks', 'stayTicks', 'fadeOutTicks', 'everyTicks', 'cooldownTicks'};

Widget _field(FileContext file, String path, JsonMap action, String type, GuiField field, GuiScope scope) {
  final String place = childPath(path, field.name), label = fieldLabel(type, field.name);
  final String? tip = _tip(type, field);
  switch (field.kind) {
    case GuiFieldKind.template:
      return GuiTextRow(file, place, label: label, tip: tip, names: scope.names, lines: type == 'message' ? 4 : 1);
    case GuiFieldKind.expression:
      return GuiTextRow(file, place, label: label, tip: tip, mode: GuiTextMode.expression, names: scope.names, placeholder: field.name == 'when' && type != 'if' ? 'Always' : (field.name == 'amount' && !field.required ? '1' : null));
    case GuiFieldKind.text:
      return _named(file, path, action, type, field, scope, label, tip);
    case GuiFieldKind.integer || GuiFieldKind.number:
      final (double?, double?) limits = switch ((type, field.name)) {
        ('chance', 'percent') => (0, 100),
        ('effect', 'amplifier') => (0, 255),
        ('repeat', 'times') => (1, null),
        ('teleport', _) => (null, null),
        _ => (0, null),
      };
      return NumberRow(
        file,
        place,
        label: label,
        tip: tip,
        whole: field.kind == GuiFieldKind.integer,
        step: field.kind == GuiFieldKind.integer ? 1 : (type == 'teleport' || type == 'chance' ? 1 : 0.1),
        min: limits.$1,
        max: limits.$2,
        unit: _tickFields.contains(field.name) ? 'ticks' : (field.name == 'percent' ? '%' : (field.name == 'radius' || field.name == 'offset' ? 'blocks' : null)),
        placeholder: field.required ? null : (type == 'bossbar' && field.name == 'ticks' ? '100' : (field.name == 'cooldownTicks' ? 'None' : 'Default')),
      );
    case GuiFieldKind.boolean:
      return SwitchRow(file, place, label: label, tip: tip);
    case GuiFieldKind.choice:
      return _ChoiceRow(file, place, type: type, field: field, label: label, tip: tip);
    case GuiFieldKind.multiChoice:
      return _PlacesRow(file, place, choices: field.choices, label: label, tip: tip);
    case GuiFieldKind.actions:
      final bool steps = field.name == 'steps' && type == 'sequence';
      return partGroup(
        file,
        label,
        <String>[place],
        () => <Widget>[ActionRows.scoped(file, place, scope, label: label, steps: steps, keeps: field.required)],
        also: scope,
        startsOpen: true,
        summary: () => _count(file, place),
      );
    case GuiFieldKind.branches:
      return partGroup(file, 'Branches', <String>[place], () => <Widget>[_branches(file, place, scope)], also: scope, startsOpen: true, summary: () => _count(file, place));
    case GuiFieldKind.cases:
      return partGroup(file, 'Cases', <String>[place], () => <Widget>[_cases(file, place, scope)], also: scope, startsOpen: true, summary: () => _count(file, place));
    case GuiFieldKind.icon:
      return partGroup(
        file,
        'Item',
        <String>[place],
        () => <Widget>[
          GuiItemRow(file, below(place, 'item'), names: scope.names),
          NumberRow(file, below(place, 'count'), label: 'Count', whole: true, min: 1, max: 99, standard: 1),
          GuiTextRow(file, below(place, 'name'), label: 'Name', names: scope.names, item: true),
          GuiLinesRow(file, below(place, 'lore'), label: 'Lore', names: scope.names),
          NumberRow(file, below(place, 'customModelValue'), label: 'Custom model', whole: true, placeholder: 'None'),
        ],
        also: scope,
        startsOpen: true,
        summary: () => iconWords(asMap(file.at(place))),
      );
    case GuiFieldKind.object:
      return partGroup(file, label, <String>[place], () => <Widget>[_Arguments(file, place, label: label)], summary: () => _count(file, place));
  }
}

String _count(FileContext file, String path) => switch (file.at(path)) {
      final JsonList list when list.isNotEmpty => '${list.length}',
      final JsonMap map when map.isNotEmpty => '${map.length}',
      _ => 'None',
    };

/// What the name of a field cannot say.
String? _tip(String type, GuiField field) => switch ((type, field.name)) {
      ('command', 'command') => 'Without the slash. It runs only when config.toml allows commands from this file.',
      ('inventory', 'args') => 'The chest GUI reads them as args.<name>.',
      ('setSession', 'var') => 'Expressions read it as session.<name>.',
      ('teleport', 'world') => 'Nothing more runs when the world is not loaded.',
      ('bossbar', 'id') => 'A new bar with the same name takes the place of the old one.',
      ('bossbar', 'progress') => 'From 0 to 1.',
      ('repeat', 'everyTicks') => '0 runs all of them at once.',
      ('repeat', 'while') => 'It ends once this is not true.',
      ('particle', 'particle') => 'Only the player sees them.',
      ('particle', 'at') => 'The place of the menu or hologram, or where the player stands.',
      ('call', 'action') => 'One of the named lists of this file.',
      ('switch', 'on') => 'The case with this value runs, or Otherwise when there is none.',
      ('cooldown', 'key') => 'Cooldowns with one name count together.',
      ('actionbar', 'ticks' || 'slots' || 'priority') || ('title' || 'bossbar', 'priority') => 'Only Gloss uses it.',
      (_, 'cooldownTicks') => 'Counts for each player.',
      (_, 'trigger') => 'The click that runs it.',
      _ => null,
    };

/// A field that names something: a file, a sound, a list of the file.
Widget _named(FileContext file, String path, JsonMap action, String type, GuiField field, GuiScope scope, String label, String? tip) {
  final String place = childPath(path, field.name);
  final String step = changeStep(label);
  final DocumentKind? kind = actionReference(type, field.name, file.kind);
  final String? mode = asString(action['mode']);
  Widget row(Widget Function(String id) control) => SettingRow(file, place, label: label, tip: tip, control: control);
  void set(String? next) => file.edit(place, next == null || next.isEmpty ? null : next, step: step);
  final String? value = file.at(place) == null ? null : '${file.at(place)}';
  Widget pick(List<String> names, String nothing) => row((String id) => PickField<String>(
        id: id,
        label: label,
        value: value,
        shown: value,
        nothing: nothing,
        picks: () => <Pick<String>>[for (final String name in names) Pick<String>(name, name)],
        typed: (String text) => text.trim().isEmpty ? null : text.trim(),
        onPicked: set,
        onCleared: field.required ? null : () => set(null),
      ));
  return switch ((type, field.name)) {
    ('call', 'action') => pick(scope.lists, 'No named lists yet'),
    ('navigate', 'list') => pick(scope.pages, 'No list components yet'),
    ('navigate', 'target') when mode == 'page' => row((String id) => GuideField(
          id: id,
          value: value ?? '',
          label: label,
          placeholder: 'next, prev or a number',
          suggestions: navigateTargetOptions(mode: mode, ids: const <String>[]),
          onChanged: (String next) => file.edit(place, next.isEmpty ? null : (int.tryParse(next) ?? next), step: step, coalesce: place),
        )),
    ('navigate', 'target') when kind != null && (mode == null || mode == 'push' || mode == 'replace') => FileRow(file, place, kind: kind, label: label, tip: tip),
    ('inventory', 'id') || ('animus:open-shop', 'shop') => FileRow(file, place, kind: kind!, label: label, tip: tip, required: true),
    ('sound', 'sound') => row((String id) => SoundPicker(id: id, value: value, label: label, required: true, onChanged: set)),
    ('effect', 'effect') => row((String id) => NamePicker(registry: RegistryKind.effect, id: id, value: value, label: label, required: true, onChanged: set)),
    ('particle', 'particle') => row((String id) => NamePicker(registry: RegistryKind.particle, id: id, value: value, label: label, required: true, onChanged: set)),
    ('teleport', 'world') => row((String id) => WorldPicker(id: id, value: value, label: label, onChanged: set)),
    _ => TextRow(file, place, label: label, tip: tip, code: true),
  };
}

/// One of a few values, and the one that counts while none is set.
class _ChoiceRow extends StatelessWidget implements SettingPlace {
  const _ChoiceRow(this.file, this.path, {required this.type, required this.field, required this.label, this.tip});

  final FileContext file;
  final String path, type, label;
  final GuiField field;
  final String? tip;

  @override
  Iterable<String> get places => <String>[path];

  static const String _unset = '';

  /// A hologram opens nothing, and a chest window stands nowhere.
  bool _refused(String value) => switch ((file.kind, type, field.name)) {
        (DocumentKind.hologram, 'navigate', 'mode') => value != 'page',
        (DocumentKind.inventory, 'particle', 'at') => value == 'location',
        _ => false,
      };

  @override
  Widget build(BuildContext context) {
    final String value = asString(file.at(path)) ?? _unset;
    final String unset = unsetChoice(type, field.name);
    // A value that is written out reads like the default it repeats.
    final List<String> choices = <String>[
      for (final String each in field.choices)
        if (each == value || !_refused(each) && (field.required || choiceLabel(type, field.name, each) != unset)) each,
    ];
    return SettingRow(
      file,
      path,
      label: label,
      tip: tip,
      control: (String id) => ChoiceField<String>(
        id: id,
        label: label,
        value: value,
        beside: false,
        options: <Pick<String>>[
          if (!field.required) Pick<String>(_unset, unset),
          for (final String each in choices) Pick<String>(each, choiceLabel(type, field.name, each)),
          if (value != _unset && !field.choices.contains(value)) Pick<String>(value, '$value (unknown)'),
        ],
        onChanged: (String next) => file.edit(path, next == _unset ? null : next, step: changeStep(label)),
      ),
    );
  }
}

/// Any of a few places, as buttons that are on or off.
class _PlacesRow extends StatelessWidget implements SettingPlace {
  const _PlacesRow(this.file, this.path, {required this.choices, required this.label, this.tip});

  final FileContext file;
  final String path, label;
  final List<String> choices;
  final String? tip;

  @override
  Iterable<String> get places => <String>[path];

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, columnGap: Length.px(12), rowGap: Length.px(4));

  @override
  Widget build(BuildContext context) {
    final List<Object?> chosen = asList(file.at(path));
    return SettingRow(
      file,
      path,
      label: label,
      tip: tip,
      named: false,
      control: (String id) => StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        for (final String choice in choices)
          Checkbox(
            value: chosen.contains(choice),
            label: humanizeKey(choice),
            size: ComponentSize.sm,
            onChanged: (bool on) {
              final List<Object?> next = <Object?>[for (final String each in choices) if (each == choice ? on : chosen.contains(each)) each];
              file.edit(path, next.isEmpty ? null : next, step: changeStep(label));
            },
          ),
      ]),
    );
  }
}

/// What a chest GUI is opened with.
class _Arguments extends StatelessWidget implements SettingPlace {
  const _Arguments(this.file, this.path, {required this.label});

  final FileContext file;
  final String path, label;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) => SettingPart(
        places: places,
        inset: true,
        child: StyledBox(children: <Widget>[
          KeyValueRows(file, path, label: label, addLabel: 'Add argument', noun: 'argument', nothing: 'No arguments yet', profileOf: (String _) => FieldProfile.guiText),
          for (final String name in asMap(file.at(path)).keys)
            if (argumentNameProblem(name) case final String problem) FaultLine('$name: $problem'),
        ]),
      );
}

/// Lists of actions that start together.
Widget _branches(FileContext file, String path, GuiScope scope) => OrderedRows(
      file,
      path,
      label: 'Branches',
      noun: 'branch',
      min: 1,
      also: scope,
      blank: () => const <Object?>[],
      removed: (Object? value) => asList(value).isEmpty ? null : 'Removed a branch',
      item: (int index, Object? value) => OrderedItem(
        'Branch ${index + 1}',
        body: () => ActionRows.scoped(file, indexPath(path, index), scope, label: 'Branch ${index + 1}'),
      ),
    );

/// Lists of actions by the value that runs them.
Widget _cases(FileContext file, String path, GuiScope scope) => NamedRows(
      file,
      path,
      label: 'Cases',
      noun: 'case',
      nameLabel: 'When it is',
      valued: true,
      keeps: true,
      also: scope,
      refuses: (String to) => to.isEmpty ? 'Needs a value' : null,
      blank: (JsonMap now) {
        int next = now.length + 1;
        while (now.containsKey('case$next')) {
          next++;
        }
        return ('case$next', <Object?>[]);
      },
      removed: (String name, Object? value) => asList(value).isEmpty ? null : 'Removed the case $name',
      item: (String name, Object? value) => OrderedItem(name, body: () => ActionRows.scoped(file, childPath(path, name), scope, label: name)),
    );
