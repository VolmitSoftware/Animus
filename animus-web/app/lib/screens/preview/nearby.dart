import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../mc/npc/npc_neighbours.dart';
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/library.dart';

/// How many others stand around a figure. It lists them, the nearest first,
/// and opens the one that is pressed.
class NearbyList extends StatelessWidget {
  const NearbyList(this.near, {super.key});

  final NpcNeighbourhood near;

  /// Its words begin where those of a line without a button do.
  static const BoxStyle _hung = BoxStyle(margin: Insets.only(left: Length.px(-8)));
  static const BoxStyle _list = BoxStyle(maxHeight: Length.px(320), overflowY: BoxOverflow.auto, minHeight: Length.zero);

  @override
  Widget build(BuildContext context) {
    final Editor editor = EditorScope.of(context);
    return StyledBox(styles: const <BoxStyle>[_hung], children: <Widget>[
      WorkPopover(
        label: 'Nearby',
        width: 280,
        position: FloatingPosition.topStart,
        trigger: Button.ghost(label: near.capped ? '${near.shown.length} of ${near.total} nearby' : '${near.total} nearby', size: ButtonSize.sm),
        builder: (VoidCallback close) => StyledBox(styles: const <BoxStyle>[
          _list
        ], children: <Widget>[
          WorkList(label: 'Nearby', children: <Widget>[
            for (final NpcNeighbour each in near.shown)
              WorkRow(
                id: 'near-${each.place.id}',
                name: each.place.name,
                leading: switch (editor.store.libraryEntry(DocumentKind.npc, each.place.id)) { final LibraryEntry npc => Face.npc(npc, size: 16), null => null },
                marks: <Widget>[_Blocks(each.distance)],
                onTap: () {
                  close();
                  editor.actions.open(DocumentKind.npc, each.place.id);
                },
              ),
          ]),
        ]),
      ),
    ]);
  }
}

class _Blocks extends StatelessWidget {
  const _Blocks(this.distance);

  final double distance;

  @override
  Widget build(BuildContext context) {
    final int blocks = distance.round();
    return StyledBox.text(blocks == 1 ? '1 block' : '$blocks blocks', styles: <BoxStyle>[const BoxStyle(fontSize: Length.px(12), whiteSpace: WhiteSpace.nowrap), BoxStyle(color: WorkColors.of(context).muted)]);
  }
}

/// Who was pressed on the stage, at the place of the press.
class NearbyCard extends StatelessWidget {
  const NearbyCard(this.place, {required this.x, required this.y, required this.width, required this.height, required this.onClose, super.key});

  final NpcPlace place;

  /// Where the press was, on a stage of [width] by [height] pixels.
  final double x, y, width, height;
  final VoidCallback onClose;

  static const double _wide = 212, _high = 38, _edge = 6;
  static const BoxStyle _box = BoxStyle(
    position: BoxPosition.absolute,
    layer: 5,
    display: BoxDisplay.flex,
    align: BoxAlign.center,
    columnGap: Length.px(4),
    width: Length.px(_wide),
    height: Length.px(_high),
    padding: Insets.only(left: Length.px(10), right: Length.px(4)),
    corners: BoxCorners.all(Length.px(6)),
  );
  static const BoxStyle _name = BoxStyle(grow: 1, minWidth: Length.zero, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true, display: BoxDisplay.block);

  static double _within(double at, double size, double room) => at.clamp(_edge, (room - size - _edge).clamp(_edge, double.infinity)).toDouble();

  @override
  Widget build(BuildContext context) {
    final WorkColors c = WorkColors.of(context);
    return StyledBox(
      semantics: BoxSemantics(role: BoxRole.group, label: place.name),
      onKey: (KeyPress press) {
        if (press.key != BoxKey.escape) return false;
        onClose();
        return true;
      },
      styles: <BoxStyle>[
        _box,
        BoxStyle(left: Length.px(_within(x - _wide / 2, _wide, width)), top: Length.px(_within(y + 8, _high, height)), background: c.panel, border: BoxLines.all(BoxLine(1, c.border))),
      ],
      children: <Widget>[
        StyledBox.text(place.name, styles: const <BoxStyle>[_name]),
        Button.outline(label: 'Open', size: ButtonSize.sm, onPressed: () => EditorScope.of(context).actions.open(DocumentKind.npc, place.id)),
        IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Close', size: ButtonSize.iconSm, onPressed: onClose),
      ],
    );
  }
}
