/// What the page around the editor draws itself. Each stands in a screen as
/// `PlatformSlot(pictureSlot, picture, fallback: ...)`, and the browser side
/// is in `web/lib/slots/`.
library;

import 'package:arcane_ui/arcane_ui.dart';
import 'package:block_stage/block_stage.dart' show WalkInput;

import '../parts/gui/head_skins.dart';
import '../parts/gui/screen_controller.dart';
import '../parts/stage/stage_controller.dart';
import '../services/model_pack.dart';
import 'pixels.dart';

/// A picture drawn from pixels: terrain from above, faces of skins.
const Slot<PixelPicture> pictureSlot = Slot<PixelPicture>('animus.picture');

final class PixelPicture {
  const PixelPicture(this.image, this.label, {this.part, this.width, this.height, this.smooth = false});

  final Pixels image;

  /// What a screen reader says. Empty for a picture beside its name.
  final String label;

  /// Draws a part of [image] only.
  final PixelPart? part;

  /// Its size on the page. Null fills the box around it.
  final double? width, height;

  /// Mixes the pixels when enlarged; otherwise they keep hard edges.
  final bool smooth;

  @override
  bool operator ==(Object other) =>
      other is PixelPicture && identical(other.image, image) && other.label == label && other.part == part && other.width == width && other.height == height && other.smooth == smooth;

  @override
  int get hashCode => Object.hash(identityHashCode(image), label, part, width, height, smooth);
}

final class PixelPart {
  const PixelPart(this.x, this.y, this.width, this.height, {this.flip = false});

  final int x, y, width, height;

  /// Mirrored from left to right.
  final bool flip;

  @override
  bool operator ==(Object other) => other is PixelPart && other.x == x && other.y == y && other.width == width && other.height == height && other.flip == flip;

  @override
  int get hashCode => Object.hash(x, y, width, height, flip);
}

/// Lines and shapes under the buttons of a map, a recording or a timeline.
/// It fills the box around it.
const Slot<Drawing> drawingSlot = Slot<Drawing>('animus.drawing');

final class Drawing {
  const Drawing(this.shapes, {required this.view, this.ground, this.onSize});

  /// In the order they are painted. A new list paints anew.
  final List<DrawnShape> shapes;
  final DrawnView view;

  /// Lies under the shapes, with its place in the units of [view].
  final DrawnGround? ground;

  /// Hears the size of the box in pixels when it is known and changes.
  final void Function(double width, double height)? onSize;
}

/// Which part of the drawing shows: the place in the middle of the box, and
/// how many pixels one unit takes.
final class DrawnView {
  const DrawnView(this.x, this.y, this.scale);

  final double x, y, scale;

  /// Where the place ([px], [py]) is in a box of [width] by [height] pixels.
  (double, double) toBox(double px, double py, double width, double height) => (width / 2 + (px - x) * scale, height / 2 + (py - y) * scale);

  /// The place at the point ([bx], [by]) of the box.
  (double, double) fromBox(double bx, double by, double width, double height) => (x + (bx - width / 2) / scale, y + (by - height / 2) / scale);

  @override
  bool operator ==(Object other) => other is DrawnView && other.x == x && other.y == y && other.scale == scale;

  @override
  int get hashCode => Object.hash(x, y, scale);
}

/// A picture under a drawing, from ([x], [y]) on.
final class DrawnGround {
  const DrawnGround(this.image, this.x, this.y, this.width, this.height);

  final Pixels image;
  final double x, y, width, height;
}

/// Places are in the units of the [DrawnView]; widths and sizes are pixels.
sealed class DrawnShape {
  const DrawnShape(this.color);

  /// As `Color.argb` has it.
  final int color;
}

final class DrawnLine extends DrawnShape {
  const DrawnLine(this.points, super.color, {this.width = 1.5, this.dashes, this.closed = false, this.fill});

  final List<(double, double)> points;
  final double width;

  /// Lengths of dash and gap.
  final List<double>? dashes;
  final bool closed;

