import 'dart:math' as math;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/schema_fields.dart';
import '../../logic/inspect/typed_values.dart';
import '../../logic/offline/document_fixes.dart' show parseJsonPath;
import '../../logic/suggest/field_profile.dart';
import '../../logic/words.dart' show inSentence;
import '../../model/animus_document.dart';
import '../text/guide_field.dart';
import 'json_field.dart';
import 'number_field.dart';
import 'on_off.dart';
import 'ordered_rows.dart' show PageTurner, rowsPerPage;
import 'schema_form.dart';
import 'setting_row.dart';

/// Lists and objects deeper than this are edited as JSON.
const int nestedValues = 4;

/// What a text completes, by the key it stands under.
typedef ProfileOf = FieldProfile Function(String key);

FieldProfile _spoken(String key) => FieldProfile.richText;

/// Writes [value] at [path] of a value without a schema, where null is a
/// value of its own and no removal.
void writeValue(FileContext file, String path, Object? value, {required String step, String? coalesce}) {
  if (value != null) {
    file.edit(path, value, step: step, coalesce: coalesce);
    return;
  }
  final List<JsonStep> steps = parseJsonPath(path)!;
  final String parent = formatPath(steps.sublist(0, steps.length - 1));
  final Object? holder = file.latest.at(parent);
  file.edit(parent, holder is List<Object?> ? (<Object?>[...holder]..[steps.last as int] = null) : putEntry(asMap(holder), steps.last as String, null), step: step);
}

/// Entries of an object whose keys the file is free to choose: a key and its
/// value a row, with the kind of the value where no schema says it.
class KeyValueRows extends StatelessWidget implements SettingPlace {
  const KeyValueRows(this.file, this.path, {required this.label, this.keys, this.view, this.values, this.profileOf = _spoken, this.addLabel = 'Add field', this.noun = 'field', this.depth = 0, this.nothing, this.blank = '', this.keeps = true, super.key});

  final FileContext file;
  final String path;
  final String label;

  /// Only these keys show, for the part of an object that a form does not
  /// know. Null shows all of them.
  final Set<String>? keys;

  /// The schema of the values, when all of them share one.
  final SchemaView? view;
  final Map<String, Object?>? values;
  final ProfileOf profileOf;
  final String addLabel, noun;
  final int depth;
  final String? nothing;

  /// The value of a new entry.
  final Object? blank;

  /// Leaves an empty object in the file after the last entry went.
  final bool keeps;

  @override
  Iterable<String> get places => keys == null ? <String>[path] : <String>[for (final String key in keys!) childPath(path, key)];

  String get _full => file.full(path);
  String get _json => 'json-$_full';

  JsonMap get _now => asMap(file.latest.at(path));

  @override
  Widget build(BuildContext context) {
    final JsonMap value = asMap(file.at(path));
    final List<String> shown = <String>[for (final String key in value.keys) if (keys?.contains(key) ?? true) key];
    return Watch<(bool, int)>(
      read: (Editor editor) {
        final String? wanted = file.wanted;
        final int at = wanted == null ? -1 : shown.indexWhere((String key) => file.wantsAny(<String>[childPath(path, key)]));
        if (at >= 0) file.state.pages[_full] = at ~/ rowsPerPage;
        return (file.state.open[_json] ?? false, math.min(file.state.pages[_full] ?? 0, math.max(0, (shown.length - 1) ~/ rowsPerPage)));
      },
      also: (file.key, JsonPart(value), file.problemsAt(path).length, file.advanced, file.found, keys?.join(' ')),
      builder: (BuildContext context, Editor editor, (bool, int) now) => _rows(editor, value, shown, asJson: now.$1, page: now.$2),
    );
  }

