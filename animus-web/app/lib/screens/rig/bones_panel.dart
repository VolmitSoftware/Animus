import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../frame/reveal.dart' show fieldId;
import '../../logic/gui/gui_json.dart' show asMap, childPath;
import '../../logic/rig_edit.dart';
import '../../model/animus_document.dart' show AnimusDocument, Diagnostic;
import '../../model/document_kind.dart';
import '../../parts/form/fault_count.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../parts/form/choice_field.dart';
import '../../parts/form/json_field.dart' show FaultLine;
import '../../parts/form/setting_group.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/pick/pick_field.dart' show Pick;
import '../../parts/row_fact.dart';
import 'bone_rows.dart';
import 'commit_text.dart';
import 'rig_edits.dart';
import 'rig_open.dart';
import 'rig_work.dart';

/// What belongs to the whole rig: its bones, which of them hold equipment,
/// and the names behaviors play its animations by.
class BonesPanel extends StatelessWidget {
  const BonesPanel(this.open, this.picks, {super.key});

  final RigOpen open;
  final RigPicks picks;

  static const BoxStyle _tree = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(6), vertical: Length.px(4)));

  @override
  Widget build(BuildContext context) {
    final RigEdits edits = RigEdits(open);
    final int count = bonesOf(open.rigJson).length;
    final String? full = count >= maximumBones ? 'At most $maximumBones bones' : null;
    final String? bone = picks.bone;
    return WorkScroll(
      id: 'rig-bones',
      child: StyledBox(children: <Widget>[
        StyledBox(id: fieldId(r'$.bones'), styles: const <BoxStyle>[_tree], children: <Widget>[_BoneTree(open, picks, edits)]),
        GroupActs(<Widget>[
          Button.outline(label: 'Add child', semanticLabel: bone == null ? null : 'Add child to $bone', tooltip: full ?? (bone == null ? 'Pick a bone' : null), icon: ArcaneIcon.plus(size: IconSize.sm), size: ButtonSize.sm, disabled: bone == null || full != null, onPressed: () => edits.addUnder(bone)),
          Button.ghost(label: 'Add at origin', tooltip: full, size: ButtonSize.sm, disabled: full != null, onPressed: () => edits.addUnder(null)),
        ]),
        _sockets(edits),
        _NamedAnimations(open, edits),
      ]),
    );
  }

  Widget _sockets(RigEdits edits) {
    final FileContext rig = open.rig!;
    final List<String> bones = <String>[for (final JsonMap each in bonesOf(open.rigJson)) '${each['id']}'];
    return SettingGroup(
      rig,
      label: 'Sockets',
      id: 'sockets',
      counts: false,
      paths: const <String>[r'$.sockets'],
      also: bones.join('\n'),
      summary: () => switch (asMap(open.rigJson['sockets']).length) { 0 => null, final int set => 'Set $set' },
      rows: () => <Widget>[
        for (final MapEntry<String, String> slot in socketSlots.entries)
          ChoiceRow<String>(
            rig,
            '\$.sockets.${slot.key}',
            label: slot.value,
            standard: '',
            beside: false,
            options: <Pick<String>>[const Pick<String>('', 'None'), for (final String each in bones) Pick<String>(each, each)],
            onChanged: (String next) => edits.setSocket(slot.key, next.isEmpty ? null : next),
          ),
      ],
    );
  }
}

/// The bones under each other. A drag hangs one from another, and the keys of
/// a list go through them.
class _BoneTree extends StatelessWidget {
  const _BoneTree(this.open, this.picks, this.edits);

  final RigOpen open;
  final RigPicks picks;
  final RigEdits edits;

  bool _hangs(List<String> from, String? onto) {
    final JsonMap rig = open.rigJson;
    final JsonMap? bone = boneById(rig, _boneOf(from.first));
    return bone != null && (onto == null ? parentOf(bone) != null : parentOf(bone) != _boneOf(onto) && !subtree(rig, '${bone['id']}').contains(_boneOf(onto)));
  }

