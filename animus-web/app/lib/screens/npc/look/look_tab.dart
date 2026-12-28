import 'package:arcane_ui/arcane_ui.dart';

import '../../../config/docs_links.dart';
import '../../../frame/editor_scope.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/npc_appearance.dart';
import '../../../logic/page/setting_index.dart';
import '../../../model/document_kind.dart';
import '../../../parts/form/module_rows.dart' show modulePath;
import '../../../parts/form/setting_group.dart';
import '../../../parts/pick/pick_field.dart';
import '../../../state/editor_store.dart';
import '../../skin/skin_row.dart';
import '../loose_rows.dart';
import '../npc_values.dart';
import 'body_groups.dart';
import 'effect_rows.dart';
import 'equipment_part.dart';
import 'seen_groups.dart';
import 'skin_pool.dart';
import 'text_rows.dart';

const String _tab = 'look';
const String _equipment = 'Equipment', _pose = 'Pose and size', _text = 'Name and text above it', _effects = 'Effects', _bossBar = 'Boss bar', _seen = 'Who sees it', _rig = 'Rig', _plugins = 'Other plugins';

/// What people look for in the settings of a body that its name does not say.
const Map<String, List<String>> _bodyWords = <String, List<String>>{
  'villager': <String>['profession', 'clothes', 'badge', 'level', 'biome'],
  'zombieVillager': <String>['profession', 'clothes', 'badge', 'level', 'biome'],
  'horse': <String>['coat', 'color', 'markings'],
  'llama': <String>['wool', 'color', 'chest'],
  'sheep': <String>['wool', 'color', 'sheared'],
  'wolf': <String>['coat', 'collar', 'sitting', 'angry', 'dog'],
  'cat': <String>['coat', 'collar', 'sitting', 'lying'],
  'parrot': <String>['feathers', 'color', 'sitting'],
  'fox': <String>['snow', 'sitting', 'sleeping', 'crouching'],
  'slime': <String>['size'],
  'magmaCube': <String>['size'],
  'phantom': <String>['size'],
  'blockDisplay': <String>['block', 'transform', 'scale'],
  'itemDisplay': <String>['item', 'transform', 'scale'],
  'textDisplay': <String>['text', 'background', 'opacity'],
  'droppedItem': <String>['item', 'stack'],
};

