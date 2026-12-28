import 'package:arcane_ui/arcane_ui.dart';

import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/combat_presets.dart';
import '../../../logic/npc/health_settings.dart';
import '../../../logic/npc/npc_attributes.dart' show attributeValue;
import '../../../logic/words.dart' show inSentence;
import '../../../model/document_kind.dart';
import '../../../parts/form/choice_field.dart';
import '../../../parts/form/json_field.dart';
import '../../../parts/form/on_off.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/form/value_rows.dart' show writeValue;
import '../../../parts/pick/pick_field.dart';
import '../npc_values.dart';
import 'combat_form.dart';

/// The attribute that counts while Max health is empty.
const String maxHealthPath = r'$.attributes';

/// Whether it fights, whom, and whether it can be hurt.
List<Widget> basicRows(ModuleForm combat, ModuleForm health, NpcValues values) {
  final FileContext file = combat.file;
  final Object? fights = file.at(combat.path), body = file.at(health.path);
  return <Widget>[
    if (file.kind == DocumentKind.npc && asMap(body)['dead'] == true) _dead(health),
    if (fights != null && fights is! JsonMap)
      _broken(combat, 'Combat')
    else ...<Widget>[
      _switch(
        combat,
        'enabled',
        values,
        on: combatFights,
        write: withFights,
      ),
      if (combatFights(fights)) _who(combat),
      if (fights == null && combatFights(values.moduleInherited(combat.module)))
        _taken(combat, 'targets', values, 'Who it fights', combatPresetOf(asMap(values.moduleInherited(combat.module))['targets']).label),
    ],
    if (body != null && body is! JsonMap)
      _broken(health, 'Health')
    else ...<Widget>[
      _switch(health, 'killable', values, on: healthCanBeHurt, write: withCanBeHurt),
      if (body == null && healthCanBeHurt(values.moduleInherited(health.module)))
        _taken(health, 'maximumHealth', values, health.words('maximumHealth').label, _healthWords(_most(values, asMap(values.moduleInherited(health.module))['maximumHealth']))),
      if (healthCanBeHurt(body) || file.advanced && body != null) _maxHealth(health, values),
    ],
  ];
}

Widget _dead(ModuleForm health) => SettingRow(
      health.file,
      health.at('dead'),
      label: 'Dead until revived',
      named: false,
      control: (String id) => StyledBox(styles: const <BoxStyle>[
        BoxStyle(display: BoxDisplay.flex)
      ], children: <Widget>[
        Button(label: 'Revive', variant: ButtonVariant.outline, size: ButtonSize.sm, onPressed: () => health.file.edit(health.path, revivedHealth(asMap(health.file.latest.at(health.path))), step: 'revive')),
      ]),
    );

/// A module that is no object, as it is written.
Widget _broken(ModuleForm form, String label) => SettingRow(
      form.file,
      form.path,
      label: label,
      wide: true,
      warning: 'The server needs an object here',
      control: (String id) => JsonField(id: id, value: form.file.at(form.path), label: '$label as JSON', onChanged: (Object? next) => writeValue(form.file, form.path, next, step: changeStep(label), coalesce: form.path)),
    );

/// The switch that starts a module, and leaves with it when nothing else is
/// set.
Widget _switch(ModuleForm form, String key, NpcValues values, {required bool Function(Object? module) on, required Object? Function(Object? module, bool on) write}) {
  final FileContext file = form.file;
  final Object? stored = file.at(form.path), inherited = values.moduleInherited(form.module);
  final String? from = values.moduleFrom(form.module);
  final String label = form.words(key).label;
  return SettingRow(
    file,
    form.path,
    // Also for what is wrong with the module as a whole.
    beside: <String>[form.at(key)],
    own: true,
    label: label,
    tip: form.tip(key),
    from: from,
    onSetHere: () => file.edit(form.path, deepCopy(inherited), step: 'set ${inSentence(label)} here'),
    control: (String id) => OnOff(
      id: id,
      value: on(stored ?? inherited),
      label: label,
      onChanged: from != null ? null : (bool next) => file.edit(form.path, write(file.latest.at(form.path), next), step: 'turn ${inSentence(label)} ${next ? 'on' : 'off'}'),
    ),
  );
}

Widget _who(ModuleForm combat) {
  final CombatPreset now = combatPresetOf(combat.read('targets'));
  return SettingRow(
    combat.file,
    combat.at('targets'),
    label: 'Who it fights',
    control: (String id) => ChoiceField<CombatPreset>(
      id: id,
      label: 'Who it fights',
      beside: false,
      value: now,
      options: <Pick<CombatPreset>>[
        for (final CombatPreset each in CombatPreset.values)
          if (each != CombatPreset.custom || now == CombatPreset.custom) Pick<CombatPreset>(each, each.label),
      ],
      onChanged: (CombatPreset next) {
        if (next == now || next == CombatPreset.custom) return;
        combat.file.edit(combat.path, withCombatPreset(asMap(combat.file.latest.at(combat.path)), next), step: 'change who it fights');
        if (now == CombatPreset.custom) combat.file.editor.toasts.undoable('Replaced the custom targets');
      },
    ),
  );
}

/// What a trait group says, until the module is set here.
Widget _taken(ModuleForm form, String place, NpcValues values, String label, String words) => SettingRow(
      form.file,
      form.at(place),
      label: label,
      from: values.moduleFrom(form.module),
      named: false,
      control: (String id) => StyledBox.text(words),
    );

/// The health it has: [value], or its attribute while that is not set.
num _most(NpcValues values, Object? value) => value is num ? value : attributeValue(values.at(const <String>['attributes']), 'max_health');

String? _hearts(num health) {
  final double hearts = health / 2;
  return hearts < 1 ? null : '${jsonNumber((hearts * 100).roundToDouble() / 100)} ${hearts == 1 ? 'heart' : 'hearts'}';
}

/// "40, 20 hearts".
String _healthWords(num health) => <String>['${jsonNumber(health.toDouble())}', ?_hearts(health)].join(', ');

Widget _maxHealth(ModuleForm health, NpcValues values) {
  const String place = 'maximumHealth';
  return health.number(place, standard: _most(values, null), min: 1, max: 2048, note: _hearts(_most(values, health.read(place))));
}
