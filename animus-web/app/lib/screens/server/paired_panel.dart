import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/editor_scope.dart';
import '../../frame/library/file_rows.dart' show struckName;
import '../../frame/same.dart';
import '../../logic/change_sets.dart';
import '../../logic/page/apply_blocks.dart';
import '../../logic/page/compare_rows.dart';
import '../../logic/page/save_line.dart' show clock;
import '../../logic/plural.dart';
import '../../logic/words.dart';
import '../../model/document_kind.dart';
import '../../model/server_binding.dart';
import '../../parts/face.dart';
import '../../parts/file_icon.dart';
import '../../parts/row_fact.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/library.dart';
import '../../state/live_session.dart';
import '../overview/overview_files.dart' show openAtProblem;
import 'applied_groups.dart';
import 'fact_row.dart';

/// Shows the file with [key] side by side with the server.
void openCompare(Editor editor, String key) => editor.compare(key);

/// Settles a file that both sides changed, without a look at its fields.
Future<void> settleBoth(LiveSession session, String key, {required bool takeServer}) async {
  if (!session.conflicts.containsKey(key)) await session.merge(key);
  if (session.conflicts.containsKey(key)) await session.resolve(key, dropDraft: takeServer);
}

/// What the workspace of a paired server has that the server has not, and the
/// other way round.
class PairedPanel extends StatelessWidget {
  const PairedPanel({super.key});

