import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/data_folder_export.dart' show serverFolder;
import '../../logic/page/import_plan.dart';
import '../../logic/plural.dart';
import '../../parts/face.dart';
import '../../parts/fold_group.dart';
import '../../parts/form/json_field.dart' show FaultLine;
import '../../services/server/server_imports.dart';
import '../server/fact_row.dart';
import 'import_desk.dart';
import 'import_files.dart';
import 'import_words.dart';

/// The one line that says what came out.
class ImportCounts extends StatelessWidget {
  const ImportCounts(this.words, {this.state, super.key});

  final String words;
  final Widget? state;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(12), rowGap: Length.px(4), padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(6)));
  static const BoxStyle _words = BoxStyle(weight: 500, minWidth: Length.zero, wordBreaking: WordBreaking.anywhere);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        ?state,
        StyledBox.text(words, tag: BoxTag.p, styles: const <BoxStyle>[_words, BoxStyle(margin: Insets.all(Length.zero))]),
      ]);
}

/// Sentences of a report, one under the other.
class ImportLines extends StatelessWidget {
  const ImportLines(this.lines, {this.label = '', super.key});

  final List<String> lines;
  final String label;

  static const int _most = 500;
  static const BoxStyle _list = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(4), margin: Insets.all(Length.zero), padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(4)));
  static const BoxStyle _line = BoxStyle(display: BoxDisplay.block, leading: 1.4, minWidth: Length.zero, wordBreaking: WordBreaking.anywhere);

  @override
  Widget build(BuildContext context) => StyledBox(tag: BoxTag.ul, semantics: BoxSemantics(label: label), styles: const <BoxStyle>[
        _list
      ], children: <Widget>[
        for (final String line in lines.take(_most)) StyledBox.text(line, tag: BoxTag.li, styles: const <BoxStyle>[_line]),
        if (lines.length > _most) StyledBox.text('${lines.length - _most} more in report.json', tag: BoxTag.li, styles: <BoxStyle>[_line, BoxStyle(color: WorkColors.of(context).muted)]),
      ]);
}

/// What a conversion made, or what the server made of it.
class ReviewStep extends StatelessWidget {
  const ReviewStep(this.desk, {super.key});

  final ImportDesk desk;

  /// As many lines as show without a press.
  static const int _fewLines = 20;

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    return StyledBox(children: desk.source.onServer ? _server(editor) : _own(editor, desk.facts(desk.source)));
  }

  List<Widget> _own(Editor editor, ImportFacts? made) {
    if (made == null) return const <Widget>[];
    final List<ImportedNpc> npcs = made.characters;
    return <Widget>[
      ImportCounts(createdLine(kindCounts(made.files.keys))),
      if (npcs.isNotEmpty) importGroup(editor, 'npcs', 'NPCs', count: npcs.length, opens: true, () => _Faces(npcs)),
      for (final (String id, String title, List<String> lines) in <(String, String, List<String>)>[('repairs', 'Need a repair', made.repairs), ('not-converted', 'Not converted', made.notConverted), ('warnings', 'Warnings', made.warnings)])
        if (lines.isNotEmpty) importGroup(editor, id, title, count: lines.length, opens: lines.length <= _fewLines, () => ImportLines(lines, label: title)),
      if (editor.advanced) ...<Widget>[
        for (final ImportTable table in made.tables)
          if (table.rows.isNotEmpty)
            importGroup(editor, 'table-${table.title}', table.title, () => WorkProperties(children: <Widget>[for (final (String name, int count) in table.rows) WorkProperty(label: name, control: Fact('$count'))])),
        if (made.unread.isNotEmpty) importGroup(editor, 'unread', 'Files not read', count: made.unread.length, () => ImportLines(made.unread, label: 'Files not read')),
        WorkProperties(children: <Widget>[WorkProperty(label: 'Import id', control: Fact.code(made.id))]),
      ],
    ];
  }

  List<Widget> _server(Editor editor) {
    final ImportReview? review = desk.server.review;
    if (review == null) return const <Widget>[];
    final List<String> issues = serverIssues(review);
    return <Widget>[
      ServerImportState(review),
      if (desk.server.failure case final String failure) ImportFault(failure),
      if (issues.isNotEmpty) importGroup(editor, 'problems', 'Problems', count: issues.length, opens: issues.length <= _fewLines, () => ImportLines(issues, label: 'Problems')),
      if (editor.advanced) ...<Widget>[
        if (review.lines.isNotEmpty) importGroup(editor, 'server-report', 'Server report', () => ImportLines(review.lines, label: 'Server report')),
        if (review.importId case final String id) WorkProperties(children: <Widget>[WorkProperty(label: 'Import id', control: Fact.code(id))]),
      ],
    ];
  }
}

