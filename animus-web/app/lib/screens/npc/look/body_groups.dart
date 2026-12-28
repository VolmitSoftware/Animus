import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../config/docs_links.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/npc_appearance.dart';
import '../../../logic/npc/npc_attributes.dart';
import '../../../logic/words.dart' show inSentence;
import '../../../parts/form/json_field.dart' show FaultLine;
import '../../../parts/form/number_field.dart';
import '../../../parts/form/schema_form.dart';
import '../../../parts/form/setting_group.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/form/vector_field.dart';
import '../../../parts/pick/pick_field.dart';
import '../npc_values.dart';
import '../state_rows.dart';
import '../taken_line.dart';

const String armorStandBody = 'minecraft:armor_stand';

/// The limbs of an armor stand as people call them.
const Map<String, String> _limbs = <String, String>{
  'head': 'Head',
  'body': 'Body',
  'leftArm': 'Left arm',
  'rightArm': 'Right arm',
  'leftLeg': 'Left leg',
  'rightLeg': 'Right leg',
};

/// The settings that only bodies of [type] have, under the name of the body.
/// Those of a player stand with its skin.
Widget? bodyGroup(FileContext file, NpcValues values, String type) {
  final String? field = type == armorStandBody ? 'armorStand' : bodySettingsField(type);
  if (field == null || field == 'player') return null;
  final String path = childPath(r'$', field);
  final JsonMap value = asMap(file.at(path));
  final JsonMap? node = file.schema.at(<JsonStep>[field], <String, Object?>{'type': type, field: value});
  if (node == null || node.isEmpty) return null;
  final FileContext tidy = file.tidy(path);
  final Set<String> own = type == armorStandBody ? armorStandParts.toSet() : const <String>{};
  // The id is what settings that were just added lead to.
  return StyledBox(id: fieldIdOf(file, path), children: <Widget>[
    SettingGroup(
      file,
      label: bodyLabel(type),
      startsOpen: true,
      paths: <String>[path],
      also: values,
      rows: () => <Widget>[
        if (!values.reaches((String body) => body == type)) SettingPart(places: <String>[path], inset: true, child: FaultLine('No member is ${_withArticle(bodyLabel(type))}', tone: WorkTone.warning)),
        ...SchemaForm.rows(tidy, path, view: file.schema, node: node, skip: own, depth: 1),
        if (type == armorStandBody)
          for (final MapEntry<String, String> limb in _limbs.entries) _LimbRow(tidy, limb.key, limb.value),
        ...TakenLine.of(values, path, <String>[field]),
      ],
    ),
  ]);
}

String _withArticle(String body) => '${RegExp('^[aeiou]', caseSensitive: false).hasMatch(body) ? 'an' : 'a'} ${body.toLowerCase()}';

/// The three angles of one limb.
class _LimbRow extends StatelessWidget implements SettingPlace {
  const _LimbRow(this.file, this.limb, this.label);

  final FileContext file;
  final String limb, label;

  String get _path => '\$.armorStand.$limb';

  @override
  Iterable<String> get places => <String>[_path];

  @override
  Widget build(BuildContext context) {
    final List<double>? angles = partAngles(asMap(file.at(r'$.armorStand')), limb);
    return SettingRow(
      file,
      _path,
      label: label,
      tip: 'Degrees. X tilts it forward, Y turns it and Z tilts it to the side.',
      docs: Docs.npcFlags,
      onReset: angles == null ? null : () => file.edit(_path, null, step: 'reset ${inSentence(label)}'),
      wide: file.phone,
      control: (String id) => VectorField(
        id: id,
        label: label,
        step: 5,
        min: -360,
        max: 360,
        values: angles ?? const <double?>[0, 0, 0],
        onChanged: (List<double?> next) {
          // All three at zero is the pose that the game gives it.
          final bool none = next.every((double? each) => (each ?? 0) == 0);
          file.edit(_path, none ? null : <num>[for (final double? each in next) jsonNumber(each ?? 0)], step: changeStep(label), coalesce: _path);
        },
      ),
    );
  }
}

const Map<String, String> _poseNames = <String, String>{'bellyflop': 'Belly flop'};

/// How the body stands, lies or sits.
class PoseRow extends StatelessWidget implements SettingPlace {
  const PoseRow(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  /// Whether the body has more than one pose, or a value to take out.
  static bool applies(NpcValues values) => values.isGroup || posesFor(values.body).length > 1 || values.json['pose'] != null;

  @override
  Iterable<String> get places => const <String>[r'$.pose'];

  @override
  Widget build(BuildContext context) {
    final List<String> poses = values.isGroup ? npcPoses : posesFor(values.body);
    final String? now = asString(values.json['pose']);
    return PresetRow(
      file,
      r'$.pose',
      values,
      at: const <String>['pose'],
      standard: 'standing',
      beside: false,
      note: values.isGroup ? 'All but Standing and Sitting need a player body' : null,
      warning: now != null && !values.reaches((String body) => posesFor(body).contains(now)) ? 'No member has a body with this pose' : null,
      options: <Pick<String>>[
        for (final String pose in <String>{...poses, ?now}) Pick<String>(pose, _poseNames[pose] ?? humanizeKey(pose)),
      ],
    );
  }
}

/// How big the body is, which the file keeps as an attribute.
class ScaleRow extends StatelessWidget implements SettingPlace {
  const ScaleRow(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => <String>[scalePath(file)];

  @override
  Widget build(BuildContext context) {
    final Object? own = bareAttributes(file.at(r'$.attributes'))['scale'];
    final String? from = own == null ? values.giver(const <String>['attributes', 'scale']) : null;
    final Object? shown = own ?? values.shared(const <String>['attributes', 'scale']);
    final AttributeSpec? spec = attributeTable(file.schema)['scale'];
    void put(num? next, {bool typing = false}) => file.edit(r'$.attributes', withAttribute(file.latest.at(r'$.attributes'), 'scale', next), step: 'change scale', coalesce: typing ? r'$.attributes.scale' : null);
    return SettingRow(
      file,
      scalePath(file),
      label: 'Scale',
      tip: file.entry(r'$.attributes.scale')?.tip,
      docs: Docs.npcAppearance,
      from: from,
      onSetHere: () => put(shown is num ? shown : 1),
      onReset: own == null ? null : () => put(null),
      control: (String id) => NumberField(
        id: id,
        label: 'Scale',
        value: asDouble(shown),
        min: spec?.minimum ?? 0.0625,
        max: spec?.maximum ?? 16,
        step: .1,
        placeholder: '1',
        readOnly: from != null,
        onChanged: (double? next) => put(next == null ? null : jsonNumber(next), typing: true),
      ),
    );
  }
}

/// The attribute as the file writes it, with or without `minecraft:`.
String scalePath(FileContext file) => childPath(r'$.attributes', asMap(file.at(r'$.attributes')).containsKey('minecraft:scale') ? 'minecraft:scale' : 'scale');
