/// What a program on this computer may see and prepare.
library;

import 'dart:async';
import 'dart:convert';

import 'package:arcane_ui/workbench.dart' show WorkTone;
import 'package:mcp_link/mcp_link.dart';

import '../frame/editor_scope.dart';
import '../host/app_files.dart';
import 'edit_tools.dart';
import 'knowledge_tools.dart';
import 'picture_tools.dart';
import 'reading_tools.dart';
import 'reference_tools.dart';
import 'surface.dart';
import 'test_tool.dart';
import 'view_tools.dart';
import 'workspace_files.dart';

/// The access is off after every start, and goes off with another workspace or
/// another server.
final class AnimusMcp {
  AnimusMcp(this._editor) {
    _place = _now;
    _editor.addListener(_look);
  }

  final Editor _editor;
  late final WorkspaceFiles _files = WorkspaceFiles(_editor);
  late final ReadingTools _reading = ReadingTools(_files);
  late final KnowledgeTools _knowledge = KnowledgeTools(_files);
  late final ReferenceTools _references = ReferenceTools(_files);
  late final EditTools _edits = EditTools(_files, _references);
  late final TestTool _test = TestTool(_files);
  late final ViewTools _views = ViewTools(_files);
  late final PictureTools _pictures = PictureTools(_files, _references, _views);
  late final McpLink link = McpLink(surface: animusSurface, answer: _answer, host: _editor.host.link, fault: Zone.current.handleUncaughtError);
  late (int, String?) _place;

  (int, String?) get _now => (_editor.store.workspaceSession, _editor.session?.serverId);

  void _look() {
    if (_place == _now) return;
    _place = _now;
    _edits.forget();
    if (link.access != Access.off) link.choose(Access.off);
  }

  Future<Json> _answer(ToolCall call) async => switch (call.tool) {
        'project' => await _reading.project(link.access),
        'list' => _reading.list(call),
        'search' => await _reading.search(call),
        'read' => await _reading.read(call),
        'schema' => await _knowledge.schema(call),
        'catalog' => await _knowledge.catalog(call),
        'references' => await _references.references(call),
        'validate' => await _reading.validate(call),
        'test' => await _test.test(call),
        'views' => _views.views(),
        'viewport' => await _pictures.viewport(),
        'render' => await _pictures.render(call),
        'open' => await _views.open(call),
        'edit' => await _edits.edit(call),
        'create' => await _edits.create(call),
        'rename' => await _edits.rename(call),
        'delete' => await _edits.delete(call),
        'undo' => await _edits.undo(call),
        'redo' => await _edits.redo(call),
        _ => throw const Refusal('Unknown tool.'),
      };

  /// Saves the program with the key of this browser in it.
  Future<void> download() async {
    final String template;
    try {
      template = await _editor.host.files.text(animusSurface.file);
    } on AppFileFailure {
      _editor.toasts.say('${animusSurface.file} did not download', tone: WorkTone.problem);
      return;
    }
    await _editor.computer.save(animusSurface.file, utf8.encode(link.fileFrom(template)), type: 'text/javascript');
  }

  void copy(String command) => unawaited(_editor.actions.copyText(command, 'Command copied'));

  void dispose() {
    _editor.removeListener(_look);
    link.dispose();
  }
}
