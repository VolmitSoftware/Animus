import 'package:arcane_ui/arcane_ui.dart';

import '../../../config/docs_links.dart';
import '../../../frame/editor_scope.dart';
import '../../../frame/editor_view.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/change_sets.dart' show DraftState;
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/npc_tabs.dart' show shopModuleKey;
import '../../../logic/page/kind_words.dart' show kindNoun, kindPlural;
import '../../../logic/page/new_file_kinds.dart' show folderFor;
import '../../../model/document_kind.dart';
import '../../../parts/face.dart';
import '../../../parts/file_icon.dart';
import '../../../parts/form/module_rows.dart' show modulePath, moduleSpec;
import '../../../parts/form/schema_form.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/form/vector_field.dart';
import '../../../parts/pick/file_picker.dart';
import '../../../parts/pick/pick_field.dart';
import '../../../state/editor_store.dart';
import '../../../state/library.dart';
import '../npc_values.dart';
import '../state_rows.dart';

const String guiModuleKey = 'animus:gui';

final String shopPath = modulePath(shopModuleKey), guiPath = modulePath(guiModuleKey);
final String guiOpenPath = '$guiPath.open', guiHologramPath = '$guiPath.hologram';

const List<Pick<String>> clickPicks = <Pick<String>>[Pick<String>('right', 'Right click'), Pick<String>('left', 'Left click'), Pick<String>('both', 'Either click')];


/// The shop that a click opens, and what of it is meant for this NPC.
List<Widget> shopRows(FileContext file, NpcValues values, {required String? clash}) {
  const String shopKey = 'modules.$shopModuleKey.shop';
  final String? shop = asString(values.at(const <String>['modules', shopModuleKey, 'shop']));
  return <Widget>[
    _ShopRow(file, values, clash: clash),
    if (shop != null) ...<Widget>[
      PresetRow(file, '$shopPath.openOn', values, at: const <String>['modules', shopModuleKey, 'openOn'], standard: 'right', options: clickPicks),
      if (values.from(shopKey) == null && moduleSpec(file, shopModuleKey) != null)
        ...SchemaForm.rows(file, shopPath, view: file.schema, node: moduleSpec(file, shopModuleKey)!.schema, skip: <String>{'shop', 'openOn', if (!asMap(file.at(shopPath)).containsKey('imported')) 'imported'}, only: file.advanced ? null : asMap(file.at(shopPath)).keys.toSet(), depth: 1),
    ],
  ];
}

class _ShopRow extends StatelessWidget implements SettingPlace {
  const _ShopRow(this.file, this.values, {required this.clash});

  final FileContext file;
  final NpcValues values;
  final String? clash;

  static const String _key = 'modules.$shopModuleKey.shop';

  @override
  Iterable<String> get places => <String>['$shopPath.shop'];

  void _put(String? id) {
    if (id != null) return file.latest.edit('$shopPath.shop', id, step: 'choose a shop');
    // The rest of the module says how to open a shop, so it goes along.
    final bool more = asMap(file.latest.at(shopPath)).length > 1;
    file.latest.remove(shopPath, step: 'take the shop off', toast: more ? 'Shop taken off' : null);
  }

  @override
  Widget build(BuildContext context) {
    final String path = '$shopPath.shop';
    final String? own = asString(file.at(path)), from = values.from(_key);
    final String? shop = own ?? asString(values.inherited(_key));
    return SettingRow(
      file,
      path,
      beside: <String>[if (own == null) shopPath],
      from: from,
      onSetHere: () => file.edit(path, shop, step: 'choose a shop'),
      warning: clash ?? missingFile(file.editor, const <DocumentKind>[DocumentKind.shop], shop),
      control: (String id) => FilePicker(id: id, kind: DocumentKind.shop, label: 'Shop', value: shop == null || shop.isEmpty ? null : shop, placeholder: 'None', disabled: from != null, onChanged: _put),
    );
  }
}

/// The kinds of windows that a click opens, by the word of the file.
const Map<String, DocumentKind> _windows = <String, DocumentKind>{'inventory': DocumentKind.inventory, 'menu': DocumentKind.menu, 'shop': DocumentKind.shop};

final RegExp _glossPath = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._/-]{0,254}$');

/// The window that a click opens, and the hologram that goes with it.
List<Widget> guiRows(FileContext file, NpcValues values, {required String? clash}) {
  const String signKey = 'modules.$guiModuleKey.hologram.id';
  final FileContext tidy = file.tidy(guiPath);
  final bool opens = values.at(const <String>['modules', guiModuleKey, 'open']) is JsonMap;
  final bool sign = values.at(const <String>['modules', guiModuleKey, 'hologram']) is JsonMap;
  return <Widget>[
    _GuiRow(tidy, values, clash: clash),
    if (opens)
      PresetRow(file, '$guiOpenPath.openOn', values, at: const <String>['modules', guiModuleKey, 'open', 'openOn'], standard: 'right', options: clickPicks),
    if (file.advanced || sign) _HologramRow(tidy, from: values.from(signKey), inherited: asString(values.inherited(signKey))),
    if (file.at(guiHologramPath) is JsonMap) _OffsetRow(file),
  ];
}

class _GuiRow extends StatelessWidget implements SettingPlace {
  const _GuiRow(this.file, this.values, {required this.clash});

  final FileContext file;
  final NpcValues values;
  final String? clash;

  @override
  Iterable<String> get places => <String>[guiOpenPath];

  String get _path => '$guiOpenPath.id';

  void _put(String window, String id) {
    final JsonMap now = asMap(file.latest.at(guiOpenPath));
    file.latest.edit(guiOpenPath, <String, Object?>{if (window != 'inventory') 'kind': window, 'id': id, if (now['openOn'] case final Object click) 'openOn': click}, step: 'choose what a click opens');
  }

