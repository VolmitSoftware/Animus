import '../../npc/mc_text.dart';
import '../../npc/npc_look.dart' show NpcItem;
import 'screen_font.dart';

/// One thing that is painted on a window of the game. All numbers are pixels
/// of the game from the upper left corner.
sealed class ScreenMark {
  const ScreenMark(this.x, this.y);

  final int x, y;

  List<Object?> get _looks;

  @override
  bool operator ==(Object other) {
    if (other is! ScreenMark || other.runtimeType != runtimeType || other.x != x || other.y != y) return false;
    final List<Object?> mine = _looks, theirs = other._looks;
    for (int at = 0; at < mine.length; at++) {
      if (mine[at] != theirs[at]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(runtimeType, x, y, Object.hashAll(_looks));

  @override
  String toString() => '$runtimeType($x, $y, ${_looks.join(', ')})';
}

/// A plate of one colour, or of one that turns into [below] downwards. Colours
/// are `0xAARRGGBB`.
final class FillMark extends ScreenMark {
  const FillMark(super.x, super.y, this.width, this.height, this.color, {this.below});

  final int width, height, color;
  final int? below;

  @override
  List<Object?> get _looks => <Object?>[width, height, color, below];
}

/// A picture of the client.
final class SpriteMark extends ScreenMark {
  const SpriteMark(this.sprite, super.x, super.y, {this.width, this.height, this.top = 0, this.alpha = 1});

  final String sprite;

  /// Its own size when null. A picture with a border grows to it, another one
  /// ends there.
  final int? width, height;

  /// The row of the picture that comes first, for a window in two parts.
  final int top;
  final double alpha;

  @override
  List<Object?> get _looks => <Object?>[sprite, width, height, top, alpha];
}

/// An item, 16 pixels wide and high.
final class ItemMark extends ScreenMark {
  const ItemMark(this.item, super.x, super.y, {this.alpha = 1});

  final ScreenItem item;
  final double alpha;

  @override
  List<Object?> get _looks => <Object?>[item, alpha];
}

final class WordsMark extends ScreenMark {
  const WordsMark(this.runs, super.x, super.y, {this.shadow = true, this.scale = 1, this.alpha = 1, this.tick = 0});

  final List<McTextRun> runs;
  final bool shadow;
  final double scale, alpha;

  /// Obfuscated letters change with it.
  final int tick;

  String get text => runs.map((McTextRun run) => run.text).join();

  @override
  List<Object?> get _looks => <Object?>[Object.hashAll(runs), text, shadow, scale, alpha, tick];
}

/// Everything until the matching [CropEnd] stays inside.
final class CropMark extends ScreenMark {
  const CropMark(super.x, super.y, this.width, this.height);

  final int width, height;

  @override
  List<Object?> get _looks => <Object?>[width, height];
}

final class CropEnd extends ScreenMark {
  const CropEnd() : super(0, 0);

  @override
  List<Object?> get _looks => const <Object?>[];
}

/// The items that shimmer without an enchantment.
const Set<String> _shimmers = <String>{
  'enchanted_golden_apple', 'experience_bottle', 'nether_star', 'enchanted_book', 'end_crystal', 'written_book', 'debug_stick', //
};

/// How an item looks in a slot, whatever it is called.
final class ScreenItem {
  const ScreenItem(this.key, {this.glint = false, this.dye, this.head});

  /// The item [id] with the [components] of a give command.
  factory ScreenItem.of(String id, {String? components, String? head}) {
    final String bare = id.startsWith('minecraft:') ? id.substring(10) : id;
    // Half typed there is no closing bracket yet.
    final NpcItem look = NpcItem(id: bare, components: components != null && components.length > 1 ? components : null);
    final bool declares = look.component('enchantment_glint_override') != null;
    return ScreenItem(look.modelKey, glint: look.glint || !declares && _shimmers.contains(bare), dye: look.dyedColor, head: head);
  }

  /// Without `minecraft:`.
  final String key;
  final bool glint;

  /// `0xRRGGBB`.
  final int? dye;

  /// The player a player head shows.
  final String? head;

  @override
  bool operator ==(Object other) => other is ScreenItem && other.key == key && other.glint == glint && other.dye == dye && other.head == head;

  @override
  int get hashCode => Object.hash(key, glint, dye, head);

  @override
  String toString() => '$key${glint ? ' shimmers' : ''}${dye == null ? '' : ' #${dye!.toRadixString(16)}'}${head == null ? '' : ' of $head'}';
}

/// A place in a window that takes the pointer and the keyboard.
final class ScreenSpot {
  const ScreenSpot(this.id, this.x, this.y, this.width, this.height, this.label);

  /// What is there: the number of a slot, or the key of an offer.
  final Object id;
  final int x, y, width, height;

  /// For screen readers.
  final String label;

  bool holds(double atX, double atY) => atX >= x && atY >= y && atX < x + width && atY < y + height;

  (int, int) get middle => (x + width ~/ 2, y + height ~/ 2);
}

/// The spot next to [from] in one direction, or the furthest one in its row
/// with [last]. [from] itself at the edge.
ScreenSpot spotBeside(List<ScreenSpot> spots, ScreenSpot from, int across, int down, {bool last = false}) {
  ScreenSpot best = from;
  int? least;
  for (final ScreenSpot spot in spots) {
    final int along = across != 0 ? (spot.x - from.x) * across : (spot.y - from.y) * down;
    final int beside = across != 0 ? (spot.y - from.y).abs() : (spot.x - from.x).abs();
    if (along <= 0 || beside * 2 >= (across != 0 ? from.height : from.width)) continue;
    if (least != null && (last ? along <= least : along >= least)) continue;
    least = along;
    best = spot;
  }
  return best;
}

/// Where the parts of a window put what they draw.
final class ScreenSheet {
  ScreenSheet(this.font, {required this.left, required this.top, required this.right, required this.bottom, this.tick = 0, this.pointer});

  final ScreenFont font;

  /// The edges of the picture around the window, which starts at 0.
  final int left, top, right, bottom;

  /// The tick of the game, for what blinks or is obfuscated.
  final int tick;

  /// Where the pointer is, or the middle of what the keyboard is on.
  final (double, double)? pointer;

  /// Whether the picture changes with [tick].
  bool moves = false;

  final List<ScreenMark> marks = <ScreenMark>[];
  final List<ScreenSpot> spots = <ScreenSpot>[];

  /// The box of the words beside the pointer.
  ({int left, int top, int right, int bottom})? tip;

  bool hovers(int x, int y, int width, int height) => switch (pointer) {
    (final double atX, final double atY) => atX >= x && atY >= y && atX < x + width && atY < y + height,
    null => false,
  };

  void fill(int x, int y, int width, int height, int color, {int? below}) => marks.add(FillMark(x, y, width, height, color, below: below));

  void sprite(String name, int x, int y, {int? width, int? height, int top = 0, double alpha = 1}) =>
      marks.add(SpriteMark(name, x, y, width: width, height: height, top: top, alpha: alpha));

  void words(List<McTextRun> runs, int x, int y, {bool shadow = true, double scale = 1, double alpha = 1}) {
    if (runs.isEmpty || alpha <= 0) return;
    final bool scrambles = runs.any((McTextRun run) => run.obfuscated);
    moves = moves || scrambles;
    marks.add(WordsMark(runs, x, y, shadow: shadow, scale: scale, alpha: alpha, tick: scrambles ? tick : 0));
  }

  void crop(int x, int y, int width, int height, void Function() inside) {
    marks.add(CropMark(x, y, width, height));
    inside();
    marks.add(const CropEnd());
  }

  /// An item with its number at the lower right.
  void item(ScreenItem item, int x, int y, {int count = 1, double alpha = 1, bool always = false}) {
    marks.add(ItemMark(item, x, y, alpha: alpha));
    if (count == 1 && !always) return;
    final List<McTextRun> number = <McTextRun>[McTextRun('$count')];
    words(number, x + 17 - font.width(number), y + 9, alpha: alpha);
  }
}
