import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/page/setting_index.dart';
import '../../model/animus_document.dart';
import '../fold_group.dart';
import 'fault_count.dart';
import 'setting_row.dart';

/// Settings under a name that folds them away.
///
/// It is built again only when a value at [paths], one of their problems or
/// [also] changes: [rows] and [summary] must not read anything else while they
/// build. Callbacks read the rest from `FileContext.latest`.
///
/// It opens itself for a problem, for a place that somebody asked to see and
/// for what Find a setting has found. What somebody opened or closed stays so
/// while the page is open.
class SettingGroup extends StatelessWidget implements SettingPlace {
  const SettingGroup(
    this.file, {
    required this.label,
    required this.paths,
    required this.rows,
    this.also,
    this.summary,
    this.startsOpen = false,
    this.marks,
    this.tools,
    this.tip,
    this.depth = 0,
    this.id,
    this.counts = true,
    this.rowsTall,
    super.key,
  });

  final FileContext file;
  final String label;

  /// Every place that a part of the group reads or writes.
  final List<String> paths;

  /// The settings, each a [SettingPlace]. Other widgets are left out while
  /// Find a setting is used.
  final List<Widget> Function() rows;

  /// What the parts read besides the file, compared with `==`.
  final Object? also;

  /// A few words on what is set, shown while the group is closed. Without it
  /// a group with nothing set says so.
  final String? Function()? summary;
  final bool startsOpen;
  final List<Widget> Function()? marks, tools;

  /// The setting whose words explain the group.
  final SettingEntry? tip;

  /// How far the group is inside another one.
  final int depth;

  /// Keeps the group apart from another one with the same name.
  final String? id;

  /// Says "Set 2" beside the name. A list says how long it is instead, in
  /// its [summary].
  final bool counts;

  /// How many rows it is tall while it is open, where that is not the number
  /// of its settings.
  final int? rowsTall;

  /// How many rows it is tall now, its name included.
  int get tall => 1 + (_isOpen(file.state.open[_id], const <Diagnostic>[]) ? rowsTall ?? _entries.length : 0);

  String get _id => idOf(file, tab: file.tab?.slug, label: id ?? label);

  /// The name under which [FileState.open] has the group [label] of [tab].
  static String idOf(FileContext file, {required String? tab, required String label}) => 'group-${file.full(r'$')}-${tab ?? ''}-$label';

  @override
  Iterable<String> get places => paths;

  /// An item that moves takes its values along, and its group writes to where
  /// they are now.
  String get _places => paths.map(file.full).join('\n');

  /// The settings of the group that Find a setting knows of.
  Iterable<SettingEntry> get _entries sync* {
    for (final SettingEntry each in file.settings) {
      if (each.group == label && (file.tab == null || each.tab == file.tab!.slug) && paths.any((String path) => pathWithin(each.path, file.full(path)))) yield each;
    }
  }

  /// What somebody asked to see in here, or null. A group inside of an item
  /// stays as it is when the item itself is asked for.
  String? get _wanted {
    final String? wanted = file.wanted;
    if (wanted == null) return null;
    return (depth == 0 ? file.wantsAny(paths) : paths.any((String path) => pathWithin(wanted, file.full(path)))) ? wanted : null;
  }

  bool _isOpen(bool? chosen, List<Diagnostic> problems) => file.finding || (chosen ?? (startsOpen || problems.isNotEmpty));

  @override
  Widget build(BuildContext context) {
    final List<Diagnostic> problems = <Diagnostic>[for (final String path in paths) ...file.problemsAt(path)];
    // The open flag and the place that is asked for change without the form
    // around this group being built again.
    return Watch<(bool?, String?, int?)>(
      read: (Editor editor) {
        final String? wanted = _wanted;
        // It has to stay open once nothing asks for it any more, and when its
        // last value is taken out while somebody works in it.
        if (wanted != null || (!file.finding && _isOpen(file.state.open[_id], problems))) file.state.open[_id] = true;
        return (file.state.open[_id], wanted, paths.map((String path) => editor.reveal.lights(file.kind, file.id, file.full(path))).nonNulls.firstOrNull);
      },
      also: (file.key, _places, file.parts(paths), _Problems(problems), file.found, file.phone, also),
      builder: (BuildContext context, Editor editor, (bool?, String?, int?) now) => file.finding ? _found() : _group(problems, _isOpen(now.$1, problems)),
    );
  }

  Widget _found() {
    final List<Widget> shown = shownRows(file, rows());
    if (shown.isEmpty) return const StyledBox();
    return StyledBox(
      tag: BoxTag.section,
      styles: <BoxStyle>[_column, if (depth > 0) FoldGroup.inner],
      children: <Widget>[
        StyledBox(styles: const <BoxStyle>[_heading], children: <Widget>[WorkHeading(file.tab == null || depth > 0 ? label : '${file.tab!.label}, $label', tag: depth == 0 ? BoxTag.h2 : BoxTag.h3)]),
        WorkProperties(depth: depth, children: shown),
      ],
    );
  }

  Widget _group(List<Diagnostic> problems, bool open) {
    final int errors = problems.where((Diagnostic each) => each.severity == DiagnosticSeverity.error).length;
    final int warnings = problems.length - errors;
    final List<SettingEntry> entries = _entries.toList();
    final int set = !counts ? 0 : entries.where((SettingEntry each) => isSet(each, file.document.json)).length;
    return FoldGroup(
      id: _id,
      depth: depth,
      label: label,
      open: open,
      onToggle: (bool next) => file.editor.view.change(() => file.state.open[_id] = next),
      summary: open ? null : summary?.call() ?? (entries.isNotEmpty && set == 0 ? 'Not set' : null),
      count: set,
      marks: <Widget>[
        ...?marks?.call(),
        ...FaultCount.of(errors, warnings),
      ],
      tip: tip?.tip,
      tipHref: tip?.docs?.url,
      tools: tools?.call() ?? const <Widget>[],
      builder: () => WorkProperties(depth: depth, children: rows()),
    );
  }

  /// The heading starts where the names of the rows do.
  static const BoxStyle _heading = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(4)));
  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, shrink: 0);
}

/// Problems by what they say, as each check of a file makes new ones.
final class _Problems {
  const _Problems(this.all);

  final List<Diagnostic> all;

  @override
  bool operator ==(Object other) {
    if (other is! _Problems || other.all.length != all.length) return false;
    for (int at = 0; at < all.length; at++) {
      final Diagnostic a = all[at], b = other.all[at];
      if (a.path != b.path || a.message != b.message || a.severity != b.severity) return false;
    }
    return true;
  }

  @override
  int get hashCode => all.length;
}
