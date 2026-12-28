import 'package:arcane_ui/arcane_ui.dart';

import '../../../config/docs_links.dart';
import '../../../frame/editor_scope.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/item_slots.dart' show hireModule;
import '../../../logic/npc/npc_appearance.dart' show clickRedirectField;
import '../../../logic/npc/npc_tabs.dart' show shopModuleKey;
import '../../../logic/page/setting_index.dart';
import '../../../logic/suggest/person_names.dart' show PersonKind;
import '../../../model/document_kind.dart';
import '../../../parts/form/module_rows.dart';
import '../../../parts/form/schema_form.dart';
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/pick/person_picker.dart';
import '../../../state/editor_store.dart';
import '../loose_rows.dart';
import '../npc_values.dart';
import 'behavior_rows.dart';
import 'click_clash.dart';
import 'opener_rows.dart';
import 'stored_items.dart';

const String _tab = 'talk-and-trade';
const String _behaviors = 'Behaviors', _click = 'On a click', _hire = 'Hiring', _items = 'Stored items';
const String _redirect = '\$.$clickRedirectField';

/// Every row of the tab Talk and trade.
final List<SettingEntry> talkSettings = <SettingEntry>[
  const SettingEntry(r'$.behaviors', 'Behaviors', tab: _tab, group: _behaviors, words: <String>['conversation', 'talk', 'dialog', 'script', 'says'], docs: Docs.behaviors),
  SettingEntry('$shopPath.shop', 'Shop', tab: _tab, group: _click, words: const <String>['trade', 'sell', 'buy', 'merchant'], tip: 'A trade window. A sneaking administrator selects the NPC instead.', docs: Docs.shops),
  SettingEntry('$shopPath.openOn', 'Shop opens on', tab: _tab, group: _click, module: shopModuleKey, words: const <String>['click', 'left', 'right']),
  SettingEntry('$shopPath.style', 'Shop window', tab: _tab, group: _click, module: shopModuleKey, advanced: true, words: const <String>['chest', 'native', 'style'], tip: 'For this NPC. The shop has its own.'),
  SettingEntry('$shopPath.villager', 'Villager in the title', tab: _tab, group: _click, module: shopModuleKey, advanced: true, words: const <String>['profession', 'level']),
  SettingEntry('$guiOpenPath.id', 'Opens a GUI', tab: _tab, group: _click, module: guiModuleKey, words: const <String>['menu', 'chest', 'window', 'inventory', 'gloss'], docs: Docs.chestGuis),
  SettingEntry('$guiOpenPath.openOn', 'GUI opens on', tab: _tab, group: _click, module: guiModuleKey, words: const <String>['click', 'left', 'right']),
  SettingEntry('$guiHologramPath.id', 'Hologram that follows it', tab: _tab, group: _click, module: guiModuleKey, advanced: true, words: const <String>['sign', 'text']),
  SettingEntry('$guiHologramPath.offset', 'Hologram at', tab: _tab, group: _click, module: guiModuleKey, advanced: true, words: const <String>['offset'], tip: 'Blocks from its feet.'),
  const SettingEntry(_redirect, 'Passes clicks to', tab: _tab, group: _click, advanced: true, words: <String>['redirect', 'other npc'], tip: 'A click on it counts as one on that NPC while that one is spawned.', docs: Docs.npcInteractions),
  SettingEntry(hirePath, 'Can be hired', tab: _tab, group: _hire, advanced: true, words: const <String>['bodyguard', 'hire', 'price']),
  SettingEntry('$hirePath.price', 'Price', tab: _tab, group: _hire, module: hireModule, advanced: true, words: const <String>['money', 'cost'], tip: 'Money of the server economy.'),
  SettingEntry('$hirePath.items', 'Items', tab: _tab, group: _hire, module: hireModule, advanced: true, words: const <String>['cost', 'price']),
  SettingEntry('$hirePath.durationMinutes', 'Minutes', tab: _tab, group: _hire, module: hireModule, advanced: true, words: const <String>['duration', 'time', 'how long']),
  SettingEntry('$hirePath.permission', 'Permission to hire', tab: _tab, group: _hire, module: hireModule, advanced: true, docs: Docs.permissions),
  const SettingEntry(r'$.inventory.size', 'Slots', tab: _tab, group: _items, advanced: true, words: <String>['inventory', 'size', 'chest'], tip: 'Items that behaviors and modules read. Nothing in the game shows them.', docs: Docs.npcInventory),
  const SettingEntry(r'$.inventory.slots', 'Stored items', tab: _tab, group: _items, advanced: true, words: <String>['inventory'], docs: Docs.npcInventory),
];

