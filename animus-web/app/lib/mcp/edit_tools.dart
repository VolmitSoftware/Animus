/// Changes files of the workspace, in the undo steps of the editor. Nothing
/// here reaches a server.
library;

import 'package:mcp_link/mcp_link.dart';

import '../frame/editor_actions.dart' show canChangeId, canDuplicate;
import '../frame/editor_scope.dart';
import '../frame/file/file_report.dart';
import '../logic/data_folder.dart';
import '../logic/diagnostic_text.dart';
import '../logic/gui/gui_json.dart';
import '../logic/gui/shop_checks.dart' show shopUnknownItems;
import '../logic/gui/shop_templates.dart';
import '../logic/npc/npc_ids.dart';
import '../logic/offline/new_documents.dart';
import '../logic/page/file_checks.dart';
import '../logic/plural.dart';
import '../model/animus_document.dart';
import '../model/document_kind.dart';
import '../model/server_binding.dart' show documentKey;
import '../screens/create/new_file_draft.dart';
import '../state/editor_store.dart';
import '../state/library.dart';
import '../state/workspace_repository.dart';
import 'file_references.dart';
import 'reference_tools.dart';
import 'workspace_files.dart';

final class EditTools {
  EditTools(this._files, this._references);

  static const Refusal _noStep = Refusal('No matching edit for this revision.');

  final WorkspaceFiles _files;
  final ReferenceTools _references;

  Editor get _editor => _files.editor;
  EditorStore get _store => _files.editor.store;

  /// The edits of programs that follow one another on top of the undo steps,
  /// and those they have taken back, as long as [_at] is the last edit.
  int _done = 0, _undone = 0;
  int? _at;

  void forget() {
    _done = _undone = 0;
    _at = null;
  }

  Future<Json> edit(ToolCall call) async {
    final List<Json> wanted = <Json>[for (final Object? each in call.list('changes')) each! as Json];
    final Map<String, DocumentLocation> places = <String, DocumentLocation>{for (final Json each in wanted) each['path']! as String: _placeOf(each['path']! as String)};
    await _files.load(<LibraryEntry>[
      for (final DocumentLocation each in places.values) ?_store.libraryEntry(each.kind, each.id),
    ]);
    await _files.listsRead();
    await _files.hold(call);

    final Map<String, Object?> next = <String, Object?>{};
    for (final Json each in wanted) {
      final String path = each['path']! as String;
      final DocumentLocation place = places[path]!;
      final AnimusDocument? now = _store.document(place.kind, place.id);
      if (now == null || now.path != path) _mayMake(path, place, writes: each['op'] == 'write' || next.containsKey(path));
      _noCode(path, place.kind, place.id);
      if (now != null && now.json == null && each['op'] != 'write' && !next.containsKey(path)) throw Refusal('$path is no valid JSON. Use write for the whole file.');
      next[path] = _changed(next.containsKey(path) ? next[path] : now?.json, each);
    }
    final List<DocumentChange> changes = <DocumentChange>[
      for (final MapEntry<String, Object?> each in next.entries)
        if (places[each.key] case final DocumentLocation place)
          if (_store.document(place.kind, place.id) == null)
            DocumentChange(place.kind, place.id, prettyJson(each.value), path: each.key)
          else
            DocumentChange.update(place.kind, place.id, (Object? _) => each.value),
    ];
    return _carry(call, changes, said: (String files) => 'A program changed $files');
  }

  /// Code that somebody has typed and not used yet would be lost or overrun.
  void _noCode(String path, DocumentKind kind, String id) {
    if (_store.hasCodeDraft(kind, id)) throw Refusal('Somebody has typed code of $path that is not used yet. Ask the person to use it or to drop it.');
  }

  static DocumentLocation _placeOf(String path) => locateDocument(path) ?? (throw Refusal('$path is no path of a file. animus_list shows how paths look.'));

