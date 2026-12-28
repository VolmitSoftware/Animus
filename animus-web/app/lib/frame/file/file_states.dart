import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/change_sets.dart' show DraftState;
import '../../model/server_binding.dart' show documentKey;
import '../../services/server/connection_status.dart';
import '../../state/document_loader.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/live_session.dart';
import '../../state/workspace_route.dart';
import '../editor_scope.dart';

/// What stands in the middle while the text of the open file is not here: it
/// is on its way, it could not be read, or there is no such file.
class FileAbsent extends StatefulWidget {
  const FileAbsent(this.route, {super.key});

  final DocumentRoute route;

  @override
  State<FileAbsent> createState() => _FileAbsentState();
}

class _FileAbsentState extends State<FileAbsent> {
  LoadResult? _result;
  Editor? _editor;

  @override
  void didChangeDependencies() {
    if (_editor != null) return;
    _editor = EditorScope.of(context);
    unawaited(_read());
  }

  @override
  void didUpdateWidget(FileAbsent oldWidget) {
    if (oldWidget.route.kind == widget.route.kind && oldWidget.route.documentId == widget.route.documentId) return;
    _result = null;
    unawaited(_read());
  }

  Future<void> _read() async {
    final DocumentRoute route = widget.route;
    final LiveSession? session = _editor!.session;
    if (session == null || _editor!.store.libraryEntry(route.kind, route.documentId) == null) return;
    final LoadResult result = await session.ensureLoaded(<DocumentRef>[DocumentRef(route.kind, route.documentId)]);
    if (mounted && widget.route.kind == route.kind && widget.route.documentId == route.documentId) setState(() => _result = result);
  }

  void _retry() {
    setState(() => _result = null);
    unawaited(_read());
  }

  @override
  Widget build(BuildContext context) => Watch<(LibraryEntry?, bool, ConnectionPhase?, bool)>(
        read: (Editor editor) => (
          editor.store.libraryEntry(widget.route.kind, widget.route.documentId),
          editor.session != null,
          editor.session?.connection.status.phase,
          editor.session?.catalogLoaded ?? true,
        ),
        also: (widget.route.kind, widget.route.documentId, _result),
        builder: (BuildContext context, Editor editor, (LibraryEntry?, bool, ConnectionPhase?, bool) now) => _state(editor, now.$1, online: now.$2, phase: now.$3, listed: now.$4),
      );

  Widget _state(Editor editor, LibraryEntry? entry, {required bool online, required ConnectionPhase? phase, required bool listed}) {
    if (entry == null && !listed) return const WorkLoading('Reading the list of files');
    if (entry == null) return _missing(editor);
    if (entry.draft == DraftState.deleted) {
      return WorkEmpty(
        title: '${entry.name} is deleted here',
        reason: 'The server keeps it until you apply.',
        actions: <Widget>[Button.outline(label: 'Bring it back', size: ButtonSize.sm, onPressed: () => unawaited(editor.actions.discard(entry.kind, entry.id)))],
      );
    }
    final LoadResult? result = _result;
    if (result != null && result.missing.isNotEmpty || !online) return _missing(editor);
    if (result != null && result.failed.isNotEmpty) {
      return WorkEmpty.failed(
        title: '${entry.name} was not read',
        reason: result.reason?.text ?? 'The server did not answer.',
        actions: <Widget>[Button.outline(label: 'Retry', size: ButtonSize.sm, onPressed: _retry)],
      );
    }
    final bool waits = phase != null && phase != ConnectionPhase.online;
    return WorkLoading('Loading ${entry.name}', detail: waits ? 'Waiting for the server' : null);
  }

  Widget _missing(Editor editor) => WorkEmpty(
        title: 'This file is not in the workspace',
        reason: 'It was renamed or deleted, or the link is from another workspace.',
        actions: <Widget>[Button.outline(label: 'Show NPCs', size: ButtonSize.sm, onPressed: editor.actions.focusCast)],
      );
}

/// The strip over a file that the server deleted while it was edited here.
class DeletedOnServer extends StatelessWidget {
  const DeletedOnServer({super.key});

  @override
  Widget build(BuildContext context) => Watch<(String?, bool)>(
        read: (Editor editor) {
          final DocumentRoute? file = editor.file;
          final LiveSession? session = editor.session;
          if (file == null || session == null) return (null, false);
          final String key = documentKey(file.kind, file.documentId);
          final ConflictView? conflict = session.conflicts[key];
          return conflict == null || conflict.server != null ? (null, false) : (key, session.busy != null);
        },
        builder: (BuildContext context, Editor editor, (String?, bool) now) => WorkNotices(<WorkNotice>[
          if (now.$1 case final String key)
            WorkNotice(
              id: 'gone-$key',
              tone: WorkTone.warning,
              text: 'Deleted on the server',
              actions: <WorkAction>[
                WorkAction('Keep mine', () => unawaited(editor.session!.resolve(key))),
                WorkAction('Remove here', () => unawaited(_remove(editor, key))),
              ],
            ),
        ]),
      );

  static Future<void> _remove(Editor editor, String key) async {
    final DocumentRoute? file = editor.file;
    final DocumentRoute? before = editor.before;
    await editor.session!.resolve(key, dropDraft: true);
    if (file != null && identical(editor.file, file) && editor.store.document(file.kind, file.documentId) == null) editor.dropFile(before);
  }
}
