import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/editor_scope.dart';
import '../../logic/page/connection_words.dart';
import '../../logic/page/import_plan.dart';
import '../../logic/plural.dart';
import '../../parts/fold_group.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/json_field.dart' show FaultLine;
import '../../parts/pick/pick_field.dart' show Pick;
import '../../services/server/connection_status.dart';
import '../../services/server/server_imports.dart';
import '../../services/server/server_profiles.dart';
import '../../services/server/transport.dart' show ConnectionPath;
import '../../state/workspace_route.dart';
import '../pair/pair_return.dart';
import '../server/fact_row.dart';
import 'import_desk.dart';

/// Under which the open groups of the import are kept.
const String importState = 'import';

/// A folded part of a step, which stays open or closed while the page is
/// open.
Widget importGroup(Editor editor, String id, String label, Widget Function() builder, {int? count, bool opens = false}) {
  final Map<String, bool> open = editor.view.fileState(importState).open;
  final bool shows = open[id] ?? opens;
  return FoldGroup(
    id: 'import-$id',
    label: label,
    open: shows,
    onToggle: (bool next) => editor.view.change(() => open[id] = next),
    marks: <Widget>[if (count != null) WorkCount(count, label: '$count')],
    builder: builder,
  );
}

/// Where the files come from. A press on a source goes on to its files.
class SourceStep extends StatelessWidget {
  const SourceStep(this.desk, {this.workspaceId, super.key});

  final ImportDesk desk;
  final String? workspaceId;

  static final Map<ImportSource, IconData> _icons = <ImportSource, IconData>{
    ImportSource.citizens: ArcaneIcon.users,
    ImportSource.shopkeepers: ArcaneIcon.store,
    ImportSource.dtlTraders: ArcaneIcon.store,
    ImportSource.denizen: ArcaneIcon.scrollText,
    ImportSource.server: ArcaneIcon.server,
  };

  static const BoxStyle _apart = BoxStyle(padding: Insets.symmetric(vertical: Length.px(4)));

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    final bool blocked = !desk.ready(ImportSource.server);
    return StyledBox(children: <Widget>[
      _list('Import from', <Widget>[
        for (final ImportSource each in ImportSource.values)
          if (!each.onServer) _row(each),
        if (workspaceId != null && editor.advanced) WorkRow(id: 'import-gloss', name: 'Gloss bundle', leading: ArcaneIcon.package(size: IconSize.sm), onTap: () => unawaited(editor.actions.importGloss())),
      ]),
      WorkHeading(_onServer, tag: BoxTag.h3, actions: <Widget>[
        if (blocked) Button.outline(label: desk.paired ? 'Pair again' : 'Pair a server', size: ButtonSize.sm, onPressed: () => pairFor(editor, CitizensRoute(workspaceId: workspaceId), serverId: desk.paired ? desk.server.server?.id : null)),
      ]),
      if (blocked && desk.paired) const Fact('This pairing cannot import'),
      _list(_onServer, <Widget>[
        for (final ImportSource each in ImportSource.values)
          if (each.onServer) _row(each),
      ]),
    ]);
  }

  static const String _onServer = 'On a paired server';

  static Widget _list(String label, List<Widget> rows) => WorkList(label: label, children: <Widget>[
        for (final Widget each in rows) StyledBox(styles: const <BoxStyle>[_apart], children: <Widget>[each]),
      ]);

  Widget _row(ImportSource source) => WorkRow(
        id: 'import-${source.name}',
        name: source.label,
        leading: _icons[source]!(size: IconSize.sm),
        active: desk.chosen && source == desk.source,
        marks: <Widget>[if (desk.facts(source) != null) const WorkMark('Converted', icon: ArcaneIcon.check, tone: WorkTone.success)],
        disabled: !desk.ready(source),
        onTap: () {
          desk.choose(source);
          desk.goTo(1);
        },
      );
}

/// The files of the chosen source.
class FilesStep extends StatelessWidget {
  const FilesStep(this.desk, {super.key});

  final ImportDesk desk;

