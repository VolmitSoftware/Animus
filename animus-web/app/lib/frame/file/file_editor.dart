import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';

import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/schema_fields.dart' show SchemaView;
import '../../logic/npc/npc_integrations.dart' show reportedPlugins;
import '../../logic/offline/document_fixes.dart' show parseJsonPath;
import '../../logic/page/setting_index.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../model/server_binding.dart' show documentKey, jsonEquals;
import '../../state/editor_store.dart';
import '../editor_scope.dart';
import '../editor_view.dart';
import '../reveal.dart';
import 'file_report.dart';

/// A tab of the form in the middle.
final class FileTab {
  const FileTab(this.slug, this.label, {this.advanced = false, this.fills = false});

  /// `?tab=` in the address.
  final String slug;
  final String label;

  /// Shown in Advanced only.
  final bool advanced;

  /// The body takes the whole middle and scrolls by itself, as a map or a
  /// stage does. It stands without Find a setting.
  final bool fills;
}

/// A tab of the dock.
final class DockTab {
  const DockTab(this.id, this.label, {this.leads = false, this.keeps = false, this.apart = false, this.disabledBecause});

  final String id;
  final String label;

  /// On a phone the dock tabs stand among those of the file: before them, or
  /// after them.
  final bool leads;

  /// What it holds stays when another file of the kind opens, as a stage that
  /// shows the old figure until the new one is ready.
  final bool keeps;

  /// Its fields are no part of the file, so Undo leaves their text alone.
  final bool apart;

  /// Why it cannot be opened now, or null.
  final String? disabledBecause;
}

/// Every file has it, so the frame draws it.
const DockTab problemsTab = DockTab('problems', 'Problems');

/// How the files of one kind are edited. The frame draws the header, the
/// tabs, Find a setting, the code, the dock and the problems; this gives them
/// their content. All of them are listed in `editors.dart`.
abstract class FileEditor {
  const FileEditor();

  /// The tabs of the form. One alone is not drawn as a tab.
  List<FileTab> tabs(FileContext file);

  /// The tabs of the dock before Problems, which the frame adds.
  List<DockTab> dock(FileContext file) => const <DockTab>[];

  /// Every row of the form, for Find a setting, Search and jumps.
  List<SettingEntry> get settings => const <SettingEntry>[];

  /// The form of [tab]: [SettingGroup]s, or anything else on a tab that
  /// fills the middle.
  Widget body(FileContext file, String tab);

  Widget dockBody(FileContext file, String dockTab) => const StyledBox();

  /// Between the name and the tabs of the header, such as a select for what
  /// is shown.
  List<Widget> headerTools(FileContext file) => const <Widget>[];

  /// At the end of the title bar of the dock.
  List<Widget> dockTools(FileContext file, String dockTab) => const <Widget>[];

  /// Entries of "..." before Delete.
  List<ArcaneMenuItem> menu(FileContext file) => const <ArcaneMenuItem>[];
}

/// A value of a file for the inputs of a part: equal when the JSON is. The
/// store parses a file anew on every edit, so its maps are never the same.
final class JsonPart {
  const JsonPart(this.value);

  final Object? value;

  @override
  bool operator ==(Object other) => other is JsonPart && jsonEquals(other.value, value);

  @override
  int get hashCode => switch (value) {
        final Map<String, Object?> map => map.length,
        final List<Object?> list => list.length,
        _ => value.hashCode,
      };
}

/// The settings that Find a setting has found. Rows of other settings leave
/// the form for as long as it is there.
final class FoundSettings {
  FoundSettings(this.entries, {this.onlySet = false});

  final List<SettingEntry> entries;

  /// Leaves out the rows without a value, also those of a module that is set.
  final bool onlySet;

  /// Whether the row at the full path [path] belongs to what was found.
  bool has(String path) => entries.any((SettingEntry each) => pathWithin(path, each.path) || pathWithin(each.path, path));

  @override
  bool operator ==(Object other) =>
      other is FoundSettings && other.onlySet == onlySet && other.entries.length == entries.length && entries.indexed.every(((int, SettingEntry) each) => identical(other.entries[each.$1], each.$2));

