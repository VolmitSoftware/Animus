import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';

import '../host/editor_host.dart';
import '../mcp/animus_mcp.dart';
import '../model/document_kind.dart';
import '../model/server_binding.dart' show documentKey;
import '../services/model_pack.dart';
import '../parts/pick/file_picker.dart' show isConversation;
import '../services/skin_images.dart';
import '../state/editor_services.dart';
import '../state/editor_store.dart';
import '../state/library.dart';
import '../state/live_session.dart';
import '../state/server_hub.dart';
import '../state/workspace_route.dart';
import 'editor_actions.dart';
import 'editor_view.dart';
import 'file/editors.dart';
import 'file/file_editor.dart' show FileContext, FileEditor;
import 'file/file_report.dart';
import 'file/open_file.dart';
import 'library/library_specs.dart';
import 'known_names.dart';
import 'moments.dart';
import 'questions.dart';
import 'reveal.dart';
import 'session_news.dart';
import 'toasts.dart';

/// What stands in the middle of the page.
enum Place { start, pair, import, missing, overview, compare, many, town, file }

/// Why a workspace address has no files to show.
enum Absence {
  /// It is being opened.
  opening,

  /// Its server is not paired in this browser.
  unpaired,

  /// This browser has no such workspace.
  gone,
}

/// Everything a screen reads, one object per page. Screens take it from
/// [EditorScope] and follow it with [Watch].
final class Editor {
  Editor(this.host, {this.editorOf = editors}) {
    services.addListener(_followStores);
    _gone = services.workspaceGone.listen((void _) => go(const HomeRoute(), replace: true));
    // What waits for the end of its Undo has to happen before the page is gone.
    _leaves = host.page.leaves.listen((void _) => toasts.dismiss());
    _news = SessionNews(this);
    router = Router<EditorRoute>(
      history: host.history,
      initial: const HomeRoute(),
      parse: (Uri address) => EditorRoute.parse('#$address'),
      encode: (EditorRoute route) => Uri.parse(route.format().substring(1)),
      onChanged: _arrive,
    );
    _arrive(router.current);
    mcp = AnimusMcp(this);
  }

  final EditorHost host;

  /// How the files of a kind are edited.
  final FileEditor Function(DocumentKind kind) editorOf;

  late final EditorServices services = EditorServices(host);
  late final EditorView view = EditorView(host.settings, changed);
  late final Moments moments = Moments(store, view, changed);
  late final Toasts toasts = Toasts(undo: () => unawaited(actions.undo()), edits: () => store.askedCount, inDrawer: () => drawerOpen, changed: changed);
  late final Reveal reveal = Reveal(changed);
  late final KnownNames names = KnownNames(host.files, store, () => session, changed);
  late final FileReports reports = FileReports(this);
  late final EditorActions actions = EditorActions(this);
  late final OpenFile open = OpenFile(this);
  final Questions questions = Questions();

  /// What programs on this computer may do here.
  late final AnimusMcp mcp;
  late final Router<EditorRoute> router;

  /// Clipboard, focus, scroll and frames of the page. Set by `EditorApp`,
  /// after the first address has arrived.
  PageWindow get window => _window!;
  PageWindow? _window;

  set window(PageWindow next) {
    final bool first = _window == null;
    _window = next;
    if (first) _showPreview();
  }

  /// Picking and saving files. Set with [window].
  late Files computer;

  late final StreamSubscription<void> _gone, _leaves;
  late final SessionNews _news;
  final List<void Function()> _listeners = <void Function()>[];

  EditorStore get store => services.store;
  ServerHub get hub => services.hub;
  SkinImages get skins => services.skins;
  ModelPack get models => services.models;

  /// Live editing of the open workspace, when it belongs to a paired server.
  LiveSession? get session => services.session;

  EditorRoute get route => router.current;
  bool get advanced => view.advanced;

  /// The page is as wide as a phone: no column stands beside the work.
  bool get phone => window.width <= phoneWidth;

  /// Too narrow for the dock beside the work.
  bool get narrow => window.width < dockWidth;

  /// Whether a drawer lies over the work.
  bool get drawerOpen => phone ? view.sideDrawer : narrow && view.dockDrawer;

  /// Whether the list is the page: on a phone, at the address of a list.
  bool get listFills => phone && inWorkspace && atList && place != Place.compare && place != Place.many;

  DocumentRoute? _file;
  final List<DocumentRoute> _trail = <DocumentRoute>[];
  int _opening = 0;

  /// The workspace that opens at its last file.
  String? _landing;

  /// The address under the New dialog and the one under Compare; null when
  /// the page started there.
  EditorRoute? _beforeNew, _beforeCompare, _last;