  static const BoxStyle _fill = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero, minWidth: Length.zero);
  static const BoxStyle _rows = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(6), vertical: Length.px(4)));
  static const BoxStyle _buttons = BoxStyle(display: BoxDisplay.flex, wrap: true, rowGap: Length.px(WorkSize.gap), columnGap: Length.px(WorkSize.gap), padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(8)));
  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, wrap: true, columnGap: Length.px(8), rowGap: Length.px(4), padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(6)));
  static const BoxStyle _grow = BoxStyle(grow: 1, basis: Length.px(120), minWidth: Length.zero);

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: _read,
        builder: (BuildContext context, Editor editor, _Facts now) {
          final LiveSession? session = editor.session;
          if (session == null) return const StyledBox();
          final List<DraftChange> drafts = session.drafts;
          final List<String> both = <String>{...session.stale, ...session.conflicts.keys}.toList();
          final Set<String> stopped = <String>{
            for (final DraftChange each in applyBlockers(session))
              if (!both.contains(each.key)) each.key,
          };
          final List<DraftChange> blocked = drafts.where((DraftChange each) => stopped.contains(each.key)).toList();
          final List<DraftChange> plain = drafts.where((DraftChange each) => !stopped.contains(each.key) && !both.contains(each.key)).toList();
          final bool nothing = drafts.isEmpty && both.isEmpty;
          return WorkScroll(
            id: 'server-tab',
            child: StyledBox(styles: const <BoxStyle>[
              _fill
            ], children: <Widget>[
              if (now.preview case final PreviewState preview when preview.running) _preview(editor, session, preview, ready: now.ready),
              // The footer says that everything is applied.
              if (nothing && !now.advanced && (session.binding?.history ?? const <AppliedChange>[]).isEmpty) const WorkEmpty(title: 'No changes yet'),
              if (!nothing)
                StyledBox(styles: const <BoxStyle>[
                  _rows
                ], children: <Widget>[
                  if (both.isNotEmpty)
                    ..._group('Changed on the server', <Widget>[
                      for (final String key in both)
                        if (parseDocumentKey(key) case (final DocumentKind kind, final String id)) _both(editor, session, key, kind, id, now),
                    ]),
                  if (blocked.isNotEmpty) ..._group('Fix before Apply', <Widget>[for (final DraftChange each in blocked) _draft(editor, session, each, now, blocked: true)]),
                  if (plain.isNotEmpty) ..._group('Not applied', <Widget>[for (final DraftChange each in plain) _draft(editor, session, each, now)]),
                ]),
              if (now.advanced) ..._advanced(editor, session, now),
              AppliedGroups(session: session, ready: now.ready, leads: nothing, activity: now.advanced),
            ]),
          );
        },
      );

  static List<Widget> _group(String label, List<Widget> rows) => <Widget>[
        WorkHeading(label, actions: <Widget>[WorkCount(rows.length, label: countOf(rows.length, 'file'))]),
        WorkList(label: label, children: rows),
      ];

  static Widget _picture(LibraryEntry? entry, DocumentKind kind) => RowPicture(entry == null ? FileIcon(kind) : FileFace(entry));

  static Widget _both(Editor editor, LiveSession session, String key, DocumentKind kind, String id, _Facts now) {
    final LibraryEntry? entry = editor.store.libraryEntry(kind, id);
    final ConflictView? view = session.conflicts[key];
    return WorkRow(
      id: 'both:$key',
      name: editor.actions.nameOf(kind, id),
      content: entry == null ? null : struckName(entry),
      leading: _picture(entry, kind),
      active: now.compare == key,
      marks: <Widget>[if (view != null && view.server == null) const RowFact('Deleted there')],
      onTap: () => openCompare(editor, key),
      menu: <ArcaneMenuItem>[
        MenuItemAction(label: 'Compare', icon: ArcaneIcon.gitCompare(size: IconSize.sm), onSelect: () => openCompare(editor, key)),
        MenuItemAction(label: 'Open', icon: ArcaneIcon.squareArrowOutUpRight(size: IconSize.sm), onSelect: () => editor.actions.open(kind, id)),
        if (now.ready) ...<ArcaneMenuItem>[
          MenuItemAction(label: 'Keep mine', icon: ArcaneIcon.check(size: IconSize.sm), onSelect: () => unawaited(settleBoth(session, key, takeServer: false))),
          MenuItemAction(label: 'Take server', icon: ArcaneIcon.download(size: IconSize.sm), onSelect: () => unawaited(settleBoth(session, key, takeServer: true))),
        ],
      ],
    );
  }

  static Widget _draft(Editor editor, LiveSession session, DraftChange draft, _Facts now, {bool blocked = false}) {
    final LibraryEntry? entry = editor.store.libraryEntry(draft.kind, draft.id);
    final String line = changeLine(draft, base: session.binding?.bases[draft.key]?.source, mine: editor.store.document(draft.kind, draft.id)?.json);
    final bool discards = editor.actions.discardable(draft.kind, draft.id)?.isNotEmpty ?? false;
    void compare() => openCompare(editor, draft.key);
    return WorkRow(
      id: 'draft:${draft.key}',
      name: editor.actions.nameOf(draft.kind, draft.id),
      content: entry == null ? null : struckName(entry),
      leading: _picture(entry, draft.kind),
      active: now.compare == draft.key,
      tone: blocked ? WorkTone.problem : WorkTone.neutral,
      marks: <Widget>[blocked ? RowFact(_stops(editor, session, draft), tip: draft.problem ?? commandsBlock(session, draft)) : RowFact(shortChange(line), tip: line)],
      onTap: blocked ? () => openAtProblem(editor, draft.kind, draft.id) : compare,
      menu: <ArcaneMenuItem>[
        MenuItemAction(label: 'Compare', icon: ArcaneIcon.gitCompare(size: IconSize.sm), onSelect: compare),
        if (draft.state != DraftState.deleted) MenuItemAction(label: 'Open', icon: ArcaneIcon.squareArrowOutUpRight(size: IconSize.sm), onSelect: () => editor.actions.open(draft.kind, draft.id)),
        if (discards) MenuItemAction(label: 'Discard changes', icon: ArcaneIcon.undo2(size: IconSize.sm), onSelect: () => unawaited(editor.actions.discard(draft.kind, draft.id))),
      ],
    );
  }

  /// Why the file cannot go: "2 problems", "Not valid JSON" or the permission
  /// that the pairing lacks.
  static String _stops(Editor editor, LiveSession session, DraftChange draft) {
    if (draft.problem != null) return 'Not valid JSON';
    final int count = (editor.store.libraryEntry(draft.kind, draft.id)?.problems ?? 0) + lookupProblems(session, draft);
    return count == 0 ? 'Needs Run commands' : countOf(count, 'problem');
  }

  static Widget _preview(Editor editor, LiveSession session, PreviewState preview, {required bool ready}) {
    final String names = <String>[for (final String id in preview.npcs) editor.actions.nameOf(DocumentKind.npc, id)].join(', ');
    final String hidden = <String>[for (final String id in preview.hidden) editor.actions.nameOf(DocumentKind.npc, id)].join(', ');
    return StyledBox(styles: const <BoxStyle>[
      _line
    ], children: <Widget>[
      StyledBox(
        styles: const <BoxStyle>[_grow],
        title: <String>[if (names.isNotEmpty) 'Shown: $names', if (hidden.isNotEmpty) 'Hidden: $hidden', 'Commands, combat and the economy are off'].join('. '),
        children: <Widget>[TextRun('Shown to you only${preview.expiresAt == null ? '' : ' until ${clock(preview.expiresAt!)}'}')],
      ),
      Button.outline(label: 'End preview', size: ButtonSize.sm, disabled: !ready, onPressed: () => unawaited(session.endPreview())),
    ]);
  }

  static List<Widget> _advanced(Editor editor, LiveSession session, _Facts now) {
    final PreviewState? preview = now.preview;
    final bool changes = session.drafts.isNotEmpty;
    final String? open = now.file;
    final Set<String>? focus = open != null && open.startsWith('${DocumentKind.npc.wireName}:') ? <String>{open} : null;
    final String? previewRests = changes || focus != null ? null : 'Open or change an NPC first';
    return <Widget>[
      if (changes)
        WorkProperties(children: <Widget>[
          WorkProperty(
            label: 'Change note',
            controlId: 'change-note',
            tip: 'The history on the server keeps it with the change.',
            tipHref: Docs.liveApply.url,
            control: WorkText(id: 'change-note', value: now.note, onChanged: (String next) => editor.view.change(() => editor.view.changeNote = next)),
          ),
        ]),
      StyledBox(styles: const <BoxStyle>[
        _buttons
      ], children: <Widget>[
        Button.outline(label: 'Check', size: ButtonSize.sm, disabled: !now.ready || !changes && open == null, onPressed: () => unawaited(session.validate(only: changes ? null : <String>{open!}))),
        Button.outline(
          label: preview != null && preview.running ? 'Update preview' : 'Preview in game',
          tooltip: previewRests,
          size: ButtonSize.sm,
          disabled: !now.ready || previewRests != null,
          onPressed: () => unawaited(session.startPreview(focus: focus)),
        ),
      ]),
      if (preview != null && !preview.running) StyledBox(styles: const <BoxStyle>[_line], children: <Widget>[TextRun('The preview ${preview.stateLine}')]),
    ];
  }

  static _Facts _read(Editor editor) {
    final LiveSession? session = editor.session;
    return (
      drafts: session?.drafts,
      both: Same(<Object?>[...?session?.stale, null, ...?session?.conflicts.entries.expand((MapEntry<String, ConflictView> each) => <Object?>[each.key, each.value])]),
      library: editor.store.libraryRevision,
      lookups: session?.lookups,
      token: session?.connection.token?.tokenId,
      history: session?.binding?.history,
      log: session?.log.length ?? 0,
      preview: session?.preview,
      ready: session != null && session.online && session.owned && session.busy == null,
      compare: editor.comparing,
      file: switch (editor.file) {
        final file? => documentKey(file.kind, file.documentId),
        null => null,
      },
      advanced: editor.advanced,
      note: editor.view.changeNote,
    );
  }
}

typedef _Facts = ({List<DraftChange>? drafts, Same both, int library, Object? lookups, String? token, Object? history, int log, PreviewState? preview, bool ready, String? compare, String? file, bool advanced, String note});

/// "Changed name and skin" in the room of a row: "Name and skin".
String shortChange(String line) {
  const String start = 'Changed ';
  if (!line.startsWith(start)) return line;
  final String rest = line.substring(start.length);
  return capital(rest);
}