/// Every row of the tab Look.
final List<SettingEntry> lookSettings = <SettingEntry>[
  const SettingEntry(r'$.equipment', 'Equipment', tab: _tab, group: _equipment, words: <String>['armor', 'helmet', 'chestplate', 'boots', 'hand', 'held', 'item', 'weapon', 'saddle', 'wears'], docs: Docs.npcAppearance),
  for (final MapEntry<String, String> each in bodySettingsTypes.entries)
    if (each.key != 'player') SettingEntry(childPath(r'$', each.key), bodyLabel(each.value), tab: _tab, group: bodyLabel(each.value), words: _bodyWords[each.key] ?? const <String>['variant'], docs: Docs.npcFlags),
  SettingEntry(r'$.armorStand', bodyLabel(armorStandBody), tab: _tab, group: bodyLabel(armorStandBody), words: const <String>['arms', 'base plate', 'limbs', 'head', 'legs', 'marker', 'invisible', 'small'], docs: Docs.npcFlags),
  const SettingEntry(r'$.pose', 'Pose', tab: _tab, group: _pose, words: <String>['sitting', 'sleeping', 'sneaking', 'swimming', 'lying'], docs: Docs.npcPoses),
  const SettingEntry(r'$.attributes.scale', 'Scale', tab: _tab, group: _pose, words: <String>['size', 'big', 'small', 'giant'], tip: '1 is the usual size.', docs: Docs.npcAppearance),
  const SettingEntry(r'$.nameplate.visible', 'Name shown', tab: _tab, group: _text, words: <String>['nameplate', 'name tag', 'hide name'], docs: Docs.npcText),
  const SettingEntry(r'$.hologram.lines', 'Lines above it', tab: _tab, group: _text, words: <String>['hologram', 'text', 'title'], tip: 'Players see them above its name.', docs: Docs.npcText),
  const SettingEntry(r'$.hologram', 'Text style', tab: _tab, group: _text, words: <String>['line height', 'view range', 'shadow', 'billboard', 'see through', 'animate'], docs: Docs.npcText),
  const SettingEntry(r'$.glowing', 'Glowing', tab: _tab, group: _effects, words: <String>['glow', 'outline'], docs: Docs.npcFlags),
  const SettingEntry(r'$.teamColor', 'Glow color', tab: _tab, group: _effects, words: <String>['team', 'outline'], docs: Docs.npcFlags),
  const SettingEntry(r'$.baby', 'Baby', tab: _tab, group: _effects, words: <String>['child', 'small'], docs: Docs.npcFlags),
  const SettingEntry(r'$.usingItem', 'Using item', tab: _tab, group: _effects, words: <String>['shield', 'block', 'bow', 'eat'], tip: 'Raises a shield, draws a bow or eats what is in its hand.', docs: Docs.npcFlags),
  const SettingEntry(r'$.listed', 'In tab list', tab: _tab, group: _effects, words: <String>['player list'], docs: Docs.npcFlags),
  const SettingEntry(r'$.gravity', 'Gravity', tab: _tab, group: _effects, words: <String>['fall', 'float'], docs: Docs.npcFlags),
  const SettingEntry(r'$.bossBar', 'Boss bar', tab: _tab, group: _bossBar, advanced: true, words: <String>['health bar'], docs: Docs.npcFlags),
  const SettingEntry(r'$.bossBar.title', 'Title', tab: _tab, group: _bossBar, advanced: true),
  const SettingEntry(r'$.bossBar.color', 'Color', tab: _tab, group: _bossBar, advanced: true),
  const SettingEntry(r'$.bossBar.style', 'Notches', tab: _tab, group: _bossBar, advanced: true, words: <String>['segments', 'style']),
  const SettingEntry(r'$.bossBar.progress', 'Fill', tab: _tab, group: _bossBar, advanced: true, words: <String>['progress', 'health']),
  const SettingEntry(r'$.bossBar.range', 'Seen from', tab: _tab, group: _bossBar, advanced: true, words: <String>['range', 'distance']),
  const SettingEntry(r'$.bossBar.flags', 'Around it', tab: _tab, group: _bossBar, advanced: true, words: <String>['fog', 'music', 'sky', 'flags']),
  const SettingEntry(r'$.bossBar.permission', 'Permission', tab: _tab, group: _bossBar, advanced: true, tip: 'Only players who have it see the bar.', docs: Docs.permissions),
  const SettingEntry(r'$.viewers.mode', 'Shown to', tab: _tab, group: _seen, advanced: true, words: <String>['hide', 'visibility', 'viewers', 'allow', 'deny'], docs: Docs.npcLimits),
  const SettingEntry(r'$.viewers.players', 'Players', tab: _tab, group: _seen, advanced: true, words: <String>['viewers']),
  const SettingEntry(r'$.viewers.groups', 'Permission groups', tab: _tab, group: _seen, advanced: true, words: <String>['viewers', 'rank'], tip: 'One a line. A player is in one with the permission group.<name>.', docs: Docs.permissions),
  const SettingEntry(r'$.viewers.permissions', 'Permissions', tab: _tab, group: _seen, advanced: true, words: <String>['viewers'], tip: 'One a line. Any of them counts.', docs: Docs.permissions),
  const SettingEntry(r'$.viewers.range', 'Within', tab: _tab, group: _seen, advanced: true, words: <String>['viewers', 'range', 'distance'], tip: 'Players farther away see it like everyone else.'),
  SettingEntry(modulePath(mirrorModule), 'Mirrors the viewer', tab: _tab, group: _seen, advanced: true, words: const <String>['skin of the player', 'copy']),
  const SettingEntry(r'$.rig.id', 'Rig', tab: _tab, group: _rig, advanced: true, words: <String>['model', 'blockbench', 'custom'], tip: 'A model of display entities in place of the body.', docs: Docs.rigs),
  const SettingEntry(r'$.disguise', 'Disguise', tab: _tab, group: _plugins, advanced: true, words: <String>['libsdisguises']),
  SettingEntry(modulePath(modelEngineModule), 'Model Engine', tab: _tab, group: _plugins, advanced: true, words: const <String>['model']),
  SettingEntry(modulePath(mythicModule), 'MythicMobs', tab: _tab, group: _plugins, advanced: true, words: const <String>['mob', 'mythic']),
];

