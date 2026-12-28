import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/same.dart';
import '../../logic/page/import_plan.dart';
import '../../services/server/connection_status.dart';
import '../../services/server/server_profiles.dart';
import '../../state/server_hub.dart';
import '../../state/workspace_route.dart';
import '../overview/page_bar.dart';
import 'import_desk.dart';
import 'import_files.dart';
import 'import_review.dart';

/// Takes over the files of other plugins, into a new workspace or into the
/// one with [workspaceId].
class ImportScreen extends StatefulWidget {
  const ImportScreen({this.workspaceId, super.key});

  final String? workspaceId;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  static const String _heading = 'import-step';

  late final Editor _editor;
  bool _begun = false;
  int? _seen;

  @override
  void didChangeDependencies() {
    if (_begun) return;
    _begun = true;
    _editor = EditorScope.of(context);
    final ImportDesk desk = ImportDesk.of(_editor);
    _editor.window.afterBuild(() {
      if (!mounted) return;
      _editor.view.change(() => _editor.view.openImport = null);
      if (desk.source.onServer) desk.server.connect();
    });
  }

  @override
  void dispose() {
    final ImportDesk desk = ImportDesk.of(_editor);
    _editor.window.afterBuild(() => _editor.view.change(() => _editor.view.openImport = desk.unopened ? () => unawaited(desk.openWorkspace()) : null));
  }

