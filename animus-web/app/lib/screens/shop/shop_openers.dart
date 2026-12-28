import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/change_sets.dart' show DraftState;
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/named_ids.dart' show idName;
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../model/server_binding.dart' show documentKey;
import '../../parts/face.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/pick/pick_field.dart';
import '../../parts/row_fact.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import '../../state/live_session.dart';
import 'settings_tab.dart' show shopStyles;
import 'shop_module.dart';

/// Who opens the shop, and with which window.
class ShopOpeners extends StatelessWidget {
  const ShopOpeners(this.file, {super.key});

  final FileContext file;

  Editor get _editor => file.editor;

  static String _key(DocumentKind kind, String id) => 'opener ${documentKey(kind, id)}';

  static Object? _shared(Editor editor) => editor.store.workspace?.documents;

  @override
  Widget build(BuildContext context) => Watch<(Object?, int, String)>(
        read: (Editor editor) => (_shared(editor), editor.store.libraryRevisionOf(DocumentKind.npc), file.state.open.entries.where((MapEntry<String, bool> each) => each.value && each.key.startsWith('opener ')).map((MapEntry<String, bool> each) => each.key).join('\n')),
        also: (file.id, file.advanced),
        builder: (BuildContext context, Editor editor, (Object?, int, String) _) {
          final List<AnimusDocument> users = shopUsers(editor.store.workspace?.documents ?? const <AnimusDocument>[], file.id);
          return WorkProperties(children: <Widget>[
            WorkProperty(
              label: 'Opened by',
              wide: true,
              tip: 'A click on them opens the shop.',
              tipHref: Docs.shops.url,
              control: StyledBox(children: <Widget>[
                if (users.isEmpty) const StyledBox(styles: <BoxStyle>[_words], children: <Widget>[MutedLine('Nobody yet')]),
                if (users.isNotEmpty) WorkOrder(label: 'Opened by', items: <WorkOrderItem>[for (final AnimusDocument each in users) _user(each)]),
                StyledBox(styles: const <BoxStyle>[_under], children: <Widget>[_add(users)]),
              ]),
            ),
          ]);
        },
      );

  static const BoxStyle _under = BoxStyle(padding: Insets.symmetric(vertical: Length.px(WorkSize.gap)));
  static const BoxStyle _words = BoxStyle(padding: Insets.symmetric(vertical: Length.px(4)));

  Widget _add(List<AnimusDocument> users) => PickField<(DocumentKind, String)>(
        label: file.advanced ? 'Add NPC or trait group' : 'Add NPC',
        adds: true,
        nothing: 'No other NPC here',
        picks: () {
          final Set<String> taken = <String>{for (final AnimusDocument each in users) documentKey(each.kind, each.id)};
          return <Pick<(DocumentKind, String)>>[
            for (final DocumentKind kind in <DocumentKind>[DocumentKind.npc, if (file.advanced) DocumentKind.group])
              for (final LibraryEntry entry in _editor.store.library(kind))
                if (entry.draft != DraftState.deleted && !taken.contains(entry.key))
                  Pick<(DocumentKind, String)>(
                    (kind, entry.id),
                    entry.name,
                    leading: FileFace(entry),
                    note: switch (asString(shopModuleIn(kind, _editor.store.document(kind, entry.id)?.json)['shop'])) { null => null, final String other => 'Opens ${_editor.actions.nameOf(DocumentKind.shop, other)}' },
                    detail: _editor.advanced ? entry.id : null,
                    group: file.advanced ? kind.label : null,
                    words: <String>[entry.id],
                  ),
          ];
        },
        onPicked: ((DocumentKind, String) picked) => unawaited(_attach(picked.$1, picked.$2)),
      );