  /// Fills the shape between the points.
  final int? fill;
}

/// A line with a tip at its end, or with one in its [middle].
final class DrawnArrow extends DrawnShape {
  const DrawnArrow(this.x1, this.y1, this.x2, this.y2, super.color, {this.width = 1.5, this.tip = 7, this.middle = false});

  final double x1, y1, x2, y2, width, tip;
  final bool middle;
}

final class DrawnCircle extends DrawnShape {
  const DrawnCircle(this.x, this.y, this.radius, super.color, {this.width = 1.5, this.fill, this.pixels = false, this.dashes});

  final double x, y, radius, width;
  final int? fill;

  /// The radius is in pixels, for a point that keeps its size.
  final bool pixels;
  final List<double>? dashes;
}

final class DrawnRect extends DrawnShape {
  const DrawnRect(this.x, this.y, this.width, this.height, super.color, {this.line = 1, this.fill});

  final double x, y, width, height, line;
  final int? fill;
}

final class DrawnText extends DrawnShape {
  const DrawnText(this.text, this.x, this.y, super.color, {this.size = 11, this.dx = 0, this.dy = 0, this.halo, this.centered = false});

  final String text;
  final double x, y, size;

  /// Pixels beside its place.
  final double dx, dy;

  /// A line around the letters, so they stand out from the ground.
  final int? halo;
  final bool centered;
}

/// The 3D stage. There is one canvas for the whole editor, which moves to
/// the stage that came last.
const Slot<StageView> stageSlot = Slot<StageView>('animus.stage');

final class StageView {
  const StageView(this.controller, {required this.label, this.onPick, this.onSecond, this.onPoint, this.onPress, this.onDrag, this.onRelease, this.onKey, this.onWalk, this.walksIn});

  final StageController controller;
  final String label;

  /// A press that did not turn the camera.
  final void Function(StagePoint point)? onPick;

  /// The same with the second button, or a finger that stays for a while.
  final void Function(StagePoint point)? onSecond;

  /// Where the pointer is without a press, or null once it has left. Answers
  /// whether a press there does something.
  final bool Function(StagePoint? point)? onPoint;

  /// Answers whether a handle took the press, so that the camera rests.
  final bool Function(StagePoint point)? onPress;
  final void Function(StagePoint point)? onDrag;

  /// Null when the drag was taken away.
  final void Function(StagePoint? point)? onRelease;
  final KeyHandler? onKey;

  /// Hears which way somebody goes who walks here: with keys that are held, or
  /// with a thumb on the left side. All other drags turn his eyes.
  final void Function(WalkInput input)? onWalk;

  /// The id of a box around the stage in which letters walk too, while the
  /// focus is on something that is not typed in.
  final String? walksIn;
}

/// A place on the stage in pixels from its corner.
final class StagePoint {
  const StagePoint(this.x, this.y, {this.shift = false, this.control = false});

  final double x, y;
  final bool shift, control;
}

/// One item as the game draws it in a slot.
const Slot<ItemIconView> itemIconSlot = Slot<ItemIconView>('animus.item');

final class ItemIconView {
  const ItemIconView(this.item, {this.glint = false, this.dye, this.size = 16, this.or = const <String>[], this.label = '', this.models});

  /// With its namespace.
  final String item;

  /// Whether it shimmers as an enchanted one does.
  final bool glint;

  /// The color it is dyed in, `0xRRGGBB`.
  final int? dye;
  final double size;

  /// Drawn when the pack has no model for [item], the first that it has.
  final List<String> or;
  final String label;

  /// What the item is drawn from. Without it only its letters show.
  final ModelPack? models;
}

/// A window of the game on a canvas that fills the box around it. It hears the
/// pointer of that box.
const Slot<ScreenView> screenSlot = Slot<ScreenView>('animus.screen');

final class ScreenView {
  const ScreenView(this.controller, this.models, this.heads);

  final ScreenController controller;

  /// What the items are drawn from.
  final ModelPack models;

  /// What player heads wear.
  final HeadSkins heads;
}
