import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/editor_view.dart';
import '../../frame/same.dart';
import '../../logic/page/connection_words.dart';
import '../../logic/page/start_rows.dart';
import '../../model/document_kind.dart';
import '../../services/server/server_profiles.dart';
import '../../state/editor_store.dart' show StoreTabs;
import '../../state/workspace_repository.dart';
import '../../state/workspace_route.dart';
import 'examples.dart';
import 'start_facts.dart';
import 'start_figure.dart';
import 'start_lists.dart';

/// Where the editor opens: recent servers and workspaces, and the ways to a
/// first one.
class StartScreen extends StatefulWidget {
  const StartScreen({super.key});

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen> implements StartActs {
  static const List<String> _columns = <String>['start-ways', 'start-stored', 'start-figure'];

  /// A row has to keep the pointer for a moment before its character shows.
  static const Duration _rest = Duration(milliseconds: 150);
  static const double _shortWindow = 640, _phoneFigure = 240;

  Editor? _editor;
  late StartReader _facts;
  Timer? _wait;

  /// The row whose character shows, and the example that was pressed once.
  String? _shown, _pressed;

  /// The row that opened the window for files.
  String _reads = StartWays.folderId;
  bool _opening = false;

  static const BoxStyle _page = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.row, columnGap: Length.px(WorkSize.gap), grow: 1, minHeight: Length.zero, minWidth: Length.zero, padding: Insets.all(Length.px(WorkSize.gap)));
  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, minHeight: Length.zero, minWidth: Length.zero);
  static const BoxStyle _ways = BoxStyle(width: Length.px(224), shrink: 0), _stored = BoxStyle(width: Length.px(304), shrink: 1), _large = BoxStyle(grow: 1, basis: Length.px(240));
  static const BoxStyle _stack = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(WorkSize.gap), padding: Insets.all(Length.px(WorkSize.gap)));
  static const BoxStyle _above = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, height: Length.px(_phoneFigure));

  @override
  void didChangeDependencies() {
    if (_editor != null) return;
    final Editor editor = _editor = EditorScope.of(context);
    _facts = StartReader(editor.store, editor.host.settings, _look);
    editor.addListener(_ask);
    editor.window.afterBuild(() {
      if (mounted) editor.hub.probeServers();
    });
    _ask();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _editor?.removeListener(_ask);
  }

  void _look() {
    if (mounted) setState(() {});
  }

  /// Servers say how much is not applied, so they are all read. Of the other
  /// workspaces only the first one is, for its character.
  void _ask() {
    final Editor editor = _editor!;
    final List<ContinueRow> rows = continueRows(editor.hub.servers, editor.store.workspaces);
    for (final (int at, ContinueRow row) in rows.indexed) {
      final WorkspaceSummary? stored = row.workspace;
      if (stored != null && (at == 0 || stored.serverId != null || stored.name == examplesName)) _facts.ask(stored);
    }
  }

  // The character.

  static String _exampleKey(Example example) => 'example:${example.id}';

  StartCharacter? _characterOf(Editor editor, List<ContinueRow> rows, String key) {
    for (final Example example in Example.all) {
      if (_exampleKey(example) != key) continue;
      final WorkspaceSummary? stored = storedExamples(editor);
      final bool here = stored != null && (_facts[stored.id]?.npcs.contains(example.id) ?? false);
      return StartCharacter(key: key, name: example.name, place: '', look: example.summary, npcId: example.id, workspaceId: here ? stored.id : null, files: here ? null : Example.files, open: () => openExample(example));
    }
    final ContinueRow? row = rows.where((ContinueRow each) => each.key == key).firstOrNull;
    final WorkspaceSummary? stored = row?.workspace;
    final StartFacts? facts = stored == null ? null : _facts[stored.id];
    final String? npcId = facts?.npcId;
    if (stored == null || facts == null || npcId == null) return null;
    return StartCharacter(
      key: key,
      name: facts.npcName!,
      place: row!.name,
      look: facts.npc,
      npcId: npcId,
      workspaceId: stored.id,
      open: () => editor.go(DocumentRoute(stored.id, DocumentKind.npc, npcId)),
    );
  }

  StartCharacter? _character(Editor editor, List<ContinueRow> rows) {
    final String? shown = _shown;
    if (shown != null) {
      if (_characterOf(editor, rows, shown) case final StartCharacter character) return character;
    }
    final WorkspaceSummary? first = rows.firstOrNull?.workspace;
    if (first != null) {
      if (_facts[first.id] == null) return null;
      if (_characterOf(editor, rows, rows.first.key) case final StartCharacter character) return character;
    }
    return _characterOf(editor, rows, _exampleKey(Example.shown.first));
  }

  @override
  void rest(ContinueRow row) {
    if (row.workspace case final WorkspaceSummary stored) _facts.ask(stored);
    _showSoon(row.key);
  }

  @override
  void look(Example example) => _showSoon(_exampleKey(example));

  void _showSoon(String key) {
    _wait?.cancel();
    _wait = Timer(_rest, () {
      if (mounted && _shown != key) setState(() => _shown = key);
    });
  }

  @override
  void leave() => _wait?.cancel();

  // The ways in.

  @override
  void pair([String code = '', String? serverId]) => _editor!.go(PairRoute(code, serverId));

  @override
  void openFolder() {
    _reads = StartWays.folderId;
    unawaited(_editor!.actions.openFolder());
  }

  @override
  void openZip() {
    _reads = StartWays.zipId;
    unawaited(_editor!.actions.openZip());
  }

  @override
  void openBlank() => _once((Editor editor) async {
        final WorkspaceSnapshot made = await editor.store.createWorkspace(_freeName(editor, 'New workspace'));
        editor
          ..go(WorkspaceRoute(made.id))
          ..actions.newFile(const NewFile(kind: DocumentKind.npc));
      });

  @override
  void openImport() => _editor!.go(const CitizensRoute());

  @override
  void press(Example example) {
    final Editor editor = _editor!;
    final String key = _exampleKey(example);
    // On a phone the character is above the list and mostly out of sight.
    if (editor.phone || (_pressed == key && _shown == key)) {
      openExample(example);
      return;
    }
    _wait?.cancel();
    setState(() => _shown = _pressed = key);
  }

  @override
  void openExample([Example? example]) => _once((Editor editor) => openExamples(editor, id: example?.id));

  /// A second press while a workspace is made would make another one.
  void _once(Future<void> Function(Editor editor) act) {
    if (_opening) return;
    _opening = true;
    unawaited(act(_editor!).whenComplete(() => _opening = false));
  }

  static String _freeName(Editor editor, String name) {
    final Set<String> taken = <String>{for (final WorkspaceSummary each in editor.store.workspaces) each.name};
    if (!taken.contains(name)) return name;
    int number = 2;
    while (taken.contains('$name $number')) {
      number++;
    }
    return '$name $number';
  }

  // The page.

  bool _key(KeyPress press, String column) {
    if (press.typing) return false;
    final PageWindow window = _editor!.window;
    switch (press.key) {
      case BoxKey.arrowLeft || BoxKey.arrowRight:
        final int next = _columns.indexOf(column) + (press.key == BoxKey.arrowLeft ? -1 : 1);
        if (next < 0 || next >= _columns.length) return false;
        window.moveFocus(<String>[_columns[next]], 1);
      case BoxKey.arrowDown:
        window.moveFocus(<String>[column], 1);
      case BoxKey.arrowUp:
        window.moveFocus(<String>[column], -1);
      case _:
        return false;
    }
    return true;
  }

  Widget _box(String id, List<BoxStyle> styles, List<Widget> children) => StyledBox(id: id, onKey: (KeyPress press) => _key(press, id), styles: styles, children: children);

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: _read,
        also: (_shown, _facts.revision),
        builder: (BuildContext context, Editor editor, _Facts now) {
          final List<ContinueRow> rows = continueRows(editor.hub.servers, editor.store.workspaces);
          final StartCharacter? character = now.phone && now.short ? null : _character(editor, rows);
          final Widget ways = StartWays(acts: this, first: now.first, paired: editor.hub.servers.isNotEmpty, reading: now.reading, reads: _reads, folders: editor.computer.picksFolders);
          final Widget examples = StartExamples(acts: this, shown: _shown ?? character?.key);
          final Widget stored = StartStored(acts: this, rows: rows, first: now.first, facts: _facts);
          if (now.phone) {
            return WorkScroll(
              child: StyledBox(styles: const <BoxStyle>[
                _stack
              ], children: <Widget>[
                if (character != null) StyledBox(id: _columns[2], styles: const <BoxStyle>[_above], children: <Widget>[StartFigure(character)]),
                WorkIsland(id: _columns[1], children: <Widget>[stored]),
                WorkIsland(id: _columns[0], children: <Widget>[ways]),
                WorkIsland(children: <Widget>[examples]),
              ]),
            );
          }
          return StyledBox(styles: const <BoxStyle>[
            _page
          ], children: <Widget>[
            _box(_columns[0], const <BoxStyle>[_column, _ways], <Widget>[
              WorkIsland(fills: true, children: <Widget>[ways, examples]),
            ]),
            _box(_columns[1], const <BoxStyle>[_column, _stored], <Widget>[
              WorkIsland(fills: true, children: <Widget>[stored]),
            ]),
            _box(_columns[2], const <BoxStyle>[_column, _large], <Widget>[if (character != null) StartFigure(character)]),
          ]);
        },
      );

  static _Facts _read(Editor editor) {
    final bool stored = editor.hub.servers.isNotEmpty || editor.store.workspaces.isNotEmpty || editor.store.deleted != null || editor.store.deletedElsewhere != null;
    return (
      first: !stored && editor.store.workspacesListed && editor.store.listProblem == null,
      listed: editor.store.workspacesListed,
      problem: editor.store.listProblem,
      servers: Same(<Object?>[for (final ServerProfile server in editor.hub.servers) ...<Object?>[server.id, server.name, serverState(editor.hub.status(server.id)).$1]]),
      workspaces: Same(<Object?>[for (final WorkspaceSummary each in editor.store.workspaces) ...<Object?>[each.id, each.name, each.documentCount, each.generation]]),
      deleted: editor.store.deleted?.id,
      gone: editor.store.deletedElsewhere,
      reading: editor.view.reading,
      phone: editor.phone,
      short: editor.window.height < _shortWindow,
    );
  }
}

typedef _Facts = ({bool first, bool listed, String? problem, Same servers, Same workspaces, String? deleted, String? gone, int? reading, bool phone, bool short});