  Widget _rows(Editor editor, JsonMap value, List<String> shown, {required bool asJson, required int page}) {
    final int start = page * rowsPerPage, end = math.min(shown.length, start + rowsPerPage);
    return StyledBox(
      semantics: BoxSemantics(role: BoxRole.group, label: label),
      styles: const <BoxStyle>[_column],
      children: <Widget>[
        if (asJson)
          JsonField(
            value: <String, Object?>{for (final String key in shown) key: value[key]},
            label: '$label as JSON',
            accepts: (Object? next) => next is Map<String, Object?> ? null : 'It needs braces with fields in them',
            onChanged: (Object? next) => file.edit(path, keys == null ? next : withUnknownEntries(_now, _known, next! as JsonMap), step: changeStep(label), coalesce: path),
          )
        else ...<Widget>[
          if (shown.isEmpty && nothing != null) MutedLine(nothing!),
          for (int at = start; at < end; at++)
            _Entry(
              this,
              name: shown[at],
              key: ValueKey<String>('entry $at'),
            ),
          if (shown.length > rowsPerPage)
            PageTurner(start: start, end: end, count: shown.length, what: inSentence(label), onTurn: (int by) => editor.view.change(() => file.state.pages[_full] = page + by)),
        ],
        StyledBox(styles: const <BoxStyle>[
          _acts
        ], children: <Widget>[
          if (!asJson)
            Button(label: depth == 0 ? addLabel : 'Add to $label', semanticLabel: '$addLabel to $label', icon: ArcaneIcon.plus(size: IconSize.sm), variant: ButtonVariant.outline, size: ButtonSize.sm, onPressed: () => _add(shown.length)),
          // Only the outermost level offers it, or a deep value would end in
          // rows of the same two buttons.
          if (depth == 0) Button.ghost(label: asJson ? 'Edit as fields' : 'Edit as JSON', size: ButtonSize.sm, onPressed: () => editor.view.change(() => file.state.open[_json] = !asJson)),
        ]),
      ],
    );
  }

  /// The keys of the object that this part leaves alone.
  Set<String> get _known => <String>{for (final String key in _now.keys) if (!(keys?.contains(key) ?? true)) key};

  void _add(int count) {
    final JsonMap now = _now;
    final String key = freshKey(now);
    file.state.pages[_full] = count ~/ rowsPerPage;
    file.expect(childPath(path, key));
    file.edit(path, putEntry(now, key, deepCopy(blank)), step: 'add $noun');
  }

  void _remove(String key) {
    final JsonMap next = removeEntry(_now, key);
    file.edit(path, next.isEmpty && !keeps ? null : next, step: 'remove $noun');
  }

  static const BoxStyle _column = BoxStyle(container: _container, display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(6), minWidth: Length.zero);
  static const BoxStyle _acts = BoxStyle(display: BoxDisplay.flex, wrap: true, columnGap: Length.px(6), rowGap: Length.px(6));
}

/// Words in the place of a list that has nothing in it.
class MutedLine extends StatelessWidget {
  const MutedLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => StyledBox.text(text, styles: <BoxStyle>[BoxStyle(color: WorkColors.of(context).muted)]);
}

const String _container = 'key-values';

/// Too narrow for a key and its value side by side.
const BoxWhen _tight = BoxWhen.boxAtMost(Length.px(400), container: _container);
const BoxStyle _entry = BoxStyle(on: <BoxOn>[BoxOn(_tight, BoxStyle(padding: Insets.only(bottom: Length.px(6))))]);
const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.start, columnGap: Length.px(6), rowGap: Length.px(4), minWidth: Length.zero, on: <BoxOn>[BoxOn(_tight, BoxStyle(wrap: true))]);
const BoxStyle _name = BoxStyle(grow: 2, shrink: 1, basis: Length.px(80), minWidth: Length.zero, on: <BoxOn>[BoxOn(_tight, BoxStyle(basis: Length.full))]);
const BoxStyle _value = BoxStyle(grow: 3, shrink: 1, basis: Length.px(120), minWidth: Length.zero);

