import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/form/number_field.dart';
import '../../parts/form/on_off.dart';
import 'town.dart';
import 'town_player.dart';

/// Who walks through the town: his permissions, what he has and what he has
/// done.
class SeenAs extends StatelessWidget {
  const SeenAs(this.town, {super.key});

  final Town town;

  static const BoxStyle _list = BoxStyle(maxHeight: Length.px(420), overflowY: BoxOverflow.auto, minHeight: Length.zero);

  @override
  Widget build(BuildContext context) => WorkPopover(
    label: 'Seen as',
    position: FloatingPosition.bottomStart,
    trigger: const Button.ghost(label: 'Seen as', size: ButtonSize.sm),
    builder: (VoidCallback close) => StyledBox(styles: const <BoxStyle>[_list], children: <Widget>[_Player(town)]),
  );
}

class _Player extends StatefulWidget {
  const _Player(this.town);

  final Town town;

  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  void _put(void Function(TownPlayer player) work) => setState(() => widget.town.does((run) => work(run.player)));

  @override
  Widget build(BuildContext context) {
    final TownPlayer? player = widget.town.run?.player;
    if (player == null) return const StyledBox();
    final Editor editor = EditorScope.of(context);
    final List<AnimusDocument> quests = <AnimusDocument>[
      for (final AnimusDocument each in editor.store.workspace?.documents ?? const <AnimusDocument>[])
        if (each.kind == DocumentKind.quest) each,
    ];
    return StyledBox(
      children: <Widget>[
        WorkProperties(
          children: <Widget>[
            WorkProperty(
              label: 'Money',
              control: NumberField(
                label: 'Money',
                value: player.goods.money,
                min: 0,
                required: true,
                onChanged: (double? next) => _put((TownPlayer player) => player.owns(money: next)),
              ),
            ),
            WorkProperty(
              label: 'Levels',
              control: NumberField(
                label: 'Levels',
                value: player.goods.levels.toDouble(),
                min: 0,
                whole: true,
                required: true,
                onChanged: (double? next) => _put((TownPlayer player) => player.owns(levels: next?.round())),
              ),
            ),
            WorkProperty(
              label: 'Has every item',
              control: OnOff(label: 'Has every item', value: player.carries, onChanged: (bool on) => _put((TownPlayer player) => player.carries = on)),
            ),
          ],
        ),
        if (player.nodes.isNotEmpty) ...<Widget>[
          const WorkHeading('Permissions'),
          WorkProperties(
            children: <Widget>[
              for (final MapEntry<String, bool> each in player.nodes.entries)
                WorkProperty(
                  label: each.key,
                  control: OnOff(label: each.key, value: each.value, onChanged: (bool on) => _put((TownPlayer player) => player.nodes[each.key] = on)),
                ),
            ],
          ),
        ],
        if (quests.isNotEmpty) ...<Widget>[
          const WorkHeading('Finished quests'),
          WorkProperties(
            children: <Widget>[
              for (final AnimusDocument each in quests)
                WorkProperty(
                  label: editor.actions.nameOf(each.kind, each.id),
                  control: OnOff(
                    label: editor.actions.nameOf(each.kind, each.id),
                    value: player.finished.contains(each.id),
                    onChanged: (bool on) => _put((TownPlayer player) => on ? player.finished.add(each.id) : player.finished.remove(each.id)),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
