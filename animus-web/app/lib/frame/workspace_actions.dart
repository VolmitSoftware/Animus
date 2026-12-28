import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:arcane_ui/arcane_ui.dart' show PageFile, Result;
import 'package:arcane_ui/workbench.dart' show WorkAnswer, WorkQuestion, WorkTone;

import '../host/picked_file.dart';
import '../logic/bbmodel_import.dart';
import '../logic/data_folder.dart';
import '../logic/data_folder_export.dart';
import '../logic/gui/gloss_bundle.dart';
import '../logic/page/editor_mode.dart';
import '../logic/page/hidden_kinds.dart';
import '../logic/plural.dart';
import '../logic/rig_edit.dart';
import '../model/animus_document.dart';
import '../model/document_kind.dart';
import '../services/server/server_profiles.dart';
import '../state/editor_store.dart';
import '../state/library.dart';
import '../state/server_hub.dart';
import '../state/workspace_repository.dart';
import '../state/workspace_route.dart';
import 'editor_scope.dart';
import 'toasts.dart';

/// What can be done with whole workspaces: opening, writing out, taking in,
/// copying, deleting.
mixin WorkspaceActions {
  Editor get editor;

  EditorStore get store => editor.store;
  Toasts get toasts => editor.toasts;

  /// Opens a workspace at the file it had open last.
  void openWorkspace(String id) => editor.land(id);

  void openServer(ServerProfile server) => openWorkspace(ServerHub.workspaceIdOf(server.id));

  /// Lets a person pick a data folder and opens it as a new workspace.
  Future<void> openFolder() async {
    if (editor.view.reading == null) await openPicked(await _picked(editor.computer.pickFolder()));
  }

  Future<void> openZip() async {
    if (editor.view.reading == null) await openPicked(await _picked(editor.computer.pick(accept: const <String>['.zip', 'application/zip'])));
  }

  /// What was picked, and nothing when the window was closed.
  Future<List<PageFile>> _picked(Future<Result<List<PageFile>>> window) async => (await window).value ?? const <PageFile>[];

  Future<PageFile?> _pickOne(List<String> accept) async => (await _picked(editor.computer.pick(accept: accept))).firstOrNull;

  /// Opens a folder or a zip that was picked or dropped.
  Future<void> openPicked(List<PageFile> files) async {
    if (files.isEmpty || editor.view.reading != null) return;
    _read(0);
    try {
      final PageFile first = files.first;
      if (first.path.contains('/')) {
        final PickedFolder folder = await PickedFolder.read(files, onRead: _read);
        await _openFiles(folder.name, folder.listing, zip: false);
      } else if (!first.name.toLowerCase().endsWith('.zip')) {
        _refuse('${first.name} is no zip. Pick plugins/Animus or a zip of it.');
      } else {
        final Uint8List zip = await first.content();
        final Map<String, Uint8List> contents;
        try {
          contents = filesFromZip(zip);
        } on Object {
          _refuse('${first.name} cannot be read as a zip.');
          return;
        }
        await _openFiles(first.name.substring(0, first.name.length - 4), contents, zip: true);
      }
    } on NoDocumentsFound catch (refused) {
      _refuse(refused.message);
    } on FileUnreadable catch (unread) {
      _refuse('$unread');
    } on Object catch (failure) {
      _refuse('The files could not be opened: $failure');
    } finally {
      _read(null);
    }
  }

  void _read(int? count) => editor.view.change(() => editor.view.reading = count);

  void _refuse(String why) {
    editor.view.change(() {
      editor.view.nothingOpened = why;
      editor.view.putAside.remove('nothing-opened');
    });
    if (editor.place != Place.start) toasts.say(why, tone: WorkTone.problem);
  }

  Future<void> _openFiles(String name, Map<String, Uint8List> files, {required bool zip}) async {
    editor.view.nothingOpened = null;
    opened(await store.openFiles(name, files, requireDocuments: true, zip: zip), Arrival.imported);
  }

  /// Goes to a workspace that was just made from files and says what it holds.
  void opened(WorkspaceSnapshot workspace, Arrival arrival) {
    final int broken = workspace.documents.where((AnimusDocument document) => !document.valid).length;
    final int upgraded = store.upgraded.length;
    final AdvancedNotice? hidden = editor.advanced ? null : advancedNotice(arrival, arrivedOf(workspace.documents));
    final List<String> parts = <String>[
      'Opened ${countOf(workspace.documents.length, 'file')}',
      if (broken > 0) '$broken ${broken == 1 ? 'needs' : 'need'} a repair',
      if (upgraded > 0) '$upgraded upgraded',
      if (hidden != null) '${hidden.hidden.length} in Advanced',
    ];
    openWorkspace(workspace.id);
    final bool look = broken > 0 || upgraded > 0;
    toasts.say(
      parts.join(', '),
      tone: broken > 0 ? WorkTone.warning : WorkTone.neutral,
      act: look ? 'Show them' : (hidden == null ? null : 'Switch to Advanced'),
      onAct: look
          ? () => editor.go(WorkspaceRoute(workspace.id))
          : hidden == null
              ? null
              : () {
                  editor.view.setMode(EditorMode.advanced);
                  editor.go(hidden.landing(workspace.id));
                },
    );
  }

  /// Saves the open workspace, or the one with [id], as a zip of the data
  /// folder.
  Future<void> exportZip([String? id]) async {
    final WorkspaceSnapshot? workspace = id == null ? store.workspace : await store.loadWorkspace(id);
    if (workspace == null) return;
    final String name = '${sanitizeName(workspace.name, 'animus')}.zip';
    await editor.computer.save(name, zipFiles(workspaceFiles(workspace)), type: 'application/zip');
    final int unread = workspace.server == null || workspace.id != store.workspace?.id
        ? 0
        : <LibraryEntry>[
            for (final DocumentKind kind in DocumentKind.values)
              for (final LibraryEntry entry in store.library(kind))
                if (!entry.loaded) entry,
          ].length;
    toasts.say(
      'Saved $name, ${countOf(workspace.documents.length, 'file')}'
      '${unread == 0 ? '' : '. ${countOf(unread, 'file')} ${unread == 1 ? 'was' : 'were'} not read before and ${unread == 1 ? 'is' : 'are'} not in it'}'
      '. Unzip over $serverFolder',
      tone: unread == 0 ? WorkTone.success : WorkTone.warning,
    );
  }

  Future<void> exportGloss() async {
    final WorkspaceSnapshot? workspace = store.workspace;
    if (workspace == null) return;
    final GlossExport bundle = writeGlossBundle(workspace.documents);
    final String left = bundle.skipped.isEmpty ? '' : '. Left out ${bundle.skipped.length}: ${bundle.skipped.join('; ')}';
    if (bundle.exported == 0) {
      toasts.say('Nothing here that Gloss can run$left', tone: WorkTone.warning);
      return;
    }
    final String name = '${fileStem(workspace.name, 'animus')}.gloss-workspace.json';
    await editor.computer.save(name, utf8.encode(bundle.bundle), type: 'application/json');
    toasts.say('Saved $name, ${countOf(bundle.exported, 'file')}$left', tone: bundle.skipped.isEmpty ? WorkTone.success : WorkTone.warning);
  }

  /// Takes the files of a Gloss bundle into the open workspace.
  Future<void> importGloss() async {
    final PageFile? file = await _pickOne(const <String>['.json', 'application/json']);
    if (file == null) return;
    final String text;
    try {
      text = await file.text();
    } on FileUnreadable catch (unread) {
      toasts.say('Not imported: $unread', tone: WorkTone.problem);
      return;
    }
    final GlossImport bundle = readGlossBundle(text);
    if (bundle.error case final String error) {
      toasts.say(error, tone: WorkTone.problem);
      return;
    }
    // Replaced files come back with Undo, but the person picked a file and
    // did not see what is in it.
    final int replaced = glossConflicts(bundle, store.workspace?.documents ?? const <AnimusDocument>[]).length;
    await store.commit(
      documents: <DocumentChange>[
        for (final GlossImportedDocument document in bundle.documents) DocumentChange(document.location.kind, document.location.id, document.source),
      ],
      label: 'import ${file.name}',
    );
    final int broken = bundle.documents.where((GlossImportedDocument each) => !(store.document(each.location.kind, each.location.id)?.valid ?? false)).length;
    toasts.say(
      <String>[
        'Imported ${countOf(bundle.documents.length, 'file')}',
        if (replaced > 0) '$replaced replaced',
        if (broken > 0) '$broken ${broken == 1 ? 'needs' : 'need'} a repair',
        if (bundle.skipped.isNotEmpty) 'left out: ${bundle.skipped.join('; ')}',
        ...bundle.notes,
      ].join(', '),
      tone: broken + bundle.skipped.length > 0 ? WorkTone.warning : WorkTone.success,
      act: 'Undo',
      onAct: toasts.undo,
    );
  }

  /// Takes a Blockbench model into the open workspace as a rig with its
  /// animations. Answers what the format holds and a rig cannot.
  Future<List<String>> importModel() async {
    final WorkspaceSnapshot? workspace = store.workspace;
    if (workspace == null) return const <String>[];
    final PageFile? file = await _pickOne(const <String>['.bbmodel', 'application/json']);
    if (file == null) return const <String>[];
    try {
      final String id = importRigId(workspace, file.name);
      final BbmodelImport model = importBbmodel(await file.content(), rigId: id);
      await store.commit(
        documents: <DocumentChange>[
          DocumentChange(DocumentKind.rig, id, encodeDocument(model.rig)),
          for (final JsonMap animation in model.animations) DocumentChange(DocumentKind.animation, animation['id']! as String, encodeDocument(animation)),
        ],
        resources: model.resources,
        label: 'import ${file.name}',
      );
      editor.reports.note(DocumentKind.rig, id, model.warnings);
      editor.go(DocumentRoute(workspace.id, DocumentKind.rig, id));
      toasts.say(
        'Imported ${countOf(bonesOf(model.rig).length, 'bone')} and ${countOf(model.animations.length, 'animation')}${model.warnings.isEmpty ? '' : '. ${countOf(model.warnings.length, 'note')} in Problems'}',
        tone: model.warnings.isEmpty ? WorkTone.success : WorkTone.warning,
        act: 'Undo',
        onAct: toasts.undo,
      );
      return model.warnings;
    } on BbmodelImportException catch (refused) {
      toasts.say('Not imported: ${refused.message}', tone: WorkTone.problem);
    } on FileUnreadable catch (unread) {
      toasts.say('Not imported: $unread', tone: WorkTone.problem);
    }
    return const <String>[];
  }

  Future<void> duplicateWorkspace(String id, String name) async {
    final WorkspaceSnapshot? copy = await store.duplicateWorkspace(id, '$name copy');
    if (copy == null) return;
    toasts.say('Copied $name', act: 'Open', onAct: () => openWorkspace(copy.id));
  }

  /// Deletes a workspace of this browser after asking. Start can bring back
  /// the last one while the page is open.
  Future<void> deleteWorkspace(String id, String name, int files) async {
    final WorkAnswer answer = await editor.questions.ask(WorkQuestion(
      'Delete $name?',
      text: '${countOf(files, 'file')} ${files == 1 ? 'goes' : 'go'} with it.',
      main: 'Delete workspace',
      other: 'Export zip',
      destructive: true,
    ));
    if (answer == WorkAnswer.other) await exportZip(id);
    if (answer != WorkAnswer.main) return;
    final EditorRoute? at = store.workspace?.id == id ? editor.route : null;
    if (at != null) editor.go(const HomeRoute());
    await store.deleteWorkspace(id);
    editor.restFocus();
    toasts.say(
      'Deleted $name',
      act: 'Undo',
      onAct: () => unawaited(store.restoreDeleted().then((void _) {
        if (at != null && editor.route is HomeRoute) editor.go(at);
      })),
    );
  }

  /// Forgets a paired server and its workspace. The pairing ends on the server
  /// too, once there is no way back. [pending] is how many files wait to be
  /// applied in a workspace that is not open.
  void forgetServer(ServerProfile server, {int pending = 0}) {
    final String workspaceId = ServerHub.workspaceIdOf(server.id);
    final EditorRoute? at = store.workspace?.id == workspaceId ? editor.route : null;
    final int changes = at == null ? pending : editor.session?.drafts.length ?? 0;
    if (at != null) editor.go(const HomeRoute());
    final ForgottenServer? forgotten = editor.hub.forget(server.id);
    if (forgotten == null) return;
    final Future<void> deleted = store.deleteWorkspace(workspaceId);
    toasts.say(
      changes == 0 ? 'Forgot ${server.name}' : 'Forgot ${server.name} and ${countOf(changes, 'change')}',
      act: 'Undo',
      onAct: () => unawaited(_bringBack(forgotten, deleted, at)),
      onGone: () => unawaited(editor.hub.end(forgotten)),
    );
    editor.restFocus();
  }

  Future<void> _bringBack(ForgottenServer forgotten, Future<void> deleted, EditorRoute? at) async {
    editor.hub.restore(forgotten);
    await deleted;
    if (store.deleted?.id == ServerHub.workspaceIdOf(forgotten.profile.id)) await store.restoreDeleted();
    if (at != null && editor.route is HomeRoute) editor.go(at);
  }
}

/// A free id for a rig made from [fileName], in the namespace that the rigs
/// of [workspace] use.
String importRigId(WorkspaceSnapshot workspace, String fileName) {
  final Iterable<String> rigs = workspace.documents.where((AnimusDocument document) => document.kind == DocumentKind.rig).map((AnimusDocument rig) => rig.id);
  final String namespace = rigs.where((String id) => id.contains(':')).firstOrNull?.split(':').first ?? 'animus';
  final String stem = fileName.replaceAll(RegExp(r'\.bbmodel$', caseSensitive: false), '');
  final String base = '$namespace:${sanitizeName(stem, 'model')}';
  if (!rigs.contains(base)) return base;
  int suffix = 2;
  while (rigs.contains('$base-$suffix')) {
    suffix++;
  }
  return '$base-$suffix';
}