  static const BoxStyle _notes = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(4), padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(6)));

  bool get _busy => desk.busy != null || desk.server.busy != null;

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    final List<Widget> files = switch (desk.source) {
      ImportSource.citizens => <Widget>[_citizens('saves.yml')],
      ImportSource.shopkeepers => <Widget>[
          _file(id: 'import-shops', label: 'save.yml', file: desk.shopSave, pick: () => desk.pickShops(config: false)),
          _config(),
          _citizens('Citizens save', tip: 'Links the shops to their NPCs.'),
        ],
      ImportSource.dtlTraders => <Widget>[
          _row(
            id: 'import-traders',
            label: 'Trader files',
            tip: 'The files under plugins/dtlTraders.',
            shown: desk.traders.isEmpty ? null : countOf(desk.traders.length, 'file'),
            detail: <String>[for (final SourceFile each in desk.traders) each.name].join(', '),
            pick: desk.pickTraders,
          ),
          _citizens('Citizens save', tip: 'Links the shops to their NPCs.'),
        ],
      ImportSource.denizen => <Widget>[
          _row(
            id: 'import-denizen',
            label: 'Folder',
            tip: 'plugins/Denizen of your server.',
            shown: desk.denizenName,
            detail: _denizenLine(),
            what: 'Choose folder',
            pick: desk.pickDenizen,
          ),
          _citizens('Citizens save', tip: 'Binds the scripts to their NPCs.'),
        ],
      ImportSource.server => const <Widget>[],
    };
    return StyledBox(children: <Widget>[
      if (desk.source.onServer) _server(editor),
      if (files.isNotEmpty) WorkProperties(children: files),
      if (desk.source == ImportSource.server)
        importGroup(editor, 'upload', 'Upload instead', () => WorkProperties(children: <Widget>[
              _citizens('Citizens save'),
              _file(id: 'import-shops', label: 'Shopkeepers save', file: desk.shopSave, pick: () => desk.pickShops(config: false), remove: () => desk.setShops(null, config: false)),
              _config(label: 'Shopkeepers config'),
            ])),
      if (desk.source != ImportSource.shopkeepers && desk.source != ImportSource.denizen) importGroup(editor, 'worlds', 'World mappings', _worlds, opens: desk.worldsProblem != null),
      StyledBox(styles: const <BoxStyle>[
        _notes
      ], children: <Widget>[
        if (desk.tradersSkipped.isNotEmpty && desk.source == ImportSource.dtlTraders)
          FaultLine('Skipped ${namesLine(desk.tradersSkipped)}: not ${desk.tradersSkipped.length == 1 ? 'a dtlTraders file' : 'dtlTraders files'}', tone: WorkTone.warning),
        for (final String problem in desk.uploadProblems) FaultLine(problem),
        if (desk.source.onServer && desk.server.nothing) const FaultLine('The server has no import yet.', tone: WorkTone.neutral),
        if (desk.failure ?? (desk.source.onServer ? desk.server.failure : null) case final String failure) FaultLine(failure),
      ]),
    ]);
  }

  String _denizenLine() {
    if (desk.denizen == null) return '';
    final int flags = desk.denizen!.input.playerFlags.length + (desk.denizen!.input.serverFlags == null ? 0 : 1);
    return <String>[countOf(desk.denizen!.scripts, 'script'), if (flags > 0) countOf(flags, 'flag file')].join(', ');
  }

  Widget _citizens(String label, {String? tip}) =>
      _file(id: 'import-citizens', label: label, tip: tip, file: desk.citizens, pick: desk.pickCitizens, remove: desk.source == ImportSource.citizens ? null : () => desk.setCitizens(null));

  Widget _config({String label = 'config.yml'}) =>
      _file(id: 'import-shop-config', label: label, tip: 'Sets the currency.', file: desk.shopConfig, pick: () => desk.pickShops(config: true), remove: () => desk.setShops(null, config: true));

  Widget _file({required String id, required String label, required SourceFile? file, required Future<void> Function() pick, VoidCallback? remove, String? tip}) =>
      _row(id: id, label: label, tip: tip, shown: file?.name, detail: file == null ? '' : formatSize(file.bytes.length), pick: pick, remove: remove);

  /// One place for files: what is in it, and the button that chooses. Only
  /// what the source can do without has [remove].
  Widget _row({required String id, required String label, required String? shown, required String detail, required Future<void> Function() pick, VoidCallback? remove, String? tip, String what = 'Choose'}) {
    final String limit = desk.source.onServer && desk.server.path == ConnectionPath.relay ? 'At most ${formatSize(relayUploadBytes)}' : '';
    return WorkProperty(
      label: label,
      tip: tip,
      tipHref: switch (desk.source) {
        ImportSource.shopkeepers => Docs.shopkeepers,
        ImportSource.dtlTraders => Docs.dtlTraders,
        ImportSource.denizen => Docs.denizen,
        ImportSource.citizens || ImportSource.server => Docs.citizens,
      }
          .url,
      controlId: id,
      control: FactLine(
        Fact(shown == null ? (limit.isEmpty ? 'None' : limit) : <String>[shown, if (detail.isNotEmpty) detail].join(', ')),
        act: Button.outline(id: id, label: shown == null ? what : 'Choose another', semanticLabel: '${shown == null ? what : 'Choose another'}: $label', size: ButtonSize.sm, disabled: _busy, onPressed: () => unawaited(pick())),
      ),
      tools: <Widget>[
        if (shown != null && remove != null) IconButton(icon: ArcaneIcon.x(size: IconSize.sm), size: ButtonSize.iconSm, tooltip: 'Remove $shown', disabled: _busy, onPressed: remove),
      ],
    );
  }

  Widget _worlds() => WorkProperties(children: <Widget>[
        WorkProperty(
          label: 'Renamed worlds',
          controlId: 'import-worlds',
          tip: 'One a line: the name in the save, then the name now. The NPCs move there.',
          tipHref: Docs.citizens.url,
          problem: desk.worldsProblem,
          wide: true,
          control: WorkText(id: 'import-worlds', value: desk.worlds, maxLines: 4, code: true, placeholder: 'old_world=new_world', disabled: _busy, onChanged: desk.setWorlds),
        ),
      ]);

  Widget _server(Editor editor) {
    final List<ServerProfile> servers = editor.hub.servers;
    final ServerProfile? server = desk.server.server;
    if (server == null) return const StyledBox();
    final ConnectionStatus link = editor.hub.link(server.id);
    final bool paired = link.phase != ConnectionPhase.needsPairing;
    final (String words, WorkTone tone) = serverState(link);
    final String reason = stateReason(link);
    return WorkProperties(children: <Widget>[
      WorkProperty(
        label: 'Server',
        controlId: servers.length > 1 ? 'import-to' : null,
        note: reason.isEmpty ? null : reason,
        control: FactLine(
          servers.length > 1
              ? ChoiceField<String>(id: 'import-to', label: 'Server', value: server.id, beside: false, disabled: _busy, options: <Pick<String>>[for (final ServerProfile each in servers) Pick<String>(each.id, each.name)], onChanged: desk.server.choose)
              : Fact(server.name),
          act: StateWord(words, tone),
        ),
        tools: <Widget>[
          if (paired && desk.server.allowed) ...<Widget>[
            if (link.phase == ConnectionPhase.offline) Button.outline(label: 'Connect', size: ButtonSize.sm, onPressed: () => unawaited(editor.hub.connect(server.id))),
            if (link.phase == ConnectionPhase.reconnecting || link.phase == ConnectionPhase.refused) Button.outline(label: 'Try now', size: ButtonSize.sm, onPressed: editor.hub.connection(server.id).retryNow),
          ] else
            Button.outline(label: 'Pair again', size: ButtonSize.sm, onPressed: () => pairFor(editor, editor.route, serverId: server.id)),
        ],
      ),
      if (editor.advanced)
        WorkProperty(
          label: 'On collision',
          controlId: 'import-collision',
          tip: 'What the server does with an NPC of this save that is installed already.',
          tipHref: Docs.liveImports.url,
          control: ChoiceField<String>(
            id: 'import-collision',
            label: 'On collision',
            value: desk.server.mode,
            beside: false,
            disabled: _busy,
            options: const <Pick<String>>[Pick<String>('reject', 'Refuse'), Pick<String>('replace', 'Replace the earlier import'), Pick<String>('duplicate', 'Install a second copy')],
            onChanged: (String mode) => desk.editServer(() => desk.server.mode = mode),
          ),
        ),
      if (editor.advanced && desk.server.mode == 'duplicate')
        WorkProperty(
          label: 'Copy label',
          controlId: 'import-copy-label',
          control: WorkText(id: 'import-copy-label', value: desk.server.label, placeholder: 'town-copy', disabled: _busy, onChanged: (String label) => desk.editServer(() => desk.server.label = label)),
        ),
    ]);
  }
}
