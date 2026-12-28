/// What the person sees, and turning the page to something.
library;

import 'package:mcp_link/mcp_link.dart';

import '../frame/editor_scope.dart';
import '../frame/editor_view.dart';
import '../frame/file/file_editor.dart';
import '../frame/file/open_file.dart';
import '../logic/gui/gui_json.dart';
import '../model/animus_document.dart';
import '../state/editor_store.dart';
import '../state/library.dart';
import '../state/workspace_route.dart';
import 'reading_tools.dart' show kindIn;
import 'workspace_files.dart';

final class ViewTools {
  ViewTools(this._files);

  final WorkspaceFiles _files;

  Editor get _editor => _files.editor;
  EditorView get _view => _files.editor.view;

  Json views() {
    final FileContext? file = _editor.open.context;
    final DocumentRoute? open = _editor.marked;
    final LibraryEntry? entry = open == null ? null : _editor.store.libraryEntry(open.kind, open.documentId);
    return <String, Object?>{
      'views': const <String>['overview', 'npcs', 'library', 'server'],
      'shows': _editor.place.name,
      'list': _view.side.name,
      if (_view.list case final LibraryList list when _view.side == SideTab.library) 'kind': list.kind.wireName,
      'mode': _view.mode.name,
      if (entry != null) 'file': entry.path,
      if (entry != null && file != null) ...<String, Object?>{
        'code': open!.view == ViewMode.code,
        'tabs': <String>[for (final FileTab each in formTabs(file)) each.slug],
        'tab': ?file.tab?.slug,
        'docks': <Json>[
          for (final DockTab each in dockTabs(file)) <String, Object?>{'id': each.id, 'name': each.label, 'rests': ?each.disabledBecause},
        ],
        'dock': dockTabOf(file).id,
      },
      if (_view.picked.isNotEmpty) 'picked': <String>[for (final String id in _view.picked) id],
      if (_busy) 'dialogOpen': true,
    };
  }

  /// Whether a dialog lies over the page: the person is in the middle of
  /// something.
  bool get _busy => _view.newFile != null || _view.searching || _view.shortcuts || _editor.questions.current != null || _editor.route is NewDocumentRoute;

  Future<Json> open(ToolCall call) async {
    if (_busy) throw Refusal.busy;
    final String? path = call.text('path'), view = call.text('view');
    if ((path == null) == (view == null)) throw const Refusal('Name either a path or a view.');
    if (view != null) {
      _turn(view, call);
      return views();
    }
    final AnimusDocument document = await _files.documentAt(path!);
    call.check();
    if (_busy) throw Refusal.busy;
    final String? at = call.text('at'), tab = call.text('tab'), dock = call.text('dock');
    if (at != null) {
      readAt(document.json, at);
      _editor.actions.openAt(document.kind, document.id, formatPath(stepsTo(document.json, at)));
    } else {
      _editor.actions.open(document.kind, document.id, tab: tab);
    }
    final FileContext? file = _editor.open.context;
    if (tab != null && (file == null || !formTabs(file).any((FileTab each) => each.slug == tab))) throw Refusal('$path is open, but it has no tab $tab. animus_views lists them.');
    if (dock != null) {
      final DockTab? wanted = file == null ? null : dockTabs(file).where((DockTab each) => each.id == dock).firstOrNull;
      if (wanted == null) throw Refusal('$path is open, but nothing named $dock stands beside it. animus_views lists the tabs.');
      if (wanted.disabledBecause case final String reason) throw Refusal('${wanted.label} rests. $reason');
      _editor.actions.showDock(dock);
    }
    return views();
  }

  void _turn(String view, ToolCall call) {
    for (final String each in const <String>['at', 'tab', 'dock']) {
      if (call.text(each) != null) throw Refusal('$each goes with path.');
    }
    switch (view) {
      case 'overview':
        _editor.actions.overview();
      case 'npcs':
        _editor.actions.showSide(SideTab.npcs);
      case 'server':
        if (_editor.session == null) throw const Refusal('This workspace has no server.');
        _editor.actions.showSide(SideTab.server);
      default:
        _editor.actions.showSide(SideTab.library, list: switch (kindIn(call)) { null => null, final kind => (kind: kind, conversations: false) });
    }
  }
}