  @override
  int get hashCode => Object.hashAll(entries.map(identityHashCode));
}

final SchemaView _noSchema = SchemaView(const <String, Object?>{});

/// One open file as its form sees it: the values, what is wrong with them,
/// and the ways to change them. A new one is made whenever the file or its
/// problems move. Paths are in the notation of `Diagnostic.path`; below
/// [root] they start at `$` again, so the form of an NPC also edits the
/// `values` of a trait group.
final class FileContext {
  FileContext({
    required this.editor,
    required this.document,
    required this.report,
    required this.settings,
    required this.advanced,
    this.tab,
    this.found,
    this.phone = false,
    this.root = r'$',
    this.tidied = const <String>[],
  });

  final Editor editor;

  /// The file with every edit asked for so far, also those not stored yet.
  final AnimusDocument document;
  final FileReport report;

  /// The entries of all tabs, with full paths.
  final List<SettingEntry> settings;

  /// Advanced settings are shown: by the mode, or by "Show" on this file.
  final bool advanced;

  /// The tab that is drawn.
  final FileTab? tab;

  /// What Find a setting has found, or null while it rests.
  final FoundSettings? found;

  /// The page is as wide as a phone: the dock tabs stand among the tabs.
  final bool phone;
  final String root;

  /// Full paths of the maps that leave the file with their last value.
  final List<String> tidied;

  DocumentKind get kind => document.kind;
  String get id => document.id;

  /// The schema of `$`. The values of a trait group have that of an NPC.
  SchemaView get schema => (root != r'$' && kind == DocumentKind.group ? editor.names.schemas.npc : editor.names.schemas.forKind(kind)) ?? _noSchema;

  /// The plugins that the server reports, for settings that need one.
  Set<String> get plugins => reportedPlugins(editor.session?.connection.capabilities);
  String get key => documentKey(kind, id);

  /// How this file stands: open groups, the search, pages of lists.
  FileState get state => editor.view.fileState(key);
  EditorStore get store => editor.store;

  /// Only rows that were found are drawn, from every tab under each other.
  bool get finding => found != null;

  /// [path] as the whole file has it.
  String full(String path) => root == r'$' ? path : '$root${path.substring(1)}';

  /// The file as it is now. A callback of a part that was kept reads the
  /// values it did not name in its inputs from here.
  FileContext get latest => _copy(document: store.shown(kind, id));

  /// The same file with `$` at [path], such as the values of a trait group.
  FileContext inside(String path) => _copy(root: full(path));

  /// The same file, which drops the map at [path] once nothing is left in it.
  FileContext tidy(String path) => _copy(tidied: <String>[...tidied, full(path)]);

  /// The same file with `$` where the file begins.
  FileContext get whole => _copy(root: r'$');

  FileContext onTab(FileTab tab) => _copy(tab: tab);

  FileContext _copy({String? root, FileTab? tab, AnimusDocument? document, List<String>? tidied}) => FileContext(
        editor: editor,
        document: document ?? this.document,
        report: report,
        settings: settings,
        advanced: advanced,
        tab: tab ?? this.tab,
        found: found,
        phone: phone,
        root: root ?? this.root,
        tidied: tidied ?? this.tidied,
      );

  List<JsonStep> _steps(String path) => parseJsonPath(full(path)) ?? (throw ArgumentError.value(path, 'path'));

  /// The value at [path], or null.
  Object? at(String path) => readIn(document.json, _steps(path));

  /// The value at [path] for the inputs of a part.
  JsonPart part(String path) => JsonPart(at(path));

  /// Several values as one input.
  JsonPart parts(Iterable<String> paths) => JsonPart(<Object?>[for (final String path in paths) at(path)]);

  /// Whether Find a setting leaves the row at [path] in the form.
  bool shows(String path) => found == null || found!.has(full(path)) && (!found!.onlySet || at(path) != null);

  /// The entry whose row is [path], for its label, tip and docs.
  SettingEntry? entry(String path) {
    final SettingEntry? found = entryAt(settings, full(path));
    return found != null && patternSteps(found.path)!.length == _steps(path).length ? found : null;
  }