  /// Where files stood that went while they were open, by `kind:id`.
  final Map<String, DocumentRoute> _left = <String, DocumentRoute>{};

  /// The file whose list the side column still has to show.
  DocumentRoute? _toList;
  bool _wantsName = false, _yields = false;

  bool _docks = true;

  /// Whether the open file has a dock. A kind without a page of its own there
  /// gets one with its first problem. While a file is read it stays as it was.
  bool get docks {
    if (place == Place.town) return true;
    if (place != Place.file || open.isAbsent) return false;
    if (open.context case final FileContext file) {
      _docks = dockTabs(file).length > 1 || file.report.errors + file.report.warnings > 0 || store.hasCodeDraft(file.kind, file.id);
    }
    return _docks;
  }

  /// The file in the middle. It stays while an address only turns the side
  /// column.
  DocumentRoute? get file => _file;

  /// The open file when it is the one with [id].
  DocumentRoute? openAs(DocumentKind kind, String id) => switch (_file) {
        final DocumentRoute file when file.kind == kind && file.documentId == id => file,
        _ => null,
      };

  /// The file that the lists mark: none while the Overview or the town is in
  /// its place.
  DocumentRoute? get marked => place == Place.overview || place == Place.town ? null : _file;

  /// The file that was open before this one.
  DocumentRoute? get before => _trail.lastOrNull;

  /// Why [route] shows no workspace; null when it does, or names none.
  Absence? get absence {
    final String? id = route.workspaceIdOrNull;
    if (id == null) return null;
    final bool server = ServerHub.isServerWorkspace(id);
    if (server && hub.serverOfWorkspace(id) == null) return Absence.unpaired;
    if (store.workspace?.id == id) return null;
    return _opening > 0 ? Absence.opening : Absence.gone;
  }

  Place get place {
    switch (route) {
      case HomeRoute():
        return Place.start;
      case PairRoute():
        return Place.pair;
      case NotFoundRoute():
        return absence == null ? Place.missing : Place.overview;
      case CitizensRoute():
        return absence == null ? Place.import : Place.overview;
      case _ when absence != null:
        return Place.overview;
      case _:
        if (comparing != null) return Place.compare;
        if (view.picked.length > 1 && view.side == SideTab.npcs && (!phone || view.showsPicked)) return Place.many;
        if (route is TownRoute) return Place.town;
        return route is WorkspaceRoute || _file == null ? Place.overview : Place.file;
    }
  }

  /// The `kind:id` of the file that Compare shows, or null.
  String? get comparing => switch (route) {
        SyncRoute(:final String? compare) => compare,
        _ => null,
      };

  /// Whether the side column and the dock belong to this page.
  bool get inWorkspace => route.workspaceIdOrNull != null && route is! CitizensRoute && absence == null;

  /// Whether the address asks for a list and not for a file: on a phone the
  /// list is the page then.
  bool get atList => route is NpcListRoute || route is RecordingListRoute || route is KindListRoute || route is SyncRoute;

  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  /// Tells everyone who reads the editor.
  void changed() {
    for (final void Function() listener in List<void Function()>.of(_listeners)) {
      listener();
    }
  }

  bool go(EditorRoute next, {bool replace = false}) => router.go(next, replace: replace);

  /// Opens the workspace [id] and goes to the file it had open last as soon
  /// as its files are known.
  void land(String id, {bool replace = false}) {
    go(NpcListRoute(id), replace: replace);
    _landing = id;
    _followStores();
  }

  /// The New dialog of the address closed without a file.
  void leaveNewFile() {
    if (_beforeNew != null) {
      router.back();
    } else if (route.workspaceIdOrNull case final String id) {
      go(_file ?? WorkspaceRoute(id), replace: true);
    }
  }

  /// Shows a changed file side by side with the server. Back leads to where
  /// it was asked for, also from the second file on.
  void compare(String key) {
    toasts.dismiss();
    if (store.workspace?.id case final String id) go(SyncRoute(id, compare: key), replace: comparing != null);
  }

  void leaveCompare() {
    if (comparing == null) return;
    if (_beforeCompare != null) {
      router.back();
    } else if (route.workspaceIdOrNull case final String id) {
      go(SyncRoute(id), replace: true);
    }
  }

  /// Hands the keyboard to the name of the file in the middle as soon as it
  /// stands there, or to the page in its place. A dialog or a drawer that
  /// closes in the same moment gives the focus back to its button first.
  void focusName({bool yields = false}) {
    _wantsName = true;
    _yields = yields;
    window.afterBuild(() => window.afterBuild(nameStands));
  }

