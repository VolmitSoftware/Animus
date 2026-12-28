import 'package:arcane_ui/arcane_ui.dart';

import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/combat_labels.dart';
import '../../../logic/plural.dart';
import '../../../logic/suggest/person_names.dart';
import '../../../logic/words.dart';
import '../../../model/animus_document.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/pick/person_picker.dart';
import '../../../parts/pick/pick_field.dart';
import '../../../state/editor_store.dart';
import 'combat_form.dart';
import 'list_rows.dart';
import 'place_rows.dart';

/// How it chases and keeps away, whom it guards, and what it says.
List<Widget> stanceGroups(ModuleForm form) => <Widget>[
      form.group(
        combatWords('pursuit').label,
        sections: const <String>['pursuit'],
        summary: () => switch (asDouble(form.counting('pursuit.speed'))) { final double speed => speedLine(speed), null => null },
        rows: () => form.section(
          'pursuit',
          () => <Widget>[
            form.ranged('pursuit', 'speed', unit: 'blocks/s'),
            form.ranged('pursuit', 'giveUpRange', unit: 'blocks'),
            form.ranged('pursuit', 'leashRange', unit: 'blocks'),
            form.ranged('pursuit', 'replanTicks'),
            ...form.toggles('pursuit'),
            form.text('pursuit.region'),
          ],
        ),
      ),
      form.group(
        combatWords('avoidance').label,
        sections: const <String>['avoidance'],
        summary: () => switch (form.counting('avoidance.returnPoint')) { null => null, final Object point => 'Runs to ${placeWords(point)}' },
        rows: () => form.section('avoidance', () => <Widget>[form.ranged('avoidance', 'range', unit: 'blocks'), ...form.toggles('avoidance'), SpotRow(form, 'avoidance.returnPoint')]),
      ),
      form.group(
        combatWords('guard').label,
        sections: const <String>['guard'],
        also: form.file.store.libraryRevision,
        summary: () => _guarded(form) ?? 'Nobody',
        rows: () => form.section(
          'guard',
          () => <Widget>[
            _person(form, 'guard.player', PersonKind.player),
            _person(form, 'guard.npc', PersonKind.npc),
            for (final String key in const <String>['followDistance', 'pointRange', 'catchUpDistance', 'replanDistance']) form.ranged('guard', key, unit: 'blocks'),
            ...form.toggles('guard'),
          ],
        ),
      ),
      form.group(
        combatWords('squad').label,
        sections: const <String>['squad'],
        summary: () => asString(form.counting('squad.name')) ?? 'None',
        rows: () => form.section('squad', () => <Widget>[_squad(form), form.ranged('squad', 'alertRange', unit: 'blocks')]),
      ),
      form.group(
        combatWords('greetings').label,
        sections: const <String>['greetings'],
        summary: () => switch (<String>[if (form.counting('greetings.hostile') != null) 'Hostile', if (form.counting('greetings.friendly') != null) 'friendly']) {
          final List<String> lines when lines.isEmpty => null,
          final List<String> lines => capital(lines.join(', ')),
        },
        rows: () => form.section(
          'greetings',
          () => <Widget>[form.text('greetings.hostile'), form.text('greetings.friendly'), form.ranged('greetings', 'range', unit: 'blocks'), form.ranged('greetings', 'cooldownTicks')],
        ),
      ),
    ];

String? _guarded(ModuleForm form) {
  for (final (String place, PersonKind kind) in const <(String, PersonKind)>[('guard.player', PersonKind.player), ('guard.npc', PersonKind.npc)]) {
    final String? who = asString(form.counting(place));
    if (who != null && who.isNotEmpty) return personNames(form.file.editor.names.sources, kind)[who] ?? unknownPersonLabel(kind, who, advanced: true);
  }
  return null;
}

Widget _person(ModuleForm form, String place, PersonKind kind) {
  final Object? value = form.read(place);
  if (value != null && value is! String) return form.kept(place);
  final String label = combatWords(place).label;
  final String? own = asString(asMap(form.file.at(r'$'))['uuid']);
  final bool both = asString(form.read('guard.player')) != null && asString(form.read('guard.npc')) != null;
  return SettingRow(
    form.file,
    form.at(place),
    label: label,
    tip: form.tip(place),
    warning: both ? 'It can guard a player or an NPC, not both' : null,
    control: (String id) => PersonPicker(id: id, kind: kind, label: label, value: value as String?, exclude: <String>{?own}, onChanged: (String? uuid) => form.write(place, uuid, changeStep(label))),
  );
}

/// A squad is a name that several NPCs share, so those of the workspace are
/// offered.
Widget _squad(ModuleForm form) {
  const String place = 'squad.name';
  final Object? value = form.read(place);
  if (value != null && value is! String) return form.kept(place);
  final String label = combatWords(place).label;
  return SettingRow(
    form.file,
    form.at(place),
    label: label,
    tip: form.tip(place),
    control: (String id) => PickField<String>(
      id: id,
      label: label,
      value: value as String?,
      shown: value,
      placeholder: 'None',
      nothing: 'Type the name of a new squad',
      picks: () => <Pick<String>>[for (final String squad in squadsOf(form.file.store.workspace?.documents ?? const <AnimusDocument>[])) Pick<String>(squad, squad)],
      free: true,
      typed: (String text) => text.trim().isEmpty ? null : text.trim(),
      onPicked: (String squad) => form.write(place, squad, changeStep(label)),
      onCleared: () => form.write(place, null, 'leave the squad'),
    ),
  );
}
