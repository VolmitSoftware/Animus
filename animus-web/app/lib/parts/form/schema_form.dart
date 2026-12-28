import 'dart:convert';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/named_ids.dart';
import '../../logic/inspect/schema_fields.dart';
import '../../logic/inspect/typed_values.dart';
import '../../logic/minecraft_ids.dart';
import '../../mc/npc/npc_objects.dart' show mcPaintings;
import '../../logic/plural.dart';
import '../../logic/suggest/field_profile.dart';
import '../../logic/words.dart';
import '../items/item_picker.dart';
import '../pick/name_picker.dart';
import '../pick/pick_field.dart';
import '../text/guide_field.dart';
import 'choice_field.dart';
import 'number_field.dart';
import 'on_off.dart';
import 'ordered_rows.dart';
import 'setting_group.dart';
import 'setting_row.dart';
import 'value_rows.dart';

/// What a text field of a schema completes, by its place in the file.
typedef SchemaProfile = FieldProfile Function(String path, FieldSpec field);

FieldProfile _plain(String path, FieldSpec field) => FieldProfile.none;

/// The names of fields whose key says too little.
const Map<String, String> _labels = <String, String>{'yaw': 'Facing', 'pitch': 'Head tilt'};

// The pitch of a sound is no angle, and its least is above 0.
String fieldLabel(FieldSpec field) => (_turns(field) ? _labels[field.key] : null) ?? amountName(field.key);

bool _turns(FieldSpec field) => (field.minimum ?? 0) <= 0 && _labels.containsKey(field.key);

String? _unitOf(FieldSpec field) => _turns(field) ? '°' : (const <String>{'radius', 'distance'}.contains(field.key) ? 'blocks' : keyUnit(field.key));

/// What the tip of a schema field says. Simple hears nothing about ids.
String? fieldTip(FieldSpec field, {required bool advanced}) {
  if (advanced) return field.help.isEmpty ? null : field.help;
  final String words = withoutIdSentences(bodiesInWords(field.description ?? ''));
  final String text = <String>[if (words.isNotEmpty) words, if (field.boundsHint case final String hint) '$hint.'].join(' ');
  return text.isEmpty ? null : text;
}

/// Whether the control of [field] takes the whole width under its name.
bool isWide(FieldSpec field, Object? value, SchemaView view) => switch (field.kind) {
      FieldKind.object => value is JsonMap || value == null,
      FieldKind.array => value is List<Object?> || value == null,
      FieldKind.any => value is JsonMap || value is List<Object?>,
      _ => false,
    };

/// Every field of the object at [path] that its schema has: one row a value,
/// a group for an object in it, and the fields that the schema does not know
/// at the end.
class SchemaForm extends StatelessWidget implements SettingPlace {
  const SchemaForm(this.file, this.path, {required this.view, required this.node, this.skip = const <String>{}, this.only, this.otherLabel = 'Other fields', this.profileOf = _plain, this.depth = 0, super.key});

  final FileContext file;
  final String path;
  final SchemaView view;

  /// The schema of the object.
  final Object? node;

  /// Keys that another part of the form shows, or the only ones that this
  /// one shows.
  final Set<String> skip;
  final Set<String>? only;

  /// Stands over the fields that the schema does not know.
  final String otherLabel;
  final SchemaProfile profileOf;
  final int depth;

  @override
  Iterable<String> get places => only == null ? <String>[path] : <String>[for (final String key in only!) childPath(path, key)];

  @override
  Widget build(BuildContext context) => WorkProperties(depth: depth, children: rows(file, path, view: view, node: node, skip: skip, only: only, otherLabel: otherLabel, profileOf: profileOf, depth: depth));

  /// The rows alone, for a [SettingGroup] that has others around them.
  static List<Widget> rows(
    FileContext file,
    String path, {
    required SchemaView view,
    required Object? node,
    Set<String> skip = const <String>{},
    Set<String>? only,
    String otherLabel = 'Other fields',
    SchemaProfile profileOf = _plain,
    int depth = 0,
  }) {
    final JsonMap value = asMap(file.at(path));
    final List<FieldSpec> fields = view.fields(node, value);
    final Set<String> known = <String>{for (final FieldSpec field in fields) field.key, ...skip};
    // Simple keeps the text of components and what an import wrote, unseen.
    if (!file.advanced) known.addAll(simpleHiddenKeys(file.full(path), <String>{for (final FieldSpec field in fields) field.key}));
    final Set<String> hidden = <String>{...skip, if (!file.advanced) ...simpleHiddenKeys(file.full(path), <String>{for (final FieldSpec field in fields) field.key})};
    final Set<String> other = only != null ? const <String>{} : <String>{for (final String key in value.keys) if (!known.contains(key)) key};
    return <Widget>[
      for (final FieldSpec field in fields)
        if (!hidden.contains(field.key) && (only?.contains(field.key) ?? true)) row(file, childPath(path, field.key), field: field, view: view, profileOf: profileOf, depth: depth),
      if (other.isNotEmpty)
        SettingGroup(
          file,
          id: 'other ${file.full(path)}',
          label: otherLabel,
          depth: depth,
          paths: <String>[for (final String key in other) childPath(path, key)],
          summary: () => countOf(other.length, 'value'),
          rows: () => <Widget>[
            SettingPart(places: <String>[for (final String key in other) childPath(path, key)], inset: true, child: KeyValueRows(file, path, label: otherLabel, keys: other, addLabel: 'Add field')),
          ],
        ),
    ];
  }