/// What it wears, how it stands and what is written above it. `$` of [file]
/// is the NPC, or the values of a trait group.
class LookTab extends StatelessWidget {
  const LookTab(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<(Object?,)>(
        // Trait groups change what counts here.
        read: (Editor editor) => (editor.store.workspace?.documents,),
        also: file,
        builder: (BuildContext context, Editor editor, (Object?,) now) => _tabOf(file.tidy(r'$.modules'), NpcValues(file)),
      );

  Widget _tabOf(FileContext file, NpcValues values) {
    final List<Widget> bodies = values.isGroup ? _bodiesOfGroup(values) : <Widget>[?bodyGroup(file, values, values.body)];
    final List<Widget> effects = effectRows(file, values);
    return TabColumn(<Widget>[
      if (values.isGroup) ...<Widget>[
        LooseRows(
          file,
          group: 'Skin',
          paths: <String>[r'$.skin', r'$.player', skinModulePath],
          also: (values, file.store.libraryRevisionOf(DocumentKind.skin)),
          rows: () => <Widget>[SkinRow(file, values), SkinOptions(file, values)],
        ),
        skinPoolGroup(file),
      ],
      SettingGroup(
        file,
        label: _equipment,
        startsOpen: true,
        paths: const <String>[r'$.equipment'],
        also: values,
        rows: () => <Widget>[EquipmentPart(file, values), ...otherEquipmentRows(file)],
      ),
      ...bodies,
      SettingGroup(
        file,
        label: _pose,
        startsOpen: true,
        paths: const <String>[r'$.pose', r'$.attributes'],
        also: values,
        rows: () => <Widget>[if (PoseRow.applies(values)) PoseRow(file, values), ScaleRow(file, values)],
      ),
      SettingGroup(
        file,
        label: _text,
        startsOpen: true,
        paths: const <String>[r'$.nameplate', r'$.hologram'],
        also: values,
        rows: () => <Widget>[NameShownRow(file, values), HologramLines(file, values), if (TextStylePart.applies(values)) TextStylePart(file, values)],
      ),
      if (effects.isNotEmpty)
        SettingGroup(
          file,
          label: _effects,
          startsOpen: true,
          paths: <String>[for (final String trait in npcTraits) childPath(r'$', trait)],
          also: values,
          rows: () => effectRows(file, values),
        ),
      if (file.advanced) ...<Widget>[bossBarGroup(file, values), viewersGroup(file, values), rigGroup(file, values), pluginGroup(file, values)],
    ]);
  }

  /// A trait group can carry settings for bodies of any kind, so it shows the
  /// ones it has and offers the others.
  List<Widget> _bodiesOfGroup(NpcValues values) {
    final List<String> types = <String>[
      for (final MapEntry<String, String> each in bodySettingsTypes.entries)
        if (each.key != 'player' && values.own.containsKey(each.key)) each.value,
      if (values.own.containsKey('armorStand')) armorStandBody,
    ];
    return <Widget>[
      for (final String type in types) ?bodyGroup(file, values, type),
      if (file.advanced && !file.finding) _AddBody(file, types),
    ];
  }
}

class _AddBody extends StatelessWidget {
  const _AddBody(this.file, this.have);

  final FileContext file;
  final List<String> have;

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(8)));

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _line
      ], children: <Widget>[
        PickField<String>(
          label: 'Add settings of a body',
          adds: true,
          picks: () => <Pick<String>>[
            for (final String type in <String>[...bodySettingsTypes.values, armorStandBody])
              if (type != playerBody && !have.contains(type)) Pick<String>(type, bodyLabel(type)),
          ]..sort((Pick<String> a, Pick<String> b) => a.name.compareTo(b.name)),
          onPicked: (String type) {
            final String path = childPath(r'$', type == armorStandBody ? 'armorStand' : bodySettingsField(type)!);
            file.expect(path);
            file.edit(path, const <String, Object?>{}, step: 'add ${bodyLabel(type).toLowerCase()} settings');
          },
        ),
      ]);
}