  /// The header of a file came to the page.
  void nameStands() {
    if (_yields && window.hasFocus) _wantsName = false;
    if (!_wantsName) return;
    if (place == Place.file && !listFills) {
      window.focus(fileNameId, scrolls: false);
      _wantsName = !window.holdsFocus(fileNameId);
    } else if (_opening == 0) {
      window.focus(contentId, scrolls: false);
      _wantsName = false;
    }
  }

  /// Gives the focus to the first of [ids] that takes it when what had it
  /// went with a change.
  void keepFocus(List<String> ids) => window.afterBuild(() {
        for (final String id in ids) {
          if (window.hasFocus) return;
          window.focus(id, scrolls: false);
        }
      });

  /// Gives the focus to the page if what had it is gone. A dialog that closes
  /// in the same moment gives it back to its button first.
  void restFocus() => window.afterBuild(() => window.afterBuild(() {
        if (!window.hasFocus) focusName(yields: true);
      }));

  /// Moves on from a button that rests after its own press, to the first of
  /// [ids] that takes the focus.
  void moveOn(List<String> ids) => window.afterBuild(() {
        for (final String id in ids) {
          window.focus(id, scrolls: false);
          if (window.holdsFocus(id)) return;
        }
      });

  void _followStores() {
    toasts.look();
    moments.look(session);
    _keepFile();
    _showList();
    if (_landing != null && _landing == store.workspace?.id && _opening == 0) _land(_landing!);
    _news.look();
    changed();
  }

  /// The files of a paired server arrive after its workspace is open.
  void _land(String id) {
    final DocumentRoute? landing = this.landing;
    if (landing == null && session != null && !session!.catalogLoaded) return;
    _landing = null;
    final bool free = !window.hasFocus || window.holdsFocus(contentId);
    go(landing ?? WorkspaceRoute(id), replace: true);
    if (free) focusName();
  }

  void _arrive(EditorRoute next) {
    _landing = null;
    _wantsName = false;
    if (next is NewDocumentRoute && _last is! NewDocumentRoute) _beforeNew = _last;
    if (next case SyncRoute(compare: String _) when _last is! SyncRoute || (_last as SyncRoute).compare == null) _beforeCompare = _last;
    if (_last?.workspaceIdOrNull case final String left when left != next.workspaceIdOrNull) {
      toasts.dismiss();
      _left.clear();
    }
    if (_window != null && _last != null) restFocus();
    _last = next;
    _opening++;
    unawaited(services.show(next).whenComplete(() {
      _opening--;
      _followStores();
    }));
    view.enter(next.workspaceIdOrNull);
    view.sideDrawer = false;
    view.dockDrawer = false;
    view.picked = <String>{};
    view.showsPicked = false;
    _turnSide(next);
    _openFile(next);
    _news.look();
    changed();
  }

  void _turnSide(EditorRoute next) {
    switch (next) {
      case NpcListRoute():
        view.side = SideTab.npcs;
      case RecordingListRoute():
        view.side = SideTab.library;
        view.list = (kind: DocumentKind.recording, conversations: false);
      case KindListRoute(kind: DocumentKind.npc):
        view.side = SideTab.npcs;
      case KindListRoute(:final DocumentKind kind, :final bool conversations):
        view.side = SideTab.library;
        view.list = (kind: kind, conversations: conversations);
      case SyncRoute():
        view.side = SideTab.server;
      case _:
    }
  }

  void _openFile(EditorRoute next) {
    final DocumentRoute? last = _file;
    if (last != null && last.workspaceId != next.workspaceIdOrNull) {
      _file = null;
      _trail.clear();
    }
    if (next is! DocumentRoute) return;
    final bool other = last == null || last.kind != next.kind || last.documentId != next.documentId || last.workspaceId != next.workspaceId;
    if (other && last != null && last.workspaceId == next.workspaceId) {
      // Back to the file before is a step back, not a new one.
      if (_trail.lastOrNull case final DocumentRoute before when before.kind == next.kind && before.documentId == next.documentId) {
        _trail.removeLast();
      } else {
        _trail.add(last);
      }
    }
    if (next.tab case final String tab) view.fileTabs[next.kind] = tab;
    _file = next;
    if (_window != null) _showPreview();
    view.remember(documentKey(next.kind, next.documentId));
    if (!other) return;
    _toList = next;
    _showList();
    if (_window != null) focusName();
  }

  /// The Library follows the open file to the list that holds it. Which list
  /// holds a behavior shows only once it is loaded.
  void _showList() {
    final DocumentRoute? file = _toList;
    if (file == null || store.workspace?.id != file.workspaceId) return;
    final LibraryEntry? entry = store.libraryEntry(file.kind, file.documentId);
    if (entry == null) return;
    _toList = null;
    if (view.side == SideTab.server) return;
    if (file.kind == DocumentKind.npc) {
      view.side = SideTab.npcs;
      return;
    }
    final LibraryList list = (kind: file.kind, conversations: file.kind == DocumentKind.behavior && isConversation(this, entry));
    view
      ..side = SideTab.library
      ..list = specOf(list) == null ? null : list;
  }

