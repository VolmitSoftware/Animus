import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../frame/reveal.dart' show fieldId;
import '../../logic/gui/gui_json.dart' show asString;
import '../../logic/inspect/named_ids.dart' show facingWords;
import '../../logic/rig_edit.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/setting_group.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/gui/style_rows.dart' show ColorRow;
import '../../parts/items/item_picker.dart';
import '../../parts/pick/pick_field.dart' show Pick;
import '../../parts/text/guide_field.dart';
import 'bone_rows.dart';
import 'commit_text.dart';
import 'number_list_row.dart';
import 'rig_edits.dart';
import 'rig_open.dart';
import 'rig_work.dart';

/// How an item is held, with its name.
const Map<String, String> _held = <String, String>{
  'none': 'None',
  'fixed': 'Fixed',
  'head': 'On the head',
  'gui': 'In a slot',
  'ground': 'On the ground',
  'thirdperson_righthand': 'Right hand',
  'thirdperson_lefthand': 'Left hand',
  'firstperson_righthand': 'First person right',
  'firstperson_lefthand': 'First person left',
};


List<Pick<String>> _picks(Map<String, String> names) => <Pick<String>>[for (final MapEntry<String, String> each in names.entries) Pick<String>(each.key, each.value)];

/// The picked bone: where it hangs and turns, and what it shows.
class BonePanel extends StatelessWidget {
  const BonePanel(this.open, this.picks, {super.key});

  final RigOpen open;
  final RigPicks picks;

  /// The farthest a part of a visual goes, in the plugin as well.
  static const double _far = 1024;

  @override
  Widget build(BuildContext context) {
    final FileContext rig = open.rig!;
    final JsonMap json = open.rigJson;
    final List<JsonMap> bones = bonesOf(json);
    final int at = bones.indexWhere((JsonMap each) => each['id'] == picks.bone);
    if (at < 0) return const WorkEmpty(title: 'Pick a bone', reason: 'On the stage or under Bones', icon: ArcaneIcon.bone);
    final RigEdits edits = RigEdits(open);
    final String bone = picks.bone!, base = '\$.bones[$at]';
    final Set<String> own = subtree(json, bone).toSet();
    return WorkScroll(
      id: 'rig-bone',
      key: ValueKey<String>(bone),
      child: StyledBox(id: fieldId(base), children: <Widget>[
        WorkProperties(children: <Widget>[
          SettingRow(rig, '$base.id', control: (String id) => CommitText(id: id, value: bone, label: 'Name', code: true, onCommit: (String to) => edits.rename(bone, to))),
          ChoiceRow<String>(
            rig,
            '$base.parent',
            standard: '',
            beside: false,
            options: <Pick<String>>[
              const Pick<String>('', 'Rig origin'),
              for (final JsonMap each in bones)
                if (!own.contains(each['id'])) Pick<String>('${each['id']}', '${each['id']}'),
            ],
            onChanged: (String next) => edits.reparent(bone, next.isEmpty ? null : next),
          ),
          NumberListRow(rig, '$base.pivot', step: 1 / 16),
          NumberListRow(rig, '$base.rotation', step: 5, dropsStandard: true),
        ]),
        SettingGroup(
          rig,
          id: 'visual',
          label: 'Visual',
          startsOpen: true,
          counts: false,
          paths: <String>['$base.visual'],
          also: bone,
          summary: () => visualNames[visualOf(bones[at])],
          rows: () => _visual(rig, edits, bone, '$base.visual', visualOf(bones[at])),
        ),
      ]),
    );
  }

  List<Widget> _visual(FileContext rig, RigEdits edits, String bone, String base, String type) => <Widget>[
        ChoiceRow<String>(
          rig,
          '$base.type',
          standard: 'none',
          beside: true,
          options: _picks(visualNames),
          onChanged: (String next) => edits.editRig(
            'change what $bone shows',
            (JsonMap json) => updateBone(json, bone, (JsonMap each) {
              final Object? before = each['visual'];
              next == 'none' ? each.remove('visual') : each['visual'] = visualOfType(next, before is JsonMap ? before : null);
            }),
          ),
        ),
        ...switch (type) {
          'item' => _item(rig, base),
          'block' => _block(rig, base),
          'text' => _text(rig, base),
          _ => const <Widget>[],
        },
        if (type != 'none') ...<Widget>[
          NumberListRow(rig, '$base.translation', step: 1 / 16, limit: _far),
          NumberListRow(rig, '$base.rotation', step: 5, limit: _far),
          NumberListRow(rig, '$base.scale', standard: 1, step: 0.05, limit: _far),
        ],
      ];

  List<Widget> _item(FileContext rig, String base) => <Widget>[
        SettingRow(
          rig,
          '$base.item.id',
          control: (String id) => ItemPicker(id: id, label: 'Item', value: asString(rig.at('$base.item.id')), required: true, onChanged: (String next) => rig.edit('$base.item.id', next, step: 'change item')),
        ),
        NumberRow(rig, '$base.item.count', min: 1, max: 99, whole: true, standard: 1),
        TextRow(rig, '$base.item.components', code: true, placeholder: '[custom_model_data={floats:[1]}]'),
        ChoiceRow<String>(rig, '$base.itemDisplay', standard: 'none', options: _picks(_held)),
      ];

  List<Widget> _block(FileContext rig, String base) {
    final String path = '$base.block', whole = asString(rig.at(path)) ?? '';
    final int state = whole.indexOf('[');
    final String block = state < 0 ? whole : whole.substring(0, state);
    void write(String next, String step, {String? coalesce}) => rig.edit(path, next, step: step, coalesce: coalesce);
    return <Widget>[
      SettingRow(
        rig,
        path,
        // Another block has other states, so the old one goes.
        control: (String id) => ItemPicker(id: id, label: 'Block', blocks: true, value: block, required: true, onChanged: (String next) => write(next, 'change block')),
      ),
      SettingPart(
        places: <String>[path],
        child: WorkProperty(
          label: 'State',
          control: WorkText(
            id: 'rig-block-state',
            label: 'State',
            code: true,
            placeholder: 'facing=east',
            value: state < 0 ? '' : whole.substring(state + 1, whole.endsWith(']') ? whole.length - 1 : whole.length),
            onChanged: (String next) => write(next.isEmpty ? block : '$block[$next]', 'change block state', coalesce: '$path state'),
            onFocus: (bool inside) {
              if (!inside) leaveField(rig);
            },
          ),
        ),
      ),
    ];
  }

  List<Widget> _text(FileContext rig, String base) => <Widget>[
        SettingRow(
          rig,
          '$base.text',
          wide: true,
          control: (String id) => GuideField(
            id: id,
            label: 'Text',
            lines: 3,
            value: asString(rig.at('$base.text')) ?? '',
            onChanged: (String next) => rig.edit('$base.text', next, step: 'change text', coalesce: '$base.text'),
          ),
        ),
        ChoiceRow<String>(rig, '$base.billboard', standard: 'fixed', keepsStandard: true, options: _picks(facingWords)),
        ColorRow(rig, '$base.background', label: 'Background'),
        NumberRow(rig, '$base.lineWidth', min: 1, max: 1024, whole: true, standard: 200, unit: 'px'),
        SwitchRow(rig, '$base.shadow'),
      ];
}