  /// Whether a file that is not here may come from this change.
  void _mayMake(String path, DocumentLocation place, {required bool writes}) {
    final LibraryEntry? entry = _store.libraryEntry(place.kind, place.id);
    if (entry != null && entry.path != path) throw Refusal('${place.id} is ${entry.path}.');
    if (!writes) throw Refusal('No file $path. Use write to make it, or animus_create.');
    if (!creatableKinds.contains(place.kind) || place.kind == DocumentKind.skin) throw Refusal('${place.kind.label} cannot be made here.');
  }

  static Object? _changed(Object? json, Json change) {
    final String op = change['op']! as String, path = change['path']! as String;
    final String at = change['at'] as String? ?? '';
    if (op != 'remove' && !change.containsKey('value')) throw Refusal('$op of $path $at needs a value.');
    if (op == 'write') {
      if (at.isNotEmpty) throw Refusal('write puts a whole file there. Leave at out for $path, or use add or replace.');
      return change['value'];
    }
    if (at.isEmpty) throw Refusal('$op of $path needs at.');
    return changeAt(json, op, at, value: change['value']);
  }

  Future<Json> create(ToolCall call) async {
    final String path = call.text('path')!;
    final DocumentLocation place = _placeOf(path);
    if (newDocumentPath(place.kind, place.id) != path) throw Refusal('A new file with this id goes to ${newDocumentPath(place.kind, place.id)}.');
    final AnimusDocument? copyOf = switch (call.text('from')) {
      final String from => await _files.documentAt(from),
      null => null,
    };
    if (copyOf != null && (copyOf.kind != place.kind || !canDuplicate(copyOf.kind))) throw Refusal('${copyOf.path} cannot be copied to $path.');
    if (copyOf == null && (!creatableKinds.contains(place.kind) || place.kind == DocumentKind.skin)) throw Refusal('${place.kind.label} cannot be made here.');
    final NewFileDraft draft = NewFileDraft(_editor, place.kind, copyOf: copyOf)..typeId(place.id);
    if (call.text('name') case final String name) draft.name = name;
    if (copyOf == null) _start(draft, place, call.text('template'));
    final List<DocumentChange> changes;
    try {
      changes = await draft.prepare();
    } on NotMade catch (refused) {
      throw Refusal(refused.words);
    }
    await _files.listsRead();
    await _files.hold(call);
    return _carry(call, changes, label: draft.step(place.id), said: (String _) => 'A program created ${_editor.actions.nameOf(place.kind, place.id)}');
  }

  void _start(NewFileDraft draft, DocumentLocation place, String? template) {
    if (place.kind == DocumentKind.animation) {
      final String rig = place.id.substring(0, place.id.lastIndexOf('/'));
      if (_store.document(DocumentKind.rig, rig) == null) throw Refusal('An animation goes below its rig, and $rig is no rig of this workspace.');
      draft.rig = rig;
    }
    if (template == null) return;
    final Enum? start = startsOf(place.kind).where((Enum each) => each.name == template).firstOrNull;
    switch (start) {
      case final BehaviorTemplate start:
        draft.template = start;
      case final ShopTemplate start:
        draft.shopTemplate = start;
      case final RigStarter start:
        draft.rigStarter = start;
      case final AnimationStarter start:
        draft.motion = start;
      default:
        throw Refusal('No template $template for ${place.kind.label}. animus_catalog lists them.');
    }
  }

  Future<Json> rename(ToolCall call) async {
    final AnimusDocument document = await _files.documentAt(call.text('path')!);
    final String to = call.text('to')!;
    final DocumentLocation place = _placeOf(to);
    if (place.kind != document.kind || !canChangeId(document.kind)) throw Refusal('${document.path} cannot go to $to.');
    if (_editor.actions.idProblem(place.kind, place.id) case final String problem) throw Refusal(problem);
    if (_editor.actions.pathFor(document, place.id) case final String path when path != to) throw Refusal('With this id the file goes to $path.');
    await _files.listsRead();
    await _files.hold(call);
    _noCode(document.path, document.kind, document.id);
    final List<DocumentChange> changes = _editor.actions.renamed(document, place.id);
    final List<Json> left = _left(document, changes);
    final String name = _files.nameOf(document);
    return <String, Object?>{
      ...await _carry(call, changes, run: () => _editor.actions.changeId(document.kind, document.id, place.id), said: (String _) => 'A program renamed $name'),
      if (left.isNotEmpty) 'stillNamed': left,
    };
  }

