import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/diagnostic_text.dart' show rowSentence;
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_edit.dart';
import '../../logic/inspect/behavior_steps.dart';
import '../../logic/inspect/behavior_summary.dart';
import '../../logic/inspect/schema_fields.dart' show FieldSpec;
import '../../model/animus_document.dart';
import '../../parts/form/fault_count.dart';
import '../../parts/form/json_field.dart' show FaultLine;
import '../../parts/form/ordered_rows.dart' show addEdge;
import '../../parts/form/value_rows.dart' show MutedLine;
import '../test/running_step.dart';
import 'add_step.dart';
import 'step_fields.dart';
import 'step_notes.dart';
import 'step_place.dart';
import 'step_scope.dart';

/// The steps of a field such as the Yes of an If, whether it holds one step
/// or a list of them.
class StepField extends StatelessWidget {
  const StepField(this.scope, this.field, {required this.label, this.name, this.depth = 0, super.key});

  final StepScope scope;
  final List<JsonStep> field;

  /// What the list is for a screen reader, such as `Yes of If flag met`.
  final String label;

  /// Stands over the list, where a step has more than one.
  final String? name;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final StepPlace place = StepPlace.of(scope.document, field);
    final JsonMap node = asMap(readIn(scope.document, field));
    final String path = formatPath(field);
    // A list says its steps, not what else its file has.
    final List<String> kept = place.single ? const <String>[] : unknownKeys(node, const <String>['steps']);
    return StyledBox(
      id: placeId(path),
      styles: const <BoxStyle>[_column],
      children: <Widget>[
        if (name case final String name) _Branch(name),
        for (final Diagnostic problem in scope.file.problemsAt(path, own: true))
          if (!place.single) FaultLine(rowSentence(problem, advanced: scope.file.advanced), tone: problem.severity == DiagnosticSeverity.error ? WorkTone.problem : WorkTone.warning),
        if (kept.isNotEmpty) MutedLine('Kept as written: ${kept.join(', ')}'),
        StepList(scope, place, label: label, depth: depth),
      ],
    );
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero);
}

/// "Yes" and "No" over the steps of an If.
class _Branch extends StatelessWidget {
  const _Branch(this.name);

  final String name;

  static const BoxStyle _words = BoxStyle(fontSize: Length.px(12), weight: 600, padding: Insets.only(left: Length.px(8), top: Length.px(4)));

  @override
  Widget build(BuildContext context) => StyledBox.text(name, styles: <BoxStyle>[_words, BoxStyle(color: WorkColors.of(context).muted)]);
}

/// The steps at one place: a row each that opens to its settings, with the
/// steps that lie in it under it.
class StepList extends StatelessWidget {
  const StepList(this.scope, this.place, {required this.label, this.noun = 'step', this.depth = 0, super.key});

  final StepScope scope;
  final StepPlace place;
  final String label;

  /// `step` or `branch`.
  final String noun;
  final int depth;

  FileContext get _file => scope.file;

  /// In line with the buttons between the groups.
  // Under the name of its branch.
  static const BoxStyle _inner = BoxStyle(padding: Insets.only(left: Length.px(4)));

  static String _folded(String id) => '$id folded';

  @override
  Widget build(BuildContext context) {
    final List<Object?> steps = place.read(scope.document);
    final List<String> ids = place.single ? <String>[if (steps.isNotEmpty) singleId(place)] : _file.state.lists.of(place.path, steps);
    final List<Diagnostic> problems = _file.problemsAt(place.path);
    return Watch<(String, Object?)>(
      read: (Editor editor) {
        final String? wanted = _file.wanted;
        for (int at = 0; wanted != null && at < ids.length; at++) {
          // The step itself is lit where it stands. A place in it needs its
          // settings, or one of its lists.
          final String path = place.at(at);
          if (wanted == path || !_file.wantsAny(<String>[path])) continue;
          _file.state.open[_folded(ids[at])] = false;
          if (!_inChild(steps[at], path, wanted)) _file.state.open[ids[at]] = true;
        }
        return (
          <String>[for (final String id in ids) '${_file.state.open[id] ?? false} ${_file.state.open[_folded(id)] ?? false}'].join('\n'),
          editor.reveal.lights(_file.kind, _file.id, place.path),
        );
      },
      also: (scope.inputs, place, label, noun, depth, JsonPart(steps), problems.map((Diagnostic each) => '${each.path} ${each.message}').join('\n')),
      builder: (BuildContext context, Editor editor, (String, Object?) now) => WorkOrder(
        label: label,
        group: scope.group,
        // One that stands alone moves nowhere in its list, but into others.
        onMove: (int from, int to) => from == to ? null : scope.move(place, from, place, to > from ? to + 1 : to),
        onTake: (List<String> from, int to) => _take(from, to),
        canTake: (List<String> from, int to) => from.every((String id) => _source(id) is (StepPlace, int) && canMoveStep(_source(id)!.$1, _source(id)!.$2, place)),
        onKey: (KeyPress press, String id) => _key(press, ids.indexOf(id)),
        items: <WorkOrderItem>[for (int at = 0; at < steps.length; at++) _item(context, editor, asMap(steps[at]), ids[at], at)],
        add: StyledBox(styles: <BoxStyle>[depth == 0 ? addEdge : _inner], children: <Widget>[AddStep(scope, place, label: noun == 'step' ? 'Add step' : 'Add $noun')]),
      ),
    );
  }