  /// The row of one field, or its group.
  static Widget row(FileContext file, String path, {required FieldSpec field, required SchemaView view, String? label, SchemaProfile profileOf = _plain, int depth = 0}) {
    final Object? value = file.at(path);
    final String name = label ?? file.entry(path)?.label ?? fieldLabel(field);
    if (field.kind == FieldKind.object && (value is JsonMap || value == null) && view.fields(field.schema, value).isNotEmpty) {
      return SettingGroup(
        file,
        id: file.full(path),
        label: name,
        depth: depth,
        paths: <String>[path],
        summary: () => value == null ? 'Not set' : 'Set ${asMap(value).length}',
        rows: () => <Widget>[
          for (final Widget each in rows(file, path, view: view, node: field.schema, profileOf: profileOf, depth: depth + 1)) each,
        ],
      );
    }
    final bool wide = isWide(field, value, view);
    final String? check = file.problemsAt(path, own: wide).isEmpty ? field.check(value) : null;
    return SettingRow(
      file,
      path,
      label: name,
      tip: file.entry(path)?.tip ?? fieldTip(field, advanced: file.advanced),
      warning: check,
      own: wide,
      wide: wide,
      // A value of an open kind has no field until it has a kind.
      named: !wide && (value != null || !_loose(field, value)),
      tools: <Widget>[if (_loose(field, value)) KindMenu(file, path, label: name)],
      control: (String id) => SchemaControl(file, path, id: id, field: field, view: view, label: name, profileOf: profileOf, depth: depth),
    );
  }

  /// A value whose kind the schema leaves open, or that has the wrong one.
  static bool _loose(FieldSpec field, Object? value) => switch (field.kind) {
        FieldKind.any => true,
        FieldKind.boolean => value != null && value is! bool,
        FieldKind.integer || FieldKind.number => value != null && value is! num,
        FieldKind.string => value != null && value is! String,
        FieldKind.object => value != null && value is! JsonMap,
        FieldKind.array => value != null && value is! List<Object?>,
        FieldKind.choice => false,
      };
}

/// The control for one field of a schema, without its name.
class SchemaControl extends StatelessWidget {
  const SchemaControl(this.file, this.path, {required this.field, required this.view, required this.label, this.id, this.profileOf = _plain, this.suggestions = const <FieldOption>[], this.depth = 0, super.key});

  final FileContext file;
  final String path;
  final FieldSpec field;
  final SchemaView view;
  final String label;
  final String? id;
  final SchemaProfile profileOf;

  /// Texts to offer besides those of the schema.
  final List<FieldOption> suggestions;
  final int depth;

  String get _step => changeStep(label);

  void _put(Object? next, {bool typing = false}) => file.edit(path, next, step: _step, coalesce: typing ? path : null);
  void _text(String next) => _put(next.isEmpty && !field.required ? null : next, typing: true);

  /// What counts while the text is empty.
  String? get _placeholder => switch (field.schema['default']) { final String standard when standard.isNotEmpty => standard, _ => field.required ? null : 'Not set' };