/// One width for every kind, so names and values stand below each other.
const BoxStyle _kind = BoxStyle(display: BoxDisplay.flex, justify: BoxAlign.end, width: Length.px(80), shrink: 0);
const BoxStyle _under = BoxStyle(padding: Insets.only(left: Length.px(16), top: Length.px(6)), minWidth: Length.zero);

class _Entry extends StatelessWidget {
  const _Entry(this.rows, {required this.name, super.key});

  final KeyValueRows rows;
  final String name;

  @override
  Widget build(BuildContext context) {
    final FileContext file = rows.file;
    final String path = childPath(rows.path, name);
    final bool typed = rows.view == null || (rows.values?.isEmpty ?? true);
    final List<Diagnostic> problems = file.problemsAt(path);
    final Object? value = file.at(path);
    final Widget? nested = typed ? typedBlock(file, path, name, depth: rows.depth, profileOf: rows.profileOf) : null;
    // Nothing reads it for a value without a schema.
    final SchemaView view = rows.view ?? SchemaView(const <String, Object?>{});
    final FieldSpec? field = typed ? null : view.field(name, rows.values);
    final bool below = field != null && isWide(field, value, view);
    return StyledBox(
      id: fieldIdOf(file, path),
      styles: const <BoxStyle>[_entry],
      onFocus: (bool inside) {
        if (!inside) leaveField(file);
      },
      children: <Widget>[
        StyledBox(styles: const <BoxStyle>[
          _line
        ], children: <Widget>[
          StyledBox(styles: const <BoxStyle>[
            _name
          ], children: <Widget>[
            _KeyName(
              name: name,
              label: '${rows.label}, name of $name',
              problemOf: (String to) => renameProblem(rows._now, name, to),
              onRename: (String to) => file.edit(rows.path, renameKey(rows._now, name, to), step: 'rename ${rows.noun}'),
            ),
          ]),
          StyledBox(styles: const <BoxStyle>[
            _value
          ], children: <Widget>[
            if (typed)
              TypedControl(file, path, label: name, profileOf: rows.profileOf)
            else if (!below)
              SchemaControl(file, path, field: field!, view: view, label: name),
          ]),
          if (typed) StyledBox(styles: const <BoxStyle>[_kind], children: <Widget>[KindMenu(file, path, label: name)]),
          IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Remove $name', size: ButtonSize.iconSm, onPressed: () => rows._remove(name)),
        ]),
        if (nested != null) StyledBox(styles: const <BoxStyle>[_under], children: <Widget>[nested]),
        if (below) StyledBox(styles: const <BoxStyle>[_under], children: <Widget>[SchemaControl(file, path, field: field, view: view, label: name, depth: rows.depth + 1)]),
        // Below a schema the parts say their own problems.
        if (!below || nested == null)
          for (final Diagnostic problem in problems.take(1)) FaultLine(rowProblemWords(file, path, problem), tone: problem.severity == DiagnosticSeverity.error ? WorkTone.problem : WorkTone.warning),
      ],
    );
  }
}

/// The control for a value without a schema. A list or an object says how
/// much it holds, and [typedBlock] stands under it.
class TypedControl extends StatelessWidget {
  const TypedControl(this.file, this.path, {required this.label, this.id, this.profileOf = _spoken, super.key});

  final FileContext file;
  final String path;
  final String label;
  final String? id;
  final ProfileOf profileOf;

  @override
  Widget build(BuildContext context) {
    final Object? value = file.at(path);
    final String step = changeStep(label);
    return switch (value) {
      final String text => GuideField(id: id, value: text, label: label, profile: profileOf(label), onChanged: (String next) => file.edit(path, next, step: step, coalesce: path)),
      final num number => NumberField(id: id, value: number.toDouble(), label: label, required: true, onChanged: (double? next) => file.edit(path, jsonNumber(next ?? 0), step: step, coalesce: path)),
      final bool on => OnOff(id: id, value: on, label: label, onChanged: (bool next) => file.edit(path, next, step: step)),
      final List<Object?> list => _amount(list.isEmpty ? 'No items' : (list.length == 1 ? '1 item' : '${list.length} items')),
      final Map<String, Object?> map => _amount(map.isEmpty ? 'No fields' : (map.length == 1 ? '1 field' : '${map.length} fields')),
      _ => _amount('Empty'),
    };
  }

