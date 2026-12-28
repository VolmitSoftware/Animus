import 'package:arcane_ui/arcane_ui.dart';

import '../../../config/docs_links.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/mount_seat.dart';
import '../../../logic/npc/npc_appearance.dart' show bodyLabel;
import '../../../logic/npc/npc_ids.dart';
import '../../../logic/page/setting_index.dart';
import '../../../logic/suggest/completion_sources.dart' show RegistryKind;
import '../../../model/document_kind.dart';
import '../../../parts/form/choice_field.dart';
import '../../../parts/form/module_rows.dart';
import '../../../parts/form/on_off.dart';
import '../../../parts/form/schema_form.dart' show SchemaForm;
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/pick/npc_id_row.dart';
import '../../../parts/pick/pick_field.dart';
import '../../../state/editor_store.dart';
import '../npc_values.dart';
import '../state_rows.dart';

const String _rides = 'Rides on', _seats = 'Seat for players';
final String _mount = modulePath(mountModuleKey), _seat = modulePath(seatModuleKey), _riding = modulePath(ridingModuleKey);

List<SettingEntry> rideSettings(String mount, String seat, String riding, String tab) => <SettingEntry>[
      SettingEntry(mount, 'Vehicle', tab: tab, group: _rides, advanced: true, words: const <String>['mount', 'vehicle', 'horse', 'boat', 'minecart'], docs: Docs.mounts),
      SettingEntry('$mount.vehicle', 'NPC', tab: tab, group: _rides, module: mountModuleKey, advanced: true, words: const <String>['vehicle'], tip: 'It follows wherever that NPC goes.', docs: Docs.mounts),
      SettingEntry('$mount.entity', 'Entity', tab: tab, group: _rides, module: mountModuleKey, advanced: true, words: const <String>['horse', 'boat', 'uuid'], tip: 'A type rides the nearest one within range; a UUID rides that one entity.', docs: Docs.mountEntities),
      SettingEntry('$mount.range', 'Range', tab: tab, group: _rides, module: mountModuleKey, advanced: true, tip: 'How far from the NPC to look for one.'),
      SettingEntry('$mount.enabled', 'Rides now', tab: tab, group: _rides, module: mountModuleKey, advanced: true, tip: 'Off keeps the setting, but the NPC walks on its own.'),
      SettingEntry(seat, 'Players sit', tab: tab, group: _seats, advanced: true, words: const <String>['seat', 'chair', 'gsit'], tip: 'Players click the NPC to sit on top of it and sneak to get off.', docs: Docs.seats),
      SettingEntry('$seat.click', 'Click', tab: tab, group: _seats, module: seatModuleKey, advanced: true, words: const <String>['sneak', 'right-click'], tip: 'Sneak right-click leaves a plain right-click for riding, talking and shops.'),
      SettingEntry('$seat.permission', 'Permission', tab: tab, group: _seats, module: seatModuleKey, advanced: true, tip: 'What a player needs to sit.'),
      SettingEntry('$seat.stack', 'Stack', tab: tab, group: _seats, module: seatModuleKey, advanced: true, words: const <String>['tower'], tip: 'How many players can sit, each on the one below.'),
      SettingEntry('$seat.emptyHand', 'Empty hand', tab: tab, group: _seats, module: seatModuleKey, advanced: true, tip: 'Only a player with nothing in the main hand sits.'),
      SettingEntry(riding, 'Players can ride it', tab: tab, group: _seats, advanced: true, words: const <String>['ride', 'steer', 'saddle'], docs: Docs.riding),
    ];