  @override
  Widget build(BuildContext context) {
    final Object? value = file.at(path);
    switch (field.kind) {
      case FieldKind.choice:
        return _choice(context, value);
      case FieldKind.boolean when value is bool || value == null:
        if (field.required) return OnOff(id: id, value: value == true, label: label, onChanged: _put);
        // One that may be left out has three states, so it is no switch.
        final Object? standard = field.schema['default'];
        return OnOffOrLeft(id: id, label: label, value: value as bool?, standard: standard is bool ? standard : null, onChanged: _put);
      case FieldKind.integer || FieldKind.number when value is num || value == null:
        return NumberField(
          id: id,
          label: label,
          value: (value as num?)?.toDouble(),
          whole: field.kind == FieldKind.integer,
          min: field.exclusiveMinimum ? null : field.minimum?.toDouble(),
          max: field.exclusiveMaximum ? null : field.maximum?.toDouble(),
          step: field.kind == FieldKind.integer ? 1 : 0.1,
          unit: _unitOf(field),
          required: field.required,
          placeholder: field.schema['default'] is num ? WorkNumber.write((field.schema['default']! as num).toDouble()) : 'Not set',
          onChanged: (double? next) => _put(next == null ? null : jsonNumber(next), typing: true),
        );
      case FieldKind.string when value is String || value == null:
        return _string(value as String? ?? '');
      case FieldKind.object when value is JsonMap || value == null:
        if (view.fields(field.schema, value).isNotEmpty) return SchemaForm(file, path, view: view, node: field.schema, profileOf: profileOf, depth: depth);
        final JsonMap? values = view.additional(field.schema, value, '');
        return KeyValueRows(file, path, label: label, view: view, values: values, blank: values == null ? '' : blankValue(view.field('', values)), nothing: 'None');
      case FieldKind.array when value is List<Object?> || value == null:
        final JsonMap items = view.resolve(field.schema['items']);
        if (items['type'] == 'string' && !items.containsKey('enum') && asList(value).every((Object? item) => item is String)) {
          return LinesField(id: id, label: label, lines: <String>[for (final Object? line in asList(value)) line! as String], onChanged: (List<String> next) => _put(next.isEmpty && !field.required ? null : next, typing: true));
        }
        if (items.isNotEmpty) return _SchemaList(this, view.field('${field.key} item', items));
      case _:
        break;
    }
    return typedBlock(file, path, label, depth: depth) ?? TypedControl(file, path, id: id, label: label);
  }

  Widget _choice(BuildContext context, Object? value) {
    final List<FieldOption> options = field.options;
    // Only one value, and it can be left out: there or not.
    if (options.length == 1 && !field.required && (value == null || value == options.first.value)) {
      return OnOff(id: id, value: value != null, label: label, onChanged: (bool on) => _put(on ? options.first.value : null));
    }
    if (options.length == 1 && (value == null || value == options.first.value)) return StyledBox.text(jsonEncode(options.first.value), styles: <BoxStyle>[BoxStyle(color: WorkColors.of(context).muted)]);
    if (field.openChoice && options.every((FieldOption option) => option.value is String)) {
      return GuideField(id: id, label: label, value: value is String ? value : '', profile: profileOf(file.full(path), field), suggestions: <FieldOption>[...options, ...suggestions], placeholder: _placeholder, onChanged: _text);
    }
    return ChoiceField<Object>(
      id: id,
      label: label,
      beside: false,
      value: value ?? (field.required ? null : _unset),
      placeholder: 'Choose',
      options: <Pick<Object>>[
        if (!field.required) const Pick<Object>.unset(_unset),
        for (final FieldOption option in options) Pick<Object>(option.value, option.value is String ? choiceName(field.key, option.label) : option.label, words: <String>[option.label, ?option.description]),
      ],
      onChanged: (Object next) => _put(next == _unset ? null : next),
    );
  }

  /// Stands for a choice that is left out: no choice of a schema is a type.
  static const Object _unset = _Unset.unset;

  Widget _string(String value) {
    final NamedId? named = file.advanced ? null : namedIdOf(file.full(path), field.key, field.schema);
    switch (named) {
      case NamedId.item:
        return ItemPicker(id: id, value: value, label: label, required: field.required, onChanged: _text);
      case NamedId.block:
        // The state of the block stays until another block is picked.
        return ItemPicker(id: id, blocks: true, value: blockOfState(value), label: label, required: field.required, onChanged: (String next) => _text(next.isNotEmpty && blockOfState(next) == blockOfState(value) ? value : next));
      case NamedId.painting:
        final String painting = value.isEmpty ? value : withNamespace(value);
        return PickField<String>(
          id: id,
          label: label,
          value: painting,
          shown: painting.isEmpty ? null : paintingName(painting),
          placeholder: 'Not set',
          picks: () => <Pick<String>>[for (final String key in mcPaintings.keys) Pick<String>('minecraft:$key', paintingName('minecraft:$key'), words: <String>[key])],
          onPicked: _text,
          onCleared: field.required ? null : () => _text(''),
        );
      case null:
        break;
    }
    final FieldProfile profile = profileOf(file.full(path), field);
    if (ValuePicker.refsOf(profile) case final List<ValueRef> refs) return ValuePicker(id: id, refs: refs, value: value, label: label, required: field.required, onChanged: (String? next) => _text(next ?? ''));
    return GuideField(id: id, label: label, value: value, profile: profile, suggestions: suggestions, placeholder: _placeholder, onChanged: _text);
  }
}

enum _Unset { unset }

