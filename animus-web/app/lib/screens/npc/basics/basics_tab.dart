import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../config/docs_links.dart';
import '../../../frame/editor_scope.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/group_model.dart' show npcGroups;
import '../../../logic/npc/npc_appearance.dart' show validOwner;
import '../../../logic/page/setting_index.dart';
import '../../../logic/plural.dart';
import '../../../logic/suggest/person_names.dart' show PersonKind;
import '../../../model/document_kind.dart';
import '../../../model/server_binding.dart' show ServerBase;
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/mono.dart';
import '../../../parts/pick/person_picker.dart';
import '../../../state/editor_store.dart';
import '../../skin/skin_row.dart';
import '../loose_rows.dart';
import '../npc_values.dart';
import '../rich_text_field.dart';
import 'body_row.dart';
import 'named_places_rows.dart';
import 'place_rows.dart';
import 'shared_rows.dart';
import 'tags_row.dart';

const String _tab = 'basics';
const String _first = 'Character', _place = 'Place', _shared = 'Trait groups and tags', _identity = 'Identity', _named = 'Named places';

/// Whether the rows of the place of an NPC are open.
bool placeIsOpen(FileContext file) => file.tab?.slug == _tab && !file.finding && (file.state.open[SettingGroup.idOf(file, tab: _tab, label: _place)] ?? true);

bool _tilted(Object? value) => (asDouble(value) ?? 0) != 0;

/// The server gives every NPC a UUID.
bool _never(Object? _) => false;

/// Every row of the tab Basics.
final List<SettingEntry> basicsSettings = <SettingEntry>[
  const SettingEntry(r'$.name', 'Name', tab: _tab, group: _first, words: <String>['title', 'called', 'color'], tip: 'Shown above it. Codes such as &a give it colors.', docs: Docs.npcText),
  const SettingEntry(r'$.type', 'Body', tab: _tab, group: _first, words: <String>['mob', 'creature', 'entity', 'type', 'villager', 'player'], docs: Docs.npcAppearance),
  ...skinSettings(tab: _tab, group: _first),
  const SettingEntry(r'$.spawned', 'Spawned', tab: _tab, group: _first, words: <String>['active', 'visible', 'despawn'], tip: 'Whether it stands in the world. A despawned one stays saved.', docs: Docs.npcActivation),
  const SettingEntry(r'$.position.world', 'World', tab: _tab, group: _place, words: <String>['dimension'], docs: Docs.npc),
  const SettingEntry(r'$.position', 'Position', tab: _tab, group: _place, words: <String>['location', 'coordinates', 'where', 'x y z'], tip: 'Where its feet are. Y is one above the block that it stands on.', docs: Docs.npc),
  const SettingEntry(r'$.position.yaw', 'Facing', tab: _tab, group: _place, words: <String>['yaw', 'direction', 'rotation', 'looks'], tip: '0 is south, 90 west, 180 north and -90 east.', docs: Docs.npc),
  const SettingEntry(r'$.position.pitch', 'Head tilt', tab: _tab, group: _place, advanced: true, words: <String>['pitch', 'look up', 'look down'], tip: '-90 looks up and 90 looks down.', docs: Docs.npc, counts: _tilted),
  const SettingEntry(r'$.groups', 'Trait groups', tab: _tab, group: _shared, advanced: true, words: <String>['template', 'inherit'], docs: Docs.groupMerge),
  const SettingEntry(r'$.tags', 'Tags', tab: _tab, group: _shared, advanced: true, words: <String>['label'], tip: 'For finding NPCs, at most 32.', docs: Docs.npc),
  const SettingEntry(r'$.uuid', 'UUID', tab: _tab, group: _identity, advanced: true, words: <String>['id'], docs: Docs.npc, counts: _never),
  const SettingEntry(r'$.owner', 'Owner', tab: _tab, group: _identity, advanced: true, words: <String>['player'], tip: 'A player who can change it in the game. None for an NPC of the server.', docs: Docs.npcOwner),
  const SettingEntry(r'$.poses', 'Named facings', tab: _tab, group: _named, advanced: true, words: <String>['pose', 'direction', 'turn'], docs: Docs.namedFacings),
  const SettingEntry(r'$.anchors', 'Anchors', tab: _tab, group: _named, advanced: true, words: <String>['place', 'navigate', 'teleport'], docs: Docs.npcAnchors),
];