  /// As high as the fields of the rows around it.
  static Widget _amount(String words) => StyledBox(styles: const <BoxStyle>[_high], children: <Widget>[MutedLine(words)]);

  static const BoxStyle _high = BoxStyle(padding: Insets.symmetric(vertical: Length.px(4)));
}

/// The items of a list or the fields of an object at [path], or null for a
/// value that [TypedControl] shows in full.
Widget? typedBlock(FileContext file, String path, String label, {int depth = 0, ProfileOf profileOf = _spoken}) {
  final Object? value = file.at(path);
  if (value is! List<Object?> && value is! Map<String, Object?>) return null;
  if (depth >= nestedValues) return JsonField(value: value, label: label, onChanged: (Object? next) => writeValue(file, path, next, step: changeStep(label), coalesce: path));
  if (value is Map<String, Object?>) return KeyValueRows(file, path, label: label, depth: depth + 1, profileOf: profileOf);
  final FieldProfile profile = profileOf(label);
  return OrderedValues(file, path, label: label, depth: depth + 1, profileOf: (String _) => profile);
}

/// What kind of value stands at [path], as a menu that turns it into another
/// one and keeps what carries over.
class KindMenu extends StatelessWidget {
  const KindMenu(this.file, this.path, {required this.label, super.key});

  final FileContext file;
  final String path;
  final String label;

  @override
  Widget build(BuildContext context) {
    final TypedKind kind = typedKindOf(file.at(path));
    return ArcaneDropdownMenu(
      alignment: DropdownAlignment.right,
      menuLabel: 'Kind of $label',
      trigger: Button.ghost(label: kind.label, semanticLabel: 'Kind of $label, ${kind.label}', size: ButtonSize.sm),
      items: <ArcaneMenuItem>[
        for (final TypedKind each in TypedKind.values)
          MenuItemRadio(
            label: each.label,
            group: 'kind',
            value: each.name,
            selected: each == kind,
            onChanged: (String next) => writeValue(file, path, convertTyped(file.latest.at(path), TypedKind.parse(next) ?? kind), step: changeStep(label)),
          ),
      ],
    );
  }
}

/// A key that is renamed with Enter or by leaving the field. Escape takes the
/// old one back.
class _KeyName extends StatefulWidget {
  const _KeyName({required this.name, required this.label, required this.problemOf, required this.onRename});

  final String name, label;
  final String? Function(String to) problemOf;
  final ValueChanged<String> onRename;

  @override
  State<_KeyName> createState() => _KeyNameState();
}

class _KeyNameState extends State<_KeyName> {
  String? _typed, _fault;

  void _commit() {
    final String? typed = _typed;
    if (typed == null) return;
    final String to = typed.trim();
    final String? fault = widget.problemOf(to);
    setState(() {
      _fault = fault;
      if (fault == null) _typed = null;
    });
    if (fault == null && to != widget.name) widget.onRename(to);
  }

  bool _key(KeyPress press) {
    if (press.key != BoxKey.escape || _typed == null) return false;
    setState(() => _typed = _fault = null);
    return true;
  }

  @override
  Widget build(BuildContext context) => StyledBox(children: <Widget>[
        WorkText(
          value: _typed ?? widget.name,
          label: widget.label,
          code: true,
          semantics: refusedText(_fault != null),
          onChanged: (String text) => setState(() {
            _typed = text;
            _fault = null;
          }),
          onSubmitted: (String _) => _commit(),
          onFocus: (bool inside) {
            if (!inside) _commit();
          },
          onKey: _key,
        ),
        if (_fault case final String fault) FaultLine(fault),
      ]);
}