  Future<Json> delete(ToolCall call) async {
    final AnimusDocument document = await _files.documentAt(call.text('path')!);
    await _files.listsRead();
    await _files.hold(call);
    _noCode(document.path, document.kind, document.id);
    final List<DocumentChange> changes = <DocumentChange>[DocumentChange(document.kind, document.id, null)];
    final List<Json> left = _left(document, changes);
    final String name = _files.nameOf(document);
    return <String, Object?>{
      ...await _carry(call, changes, run: () => _editor.actions.delete(document.kind, document.id), said: (String _) => 'A program deleted $name'),
      if (left.isNotEmpty) 'stillNamed': left,
    };
  }

  /// The places that name [document] after [changes] have taken it away.
  List<Json> _left(AnimusDocument document, List<DocumentChange> changes) {
    final Map<String, AnimusDocument?> tried = _store.tried(changes);
    final FileReferences references = FileReferences(<NamedFile>[
      namedFile(document),
      for (final AnimusDocument each in _files.workspace.documents)
        if (tried.containsKey(documentKey(each.kind, each.id)) ? tried[documentKey(each.kind, each.id)] : each case final AnimusDocument left) namedFile(left),
    ]);
    return _references.placesOf(references.usersOf(namedFile(document)));
  }

  /// Checks [changes], and stores them unless [call] only asks.
  Future<Json> _carry(ToolCall call, List<DocumentChange> changes, {String? label, Future<void> Function()? run, required String Function(String files) said}) async {
    final Map<String, AnimusDocument?> tried = _store.tried(changes);
    final Map<String, AnimusDocument> before = Map<String, AnimusDocument>.of(_files.workspace.byKey);
    final List<String> faults = <String>[
      for (final MapEntry<String, AnimusDocument?> each in tried.entries)
        if (each.value case final AnimusDocument document)
          for (final Diagnostic error in _newErrors(before[each.key], document)) '${document.path} ${placeOf(error.path)}: ${diagnosticSentence(error)}',
    ];
    if (faults.isNotEmpty) {
      throw Refusal('Not changed. ${faults.take(5).join('. ')}${faults.length > 5 ? '. ${faults.length - 5} more' : ''}.');
    }
    final bool dry = call.flag('dryRun');
    if (!dry && tried.isNotEmpty) {
      final int edits = _store.editCount;
      await (run == null ? _store.commit(documents: changes, label: label) : run());
      if (_store.unsavedReason case final String reason) throw Refusal('The browser did not store the edit. $reason');
      if (_store.editCount == edits) throw const Refusal('The workspace changed in the meantime. Read the project again.');
      _count(edits);
      _editor.toasts.undoable(said(_named(tried)));
    }
    return <String, Object?>{
      'revision': _files.revision,
      if (dry) 'dryRun': true,
      'files': <Json>[
        for (final MapEntry<String, AnimusDocument?> each in tried.entries) _fileJson(before[each.key], dry || each.value == null ? each.value : _files.workspace.byKey[each.key], dry: dry),
      ],
    };
  }

  void _count(int before) {
    if (_at != before) _done = 0;
    // Another edit came in between: the last step is not this one.
    _done = _store.editCount == before + 1 ? _done + 1 : 0;
    _undone = 0;
    _at = _store.editCount;
  }

  String _named(Map<String, AnimusDocument?> files) => switch (files.values.toList()) {
        <AnimusDocument?>[final AnimusDocument only] => _files.nameOf(only),
        final List<AnimusDocument?> all => countOf(all.length, 'file'),
      };