  /// Another step puts the focus on its heading, so that the keys and a
  /// screen reader go on there.
  void _follow(int step) {
    final int? seen = _seen;
    _seen = step;
    if (seen != null && seen != step) _editor.window.afterBuild(() => _editor.window.focus(_heading));
  }

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);
  static const BoxStyle _across = BoxStyle(display: BoxDisplay.flex, grow: 1, minWidth: Length.zero, minHeight: Length.zero);
  static const BoxStyle _steps = BoxStyle(width: Length.px(220), shrink: 0, padding: Insets.all(Length.px(6)));
  static const BoxStyle _title = BoxStyle(fontSize: Length.px(16), weight: 600, margin: Insets.all(Length.zero), padding: Insets.all(Length.px(8)), outline: BoxLine.none);
  static const BoxStyle _actions = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, justify: BoxAlign.end, columnGap: Length.px(8), rowGap: Length.px(8), padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(8)), shrink: 0);
  static const BoxStyle _reason = BoxStyle(grow: 1, basis: Length.zero, minWidth: Length.zero, fontSize: Length.px(12), textAlign: TextAlign.end);
  static const BoxStyle _wide = BoxStyle(basis: Length.px(160));

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: _read,
        also: widget.workspaceId,
        builder: (BuildContext context, Editor editor, _Facts now) {
          final ImportDesk desk = ImportDesk.of(editor);
          final int step = now.step;
          _follow(step);
          final BoxLine line = BoxLine(1, WorkColors.of(context).border);
          final String title = step == 1 ? 'Files from ${desk.source == ImportSource.server ? desk.server.server?.name ?? 'the server' : desk.source.label}' : importSteps[step];
          return StyledBox(styles: const <BoxStyle>[
            _fill
          ], children: <Widget>[
            WorkDrop(label: 'Use here', onFiles: (List<PageFile> files) => unawaited(desk.take(files))),
            PageBar('Import', back: () => _leave(editor), backLabel: widget.workspaceId == null ? 'All workspaces' : 'All files'),
            StyledBox(styles: const <BoxStyle>[
              _across
            ], children: <Widget>[
              if (!now.phone)
                StyledBox(tag: BoxTag.nav, semantics: const BoxSemantics(label: 'Steps'), styles: <BoxStyle>[
                  _steps,
                  BoxStyle(border: BoxLines.only(right: line)),
                ], children: <Widget>[
                  _StepList(desk, step),
                ]),
              StyledBox(styles: const <BoxStyle>[
                _fill
              ], children: <Widget>[
                WorkScroll(
                  key: ValueKey<int>(step),
                  id: 'import',
                  maxWidth: 720,
                  padding: 4,
                  child: StyledBox(children: <Widget>[
                    StyledBox(id: _heading, tag: BoxTag.h2, tabIndex: -1, styles: const <BoxStyle>[
                      _title
                    ], children: <Widget>[
                      TextRun(now.phone ? '${step + 1} of ${importSteps.length}: $title' : title),
                    ]),
                    switch (step) {
                      0 => SourceStep(desk, workspaceId: widget.workspaceId),
                      1 => FilesStep(desk),
                      2 => ReviewStep(desk),
                      _ => ResultStep(desk),
                    },
                  ]),
                ),
                if (step > 0)
                  StyledBox(styles: <BoxStyle>[
                    _actions,
                    BoxStyle(border: BoxLines.only(top: line)),
                  ], children: _bar(editor, desk, step)),
              ]),
            ]),
          ]);
        },
      );

  void _leave(Editor editor) => editor.go(switch (widget.workspaceId) {
        final String id => WorkspaceRoute(id),
        null => const HomeRoute(),
      });

  // What the bar under a step offers. The way on is last.

  List<Widget> _bar(Editor editor, ImportDesk desk, int step) {
    final bool idle = desk.busy == null && desk.server.busy == null;
    final String waits = step == 1 ? _waits(desk) : '';
    final Widget back = Button.outline(label: 'Back', size: ButtonSize.sm, disabled: !idle, onPressed: () => desk.goTo(step - 1));
    return <Widget>[
      back,
      StyledBox.text(waits, styles: <BoxStyle>[_reason, if (waits.isNotEmpty) _wide, BoxStyle(color: WorkColors.of(context).muted)], semantics: const BoxSemantics(role: BoxRole.status)),
      ...switch ((step, desk.source.onServer)) {
        (1, _) => _files(desk, idle),
        (2, false) => <Widget>[_go('import-next', 'Next', idle, () => desk.goTo(3))],
        (2, true) => <Widget>[if (desk.server.review?.state == 'staged') _go('import-install', 'Install', idle, () => unawaited(desk.install()), busy: desk.server.busy)],
        (_, true) => <Widget>[
            Button.destructive(id: 'import-undo', label: 'Undo on the server', loadingLabel: desk.server.busy ?? '', loading: desk.server.busy != null, size: ButtonSize.sm, disabled: !idle, onPressed: () => unawaited(desk.undoOnServer())),
            _go('import-open', 'Open server', idle, desk.openServer),
          ],
        (_, false) => _made(editor, desk, idle),
      },
    ];
  }

  static Widget _go(String id, String label, bool ready, VoidCallback act, {String? busy}) => Button.primary(id: id, label: label, loadingLabel: busy ?? '', loading: busy != null, size: ButtonSize.sm, disabled: !ready, onPressed: act);

  static Widget _also(String id, String label, bool ready, VoidCallback act) => Button.outline(id: id, label: label, size: ButtonSize.sm, disabled: !ready, onPressed: act);

  /// Why Convert waits, or how far it is.
  static String _waits(ImportDesk desk) {
    if (desk.progress case (final int done, final int total)) return '${desk.busy ?? 'Converting'} $done of $total';
    if (desk.server.sent case (final int at, final int total)) return 'Sending file $at of $total';
    return desk.server.busy ?? desk.busy ?? desk.waitsFor ?? '';
  }

  static List<Widget> _files(ImportDesk desk, bool idle) => <Widget>[
        if (desk.busy != null) _also('import-stop', 'Stop', true, desk.stop),
        if (desk.source.onServer) _also('import-check', 'Check server', idle && desk.server.online && desk.server.allowed, () => unawaited(desk.check())),
        _go('import-convert', 'Convert', idle && desk.waitsFor == null, () => unawaited(desk.convert())),
      ];

  List<Widget> _made(Editor editor, ImportDesk desk, bool idle) => <Widget>[
        _also('import-more', 'Add a source', idle, () => desk.goTo(0)),
        _also('import-export', 'Export zip', idle, () => unawaited(desk.export())),
        if (desk.paired) _also('import-send', 'Send to a server', idle, () => unawaited(desk.openWorkspace(sends: true))),
        if (widget.workspaceId != null && editor.store.workspace != null) _also('import-into', 'Into this workspace', idle, () => unawaited(desk.intoWorkspace())),
        _go('import-open', 'Open workspace', idle, () => unawaited(desk.openWorkspace()), busy: desk.busy),
      ];

  static _Facts _read(Editor editor) {
    final ImportDesk desk = ImportDesk.of(editor);
    final ServerHub hub = editor.hub;
    final int last = desk.last;
    return (
      desk: desk.revision,
      step: desk.step > last ? last : desk.step,
      phone: editor.phone,
      advanced: editor.advanced,
      link: desk.server.connection?.status,
      servers: Same(<Object?>[for (final ServerProfile each in hub.servers) ...<Object?>[each.id, each.name, hub.hasToken(each.id)]]),
      open: Object.hashAllUnordered(editor.view.fileState(importState).open.entries.map((MapEntry<String, bool> each) => Object.hash(each.key, each.value))),
      workspace: editor.store.workspace?.id,
    );
  }
}

typedef _Facts = ({int desk, int step, bool phone, bool advanced, ConnectionStatus? link, Same servers, int open, String? workspace});

/// The way through the import. A step opens as soon as it has something to
/// show.
class _StepList extends StatelessWidget {
  const _StepList(this.desk, this.step);

  final ImportDesk desk;
  final int step;

  static const BoxStyle _number = BoxStyle(display: BoxDisplay.block, width: Length.px(16), textAlign: TextAlign.center, tabularFigures: true, fontSize: Length.px(12), shrink: 0);

  @override
  Widget build(BuildContext context) => WorkList(label: 'Steps', children: <Widget>[
        for (final (int at, String name) in importSteps.indexed)
          WorkRow(
            id: 'step-$at',
            name: name,
            note: at == 0 && desk.chosen ? desk.source.label : null,
            leading: StyledBox.text('${at + 1}', tag: BoxTag.span, styles: <BoxStyle>[_number, BoxStyle(color: WorkColors.of(context).muted)]),
            active: at == step,
            disabled: at > (desk.chosen || desk.unopened ? desk.last : 0) || desk.busy != null || desk.server.busy != null,
            onTap: () => desk.goTo(at),
          ),
      ]);
}
