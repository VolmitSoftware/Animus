import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../config/docs_links.dart';
import '../../../frame/editor_scope.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/inspect/schema_fields.dart' show FieldSpec;
import '../../../logic/npc/item_slots.dart' show hireModule;
import '../../../logic/npc/module_rows.dart';
import '../../../logic/npc/npc_attributes.dart';
import '../../../logic/npc/npc_integrations.dart' show integrationModules;
import '../../../logic/npc/npc_tabs.dart';
import '../../../logic/npc/schedule_model.dart' show scheduleModule;
import '../../../logic/page/setting_index.dart';
import '../../../logic/plural.dart';
import '../../../parts/form/attribute_rows.dart';
import '../../../parts/form/module_rows.dart';
import '../../../parts/form/schema_form.dart';
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/form/value_rows.dart' show MutedLine;
import '../../../parts/text/code_field.dart';
import '../../skin/skin_row.dart' show skinModuleKey;
import '../loose_rows.dart';
import '../look/seen_groups.dart' show mirrorModule;
import '../npc_values.dart';
import '../talk/opener_rows.dart' show guiModuleKey;

const String _tab = 'modules';
const String _attributes = 'Other attributes', _modules = 'Modules of other plugins', _fields = 'Other fields';

/// Modules that another tab has a form for.
final Set<String> _placed = <String>{...tabModules, ...integrationModules.keys, 'animus:look-close', 'animus:home', 'animus:riding', scheduleModule, mirrorModule, guiModuleKey, hireModule, skinModuleKey};

/// Root fields that another part of the form or the code alone has.
final Set<String> _known = <String>{...npcLaidOut, ...importRecordKeys};

/// Every row of the tab More.
final List<SettingEntry> moreSettings = <SettingEntry>[
  ...attributeSettings(AttributePlace.other, tab: _tab, group: _attributes, docs: Docs.npcAppearance),
  const SettingEntry(r'$.modules', 'Modules', tab: _tab, group: _modules, advanced: true, words: <String>['plugin', 'import', 'citizens', 'shopkeepers', 'denizen', 'add module'], docs: Docs.npc, counts: _hasOtherModule),
];

bool _otherAttribute(String id) => attributePlace(id) == AttributePlace.other;

/// What an import wrote down for itself changes nothing in the game.
bool _hasOtherModule(Object? modules) => asMap(modules).keys.any((String key) => !_placed.contains(key) && !importedModule(key));

/// What no other tab knows: numbers of the body, what an import brought and
/// what plugins keep in the file.
class MoreTab extends StatelessWidget {
  const MoreTab(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<(Object?,)>(
        // Trait groups change the values that count.
        read: (Editor editor) => (editor.store.workspace?.documents,),
        also: file,
        builder: (BuildContext context, Editor editor, (Object?,) now) => _tabOf(file.tidy(r'$.modules'), NpcValues(file)),
      );

  Widget _tabOf(FileContext file, NpcValues values) {
    final List<String> modules = <String>[for (final String key in asMap(file.at(r'$.modules')).keys) if (!_placed.contains(key)) key];
    final List<String> imported = modules.where(importedModule).toList(), other = modules.where((String key) => !importedModule(key)).toList();
    final bool attributes = attributeSpecs(file.schema).any((AttributeSpec each) => _otherAttribute(each.id)) || asMap(file.at(r'$.attributes')).keys.any((String key) => _otherAttribute(bareAttributeId(key)));
    final JsonMap root = asMap(file.at(r'$'));
    final List<String> rest = <String>[
      for (final String key in <String>{...root.keys, ..._schemaKeys()})
        if (!_known.contains(key) && key != 'skins') key,
    ];
    final int set = rest.where(root.containsKey).length;
    return TabColumn(<Widget>[
      if (attributes)
        SettingGroup(
          file,
          label: _attributes,
          startsOpen: true,
          counts: false,
          paths: const <String>[r'$.attributes'],
          rows: () => AttributeRows.rows(file, where: _otherAttribute, bodyType: values.isGroup ? null : values.body),
        ),
      for (final String key in imported) UnknownModule(file, key),
      SettingGroup(
        file,
        label: _modules,
        startsOpen: true,
        counts: false,
        paths: <String>[for (final String key in other) modulePath(key), if (other.isEmpty) r'$.modules'],
        also: (values, file.plugins.join(' '), other.join(' ')),
        rows: () => <Widget>[
          if (other.isEmpty) const _Nothing(),
          for (final String key in other)
            if (moduleSpec(file, key) == null) UnknownModule(file, key, depth: 1) else ModuleRows(file, key, from: values.moduleFrom(key), inherited: values.moduleInherited(key)),
          if (!file.finding) AddModule(file, where: (String key) => !_placed.contains(key)),
        ],
      ),
      if (rest.isNotEmpty)
        SettingGroup(
          file,
          label: _fields,
          counts: false,
          paths: <String>[for (final String key in rest) childPath(r'$', key)],
          summary: () => set == 0 ? 'None' : countOf(set, 'field'),
          rows: () => SchemaForm.rows(file, r'$', view: file.schema, node: file.schema.root, skip: _known, otherLabel: 'Without a form', depth: 1),
        ),
      if (values.merged != null && !file.finding) _Effective(file, values),
    ]);
  }

  Iterable<String> _schemaKeys() => file.schema.fields(file.schema.root, file.at(r'$')).map((FieldSpec field) => field.key);
}

class _Nothing extends StatelessWidget {
  const _Nothing();

  static const BoxStyle _line = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(WorkSize.gap)));

  @override
  Widget build(BuildContext context) => const StyledBox(styles: <BoxStyle>[_line], children: <Widget>[MutedLine('Nothing here')]);
}

/// The NPC as the server sees it, with its trait groups laid under it.
class _Effective extends StatelessWidget {
  const _Effective(this.file, this.values);

  final FileContext file;
  final NpcValues values;

  @override
  Widget build(BuildContext context) => SettingGroup(
        file,
        label: 'Effective values',
        paths: const <String>[],
        also: values,
        summary: () => 'With ${namesLine(values.merged!.groups)}',
        tools: () => <Widget>[
          Button.ghost(label: 'Copy', semanticLabel: 'Copy the effective values', icon: ArcaneIcon.copy(size: IconSize.sm), size: ButtonSize.sm, onPressed: () => unawaited(file.editor.actions.copyText(prettyJson(values.json), 'Effective values copied'))),
        ],
        rows: () => <Widget>[
          SettingPart(places: const <String>[], inset: true, child: CodeField(text: prettyJson(values.json), label: 'Effective values', readOnly: true, lines: 24, onChanged: (String _) {})),
        ],
      );
}
