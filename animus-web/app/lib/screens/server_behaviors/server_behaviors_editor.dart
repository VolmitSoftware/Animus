import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_words.dart' show startLine;
import '../../logic/inspect/server_behaviors.dart';
import '../../model/document_kind.dart';
import '../../parts/file_icon.dart';
import '../../parts/form/ordered_rows.dart';
import '../../parts/mono.dart';
import '../../parts/pick/file_picker.dart';
import '../../parts/row_fact.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import 'server_list.dart';

const String _path = r'$.behaviors';

/// The behaviors that run for the whole server.
final class ServerBehaviorsEditor extends FileEditor {
  const ServerBehaviorsEditor();

  @override
  List<FileTab> tabs(FileContext file) => const <FileTab>[
        FileTab('server', 'Server behaviors'),
      ];

  @override
  Widget body(FileContext file, String tab) => _List(file);
}

/// The behaviors in the order that the server asks them.
class _List extends StatelessWidget {
  const _List(this.file);

  final FileContext file;

  static const BoxStyle _page = BoxStyle(padding: Insets.symmetric(vertical: Length.px(8)));

  @override
  Widget build(BuildContext context) => Watch<int>(
        read: (Editor editor) => editor.store.libraryRevisionOf(DocumentKind.behavior),
        also: file,
        builder: (BuildContext context, Editor editor, int revision) {
          final List<Object?> listed = asList(file.at(_path));
          if (listed.isEmpty && file.problemsAt(_path).isEmpty) return WorkEmpty(title: 'No behavior runs on the server', actions: <Widget>[_add(listed)]);
          return StyledBox(styles: const <BoxStyle>[
            _page
          ], children: <Widget>[
            OrderedRows(
              file,
              _path,
              label: 'Server behaviors',
              noun: 'behavior',
              max: serverBehaviorsMaximum,
              keeps: true,
              duplicates: false,
              also: revision,
              removed: (Object? id) => 'Removed ${_name(asString(id) ?? '')}',
              adds: (_, {String? disabledBecause}) => _add(listed, full: disabledBecause != null),
              item: _item,
            ),
          ]);
        },
      );

  LibraryEntry? _entry(String id) => file.store.libraryEntry(DocumentKind.behavior, id);

  JsonMap _json(String id) => asMap(file.store.document(DocumentKind.behavior, id)?.json);

  String _name(String id) => id.isEmpty ? 'No behavior' : _entry(id)?.name ?? id;

  Widget _add(List<Object?> listed, {bool full = false}) => StyledBox(children: <Widget>[
        if (full) const RowFact('List full. Remove one to add another')
        else
          FilePicker(
            kind: DocumentKind.behavior,
            value: null,
            label: 'Add a behavior',
            adds: true,
            whereKey: JsonPart(listed),
            where: (LibraryEntry entry) => _json(entry.id)['server'] == true && !listed.contains(entry.id),
            onChanged: (String? id) {
              if (id != null) _put(id);
            },
          ),
      ]);

  void _put(String id) {
    // One that was just made still waits for an NPC.
    if (_entry(id) != null && _json(id)['server'] != true) return setOnServer(file.editor, id, true);
    final List<Object?> now = asList(file.latest.at(_path));
    if (!now.contains(id)) file.edit(r'$', withListed(file.latest.document.json, <Object?>[...now, id]), step: 'add ${_name(id)}');
  }

  OrderedItem _item(int index, Object? value) {
    final String id = asString(value) ?? '';
    final LibraryEntry? entry = _entry(id);
    final JsonMap json = _json(id);
    final bool off = entry != null && json['server'] != true;
    void open() => file.open(DocumentKind.behavior, id);
    return OrderedItem(
      _name(id),
      leading: _Place(index),
      marks: <Widget>[
        if (entry == null)
          const RowFact('Not in this workspace', tip: 'Runs if the server has it.')
        else if (off)
          const RowFact('Runs on NPCs', tip: 'Run on the server is off, so the server does not run it.')
        else
          _startsOf(entry, json),
        if (!file.phone && entry != null) _Id(id),
      ],
      onTap: entry == null ? null : open,
      menu: <ArcaneMenuItem>[
        if (entry != null) MenuItemAction(label: 'Open', onSelect: open),
        if (off) MenuItemAction(label: 'Run on the server', onSelect: () => setOnServer(file.editor, id, true)),
      ],
    );
  }

  /// What starts it. A phone has room for the first of them beside the name.
  RowFact _startsOf(LibraryEntry entry, JsonMap json) {
    final List<Object?>? triggers = json.isEmpty ? null : asList(json['triggers']);
    final String all = startLine(events: entry.summary.triggers, triggers: triggers);
    final List<Object?> starts = <Object?>[for (final Object? each in triggers ?? const <Object?>[]) if (asMap(each)['event'] != 'dialogue_choice') each];
    if (!file.phone || starts.length < 2) return RowFact(all);
    return RowFact('${startLine(triggers: starts.sublist(0, 1))} +${starts.length - 1}', tip: all);
  }
}

/// Which one the server asks first.
class _Place extends StatelessWidget {
  const _Place(this.index);

  final int index;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(8), shrink: 0);
  static const BoxStyle _number = BoxStyle(minWidth: Length.px(18), textAlign: TextAlign.end, fontSize: Length.px(12), tabularFigures: true);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        StyledBox.text('${index + 1}', tag: BoxTag.span, styles: <BoxStyle>[_number, BoxStyle(color: WorkColors.of(context).muted)]),
        const FileIcon(DocumentKind.behavior),
      ]);
}

class _Id extends StatelessWidget {
  const _Id(this.id);

  final String id;

  static const BoxStyle _words = BoxStyle(whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, minWidth: Length.zero, maxWidth: Length.px(240));

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox.text(id, tag: BoxTag.code, title: id, styles: <BoxStyle>[_words, monoOf(c), BoxStyle(color: c.muted)]);
  }
}
