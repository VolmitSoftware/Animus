import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../frame/reveal.dart' show fieldId;
import '../../logic/gui/gui_json.dart';
import '../../logic/offline/document_fixes.dart' show parseJsonPath;
import '../../logic/plural.dart';
import '../../model/animus_document.dart';
import '../form/fault_count.dart';
import '../form/ordered_rows.dart' show OrderedItem, addEdge, ownFaults;
import '../form/setting_row.dart';
import '../form/value_rows.dart' show MutedLine;
import 'gui_rows.dart';

/// Parts of the file that go by a name: the keys of a mask, the named lists of
/// actions, the cases of a switch. Each is a row that opens in place, with its
/// name as the first setting.
class NamedRows extends StatelessWidget implements SettingPlace {
  const NamedRows(
    this.file,
    this.path, {
    required this.label,
    required this.noun,
    required this.item,
    required this.refuses,
    this.nameLabel = 'Name',
    this.nameTip,
    this.blank,
    this.addLabel,
    this.max,
    this.keeps = false,
    this.renamed,
    this.removed,
    this.also,
    this.nothing,
    this.code = true,
    this.valued = false,
    super.key,
  });

  final FileContext file;
  final String path;

  /// What the parts are, such as `Keys`, and one of them: `key`.
  final String label, noun;
  final OrderedItem Function(String name, Object? value) item;

  /// Why a part cannot have the name [to], or null. That it is taken is known.
  final String? Function(String to) refuses;
  final String nameLabel;
  final String? nameTip;

  /// The name and the value of a new part, or null when there is no name left.
  final (String, Object?)? Function(JsonMap now)? blank;
  final String? addLabel;
  final int? max;

  /// Leaves an empty map in the file after the last part went.
  final bool keeps;

  /// Writes a new name in another way, such as in the mask as well.
  final void Function(String name, String to)? renamed;

  /// What the toast says after a part went that took work to make.
  final String? Function(String name, Object? value)? removed;

  /// What [item] reads besides the map, compared with `==`.
  final Object? also;
  final String? nothing;
  final bool code;

  /// The body has a row or a list for the value itself, which is the place of
  /// the part and says its problems. Otherwise the row of the name is.
  final bool valued;

  @override
  Iterable<String> get places => <String>[path];

  String get _full => file.full(path);
  JsonMap get _now => asMap(file.latest.at(path));

  /// The part that a place asked for lies in, or null.
  String? _wantedName(String? wanted) {
    if (wanted == null) return null;
    final List<JsonStep>? steps = parseJsonPath(wanted), own = parseJsonPath(_full);
    if (steps == null || own == null || steps.length <= own.length) return null;
    for (int at = 0; at < own.length; at++) {
      if (steps[at] != own[at]) return null;
    }
    return steps[own.length] is String ? steps[own.length] as String : null;
  }