  /// Whether [wanted] lies in a list of the step at [path], which opens the
  /// way by itself.
  bool _inChild(Object? node, String path, String wanted) {
    final String? type = asString(asMap(node)['type']);
    return <String>[...nodeListFields(type, scope.catalog), ...nodeSlotFields(type, scope.catalog)].any((String key) => wanted.startsWith('$path.$key'));
  }

  (StepPlace, int)? _source(String id) {
    if (singleOf(id) case final StepPlace single) return (single, 0);
    final (String, int)? at = _file.state.lists.placeOf(id);
    if (at == null || !at.$1.startsWith(r'$.routines')) return null;
    return (StepPlace.list(pathSteps(at.$1)), at.$2);
  }

  void _take(List<String> from, int to) {
    for (final String id in from) {
      if (_source(id) case (final StepPlace source, final int at)) scope.move(source, at, place, to);
    }
  }

  bool _key(KeyPress press, int at) {
    if (at < 0) return false;
    final bool more = (press.apple ? press.meta : press.control) && !press.alt && !press.shift;
    if (press.key == BoxKey.delete || press.key == BoxKey.backspace) {
      scope.remove(place, at);
      return true;
    }
    if (!more) return false;
    switch (press.place ?? press.character) {
      case 'c':
        scope.copy(place.read(scope.latest.document)[at]);
      case 'v' when copiedStep != null:
        scope.paste(place, at);
      case 'd':
        scope.duplicate(place, at);
      default:
        return false;
    }
    return true;
  }

  WorkOrderItem _item(BuildContext context, Editor editor, JsonMap node, String id, int at) {
    final String path = place.at(at);
    final String? type = asString(node['type']);
    final List<FieldSpec> fields = scope.catalog.nodes[type]?.fields ?? const <FieldSpec>[];
    final bool holds = nodeListFields(type, scope.catalog).isNotEmpty || nodeSlotFields(type, scope.catalog).isNotEmpty;
    final bool open = _file.state.open[id] ?? false;
    final bool folded = _file.state.open[_folded(id)] ?? false;
    final String line = nodeSummary(node, variables: scope.variables, names: scope.nameOf);
    final List<Diagnostic> problems = _file.problemsAt(path);
    final int errors = problems.where((Diagnostic each) => each.severity == DiagnosticSeverity.error).length;
    final StepNotes notes = StepNotes.of(scope, node);
    final CopiedStep? copied = copiedStep;
    void set(bool open, bool folded) => editor.view.change(() {
          _file.state.open[id] = open;
          _file.state.open[_folded(id)] = folded;
        });
    return WorkOrderItem(
      WorkRow(
        id: id,
        name: line,
        content: _StepLine(line),
        expanded: holds ? !folded : open,
        onTap: () => set(holds && folded || !open, false),
        // The arrow folds the steps under it, and the settings with them. Each
        // row has one, so their names stand below each other.
        onExpand: (bool next) => holds ? set(next && open, !next) : set(next, false),
        lit: litAt(_file, path),
        marks: <Widget>[
          RunningMark(_file.id, <String>{path}),
          ?notes.mark,
          ...FaultCount.of(errors, problems.length - errors),
        ],
        menu: <ArcaneMenuItem>[
          if (!place.single) const WorkMoveItem.up(),
          if (!place.single) const WorkMoveItem.down(),
          MenuItemAction(label: 'Duplicate', shortcut: 'Mod+D', onSelect: () => scope.duplicate(place, at)),
          MenuItemAction(label: 'Copy', shortcut: 'Mod+C', onSelect: () => scope.copy(node)),
          if (copied != null) MenuItemAction(label: 'Paste ${copied.name} after', shortcut: 'Mod+V', onSelect: () => scope.paste(place, at)),
          const MenuItemSeparator(),
          MenuItemAction(label: 'Delete', shortcut: 'Delete', destructive: true, onSelect: () => scope.remove(place, at)),
        ],
      ),
      builder: () => _StepBody(scope, place, at, node, line: line, settings: holds ? open && !folded : open, fields: fields, notes: notes, depth: depth),
    );
  }
}