/// What it does when somebody clicks it, comes near or waits. `$` of [file]
/// is the NPC, or the values of a trait group.
class TalkTab extends StatelessWidget {
  const TalkTab(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<(Object?, int, int)>(
        // Trait groups change what counts here, and what answers a click
        // depends on the behaviors, shops and quests that are here.
        read: (Editor editor) => (editor.store.workspace?.documents, editor.store.libraryRevisionOf(DocumentKind.shop), editor.store.libraryRevisionOf(DocumentKind.behavior)),
        also: file,
        builder: (BuildContext context, Editor editor, (Object?, int, int) now) => _tabOf(file.tidy(r'$.modules'), NpcValues(file), libraries: (now.$2, now.$3)),
      );

  Widget _tabOf(FileContext file, NpcValues values, {required Object libraries}) {
    final Map<String, String> clashes = clickClashes(file, values);
    return TabColumn(<Widget>[
      SettingGroup(
        file,
        label: _behaviors,
        startsOpen: true,
        paths: const <String>[r'$.behaviors'],
        also: (values, libraries, file.store.libraryRevisionOf(DocumentKind.group)),
        rows: () => <Widget>[BehaviorRows(file, values)],
      ),
      SettingGroup(
        file,
        label: _click,
        startsOpen: true,
        paths: <String>[shopPath, guiPath, _redirect],
        also: (values, libraries, clashes.values.join('\n'), file.store.libraryRevisionOf(DocumentKind.inventory), file.store.libraryRevisionOf(DocumentKind.hologram)),
        rows: () => <Widget>[
          ...shopRows(file, values, clash: clashes[shopModuleKey]),
          ...guiRows(file, values, clash: clashes[guiModuleKey]),
          if (file.advanced && !values.isGroup) _RedirectRow(file),
        ],
      ),
      if (file.advanced) ...<Widget>[
        LooseRows(
          file,
          group: _hire,
          paths: <String>[hirePath],
          also: values,
          rows: () => <Widget>[
            ModuleRows(
              file,
              hireModule,
              from: values.moduleFrom(hireModule),
              inherited: values.moduleInherited(hireModule),
              rows: () => <Widget>[
                ...SchemaForm.rows(file, hirePath, view: file.schema, node: moduleSpec(file, hireModule)?.schema, skip: const <String>{'enabled', 'items'}, depth: 2),
                HireItems(file),
              ],
            ),
          ],
        ),
        if (!values.isGroup || values.own['inventory'] != null) storedItemsGroup(file, values),
      ],
    ]);
  }
}

/// The NPC that answers in place of this one.
class _RedirectRow extends StatelessWidget implements SettingPlace {
  const _RedirectRow(this.file);

  final FileContext file;

  @override
  Iterable<String> get places => const <String>[_redirect];

  @override
  Widget build(BuildContext context) {
    final String? own = asString(file.at(r'$.uuid'));
    return SettingRow(
      file,
      _redirect,
      control: (String id) => PersonPicker(id: id, kind: PersonKind.npc, label: 'Passes clicks to', value: asString(file.at(_redirect)), exclude: <String>{?own}, onChanged: (String? uuid) => file.edit(_redirect, uuid, step: 'pass clicks on')),
    );
  }
}