  /// The problems at [path] and inside of it. With [own] only those of the
  /// value itself, for a row whose parts have rows of their own.
  List<Diagnostic> problemsAt(String path, {bool own = false}) {
    if (report.problems.isEmpty) return const <Diagnostic>[];
    final String place = full(path);
    return <Diagnostic>[
      for (final Diagnostic each in report.problems)
        if (own ? each.path == place : pathWithin(each.path, place)) each,
    ];
  }

  /// Writes [value] at [path]; null removes it. [step] says for Undo what
  /// this did, such as `rename to Baker`. Edits with the same [coalesce] are
  /// one step until the field is left (`EditorStore.endStep`).
  void edit(String path, Object? value, {required String step, String? coalesce}) => _commit(
        <DocumentChange>[DocumentChange.update(kind, id, writeAt(document.json, value == null ? _emptied(_steps(path)) : _steps(path), value))],
        step: step,
        coalesce: coalesce,
      );

  /// The place to remove for the one at [steps]: the outermost of the
  /// [tidied] maps that holds nothing else, in the file as it is now.
  /// The same step writes [also] as well.
  List<JsonStep> _emptied(List<JsonStep> steps, {Map<String, Object?> also = const <String, Object?>{}}) {
    if (tidied.isEmpty) return steps;
    final Object? json = (store.shown(kind, id) ?? document).json;
    final Set<String> leaving = <String>{for (final MapEntry<String, Object?> each in also.entries) if (each.value == null) formatPath(_steps(each.key))};
    final List<String> staying = <String>[for (final MapEntry<String, Object?> each in also.entries) if (each.value != null) formatPath(_steps(each.key))];
    List<JsonStep> gone = steps;
    while (gone.isNotEmpty && tidied.contains(formatPath(gone.sublist(0, gone.length - 1)))) {
      final List<JsonStep> around = gone.sublist(0, gone.length - 1);
      if (asMap(readIn(json, around)).keys.any((String key) => key != gone.last && !leaving.contains(formatPath(<JsonStep>[...around, key])))) break;
      if (staying.any((String each) => pathWithin(each, formatPath(around)))) break;
      gone = around;
    }
    return gone;
  }

  /// Writes several places as one step.
  void editAll(Map<String, Object?> values, {required String step, String? coalesce}) {
    final Map<String, Object?> written = <String, Object?>{for (final MapEntry<String, Object?> each in values.entries) formatPath(each.value == null ? _emptied(_steps(each.key), also: values) : _steps(each.key)): each.value};
    _commit(
      <DocumentChange>[for (final MapEntry<String, Object?> each in written.entries) DocumentChange.update(kind, id, writeAt(document.json, parseJsonPath(each.key)!, each.value))],
      step: step,
      coalesce: coalesce,
    );
  }

  /// Removes what stands at [path]. [toast] says what went and offers Undo,
  /// for a value that took work to make.
  void remove(String path, {required String step, String? toast}) {
    edit(path, null, step: step);
    if (toast != null) editor.toasts.undoable(toast);
  }

  void _commit(List<DocumentChange> changes, {required String step, String? coalesce}) => unawaited(store.commit(
        documents: changes,
        label: step,
        coalesce: coalesce == null ? null : '$key ${full(coalesce)}',
      ));

  /// The next edit adds an empty value at [path] that somebody is about to
  /// fill in: it takes the focus, and its problems wait until it is left.
  void expect(String path) {
    final String row = fieldId(full(path));
    editor.reports.pending.expect(row);
    editor.reveal.ask(kind, id, full(path), expected: true);
  }

  /// The place that somebody asked to see, or null.
  String? get wanted => editor.reveal.wanted(kind, id);

  /// Whether a part that holds [paths] has to open for [wanted].
  bool wantsAny(Iterable<String> paths) {
    final String? wanted = this.wanted;
    return wanted != null && paths.any((String path) => pathWithin(wanted, full(path)) || pathWithin(full(path), wanted));
  }

  /// Opens the file that a field names.
  void open(DocumentKind kind, String id, {String? tab}) => editor.actions.open(kind, id, tab: tab);
}