/// The NPCs that come over, side by side. More of them show on a press, so
/// that a save with thousands draws no thousand faces at once.
class _Faces extends StatefulWidget {
  const _Faces(this.npcs);

  final List<ImportedNpc> npcs;

  @override
  State<_Faces> createState() => _FacesState();
}

class _FacesState extends State<_Faces> {
  static const int _page = 60;
  static const BoxStyle _grid = BoxStyle(display: BoxDisplay.grid, columns: <Track>[Track.fitting(Length.px(150))], columnGap: Length.px(8), rowGap: Length.px(4), margin: Insets.all(Length.zero), padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(4)));
  static const BoxStyle _npc = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(8), minHeight: Length.px(24), minWidth: Length.zero);
  static const BoxStyle _name = BoxStyle(minWidth: Length.zero, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true);
  static const BoxStyle _more = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(4), vertical: Length.px(4)));

  int _shown = _page;

  @override
  Widget build(BuildContext context) {
    final int left = widget.npcs.length - _shown;
    return StyledBox(children: <Widget>[
      StyledBox(tag: BoxTag.ul, semantics: const BoxSemantics(label: 'NPCs'), styles: const <BoxStyle>[
        _grid
      ], children: <Widget>[
        for (final ImportedNpc npc in widget.npcs.take(_shown))
          StyledBox(key: ValueKey<String>(npc.id), tag: BoxTag.li, styles: const <BoxStyle>[
            _npc
          ], children: <Widget>[
            Face(skin: npc.texture, texture: npc.texture, body: npc.body, uuid: npc.uuid),
            StyledBox.text(npc.name, tag: BoxTag.span, title: npc.name, styles: const <BoxStyle>[_name]),
          ]),
      ]),
      if (left > 0)
        StyledBox(styles: const <BoxStyle>[
          _more
        ], children: <Widget>[
          Button.ghost(label: 'Show ${left < _page ? left : _page} more', size: ButtonSize.sm, onPressed: () => setState(() => _shown += _page)),
        ]),
    ]);
  }
}

/// How far a server is with its import, and what it holds.
class ServerImportState extends StatelessWidget {
  const ServerImportState(this.review, {super.key});

  final ImportReview review;

  @override
  Widget build(BuildContext context) => ImportCounts(
        serverCountsLine(review),
        state: StateWord(importStateLabel(review.state), review.state == 'applied' ? WorkTone.success : (review.state == 'staged' ? WorkTone.accent : WorkTone.neutral)),
      );
}

/// Why a step of the server went wrong, under what it was about.
class ImportFault extends StatelessWidget {
  const ImportFault(this.words, {super.key});

  final String words;

  static const BoxStyle _pad = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(4)));

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[_pad], children: <Widget>[FaultLine(words)]);
}

/// Everything that was converted so far, and what needs a look.
class ResultStep extends StatelessWidget {
  const ResultStep(this.desk, {super.key});

  final ImportDesk desk;

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    if (desk.source.onServer) {
      final ImportReview? review = desk.server.review;
      return StyledBox(children: <Widget>[
        if (review != null) ServerImportState(review),
        if (desk.server.failure case final String failure) ImportFault(failure),
      ]);
    }
    final List<String> warnings = desk.warnings;
    return StyledBox(children: <Widget>[
      WorkProperties(children: <Widget>[
        for (final (ImportSource source, ImportFacts made) in desk.converted)
          WorkProperty(
            label: source.label,
            tip: editor.advanced ? 'Unzip the download into $serverFolder, then run $importCommand.' : null,
            control: Fact(createdLine(kindCounts(made.files.keys))),
            tools: <Widget>[
              if (editor.advanced) Button.outline(label: 'Download', semanticLabel: 'Download the ${source.label} bundle', size: ButtonSize.sm, onPressed: () => unawaited(desk.bundle(source))),
            ],
          ),
      ]),
      if (warnings.isNotEmpty)
        FoldGroup(
          id: 'import-all-warnings',
          label: 'Warnings',
          open: editor.view.fileState(importState).open['all-warnings'] ?? warnings.length <= 20,
          onToggle: (bool open) => editor.view.change(() => editor.view.fileState(importState).open['all-warnings'] = open),
          marks: <Widget>[WorkCount(warnings.length, label: countOf(warnings.length, 'warning'))],
          tools: <Widget>[IconButton(icon: ArcaneIcon.copy(size: IconSize.sm), size: ButtonSize.iconSm, tooltip: 'Copy warnings', onPressed: () => unawaited(desk.copyWarnings()))],
          builder: () => ImportLines(warnings, label: 'Warnings'),
        ),
    ]);
  }
}