/// What the NPC itself sits on: another NPC or an entity near it.
class RideGroup extends StatelessWidget implements SettingPlace {
  const RideGroup(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => <String>[_mount];

  String _summary() {
    final JsonMap mount = asMap(file.at(_mount) ?? values.moduleInherited(mountModuleKey));
    final String? vehicle = asString(mount['vehicle']), entity = asString(mount['entity']);
    if (entity != null) return isEntityUuid(entity) ? 'One entity' : bodyLabel(entity);
    if (vehicle == null) return 'None';
    final String? npc = NpcIds.of(file.store).fileOf(vehicle);
    return npc == null ? vehicle : file.editor.actions.nameOf(DocumentKind.npc, npc);
  }

  @override
  Widget build(BuildContext context) => SettingGroup(
        file,
        label: _rides,
        paths: <String>[_mount],
        also: (values, file.store.libraryRevisionOf(DocumentKind.npc)),
        summary: _summary,
        rows: () => <Widget>[_MountRows(file, values)],
      );
}

/// Another NPC or an entity is only noted down once it was picked, so the
/// NPC never rides something that nobody chose.
class _MountRows extends StatefulWidget implements SettingPlace {
  const _MountRows(this.file, this.values);

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => <String>[_mount];

  @override
  State<_MountRows> createState() => _MountRowsState();
}

class _MountRowsState extends State<_MountRows> {
  /// What was chosen while its target is still to pick.
  MountKind? _pending;

  FileContext get _file => widget.file;
  Object? get _module => _file.latest.at(_mount);

  @override
  void didUpdateWidget(_MountRows oldWidget) {
    // Undo, or a pick, settles what it rides.
    if (_pending != null && oldWidget.file.part(_mount) != widget.file.part(_mount)) _pending = null;
  }

  void _pick(MountKind next) {
    if (next == MountKind.none) {
      setState(() => _pending = null);
      if (_module != null) _file.latest.edit(_mount, null, step: 'ride nothing');
      return;
    }
    setState(() => _pending = next == mountKindOf(_module) ? null : next);
  }

  void _write(JsonMap next) => _file.latest.edit(_mount, next, step: 'change what it rides');

  @override
  Widget build(BuildContext context) {
    final Object? stored = _file.at(_mount);
    final String? from = widget.values.moduleFrom(mountModuleKey);
    final Object? inherited = widget.values.moduleInherited(mountModuleKey);
    final MountKind written = mountKindOf(stored ?? inherited), kind = _pending ?? written;
    final bool picked = stored != null && kind == written;
    final String entity = picked ? asString(asMap(stored)['entity']) ?? '' : '';
    return StyledBox(children: <Widget>[
      SettingRow(
        _file,
        _mount,
        own: true,
        from: from,
        onSetHere: () => _file.latest.edit(_mount, deepCopy(inherited), step: 'set what it rides here'),
        control: (String id) => ChoiceField<MountKind>(
          id: id,
          label: 'Vehicle',
          value: kind,
          disabled: from != null,
          options: const <Pick<MountKind>>[Pick<MountKind>.unset(MountKind.none, 'None'), Pick<MountKind>(MountKind.npc, 'An NPC'), Pick<MountKind>(MountKind.entity, 'An entity')],
          onChanged: _pick,
        ),
      ),
      if (kind == MountKind.npc && from == null)
        NpcIdRow(
          _file,
          '$_mount.vehicle',
          label: 'NPC',
          required: true,
          placeholder: 'Choose',
          without: _file.kind == DocumentKind.npc ? _file.id : null,
          onChanged: (String? id) {
            if (id != null) _write(withMountVehicle(_module, id));
          },
        ),
      if (kind == MountKind.entity && from == null) ...<Widget>[
        _entity(entity),
        if (entity.isNotEmpty && !isEntityUuid(entity)) NumberRow(_file, '$_mount.range', min: 1, max: 32, unit: 'blocks', standard: 8),
      ],
      if (picked) StateRow(_file, '$_mount.enabled', widget.values, at: const <String>['modules', mountModuleKey, 'enabled'], standard: true),
      // What the schema does not know, such as a mistyped name.
      if (picked)
        if (moduleSpec(_file, mountModuleKey) case final spec?) ...SchemaForm.rows(_file, _mount, view: _file.schema, node: spec.schema, skip: const <String>{'enabled', 'vehicle', 'entity', 'range'}, depth: 1),
    ]);
  }

