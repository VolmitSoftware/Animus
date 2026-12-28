import 'package:arcane_ui/arcane_ui.dart';

import '../../config/docs_links.dart' show DocLink;
import '../../frame/editor_scope.dart';
import '../../frame/editor_view.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/conversation/conversation_json.dart' show conversationOf;
import '../../logic/diagnostic_text.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/page/new_file_kinds.dart' show folderFor;
import '../../logic/offline/new_documents.dart' show validDocumentId;
import '../../logic/page/kind_words.dart' show kindNoun, kindPlural;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../logic/change_sets.dart' show DraftState;
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/library.dart';
import '../face.dart';
import '../file_icon.dart';
import '../form/setting_row.dart';
import 'pick_field.dart';

/// Says that no file of [kinds] has the [id] that a setting names; null when
/// one has. The field shows its name, so Advanced hears the id here.
String? missingFile(Editor editor, List<DocumentKind> kinds, String? id) => id == null || id.isEmpty || kinds.any((DocumentKind each) => editor.store.libraryEntry(each, id) != null)
    ? null
    : (editor.advanced && kinds.first != DocumentKind.npc ? '$id is not in this workspace' : 'Not in this workspace');

/// A file of the workspace by its name, with the way to make a new one, to
/// see all of them and to open the picked one. Advanced takes the id of a
/// file that only the server has.
class FilePicker extends StatelessWidget {
  const FilePicker({
    required this.kind,
    required this.value,
    required this.onChanged,
    required this.label,
    this.id,
    this.kinds = const <DocumentKind>[],
    this.where,
    this.whereKey,
    this.conversations = false,
    this.required = false,
    this.disabled = false,
    this.opens = true,
    this.makes = true,
    this.typed = true,
    this.placeholder = 'None',
    this.adds = false,
    this.because,
    super.key,
  });

  final DocumentKind kind;

  /// The id, or null for none.
  final String? value;
  final ValueChanged<String?> onChanged;
  final String label;
  final String? id;

  /// More kinds that fit here, such as menus beside chest GUIs.
  final List<DocumentKind> kinds;

  /// Leaves files out, such as the one that is open. What it depends on
  /// belongs into [whereKey].
  final bool Function(LibraryEntry entry)? where;
  final Object? whereKey;

  /// Offers a new conversation in place of a new behavior.
  final bool conversations;
  final bool required, disabled;

  /// Shows the button that opens the picked file.
  final bool opens;

  /// Offers a new file at the end of the list.
  final bool makes;

  /// Takes an id that no file here has.
  final bool typed;
  final String placeholder;

  /// A button that adds the file to something, and keeps no value.
  final bool adds;

  /// Why nothing can be added now.
  final String? because;

  List<DocumentKind> get _all => <DocumentKind>[kind, ...kinds];

  @override
  Widget build(BuildContext context) {
    return Watch<(LibraryEntry?, bool)>(
      read: (Editor editor) => (value == null ? null : _entry(editor, value!), editor.advanced),
      also: (value, disabled, because, label, whereKey),
      builder: (BuildContext context, Editor editor, (LibraryEntry?, bool) now) {
        final LibraryEntry? entry = now.$1;
        final String? id = value;
        return StyledBox(styles: const <BoxStyle>[
          _line
        ], children: <Widget>[
          StyledBox(styles: const <BoxStyle>[
            _grow
          ], children: <Widget>[
            PickField<(DocumentKind, String)>(
              id: this.id,
              label: label,
              adds: adds,
              because: because,
              value: entry == null ? null : (entry.kind, entry.id),
              shown: entry?.name ?? (id == null ? null : editor.actions.nameOf(kind, id)),
              leading: id == null ? null : (entry == null ? FileIcon(kind) : FileFace(entry, size: 16)),
              placeholder: placeholder,
              disabled: disabled,
              nothing: 'No ${kindNoun(kind)} here',
              picks: () => _picks(editor),
              typed: typed && editor.advanced ? (String text) => _typed(editor, text) : null,
              onPicked: ((DocumentKind, String) picked) => onChanged(picked.$2),
              onCleared: required || adds ? null : () => onChanged(null),
              acts: (String query) => _acts(editor, query),
            ),
          ]),
          if (opens && !adds && entry != null) IconButton(icon: ArcaneIcon.arrowUpRight(size: IconSize.sm), tooltip: 'Open ${entry.name}', size: ButtonSize.iconSm, onPressed: () => editor.actions.open(entry.kind, entry.id)),
        ]);
      },
    );
  }

  /// Null for a file that is left out.
  (DocumentKind, String)? _typed(Editor editor, String text) {
    if (_entry(editor, text) != null) return null;
    final DocumentKind? fits = _all.where((DocumentKind each) => validDocumentId(each, text)).firstOrNull;
    return fits == null ? null : (fits, text);
  }