  Json _fileJson(AnimusDocument? before, AnimusDocument? after, {required bool dry}) {
    if (after == null) return <String, Object?>{'path': before?.path, 'deleted': true};
    final FileReport report = _editor.reports.of(after);
    return <String, Object?>{
      'path': after.path,
      if (before == null) 'created': true,
      if (before != null && before.path != after.path) 'before': before.path,
      'errors': report.errors,
      'warnings': report.warnings,
      if (report.problems.isNotEmpty)
        'problems': <Json>[
          for (final Diagnostic each in report.problems)
            // What the server said is about the file as it was.
            if (!dry || !report.server.contains(each)) problemJson(each, server: report.server.contains(each)),
        ],
    };
  }

  /// The errors of [after] that [before] does not have. An index in a path may
  /// have moved, so only their number tells.
  List<Diagnostic> _newErrors(AnimusDocument? before, AnimusDocument after) {
    final Map<String, int> had = <String, int>{};
    for (final Diagnostic each in before == null ? const <Diagnostic>[] : _errorsOf(before)) {
      had.update(_signOf(each), (int count) => count + 1, ifAbsent: () => 1);
    }
    final List<Diagnostic> found = <Diagnostic>[];
    for (final Diagnostic each in _errorsOf(after)) {
      final int left = had[_signOf(each)] ?? 0;
      left > 0 ? had[_signOf(each)] = left - 1 : found.add(each);
    }
    return found;
  }

  static final RegExp _index = RegExp(r'\[\d+\]');

  static String _signOf(Diagnostic each) => '${each.path.replaceAll(_index, '[]')} ${each.message}';

  /// What the server would refuse [document] for. A name of something that is
  /// not here yet is no such error.
  Iterable<Diagnostic> _errorsOf(AnimusDocument document) => <Diagnostic>[
        ...document.diagnostics,
        ...fileChecks(document, npcs: () => NpcIds.of(_store).ids, quests: () => <String>{for (final LibraryEntry each in _store.library(DocumentKind.quest)) each.id}, items: _editor.names.items),
        if (document.kind == DocumentKind.shop) ...shopUnknownItems(asMap(document.json), _editor.names.items),
      ].where((Diagnostic each) => each.severity == DiagnosticSeverity.error);

  Future<Json> undo(ToolCall call) => _travel(call, back: true);

  Future<Json> redo(ToolCall call) => _travel(call, back: false);

  Future<Json> _travel(ToolCall call, {required bool back}) async {
    await _files.hold(call);
    if (_at != _store.editCount || (back ? _done : _undone) == 0) throw _noStep;
    final WorkspaceSnapshot before = _files.workspace;
    final HistoryMove? move = await (back ? _editor.actions.undo() : _editor.actions.redo());
    if (move == null || move.refused != null) {
      forget();
      throw move?.refused == null ? _noStep : Refusal('${move!.refused}');
    }
    back ? _done-- : _done++;
    back ? _undone++ : _undone--;
    _at = _store.editCount;
    final WorkspaceSnapshot after = _files.workspace;
    return <String, Object?>{
      'revision': _files.revision,
      back ? 'undone' : 'redone': move.label,
      'files': <String>[
        for (final String key in changedKeys(before, after))
          if ((after.byKey[key] ?? before.byKey[key]) case final AnimusDocument file) file.path,
      ],
    };
  }
}

/// The starting points of a kind that need no further choice.
List<Enum> startsOf(DocumentKind kind) => switch (kind) {
      DocumentKind.behavior => <Enum>[for (final BehaviorTemplate each in BehaviorTemplate.values) if (each != BehaviorTemplate.shop) each],
      DocumentKind.shop => <Enum>[for (final ShopTemplate each in ShopTemplate.values) if (each != ShopTemplate.chest) each],
      DocumentKind.rig => RigStarter.values,
      DocumentKind.animation => AnimationStarter.values,
      _ => const <Enum>[],
    };