/// What a new item or entry of [field] starts with.
Object? blankValue(FieldSpec field) => switch (field.kind) {
      FieldKind.choice => field.options.firstOrNull?.value ?? '',
      FieldKind.string => '',
      FieldKind.integer || FieldKind.number => field.minimum ?? 0,
      FieldKind.boolean => false,
      FieldKind.object => <String, Object?>{
          for (final MapEntry<String, Object?> entry in asMap(field.schema['properties']).entries)
            if (asList(field.schema['required']).contains(entry.key) && entry.value is JsonMap && (entry.value! as JsonMap).containsKey('const')) entry.key: (entry.value! as JsonMap)['const'],
        },
      FieldKind.array => <Object?>[],
      FieldKind.any => '',
    };

/// Texts of a list, one a line.
class LinesField extends StatefulWidget {
  const LinesField({required this.lines, required this.onChanged, required this.label, this.id, this.placeholder, this.code = false, this.disabled = false, super.key});

  final List<String> lines;
  final ValueChanged<List<String>> onChanged;
  final String label;
  final String? id, placeholder;
  final bool code, disabled;

  @override
  State<LinesField> createState() => _LinesFieldState();
}

class _LinesFieldState extends State<LinesField> {
  /// The text with the empty lines at its end that the file does not keep.
  String? _typed;

  static List<String> _split(String text) {
    final List<String> lines = text.split('\n');
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    return lines;
  }

  @override
  Widget build(BuildContext context) {
    final String stored = widget.lines.join('\n');
    final String? typed = _typed;
    return WorkText(
      id: widget.id,
      label: widget.label,
      placeholder: widget.placeholder,
      code: widget.code,
      disabled: widget.disabled,
      maxLines: 8,
      value: typed != null && _split(typed).join('\n') == stored ? typed : stored,
      onChanged: (String text) {
        // A build before the file has the lines would bring the old ones back.
        _typed = text;
        widget.onChanged(_split(text));
      },
      onFocus: (bool inside) {
        if (!inside && _typed != null) setState(() => _typed = null);
      },
    );
  }
}

/// A list whose items share a schema.
class _SchemaList extends StatelessWidget {
  const _SchemaList(this.of, this.items);

  final SchemaControl of;
  final FieldSpec items;

  @override
  Widget build(BuildContext context) {
    final FileContext file = of.file;
    final String noun = _one(of.label);
    return OrderedRows(
      file,
      of.path,
      label: of.label,
      noun: noun,
      inRow: true,
      min: of.field.required ? 1 : 0,
      also: of.depth,
      blank: () => blankValue(items),
      item: (int index, Object? value) {
        final String path = indexPath(of.path, index);
        final FieldSpec field = of.view.field(items.key, items.schema);
        final String name = '${capital(noun)} ${index + 1}';
        if (!isWide(field, value, of.view)) {
          return OrderedItem(name, content: SchemaControl(file, path, field: field, view: of.view, label: name, profileOf: of.profileOf));
        }
        return OrderedItem(
          itemName(value) ?? name,
          body: () => SchemaControl(file, path, field: field, view: of.view, label: name, profileOf: of.profileOf, depth: of.depth + 1),
        );
      },
    );
  }

  static String _one(String label) => inSentence(singular(label) ?? label);
}

/// What an object calls itself, or null.
String? itemName(Object? value) {
  final JsonMap map = asMap(value);
  for (final String key in const <String>['name', 'title', 'label', 'id', 'type']) {
    if (map[key] case final String text when text.trim().isNotEmpty) return key == 'id' || key == 'type' ? idName(text) : text;
  }
  return null;
}

/// The items of a list without a schema, each with its own kind. The row or
/// the item around it is the place of [path].
class OrderedValues extends StatelessWidget {
  const OrderedValues(this.file, this.path, {required this.label, this.depth = 0, this.profileOf, super.key});

  final FileContext file;
  final String path;
  final String label;
  final int depth;
  final ProfileOf? profileOf;

  // What an item holds begins under its name.
  static const BoxStyle _inner = BoxStyle(padding: Insets.only(left: Length.px(38), bottom: Length.px(WorkSize.gap)), minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => OrderedRows(
        file,
        path,
        label: label,
        noun: 'item',
        inRow: true,
        also: depth,
        blank: () {
          final List<Object?> now = asList(file.latest.at(path));
          return convertTyped(null, now.isEmpty ? TypedKind.text : typedKindOf(now.last)) ?? '';
        },
        item: (int index, Object? value) {
          final String place = indexPath(path, index);
          final String name = 'Item ${index + 1}';
          final ProfileOf profile = profileOf ?? (String _) => FieldProfile.richText;
          final bool nests = value is JsonMap || value is List<Object?>;
          return OrderedItem(
            name,
            content: nests ? null : TypedControl(file, place, label: name, profileOf: profile),
            marks: <Widget>[KindMenu(file, place, label: name)],
            body: nests ? () => StyledBox(styles: const <BoxStyle>[_inner], children: <Widget>[typedBlock(file, place, name, depth: depth, profileOf: profile)!]) : null,
          );
        },
      );
}