  /// `?view=preview` of old links is a tab of the dock.
  void _showPreview() {
    final DocumentRoute? file = _file;
    if (file == null || file.view != ViewMode.preview || phone) return;
    view.dockTabs[file.kind] = 'preview';
    narrow ? view.dockDrawer = true : view.dockOpen = true;
  }

  /// A list address or a workspace without its own file shows the one that
  /// was open last, else the first NPC.
  void _keepFile() {
    if (_file != null || !inWorkspace) return;
    final DocumentRoute? landing = this.landing;
    if (landing == null) return;
    _file = landing;
    unawaited(session?.ensureLoaded(<DocumentRef>[DocumentRef(landing.kind, landing.documentId)]));
  }

  /// Where the open workspace starts: the file opened last, else its first
  /// NPC. Null while it has none.
  DocumentRoute? get landing {
    final String? workspaceId = store.workspace?.id;
    if (workspaceId == null) return null;
    for (final String key in view.recent) {
      final int colon = key.indexOf(':');
      final DocumentKind? kind = colon < 0 ? null : DocumentKind.parse(key.substring(0, colon));
      if (kind == null || store.libraryEntry(kind, key.substring(colon + 1)) == null) continue;
      return DocumentRoute(workspaceId, kind, key.substring(colon + 1));
    }
    final LibraryEntry? npc = store.library(DocumentKind.npc).firstOrNull;
    return npc == null ? null : DocumentRoute(workspaceId, DocumentKind.npc, npc.id);
  }

  /// Leaves a file that went: [next] opens in its place, or the overview.
  void dropFile(DocumentRoute? next) {
    final String? workspaceId = store.workspace?.id;
    _trail.removeWhere((DocumentRoute each) => store.libraryEntry(each.kind, each.documentId) == null);
    if (_file case final DocumentRoute gone) _left[documentKey(gone.kind, gone.documentId)] = gone;
    _file = null;
    if (workspaceId != null) go(next ?? WorkspaceRoute(workspaceId), replace: true);
  }

  /// Where the file [key] stood when it went, for the step that brings it
  /// back. Answers once.
  DocumentRoute? takeLeft(String key) => _left.remove(key);

  Future<void> dispose() async {
    mcp.dispose();
    services.removeListener(_followStores);
    moments.dispose();
    reports.dispose();
    toasts.dispose();
    questions.dispose();
    await _news.dispose();
    await _gone.cancel();
    await _leaves.cancel();
    router.dispose();
    await services.dispose();
  }
}

/// The id of the name in the header of the open file: a new file takes the
/// focus there.
const String fileNameId = 'file-name';

/// Hands the [Editor] down to every screen.
class EditorScope extends InheritedWidget {
  const EditorScope({required this.editor, required super.child, super.key});

  final Editor editor;

  static Editor of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<EditorScope>()!.editor;

  @override
  bool updateShouldNotify(EditorScope oldWidget) => !identical(oldWidget.editor, editor);
}

/// A part of the page that is built again only when what it reads has
/// changed. [read] gives a record of plain values, revisions and objects that
/// are replaced when they change; [also] holds what the caller passes in.
class Watch<T extends Object> extends StatefulWidget {
  const Watch({required this.read, required this.builder, this.also, super.key});

  final T Function(Editor editor) read;
  final Widget Function(BuildContext context, Editor editor, T value) builder;
  final Object? also;

  @override
  State<Watch<T>> createState() => _WatchState<T>();
}

class _WatchState<T extends Object> extends State<Watch<T>> {
  Editor? _editor;
  T? _value;
  Widget? _child;

  @override
  void didChangeDependencies() {
    _child = null;
    final Editor editor = EditorScope.of(context);
    if (identical(editor, _editor)) return;
    _editor?.removeListener(_look);
    _editor = editor..addListener(_look);
    _value = widget.read(editor);
  }

  @override
  void didUpdateWidget(Watch<T> oldWidget) {
    final T value = widget.read(_editor!);
    if (value != _value || widget.also != oldWidget.also) _child = null;
    _value = value;
  }

  void _look() {
    final T value = widget.read(_editor!);
    if (value == _value) return;
    setState(() {
      _value = value;
      _child = null;
    });
  }

  @override
  void dispose() => _editor?.removeListener(_look);

  // A host leaves a widget alone that is still the same object.
  @override
  Widget build(BuildContext context) => _child ??= widget.builder(context, _editor!, _value!);
}
