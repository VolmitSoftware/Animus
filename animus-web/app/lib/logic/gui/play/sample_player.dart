import 'dart:math' as math;

import '../shop_texts.dart' show shopItemName;
import '../window_item.dart';

/// The most of one item that a slot of the player holds.
int stackOf(String id) {
  final String name = id.substring(id.indexOf(':') + 1);
  if (_singles.hasMatch(name)) return 1;
  return _sixteens.hasMatch(name) ? 16 : 64;
}

final RegExp _singles = RegExp(
  r'(_(sword|pickaxe|axe|shovel|hoe|spear|helmet|chestplate|leggings|boots|horse_armor|nautilus_armor|bed|boat|raft|minecart|bundle|banner_pattern|harness|stew|soup|bucket|potion)|shulker_box|music_disc_.*)$'
  r'|^(bow|crossbow|trident|mace|shield|elytra|minecart|bundle|saddle|shears|flint_and_steel|fishing_rod|.*_on_a_stick|potion|totem_of_undying|spyglass|brush|cake|goat_horn|enchanted_book|writable_book|wolf_armor|turtle_helmet|knowledge_book|debug_stick)$',
);
final RegExp _sixteens = RegExp(r'(_(sign|banner|egg)|^(bucket|egg|snowball|ender_pearl|honey_bottle|armor_stand|written_book))$');

/// The player who tries something in the editor: his money, his levels and
/// what he carries.
final class SamplePlayer {
  SamplePlayer({this.money = 1000, this.levels = 30, Iterable<WindowItem> carries = const <WindowItem>[]}) {
    for (final WindowItem item in carries) {
      add(item, item.count);
    }
  }

  /// Three rows, then the nine of the hotbar.
  static const int slots = 36;

  /// The game fills the hotbar first.
  static final List<int> _order = <int>[for (int slot = 27; slot < slots; slot++) slot, for (int slot = 0; slot < 27; slot++) slot];

  final List<WindowItem?> bag = List<WindowItem?>.filled(slots, null);
  double money;
  int levels;

  /// Whether two stacks are one kind. Without [strict] only the item counts,
  /// not its name, lore or components.
  static bool alike(WindowItem one, WindowItem other, {bool strict = true}) =>
      one.id == other.id &&
      (!strict ||
          one.model == other.model &&
              one.components == other.components &&
              one.name == other.name &&
              one.head == other.head &&
              one.lore.join('\n') == other.lore.join('\n'));

  int count(WindowItem like, {bool strict = true}) =>
      bag.fold(0, (int all, WindowItem? held) => held != null && alike(held, like, strict: strict) ? all + held.count : all);

  int room(WindowItem item) {
    final int most = stackOf(item.id);
    return bag.fold(0, (int all, WindowItem? held) => all + (held == null ? most : (alike(held, item) ? math.max(0, most - held.count) : 0)));
  }

  /// Puts [amount] of [item] into the bag and answers how many did not fit.
  int add(WindowItem item, int amount) {
    final int most = stackOf(item.id);
    int left = amount;
    for (final bool empty in const <bool>[false, true]) {
      for (final int slot in _order) {
        if (left <= 0) return 0;
        final WindowItem? held = bag[slot];
        if (empty ? held != null : held == null || !alike(held, item)) continue;
        final int moved = math.min(left, most - (held?.count ?? 0));
        if (moved <= 0) continue;
        bag[slot] = item.times((held?.count ?? 0) + moved);
        left -= moved;
      }
    }
    return left;
  }

  /// Takes [amount] out of the bag. False, and nothing taken, when he has less.
  bool remove(WindowItem like, int amount, {bool strict = true}) {
    if (count(like, strict: strict) < amount) return false;
    int left = amount;
    for (int slot = 0; slot < slots && left > 0; slot++) {
      final WindowItem? held = bag[slot];
      if (held == null || !alike(held, like, strict: strict)) continue;
      final int taken = math.min(left, held.count);
      bag[slot] = taken == held.count ? null : held.times(held.count - taken);
      left -= taken;
    }
    return true;
  }

  /// Does all of [work], or none of it when it answers false.
  bool together(bool Function() work) {
    final List<WindowItem?> before = <WindowItem?>[...bag];
    final double had = money;
    final int stood = levels;
    if (work()) return true;
    bag.setAll(0, before);
    money = had;
    levels = stood;
    return false;
  }
}

/// `3x Oak Log`, as the plugin says what it hands over.
String amountOf(WindowItem item, int amount) => '${amount}x ${item.name ?? shopItemName(item.id)}';
