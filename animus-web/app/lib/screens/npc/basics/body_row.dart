import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';

import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/minecraft_ids.dart';
import '../../../logic/npc/npc_appearance.dart';
import '../../../logic/npc/skin_edits.dart';
import '../../../logic/plural.dart';
import '../../../mc/npc/npc_objects.dart';
import '../../../mc/rigs/mc_rigs.dart';
import '../../../model/animus_document.dart';
import '../../../parts/face.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/pick/pick_field.dart';
import '../../../state/editor_store.dart' show StoreOpening;
import '../npc_values.dart';

String _heading(String type) {
  if (type == playerBody || type == mcMannequin) return 'Players';
  if (type != 'minecraft:armor_stand' && !mcObjectBodyTypes.contains(type)) return 'Mobs';
  return 'Objects';
}

/// Every body that can be shown: players, then mobs and objects by name.
final List<Pick<String>> bodyPicks = <Pick<String>>[
  for (final String heading in const <String>['Players', 'Mobs', 'Objects'])
    ...(<String>[
      for (final String type in mcPresentedBodyTypes)
        if (_heading(type) == heading) type,
    ]..sort((String a, String b) => a == playerBody ? -1 : b == playerBody ? 1 : bodyLabel(a).compareTo(bodyLabel(b))))
        .map((String type) => Pick<String>(type, bodyLabel(type), group: heading, leading: Face(body: type), words: <String>[type])),
];

/// A body as somebody writes its id: `iron_golem` or `mymod:dragon`.
String? _typed(String text) {
  final String id = text.trim().toLowerCase();
  if (!RegExp(r'^([a-z0-9_]+:)?[a-z0-9_/]+$').hasMatch(id)) return null;
  return withNamespace(id);
}

/// What a field of another body is called in the form.
String _leftOver(String field) => switch (field) {
      'skin' => 'skin',
      'pose' => 'pose',
      _ => bodyLabel(bodySettingsTypes[field] ?? field).toLowerCase(),
    };

/// Which creature or thing it is, and what an earlier body left behind.
class BodyRow extends StatelessWidget implements SettingPlace {
  const BodyRow(this.file, this.values, {super.key});

  final FileContext file;
  final NpcValues values;

  @override
  Iterable<String> get places => const <String>[r'$.type'];

  List<AnimusDocument> get _documents => file.store.workspace?.documents ?? const <AnimusDocument>[];

  /// The trait groups that give a skin to a body that wears none.
  List<String> get _skinGroups => values.body == playerBody || values.own['skin'] != null ? const <String>[] : skinGroupsOf(_documents, values.own);

  void _change(String type) {
    final JsonMap now = asMap(file.latest.at(r'$'));
    final bool leavesSkin = now['skin'] != null && now['type'] == playerBody && type != playerBody;
    file.edit(r'$.type', type, step: 'change body');
    if (leavesSkin) file.editor.toasts.undoable('${bodyLabel(type)} bodies wear no skin. It stays in the file');
  }

  void _clean() {
    final List<MisplacedField> fields = misplacedBodyFields(asMap(file.latest.at(r'$')), values.body);
    file.editAll(<String, Object?>{for (final MisplacedField each in fields) '\$.${each.field}': null}, step: 'remove left-over settings');
    file.editor.toasts.undoable('Left-over settings removed');
  }

  Future<void> _takeFromGroups(List<String> groups) async {
    await file.store.settledWorkspace();
    final int others = otherGroupMembers(_documents, file.id, groups);
    final SkinChange change = typeWithoutSkin(documents: _documents, npcId: file.id, type: values.body);
    await file.store.commit(documents: change.documents, resources: change.resources, label: 'take the skin off ${namesLine(groups)}');
    file.editor.toasts.undoable(others == 0 ? 'Skin taken off ${namesLine(groups)}' : 'Skin taken off ${namesLine(groups)}. ${countOf(others, 'other NPC')} had it too');
  }

  @override
  Widget build(BuildContext context) {
    final String type = asString(file.at(r'$.type')) ?? '';
    final List<MisplacedField> left = misplacedBodyFields(values.own, values.body);
    final List<String> groups = left.isEmpty ? _skinGroups : const <String>[];
    return SettingRow(
      file,
      r'$.type',
      warning: left.isNotEmpty
          ? 'Left over from another body: ${left.map((MisplacedField each) => _leftOver(each.field)).join(', ')}'
          : groups.isNotEmpty
              ? '${namesLine(groups)} ${groups.length == 1 ? 'gives' : 'give'} it a skin, and only player bodies wear one'
              : null,
      tools: <Widget>[
        if (left.isNotEmpty) Button.outline(label: 'Remove', semanticLabel: 'Remove what is left over', size: ButtonSize.sm, onPressed: _clean),
        if (groups.isNotEmpty) Button.outline(label: 'Take it off', semanticLabel: 'Take the skin off ${namesLine(groups)}', size: ButtonSize.sm, onPressed: () => unawaited(_takeFromGroups(groups))),
      ],
      control: (String id) => PickField<String>(
        id: id,
        label: 'Body',
        value: type,
        shown: type.isEmpty ? null : bodyLabel(type),
        leading: type.isEmpty ? null : Face(body: type, skin: type == playerBody ? asString(values.json['skin']) : null, uuid: asString(values.own['uuid'])),
        picks: () => bodyPicks,
        typed: file.advanced ? _typed : null,
        onPicked: _change,
      ),
    );
  }
}
