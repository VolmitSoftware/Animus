import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../frame/editor_view.dart' show NewFile;
import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/page/new_file_kinds.dart' show folderFor;
import '../../../model/document_kind.dart';
import '../../../parts/file_icon.dart';
import '../../../parts/form/ordered_rows.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/pick/file_picker.dart';
import '../../../parts/row_fact.dart';
import '../../../state/editor_store.dart';
import '../../../state/library.dart';
import '../npc_values.dart';

const String _path = r'$.behaviors';

/// What it does when something happens, in the order it asks them. Those that
/// a trait group gives come first and are changed there.
class BehaviorRows extends StatelessWidget implements SettingPlace {
  const BehaviorRows(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => const <String>[_path];

  List<String> get _own => jsonStrings(file.at(_path));

  void _add(String id) {
    final List<Object?> now = asList(file.latest.at(_path));
    if (!now.contains(id)) file.latest.edit(_path, <Object?>[...now, id], step: 'add behavior');
  }

  @override
  Widget build(BuildContext context) {
    final List<String> own = _own;
    final List<String> given = <String>[for (final String id in jsonStrings(values.shared(const <String>['behaviors']))) if (!own.contains(id)) id];
    return StyledBox(children: <Widget>[
      if (given.isNotEmpty) WorkList(label: 'Behaviors of trait groups', children: <Widget>[for (final String id in given) _given(id)]),
      OrderedRows(
        file,
        _path,
        label: 'Behaviors',
        noun: 'behavior',
        duplicates: false,
        also: (file.store.libraryRevisionOf(DocumentKind.behavior), file.store.libraryRevisionOf(DocumentKind.group)),
        nothing: given.isEmpty ? 'No behaviors' : null,
        item: _item,
        adds: (void Function(Object? value) add, {String? disabledBecause}) => StyledBox(styles: const <BoxStyle>[
          _acts
        ], children: <Widget>[
          FilePicker(
            kind: DocumentKind.behavior,
            value: null,
            label: 'Add behavior',
            adds: true,
            conversations: !file.advanced,
            whereKey: (own.join('\n'), given.join('\n')),
            where: (LibraryEntry entry) => !own.contains(entry.id) && !given.contains(entry.id) && !_serverWide(entry.id),
            onChanged: (String? id) {
              if (id != null) _add(id);
            },
          ),
          Button.outline(
            label: 'New conversation',
            icon: ArcaneIcon.plus(size: IconSize.sm),
            size: ButtonSize.sm,
            onPressed: () => file.editor.actions.newFile(NewFile(
              kind: DocumentKind.behavior,
              conversation: true,
              folder: folderFor(file.kind, file.id, DocumentKind.behavior),
              onCreated: (DocumentKind _, String id) => _add(id),
            )),
          ),
        ]),
      ),
    ]);
  }

  static const BoxStyle _acts = BoxStyle(display: BoxDisplay.flex, wrap: true, align: BoxAlign.center, columnGap: Length.px(8), rowGap: Length.px(8));

  bool _serverWide(String id) => asMap(file.store.document(DocumentKind.behavior, id)?.json)['server'] == true;

  LibraryEntry? _entry(String id) => file.store.libraryEntry(DocumentKind.behavior, id);

  Widget _icon(LibraryEntry? entry) => FileIcon(DocumentKind.behavior, conversation: entry != null && isConversation(file.editor, entry));

  Widget _open(LibraryEntry entry) => IconButton(icon: ArcaneIcon.arrowUpRight(size: IconSize.sm), tooltip: 'Open ${entry.name}', size: ButtonSize.iconSm, onPressed: () => file.open(DocumentKind.behavior, entry.id));

  Widget _given(String id) {
    final LibraryEntry? entry = _entry(id);
    return WorkRow(
      id: 'given-$id',
      name: file.editor.actions.nameOf(DocumentKind.behavior, id),
      leading: _icon(entry),
      marks: <Widget>[RowFact('From ${values.giver(const <String>['behaviors']) ?? 'a trait group'}')],
      tools: <Widget>[if (entry != null) _open(entry)],
      onTap: entry == null ? null : () => file.open(DocumentKind.behavior, id),
    );
  }

  OrderedItem _item(int index, Object? value) {
    final String id = asString(value) ?? '';
    final LibraryEntry? entry = _entry(id);
    final bool wide = _serverWide(id);
    return OrderedItem(
      id.isEmpty ? 'No behavior' : file.editor.actions.nameOf(DocumentKind.behavior, id),
      leading: _icon(entry),
      tone: wide ? WorkTone.problem : WorkTone.neutral,
      marks: <Widget>[
        if (wide)
          const RowFact('Runs for the whole server', tip: 'Add it to the server behaviors. An NPC cannot run it.')
        else if (entry == null)
          const RowFact('Not in this workspace', tip: 'The server may have it.')
        else if (isConversation(file.editor, entry))
          const RowFact('Conversation'),
      ],
      tools: <Widget>[if (entry != null) _open(entry)],
      menu: <ArcaneMenuItem>[if (entry != null) MenuItemAction(label: 'Open', onSelect: () => file.open(DocumentKind.behavior, id))],
    );
  }
}