/// Who it is and where it stands.
class BasicsTab extends StatelessWidget {
  const BasicsTab(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<(Object?, Object?)>(
        // Trait groups change what counts here, and what the server has says
        // whether the switch has reached it.
        read: (Editor editor) => (editor.store.workspace?.documents, editor.store.workspace?.server?.bases[file.key]),
        also: file,
        builder: (BuildContext context, Editor editor, (Object?, Object?) now) => _tabOf(file.tidy(r'$.modules'), NpcValues(file), now.$2 as ServerBase?),
      );

  Widget _tabOf(FileContext file, NpcValues values, ServerBase? base) => TabColumn(<Widget>[
        LooseRows(
          file,
          group: _first,
          paths: <String>[r'$.name', r'$.type', r'$.skin', r'$.player', skinModulePath, r'$.spawned'],
          also: (values, base, file.store.libraryRevisionOf(DocumentKind.skin)),
          rows: () => <Widget>[
            SettingRow(
              file,
              r'$.name',
              control: (String id) => RichTextField(id: id, label: 'Name', value: asString(file.at(r'$.name')) ?? '', onChanged: (String name) => file.edit(r'$.name', name, step: 'rename', coalesce: r'$.name')),
            ),
            BodyRow(file, values),
            if (values.body == playerBody) ...<Widget>[SkinRow(file, values), SkinOptions(file, values)],
            SwitchRow(file, r'$.spawned', standard: false, keepsStandard: true, note: _spawnNote(base)),
          ],
        ),
        SettingGroup(
          file,
          label: _place,
          startsOpen: true,
          paths: const <String>[r'$.position'],
          rows: () => <Widget>[
            WorldRow(file),
            PositionRow(file),
            AngleRow(file, r'$.position.yaw', compass: true),
            if (file.advanced) AngleRow(file, r'$.position.pitch', min: -90, max: 90),
          ],
        ),
        if (file.advanced) ...<Widget>[
          SettingGroup(
            file,
            label: _shared,
            startsOpen: npcGroups(values.own).isNotEmpty || jsonStrings(values.own['tags']).isNotEmpty,
            summary: () {
              final List<String> names = <String>[...npcGroups(values.own), ...jsonStrings(values.own['tags'])];
              return names.isEmpty ? 'None' : namesLine(names);
            },
            paths: const <String>[r'$.groups', r'$.tags'],
            also: (values, file.store.libraryRevisionOf(DocumentKind.group)),
            rows: () => <Widget>[TraitGroupRows(file, values), FromGroupsPart(file, values), TagsRow(file, values)],
          ),
          SettingGroup(file, label: _identity, paths: const <String>[r'$.uuid', r'$.owner'], summary: () => null, rows: () => <Widget>[_uuid(), _owner()]),
          SettingGroup(
            file,
            label: _named,
            paths: const <String>[r'$.poses', r'$.anchors'],
            rows: () => <Widget>[
              NamedList(label: 'Named facings', path: r'$.poses', child: FacingRows(file)),
              NamedList(label: 'Anchors', path: r'$.anchors', child: AnchorRows(file)),
            ],
          ),
        ],
      ]);

  /// The switch is a value of the file, so on a server it waits for Apply.
  String? _spawnNote(ServerBase? base) {
    if (base == null) return null;
    final Object? there = asMap(base.source)['spawned'];
    return there is bool && there != file.at(r'$.spawned') ? 'Not applied yet' : null;
  }

  Widget _uuid() {
    final String uuid = asString(file.at(r'$.uuid')) ?? '';
    return SettingRow(
      file,
      r'$.uuid',
      named: false,
      control: (String _) => MonoValue(uuid),
      tools: <Widget>[
        if (uuid.isNotEmpty) IconButton(icon: ArcaneIcon.copy(size: IconSize.sm), tooltip: 'Copy the UUID', size: ButtonSize.iconSm, onPressed: () => unawaited(file.editor.actions.copyText(uuid, 'UUID copied'))),
      ],
    );
  }

  Widget _owner() {
    final String? owner = asString(file.at(r'$.owner'));
    return SettingRow(
      file,
      r'$.owner',
      warning: owner == null || owner.isEmpty || validOwner(owner) ? null : 'Not the UUID of a player',
      control: (String id) => PersonPicker(id: id, kind: PersonKind.player, label: 'Owner', value: owner, onChanged: (String? uuid) => file.edit(r'$.owner', uuid, step: 'change owner')),
    );
  }
}

/// An id that is read and copied, not changed.
class MonoValue extends StatelessWidget {
  const MonoValue(this.text, {super.key});

  final String text;

  static const BoxStyle _line = BoxStyle(overflowX: BoxOverflow.hidden, ellipsis: true, whiteSpace: WhiteSpace.nowrap, minWidth: Length.zero, display: BoxDisplay.block);

  @override
  Widget build(BuildContext context) => StyledBox.text(text, tag: BoxTag.span, title: text, styles: <BoxStyle>[_line, monoOf(WorkColors.of(context))]);
}

/// One of the two lists of a group under its own name.
class NamedList extends StatelessWidget implements SettingPlace {
  const NamedList({required this.label, required this.path, required this.child, super.key});

  final String label, path;
  final Widget child;

  @override
  Iterable<String> get places => <String>[path];

  static const BoxStyle _name = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(4)));

  @override
  Widget build(BuildContext context) => StyledBox(children: <Widget>[
        StyledBox(styles: const <BoxStyle>[_name], children: <Widget>[WorkHeading(label, tag: BoxTag.h3)]),
        child,
      ]);
}