  static String _rowId(String bone) => 'rig-bone-$bone';
  static String _boneOf(String row) => row.substring('rig-bone-'.length);

  @override
  Widget build(BuildContext context) => WorkList(
        label: 'Bones',
        onDrop: (List<String> from, String? onto) => edits.reparent(_boneOf(from.first), onto == null ? null : _boneOf(onto)),
        canDrop: _hangs,
        onKey: (KeyPress press, String id) {
          if (press.key != BoxKey.delete && press.key != BoxKey.backspace) return false;
          edits.delete(_boneOf(id));
          return true;
        },
        children: <Widget>[for (final BoneRow row in boneRows(open.rigJson, folded: picks.folded.split('\n').toSet())) _row(row)],
      );

  Widget _row(BoneRow row) {
    final RigWork work = edits.work;
    final List<Diagnostic> problems = open.rig!.problemsAt('\$.bones[${row.at}]');
    final String visual = visualOf(row.bone);
    void settings() {
      work.pickBone(row.id);
      edits.editor.actions.showDock('bone');
    }

    return WorkRow(
      key: ValueKey<String>(row.id),
      id: _rowId(row.id),
      name: row.id,
      depth: row.depth,
      active: row.id == picks.bone,
      expanded: row.holds ? !picks.folded.split('\n').contains(row.id) : null,
      onExpand: row.holds ? (bool open) => work.fold(row.id, folded: !open) : null,
      onTap: () => work.pickBone(row.id),
      onRename: (String to) {
        final String? refused = edits.rename(row.id, to);
        if (refused != null) edits.editor.toasts.say(refused, tone: WorkTone.warning);
      },
      renames: picks.fresh == row.id ? row.id : null,
      renameLabel: 'Name of the bone',
      marks: <Widget>[
        if (problems.isNotEmpty) FaultCount(problems.length),
        if (visual != 'none') RowFact(visualNames[visual]!),
      ],
      menu: <ArcaneMenuItem>[
        MenuItemAction(label: 'Settings', onSelect: settings),
        const WorkRenameItem(),
        MenuItemAction(label: 'Add child', onSelect: () => edits.addUnder(row.id)),
        const MenuItemSeparator(),
        MenuItemAction(label: 'Delete', onSelect: () => edits.delete(row.id)),
      ],
    );
  }
}

/// The names behaviors and movement play animations by.
class _NamedAnimations extends StatelessWidget {
  const _NamedAnimations(this.open, this.edits);

  final RigOpen open;
  final RigEdits edits;