  LibraryEntry? _entry(Editor editor, String id) {
    for (final DocumentKind each in _all) {
      if (editor.store.libraryEntry(each, id) case final LibraryEntry entry) return entry;
    }
    return null;
  }

  List<Pick<(DocumentKind, String)>> _picks(Editor editor) => <Pick<(DocumentKind, String)>>[
        for (final DocumentKind each in _all)
          for (final LibraryEntry entry in editor.store.library(each))
            if (entry.draft != DraftState.deleted && (where?.call(entry) ?? true))
              Pick<(DocumentKind, String)>(
                (each, entry.id),
                entry.name,
                leading: FileFace(entry, size: 20),
                detail: editor.advanced ? entry.id : _folder(entry.id),
                group: kinds.isEmpty ? null : each.label,
                words: <String>[entry.id],
              ),
      ];

  static String? _folder(String id) {
    final int slash = id.lastIndexOf('/');
    return slash > 0 ? id.substring(0, slash) : null;
  }

  List<PickAct> _acts(Editor editor, String query) {
    final (DocumentKind, String)? here = editor.file == null ? null : (editor.file!.kind, editor.file!.documentId);
    final String noun = conversations ? 'conversation' : kindNoun(kind);
    return <PickAct>[
      if (makes && kind == DocumentKind.recording)
        PickAct('Record in game', ArcaneIcon.circleDot, () {
          const String command = '/animus record start my-recording';
          editor.toasts.say('Run $command in the game', act: 'Copy command', onAct: () => editor.actions.copyText(command, 'Copied $command'));
        })
      else if (makes)
        PickAct(
          query.isEmpty ? 'New $noun' : 'New $noun "$query"',
          ArcaneIcon.plus,
          () => editor.actions.newFile(NewFile(
            kind: kind,
            conversation: conversations,
            name: query.isEmpty ? null : query,
            folder: here == null ? null : folderFor(here.$1, here.$2, kind),
            onCreated: (DocumentKind _, String id) => onChanged(id),
          )),
        ),
      PickAct('Show all ${conversations ? 'conversations' : kindPlural(kind)}', ArcaneIcon.layoutList, () => editor.actions.showSide(kind == DocumentKind.npc ? SideTab.npcs : SideTab.library, list: kind == DocumentKind.npc ? null : (kind: kind, conversations: conversations))),
    ];
  }

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(2), minWidth: Length.zero);
  static const BoxStyle _grow = BoxStyle(display: BoxDisplay.grid, grow: 1, basis: Length.zero, minWidth: Length.zero);
}

/// Whether the behavior [entry] is a conversation, as far as it is loaded.
bool isConversation(Editor editor, LibraryEntry entry) {
  final AnimusDocument? document = editor.store.document(entry.kind, entry.id);
  return document != null && conversationOf(asMap(document.json)) != null;
}

/// A [SettingRow] that names a file.
class FileRow extends StatelessWidget implements SettingPlace {
  const FileRow(
    this.file,
    this.path, {
    required this.kind,
    this.kinds = const <DocumentKind>[],
    this.label,
    this.tip,
    this.docs,
    this.required = false,
    this.where,
    this.whereKey,
    this.conversations = false,
    this.placeholder = 'None',
    this.tools = const <Widget>[],
    this.note,
    this.warning,
    this.from,
    this.inherited,
    this.changed = false,
    this.step,
    super.key,
  });

  final FileContext file;
  final String path;
  final DocumentKind kind;
  final List<DocumentKind> kinds;
  final String? label, tip;
  final DocLink? docs;
  final bool required;
  final bool Function(LibraryEntry entry)? where;
  final Object? whereKey;
  final bool conversations;
  final String placeholder;
  final List<Widget> tools;
  final String? note, warning;
  final String? from;
  final Object? inherited;
  final bool changed;
  final String? step;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    final String? stored = asString(file.at(path));
    final String? value = stored ?? asString(inherited);
    final String name = label ?? file.entry(path)?.label ?? diagnosticField(path) ?? path;
    return SettingRow(
      file,
      path,
      label: name,
      tip: tip,
      docs: docs,
      tools: tools,
      note: note,
      warning: warning ?? missingFile(file.editor, <DocumentKind>[kind, ...kinds], value),
      changed: changed,
      from: stored == null ? from : null,
      onSetHere: () => file.edit(path, value, step: step ?? changeStep(name)),
      control: (String id) => FilePicker(
        id: id,
        kind: kind,
        kinds: kinds,
        label: name,
        value: value == null || value.isEmpty ? null : value,
        required: required,
        where: where,
        whereKey: whereKey,
        conversations: conversations,
        placeholder: placeholder,
        disabled: stored == null && from != null,
        onChanged: (String? next) => file.latest.edit(path, next, step: step ?? changeStep(name)),
      ),
    );
  }
}