  @override
  Widget build(BuildContext context) {
    final JsonMap values = asMap(file.at(path));
    final List<String> names = values.keys.toList();
    // A part keeps its row under a new name, so the focus stays in it.
    final List<String> ids = file.state.lists.of(_full, <Object?>[for (final MapEntry<String, Object?> each in values.entries) <Object?>[each.key, each.value]]);
    final List<Diagnostic> problems = file.problemsAt(path);
    return Watch<String>(
      read: (Editor editor) {
        final int wanted = names.indexOf(_wantedName(file.wanted) ?? '');
        if (wanted >= 0) file.state.open[ids[wanted]] = true;
        return <String>[for (final String id in ids) if (file.state.open[id] ?? false) id].join('\n');
      },
      also: (file.key, _full, JsonPart(values), problems.map((Diagnostic each) => '${each.path} ${each.message}').join('\n'), file.advanced, file.found, file.phone, also),
      builder: (BuildContext context, Editor editor, String _) => _rows(editor, values, names, ids, problems),
    );
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, shrink: 0, minWidth: Length.zero);
  static const BoxStyle _words = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(8)));

  Widget _rows(Editor editor, JsonMap values, List<String> names, List<String> ids, List<Diagnostic> problems) {
    final String? because = max != null && values.length >= max! ? 'At most ${countOf(max!, noun)}' : (blank != null && blank!(values) == null ? 'No name is left' : null);
    return StyledBox(id: fieldIdOf(file, path), styles: const <BoxStyle>[
      _column
    ], children: <Widget>[
      ...ownFaults(file, _full, problems),
      if (values.isEmpty && nothing != null) StyledBox(styles: const <BoxStyle>[_words], children: <Widget>[MutedLine(nothing!)]),
      WorkOrder(
        label: label,
        onKey: (KeyPress press, String id) {
          if (press.key != BoxKey.delete && press.key != BoxKey.backspace) return false;
          final int at = ids.indexOf(id);
          if (at < 0) return false;
          _remove(names[at]);
          return true;
        },
        items: <WorkOrderItem>[for (final (int at, String name) in names.indexed) _item(editor, name, values[name], ids[at], problems)],
        add: blank == null ? null : StyledBox(styles: const <BoxStyle>[addEdge], children: <Widget>[GuiAct(addLabel ?? 'Add $noun', _add, adds: true, because: because)]),
      ),
    ]);
  }

  WorkOrderItem _item(Editor editor, String name, Object? value, String id, List<Diagnostic> problems) {
    final OrderedItem shown = item(name, value);
    final String place = childPath(_full, name);
    final List<Diagnostic> own = <Diagnostic>[for (final Diagnostic each in problems) if (each.path == place || each.path.startsWith('$place.') || each.path.startsWith('$place[')) each];
    final int errors = own.where((Diagnostic each) => each.severity == DiagnosticSeverity.error).length;
    final bool open = file.state.open[id] ?? false;
    return WorkOrderItem(
      WorkRow(
        id: id,
        name: shown.name,
        content: shown.content,
        leading: shown.leading,
        tone: shown.tone,
        expanded: open,
        onTap: () => editor.view.change(() => file.state.open[id] = !(file.state.open[id] ?? false)),
        lit: editor.reveal.lit(file.kind, file.id, place),
        marks: <Widget>[
          ...shown.marks,
          ...FaultCount.of(errors, own.length - errors),
        ],
        tools: <Widget>[...shown.tools, IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Remove ${shown.name}', size: ButtonSize.iconSm, onPressed: () => _remove(name))],
        keepsTools: true,
        // The x of the row removes it, so a menu needs more than that.
        menu: shown.menu.isEmpty ? const <ArcaneMenuItem>[] : <ArcaneMenuItem>[...shown.menu, MenuItemAction(label: 'Remove', shortcut: 'Del', destructive: true, onSelect: () => _remove(name))],
      ),
      builder: () => StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        WorkProperties(depth: 1, children: <Widget>[
          if (valued)
            WorkProperty(id: '${fieldId(place)}-name', controlId: '${fieldId(place)}-name-field', label: nameLabel, tip: nameTip, control: _nameField('${fieldId(place)}-name-field', name))
          else
            SettingRow(file, childPath(path, name), label: nameLabel, tip: nameTip, own: true, control: (String control) => _nameField(control, name)),
        ]),
        if (shown.body case final Widget Function() body) body(),
      ]),
    );
  }

  Widget _nameField(String id, String name) =>
      NameField(id: id, name: name, label: nameLabel, code: code, refuses: (String to) => refuses(to) ?? (_now.containsKey(to) ? '"$to" is taken' : null), onRename: (String to) => _rename(name, to));

  void _write(JsonMap next, String step) => file.latest.edit(path, next.isEmpty && !keeps ? null : next, step: step);

  void _rename(String name, String to) => renamed == null ? _write(renameKey(_now, name, to), 'rename $noun') : renamed!(name, to);

  void _add() {
    final JsonMap now = _now;
    final (String, Object?)? made = blank!(now);
    if (made == null || max != null && now.length >= max!) return;
    file.expect(childPath(path, made.$1));
    file.state.open[file.state.lists.next(_full)] = true;
    _write(<String, Object?>{...now, made.$1: made.$2}, 'add $noun');
  }

  void _remove(String name) {
    final JsonMap now = _now;
    final String? said = removed?.call(name, now[name]);
    _write(<String, Object?>{...now}..remove(name), 'remove $noun');
    if (said != null) file.editor.toasts.undoable(said);
  }
}