/// What a row says: what the step does, and what it says or uses.
class _StepLine extends StatelessWidget {
  const _StepLine(this.line);

  final String line;

  static const BoxStyle _row = BoxStyle(display: BoxDisplay.block, minWidth: Length.zero, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true);

  @override
  Widget build(BuildContext context) {
    final int at = line.indexOf(': ');
    if (at < 0 || at > 24) return StyledBox.text(line, styles: const <BoxStyle>[_row]);
    return StyledBox(tag: BoxTag.span, styles: const <BoxStyle>[
      _row
    ], children: <Widget>[
      StyledBox.text(line.substring(0, at), tag: BoxTag.span, styles: <BoxStyle>[
        const BoxStyle(padding: Insets.only(right: Length.px(8))),
        BoxStyle(color: WorkColors.of(context).muted),
      ]),
      StyledBox.text(line.substring(at + 2), tag: BoxTag.span),
    ]);
  }
}

class _StepBody extends StatelessWidget {
  const _StepBody(this.scope, this.place, this.at, this.node, {required this.line, required this.settings, required this.fields, required this.notes, required this.depth});

  final StepScope scope;
  final StepPlace place;
  final int at;
  final JsonMap node;
  final String line;
  final bool settings;
  final List<FieldSpec> fields;
  final StepNotes notes;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final String? type = asString(node['type']);
    final List<JsonStep> steps = place.stepsAt(at);
    final List<String> slots = nodeSlotFields(type, scope.catalog), lists = nodeListFields(type, scope.catalog);
    return StyledBox(styles: const <BoxStyle>[
      _column
    ], children: <Widget>[
      if (settings) StepFields(scope, place, at, node, notes: notes),
      if (slots.isNotEmpty || lists.isNotEmpty)
        StepRule(phone: scope.file.phone, children: <Widget>[
          for (final String key in lists)
            StepList(
              scope,
              StepPlace.list(<JsonStep>[...steps, key]),
              label: '${key == 'branches' ? 'Branches' : 'Steps'} of $line',
              noun: key == 'branches' ? 'branch' : 'step',
              depth: depth + 1,
            ),
          for (final String key in slots) StepField(scope, <JsonStep>[...steps, key], name: slotName(key), label: '${slotName(key) ?? 'Steps'} of $line', depth: depth + 1),
        ]),
    ]);
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero);
}

/// What stands over a field that holds steps. The one of a loop needs no name.
String? slotName(String key) => switch (key) {
      'then' => 'Yes',
      'else' => 'No',
      'body' => null,
      _ => humanizeKey(key),
    };

/// Steps that lie in another one: a line at their side says how deep.
class StepRule extends StatelessWidget {
  const StepRule({required this.phone, required this.children, super.key});

  /// Has no room to spare: 8 px a level.
  final bool phone;
  final List<Widget> children;

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minWidth: Length.zero);
  static const BoxStyle _wide = BoxStyle(margin: Insets.only(left: Length.px(15)), padding: Insets.only(left: Length.px(4)));
  static const BoxStyle _tight = BoxStyle(margin: Insets.only(left: Length.px(5)), padding: Insets.only(left: Length.px(2)));

  @override
  Widget build(BuildContext context) => StyledBox(
        styles: <BoxStyle>[_column, phone ? _tight : _wide, BoxStyle(border: BoxLines.only(left: BoxLine(1, WorkColors.of(context).divider)))],
        children: children,
      );
}