  static const BoxStyle _row = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.start, columnGap: Length.px(6), minWidth: Length.zero);
  static const BoxStyle _name = BoxStyle(display: BoxDisplay.flex, grow: 2, basis: Length.zero, minWidth: Length.px(72));
  static const BoxStyle _pick = BoxStyle(grow: 3, basis: Length.zero, minWidth: Length.zero);
  static const BoxStyle _under = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, align: BoxAlign.start, rowGap: Length.px(4), padding: Insets.only(top: Length.px(4)));

  /// The rig that the animation [id] moves, or null when it is not here.
  String? _rigOf(String id) => switch (open.store.libraryEntry(DocumentKind.animation, id)) {
        null => null,
        final Object _ => '${asMap(open.store.shown(DocumentKind.animation, id)?.json)['rig'] ?? open.rigId}',
      };

  @override
  Widget build(BuildContext context) {
    final FileContext rig = open.rig!;
    final JsonMap names = animationNames(open.rigJson);
    final Map<String, String?> rigs = <String, String?>{for (final Object? each in names.values) '$each': _rigOf('$each')};
    final int wrong = rigs.values.where((String? each) => each != open.rigId).length;
    final List<String> own = <String>[for (final AnimusDocument each in open.animations) each.id];
    return SettingGroup(
      rig,
      label: 'Animation names',
      id: 'names',
      counts: false,
      startsOpen: wrong > 0,
      paths: const <String>[r'$.animations'],
      also: (own.join('\n'), rigs.entries.map((MapEntry<String, String?> each) => '${each.key} ${each.value}').join('\n')),
      summary: () => names.isEmpty ? null : 'Set ${names.length}',
      // The file has some of them as problems, which the group counts itself.
      marks: () => <Widget>[if (wrong > 0 && rig.problemsAt(r'$.animations').isEmpty) FaultCount(wrong, tone: WorkTone.warning, label: '$wrong to fix')],
      rows: () => <Widget>[
        SettingPart(
          places: const <String>[r'$.animations'],
          inset: true,
          child: StyledBox(id: fieldId(r'$.animations'), children: <Widget>[
            for (final String name in navigationAnimations)
              if (!names.containsKey(name)) FaultLine(name == 'idle' ? 'No idle: a standing NPC holds the rest pose' : 'No walk: a walking NPC plays idle', tone: WorkTone.warning),
          ]),
        ),
        for (final MapEntry<String, Object?> each in names.entries) _entry(rig, each.key, '${each.value}', rigs['${each.value}'], own),
        GroupActs(<Widget>[
          Button.outline(
            label: 'Add name',
            tooltip: own.isEmpty ? 'No animations yet' : null,
            icon: ArcaneIcon.plus(size: IconSize.sm),
            size: ButtonSize.sm,
            disabled: own.isEmpty,
            onPressed: () {
              final String? added = edits.addName(own.firstWhere((String each) => !names.values.contains(each), orElse: () => own.first));
              if (added != null) focusSoon(edits.editor.window, _field(added));
            },
          ),
        ]),
      ],
    );
  }

  static String _field(String name) => '${fieldId(childPath(r'$.animations', name))}-field';

  Widget _entry(FileContext rig, String name, String id, String? of, List<String> own) {
    final bool foreign = of != null && of != open.rigId;
    final String shown = nameOfAnimation(open.editor, id);
    return SettingPart(
      key: ValueKey<String>(name),
      places: <String>[childPath(r'$.animations', name)],
      inset: true,
      child: StyledBox(id: fieldId(childPath(r'$.animations', name)), semantics: BoxSemantics(role: BoxRole.group, label: name), children: <Widget>[
        StyledBox(styles: const <BoxStyle>[
          _row
        ], children: <Widget>[
          StyledBox(styles: const <BoxStyle>[
            _name
          ], children: <Widget>[
            CommitText(id: _field(name), value: name, label: 'Name $name', code: true, onCommit: (String to) => edits.renameName(name, to)),
          ]),
          StyledBox(styles: const <BoxStyle>[
            _pick
          ], children: <Widget>[
            ChoiceField<String>(
              label: 'Animation for $name',
              beside: false,
              value: id,
              options: <Pick<String>>[
                for (final String each in own) Pick<String>(each, nameOfAnimation(open.editor, each), detail: rig.advanced ? each : null),
                if (!own.contains(id)) Pick<String>(id, shown, detail: foreign ? 'Other rig' : 'Missing'),
              ],
              onChanged: (String next) => edits.setName(name, next),
            ),
          ]),
          IconButton(icon: ArcaneIcon.squarePen(size: IconSize.sm), tooltip: 'Open $shown', size: ButtonSize.iconSm, disabled: of != open.rigId, onPressed: () => rig.open(DocumentKind.animation, id)),
          IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Remove $name', size: ButtonSize.iconSm, onPressed: () => edits.removeName(name)),
        ]),
        if (of != open.rigId)
          StyledBox(styles: const <BoxStyle>[
            _under
          ], children: <Widget>[
            FaultLine(foreign ? '$shown belongs to ${nameOfRig(edits.editor, of)}' : '$shown is not in this workspace. The server skips $name.', tone: WorkTone.warning),
            if (of == null && documentIdPattern.hasMatch(id)) Button.outline(label: 'Create $shown', size: ButtonSize.sm, onPressed: () => edits.makeAnimation(id)),
          ]),
      ]),
    );
  }
}
