import '../../frame/editor_scope.dart';
import '../../mc/npc/npc_look.dart' show NpcItem, NpcSlot;

/// Which side of its figure a form wants to be seen, such as the hand that an
/// item is in. The stage beside the form turns there.
final class StageTurn {
  StageTurn._();

  static final Expando<StageTurn> _all = Expando<StageTurn>('turns');

  static StageTurn of(Editor editor) => _all[editor] ??= StageTurn._();

  final List<void Function(double turn)> _listeners = <void Function(double turn)>[];

  /// [listener] gets the yaw of the view against that of the figure.
  void addListener(void Function(double turn) listener) => _listeners.add(listener);
  void removeListener(void Function(double turn) listener) => _listeners.remove(listener);

  /// Shows [item] where it is worn.
  void show(NpcSlot slot, NpcItem item) {
    final double turn = turnFor(slot, item);
    for (final void Function(double turn) each in <void Function(double turn)>[..._listeners]) {
      each(turn);
    }
  }

  /// 180 looks at its face, more at its right hand, less at its left one.
  static double turnFor(NpcSlot slot, NpcItem item) => switch (slot) {
        NpcSlot.mainHand => 225,
        NpcSlot.offHand => 135,
        NpcSlot.chest when item.key == 'elytra' => 340,
        NpcSlot.saddle || NpcSlot.body => 115,
        _ => 160,
      };
}