  /// A file of the server that is not here yet is read first.
  Future<void> _attach(DocumentKind kind, String id) async {
    final Editor editor = _editor;
    await editor.session?.ensureLoaded(<DocumentRef>[DocumentRef(kind, id)]);
    final AnimusDocument? document = editor.store.document(kind, id);
    final String name = editor.actions.nameOf(kind, id);
    if (document == null) return editor.toasts.say('Could not read $name from the server', tone: WorkTone.problem);
    final String? before = asString(shopModuleIn(kind, document.json)['shop']);
    _change(kind, id, (JsonMap module) => <String, Object?>{...module, 'shop': file.id}, 'let $name open the shop');
    if (before != null) editor.toasts.undoable('$name opened ${editor.actions.nameOf(DocumentKind.shop, before)} before');
  }

  void _change(DocumentKind kind, String id, JsonMap? Function(JsonMap module) edit, String step) => unawaited(_editor.store.commit(
        documents: <DocumentChange>[DocumentChange.update(kind, id, (Object? latest) => withShopModule(kind, asMap(latest), edit(shopModuleIn(kind, latest))))],
        label: step,
      ));

  WorkOrderItem _user(AnimusDocument user) {
    final String key = _key(user.kind, user.id), name = _editor.actions.nameOf(user.kind, user.id);
    final LibraryEntry? entry = _editor.store.libraryEntry(user.kind, user.id);
    final bool open = file.advanced && (file.state.open[key] ?? false);
    void detach() {
      _change(user.kind, user.id, (JsonMap _) => null, 'take the shop off $name');
      _editor.toasts.undoable('$name does not open it any more');
    }

    void visit() => _editor.actions.open(user.kind, user.id);
    return WorkOrderItem(
      WorkRow(
        id: key,
        name: name,
        leading: entry == null ? null : FileFace(entry),
        expanded: file.advanced ? open : null,
        onTap: file.advanced ? () => _editor.view.change(() => file.state.open[key] = !open) : visit,
        marks: <Widget>[if (user.kind == DocumentKind.group) const RowFact('Trait group')],
        tools: <Widget>[
          if (file.advanced) IconButton(icon: ArcaneIcon.arrowUpRight(size: IconSize.sm), tooltip: 'Open $name', size: ButtonSize.iconSm, onPressed: visit),
          IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Take the shop off $name', size: ButtonSize.iconSm, onPressed: detach),
        ],
        keepsTools: true,
      ),
      builder: () => _window(user, name),
    );
  }

  /// What the NPC has in place of the window of the shop.
  Widget _window(AnimusDocument user, String name) {
    final JsonMap module = shopModuleIn(user.kind, user.json), look = asMap(module['villager']);
    final bool villager = user.kind == DocumentKind.npc && isVillagerBody(asMap(user.json));
    void put(String key, Object? value) => _change(user.kind, user.id, (JsonMap now) => withField(now, key, value), 'change the shop window of $name');
    void putLook(String key, Object? value) {
      final JsonMap next = withField(look, key, value);
      put('villager', next.isEmpty ? null : next);
    }

    return WorkProperties(depth: 1, children: <Widget>[
      WorkProperty(
        label: 'Opens as',
        control: ChoiceField<String>(
          label: 'Window of $name',
          beside: false,
          value: asString(module['style']) ?? '',
          options: <Pick<String>>[const Pick<String>.unset('', 'As the shop'), ...shopStyles],
          onChanged: (String next) => put('style', next.isEmpty ? null : next),
        ),
      ),
      if (villager) ...<Widget>[
        WorkProperty(
          label: 'Profession',
          tip: 'Stands in the title of the trading screen, and is the title of a shop without one.',
          control: ChoiceField<String>(
            label: 'Profession of $name',
            value: asString(look['profession']) ?? '',
            options: <Pick<String>>[const Pick<String>.unset(''), for (final String id in villagerProfessions) Pick<String>(id, idName(id))],
            onChanged: (String next) => putLook('profession', next.isEmpty ? null : next),
          ),
        ),
        WorkProperty(
          label: 'Level',
          control: ChoiceField<int>(
            label: 'Level of $name',
            value: asInt(look['level']) ?? 1,
            options: <Pick<int>>[for (final (int at, String level) in villagerLevels.indexed) Pick<int>(at + 1, level)],
            onChanged: (int next) => putLook('level', next == 1 ? null : next),
          ),
        ),
      ],
    ]);
  }
}
