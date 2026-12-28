import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/page/editor_mode.dart';
import '../../logic/page/hidden_kinds.dart';
import '../../logic/page/library_groups.dart';
import '../../logic/page/kind_words.dart' show kindNoun;
import '../../logic/plural.dart';
import '../../model/document_kind.dart';
import '../../parts/file_icon.dart';
import '../../parts/row_fact.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../editor_scope.dart';
import '../editor_view.dart';
import 'file_list.dart' show FileList;
import 'library_specs.dart';
import 'list_spec.dart';

/// Every kind of file with its count, under the headings of what it is for.
class LibraryKinds extends StatelessWidget {
  const LibraryKinds({super.key});

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: _Facts.new,
        builder: (BuildContext context, Editor editor, _Facts now) => WorkScroll(
          padding: 6,
          child: StyledBox(children: <Widget>[
            for (final (String label, List<LibraryRowKind> kinds) in libraryGroups)
              if (_shown(now.mode, kinds) case final List<LibraryRowKind> shown when shown.isNotEmpty) ...<Widget>[
                WorkHeading(label),
                WorkList(label: label, children: <Widget>[for (final LibraryRowKind each in shown) _row(editor, each, now)]),
              ],
            if (now.hidden > 0)
              WorkList(label: 'Advanced', children: <Widget>[
                WorkRow(
                  id: 'library-advanced',
                  name: '${countOf(now.hidden, 'file')} in Advanced',
                  leading: Icon.catalogue(ArcaneIcon.slidersHorizontal, size: IconSize.sm, tint: WorkColors.of(context).muted),
                  onTap: () => editor.view.setMode(EditorMode.advanced),
                ),
              ]),
          ]),
        ),
      );

  static List<LibraryRowKind> _shown(EditorMode mode, List<LibraryRowKind> kinds) => <LibraryRowKind>[for (final LibraryRowKind each in kinds) if (kindShown(each.kind, mode)) each];

  static WorkRow _row(Editor editor, LibraryRowKind row, _Facts now) {
    final _KindFacts facts = now.of(row);
    final bool single = singleFiles.contains(row.kind);
    final String label = libraryLabel(row);
    final bool makes = !single || facts.count == 0;
    return WorkRow(
      id: 'kind-${row.conversations ? 'conversation' : row.kind.wireName}',
      name: label,
      leading: FileIcon(row.kind, conversation: row.conversations),
      active: single && editor.marked?.kind == row.kind,
      marks: <Widget>[
        if (facts.problems > 0)
          WorkMark('${countOf(facts.problems, 'file')} with problems', tone: WorkTone.problem)
        else if (facts.stale > 0)
          WorkMark('${countOf(facts.stale, 'file')} changed on the server too', tone: WorkTone.warning)
        else if (facts.changed > 0)
          WorkMark('${countOf(facts.changed, 'file')} not applied', tone: WorkTone.accent),
        if (now.known && !single) WorkCount(facts.count),
        if (single && facts.count == 0 && now.known) const RowFact('None'),
      ],
      tools: <Widget>[
        if (makes)
          IconButton(
            icon: ArcaneIcon.plus(size: IconSize.sm),
            size: ButtonSize.iconSm,
            tooltip: 'New ${row.conversations ? 'conversation' : kindNoun(row.kind)}',
            onPressed: () => editor.actions.newFile(NewFile(kind: row.kind, conversation: row.conversations)),
          ),
      ],
      onTap: () {
        if (!single) {
          editor.actions.showSide(SideTab.library, list: row);
          editor.moveOn(const <String>[FileList.nameId]);
        } else if (editor.store.library(row.kind).firstOrNull case final LibraryEntry file) {
          editor.actions.open(row.kind, file.id);
        } else {
          editor.actions.newFile(NewFile(kind: row.kind));
        }
      },
    );
  }
}

typedef _KindFacts = ({int count, int problems, int stale, int changed});

/// What the rows say, equal while no count in them moves.
final class _Facts {
  _Facts(Editor editor)
      : mode = editor.view.mode,
        open = editor.marked?.kind,
        known = editor.session?.catalogLoaded ?? true,
        rows = <_KindFacts>[
          for (final (String _, List<LibraryRowKind> kinds) in libraryGroups)
            for (final LibraryRowKind each in kinds) _count(editor, each),
        ];

  final EditorMode mode;
  final DocumentKind? open;

  /// A server that has not listed its files yet has no counts.
  final bool known;
  final List<_KindFacts> rows;

  static final List<LibraryRowKind> _kinds = <LibraryRowKind>[for (final (String _, List<LibraryRowKind> kinds) in libraryGroups) ...kinds];

  _KindFacts of(LibraryRowKind row) => rows[_kinds.indexOf(row)];

  int get hidden => mode == EditorMode.advanced
      ? 0
      : <int>[
          for (final (int at, LibraryRowKind each) in _kinds.indexed)
            if (!kindShown(each.kind, mode)) rows[at].count,
        ].fold(0, (int sum, int each) => sum + each);

  /// Counted once for the rows that a list has.
  static final Expando<_KindFacts> _conversations = Expando<_KindFacts>('conversations'), _others = Expando<_KindFacts>('files');

  static _KindFacts _count(Editor editor, LibraryRowKind row) {
    final List<LibraryEntry> entries = editor.store.library(row.kind);
    final Expando<_KindFacts> kept = row.conversations ? _conversations : _others;
    return kept[entries] ??= _read(editor, row, entries);
  }

  static _KindFacts _read(Editor editor, LibraryRowKind row, List<LibraryEntry> entries) {
    final ListSpec? spec = specOf(row);
    int count = 0, problems = 0, stale = 0, changed = 0;
    for (final LibraryEntry each in entries) {
      if (spec?.takes != null && !spec!.takes!(editor, each)) continue;
      count++;
      if (each.problems > 0) problems++;
      if (each.stale) stale++;
      if (each.changed) changed++;
    }
    return (count: count, problems: problems, stale: stale, changed: changed);
  }

  @override
  bool operator ==(Object other) => other is _Facts && other.mode == mode && other.open == open && other.known == known && rows.indexed.every(((int, _KindFacts) each) => other.rows[each.$1] == each.$2);

  @override
  int get hashCode => Object.hash(mode, open, known, Object.hashAll(rows));
}