  Widget _entity(String entity) => SettingRow(
        _file,
        '$_mount.entity',
        control: (String id) => PickField<String>(
          id: id,
          label: 'Entity',
          value: entity.isEmpty ? null : entity,
          shown: entity.isEmpty ? null : (isEntityUuid(entity) ? entity : bodyLabel(entity)),
          picks: () => <Pick<String>>[
            for (final String type in commonVehicles) Pick<String>(type, bodyLabel(type), group: 'Common', detail: type),
            for (final String type in _file.editor.names.sources.registry(RegistryKind.entity))
              if (!commonVehicles.contains(type)) Pick<String>(type, bodyLabel(type), group: 'All', detail: type),
          ],
          typed: (String text) {
            final String id = text.trim();
            return isEntityUuid(id) || _type.hasMatch(id) ? id : null;
          },
          onPicked: (String type) => _write(withMountEntity(_module, type)),
        ),
      );

  static final RegExp _type = RegExp(r'^[a-z0-9_.-]+:[a-z0-9_./-]+$');
}

/// Players who sit on top of the NPC, and players who ride it.
class SeatGroup extends StatelessWidget implements SettingPlace {
  const SeatGroup(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => <String>[_seat, _riding];

  Object? _value(String module) => file.at(modulePath(module)) ?? values.moduleInherited(module);

  String _summary() {
    final Object? seat = _value(seatModuleKey);
    return <String>[
      seat == null ? 'Server decides' : (seatOn(seat) ? 'Players sit' : 'Nobody sits'),
      if (asMap(_value(ridingModuleKey))['enabled'] == true) 'players ride it',
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) => SettingGroup(
        file,
        label: _seats,
        paths: <String>[_seat, _riding],
        also: values,
        summary: _summary,
        rows: () => <Widget>[
          _sits(),
          if (file.at(_seat) != null) ...<Widget>[
            PresetRow(file, '$_seat.click', values, at: const <String>['modules', seatModuleKey, 'click'], standard: 'right', warning: _clash(), options: const <Pick<String>>[Pick<String>('right', 'Right-click'), Pick<String>('sneak-right', 'Sneak right-click')]),
            TextRow(file, '$_seat.permission', placeholder: 'animus.seat', from: values.from('modules.$seatModuleKey.permission'), inherited: values.inherited('modules.$seatModuleKey.permission')),
            NumberRow(file, '$_seat.stack', min: 1, max: 8, whole: true, unit: 'players', standard: 4, from: values.from('modules.$seatModuleKey.stack'), inherited: values.inherited('modules.$seatModuleKey.stack')),
            StateRow(file, '$_seat.emptyHand', values, at: const <String>['modules', seatModuleKey, 'emptyHand'], standard: true),
            if (moduleSpec(file, seatModuleKey) case final spec?) ...SchemaForm.rows(file, _seat, view: file.schema, node: spec.schema, skip: const <String>{'enabled', 'click', 'permission', 'stack', 'emptyHand'}, depth: 1),
          ],
          ModuleRows(file, ridingModuleKey, docs: Docs.riding, from: values.moduleFrom(ridingModuleKey), inherited: values.moduleInherited(ridingModuleKey)),
        ],
      );

  /// A plain right-click can do only one of the two.
  String? _clash() {
    final bool plain = values.at(const <String>['modules', seatModuleKey, 'click']) != 'sneak-right';
    return plain && seatOn(file.at(_seat)) && asMap(_value(ridingModuleKey))['enabled'] == true ? 'Right-click already rides this NPC, so nobody can sit' : null;
  }

  Widget _sits() {
    final Object? stored = file.at(_seat), inherited = values.moduleInherited(seatModuleKey);
    final String? from = values.moduleFrom(seatModuleKey);
    return SettingRow(
      file,
      _seat,
      own: true,
      from: from,
      onSetHere: () => file.edit(_seat, deepCopy(inherited), step: 'set the seat here'),
      note: stored == null ? 'Server setting decides' : null,
      control: (String id) => OnOff(
        id: id,
        value: seatOn(stored ?? inherited),
        label: 'Players sit',
        onChanged: from != null ? null : (bool on) => file.edit(_seat, seatSwitched(file.latest.at(_seat), on: on, riding: asMap(_value(ridingModuleKey))['enabled'] == true), step: 'turn players sit ${on ? 'on' : 'off'}'),
      ),
    );
  }
}