  @override
  Widget build(BuildContext context) {
    const List<String> steps = <String>['modules', guiModuleKey, 'open'];
    final bool own = file.at(guiOpenPath) is JsonMap;
    final String? from = own ? null : values.giver(steps);
    final JsonMap open = asMap(own ? file.at(guiOpenPath) : values.shared(steps));
    final String window = asString(open['kind']) ?? 'inventory', id = asString(open['id']) ?? '';
    final DocumentKind? kind = _windows[window];
    final LibraryEntry? entry = kind == null ? null : file.store.libraryEntry(kind, id);
    final Editor editor = file.editor;
    return SettingRow(
      file,
      _path,
      beside: <String>['$guiOpenPath.kind', if (!own) guiPath],
      from: from,
      onSetHere: () => file.edit(guiOpenPath, deepCopy(open), step: 'choose what a click opens'),
      warning: clash ?? (kind == null ? null : missingFile(file.editor, <DocumentKind>[kind], id)),
      note: window == 'gloss' ? 'A Gloss menu, which the server has' : null,
      tools: <Widget>[if (entry != null) IconButton(icon: ArcaneIcon.arrowUpRight(size: IconSize.sm), tooltip: 'Open ${entry.name}', size: ButtonSize.iconSm, onPressed: () => file.open(entry.kind, entry.id))],
      control: (String field) => PickField<(String, String)>(
        id: field,
        label: 'Opens a GUI',
        placeholder: 'None',
        disabled: from != null,
        value: id.isEmpty ? null : (window, id),
        shown: id.isEmpty ? null : entry?.name ?? (kind == null ? id : editor.actions.nameOf(kind, id)),
        leading: id.isEmpty ? null : FileIcon(kind ?? DocumentKind.menu),
        nothing: 'No chest GUI, menu or shop here',
        picks: () => <Pick<(String, String)>>[
          for (final MapEntry<String, DocumentKind> each in _windows.entries)
            for (final LibraryEntry file in editor.store.library(each.value))
              if (file.draft != DraftState.deleted) Pick<(String, String)>((each.key, file.id), file.name, leading: FileFace(file, size: 20), detail: editor.advanced ? file.id : null, group: each.value.label, words: <String>[file.id]),
        ],
        onPicked: ((String, String) picked) => _put(picked.$1, picked.$2),
        onCleared: () => file.latest.edit(guiOpenPath, null, step: 'open no GUI'),
        acts: (String query) => <PickAct>[
          PickAct(
            query.isEmpty ? 'New ${kindNoun(DocumentKind.inventory)}' : 'New ${kindNoun(DocumentKind.inventory)} "$query"',
            ArcaneIcon.plus,
            () => editor.actions.newFile(NewFile(kind: DocumentKind.inventory, name: query.isEmpty ? null : query, folder: folderFor(file.kind, file.id, DocumentKind.inventory), onCreated: (DocumentKind _, String id) => _put('inventory', id))),
          ),
          if (editor.advanced && _glossPath.hasMatch(query)) PickAct('Gloss menu "$query"', ArcaneIcon.layoutList, () => _put('gloss', query)),
          PickAct('Show all ${kindPlural(DocumentKind.inventory)}', ArcaneIcon.layoutList, () => editor.actions.showSide(SideTab.library, list: (kind: DocumentKind.inventory, conversations: false))),
        ],
      ),
    );
  }
}

/// Text that follows the NPC as a file of its own, with more to it than the
/// lines of the tab Look.
class _HologramRow extends StatelessWidget implements SettingPlace {
  const _HologramRow(this.file, {required this.from, required this.inherited});

  final FileContext file;
  final String? from, inherited;

  String get _path => '$guiHologramPath.id';

  @override
  Iterable<String> get places => <String>[_path];

  @override
  Widget build(BuildContext context) {
    final String? id = asString(file.at(_path)) ?? inherited;
    return SettingRow(
      file,
      _path,
      docs: Docs.holograms,
      from: from,
      onSetHere: () => file.edit(_path, id, step: 'choose a hologram'),
      warning: missingFile(file.editor, const <DocumentKind>[DocumentKind.hologram], id),
      control: (String field) => FilePicker(
        id: field,
        kind: DocumentKind.hologram,
        label: 'Hologram that follows it',
        value: id == null || id.isEmpty ? null : id,
        placeholder: 'None',
        disabled: from != null,
        onChanged: (String? next) => file.latest.edit(next == null ? guiHologramPath : _path, next, step: next == null ? 'take the hologram off' : 'choose a hologram'),
      ),
    );
  }
}

/// Where the hologram stands. Left empty it is above the head.
class _OffsetRow extends StatelessWidget implements SettingPlace {
  const _OffsetRow(this.file);

  final FileContext file;

  @override
  Iterable<String> get places => <String>['$guiHologramPath.offset'];

  @override
  Widget build(BuildContext context) {
    final String path = places.first;
    final List<Object?> offset = asList(file.at(path));
    final bool set = offset.length == 3;
    return SettingRow(
      file,
      path,
      note: set ? null : 'Above its head',
      onReset: set ? () => file.edit(path, null, step: 'put the hologram above its head') : null,
      wide: file.phone,
      control: (String id) => VectorField(
        id: id,
        label: 'Hologram at',
        min: -16,
        max: 16,
        step: .1,
        values: <double?>[for (int at = 0; at < 3; at++) set ? asDouble(offset[at]) : null],
        placeholders: const <String>['', '', ''],
        required: set,
        onChanged: (List<double?> next) => file.edit(path, <num>[for (final double? each in next) jsonNumber(each ?? 0)], step: 'move the hologram', coalesce: path),
      ),
    );
  }
}
