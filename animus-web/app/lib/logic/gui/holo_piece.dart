/// What a hologram or a holographic menu puts in front of one viewer: texts,
/// items, blocks, entities and the boxes that take clicks, where the plugin
/// puts them.
library;

import '../motion/place.dart';
import 'gui_json.dart';
import 'window_item.dart';

enum HoloBillboard { fixed, vertical, horizontal, center }

enum HoloAlignment { center, left, right }

/// Gloss's display style. Colours are ARGB and RGB numbers.
final class HoloStyle {
  const HoloStyle({
    this.billboard = HoloBillboard.fixed,
    this.shadow = false,
    this.seeThrough = false,
    this.alignment = HoloAlignment.center,
    this.background = 0,
    this.opacity = 255,
    this.lineWidth = 16384,
    this.light,
    this.viewRange = 1,
    this.shadowRadius = 0,
    this.shadowStrength = 0,
    this.glow,
    this.scaleX = 1,
    this.scaleY = 1,
    this.scaleZ = 1,
  });

  /// [style] over [base].
  factory HoloStyle.of(Object? style, HoloStyle base) {
    final JsonMap own = asMap(style);
    final int? block = asInt(own['blockLight']), sky = asInt(own['skyLight']);
    final int? glow = _argb(own['glowColor']);
    return HoloStyle(
      billboard: HoloBillboard.values.asNameMap()[own['billboard']] ?? base.billboard,
      shadow: own['shadow'] is bool ? own['shadow']! as bool : base.shadow,
      seeThrough: own['seeThrough'] is bool ? own['seeThrough']! as bool : base.seeThrough,
      alignment: HoloAlignment.values.asNameMap()[own['textAlignment']] ?? base.alignment,
      background: _argb(own['backgroundArgb']) ?? base.background,
      opacity: asInt(own['textOpacity']) ?? base.opacity,
      lineWidth: asInt(own['lineWidth']) ?? base.lineWidth,
      light: block == null || sky == null ? base.light : (block: block, sky: sky),
      viewRange: asDouble(own['viewRange']) ?? base.viewRange,
      shadowRadius: asDouble(own['shadowRadius']) ?? base.shadowRadius,
      shadowStrength: asDouble(own['shadowStrength']) ?? base.shadowStrength,
      glow: glow == null ? base.glow : glow % 0x1000000,
      scaleX: asDouble(own['scaleX']) ?? base.scaleX,
      scaleY: asDouble(own['scaleY']) ?? base.scaleY,
      scaleZ: asDouble(own['scaleZ']) ?? base.scaleZ,
    );
  }

  static const HoloStyle menu = HoloStyle();
  static const HoloStyle hologram = HoloStyle(billboard: HoloBillboard.center, seeThrough: true);

  final HoloBillboard billboard;
  final bool shadow, seeThrough;
  final HoloAlignment alignment;
  final int background, opacity, lineWidth;

  /// The light it is drawn in; null for the light of its place.
  final ({int block, int sky})? light;
  final double viewRange, shadowRadius, shadowStrength;

  /// The colour of its outline; null for none.
  final int? glow;
  final double scaleX, scaleY, scaleZ;

  /// How an object row of a hologram is drawn: turned and lit as the text.
  HoloStyle objects({HoloBillboard? billboard}) => HoloStyle(billboard: billboard ?? this.billboard, light: light, viewRange: viewRange);

  static int? _argb(Object? value) => value is String && RegExp(r'^#[0-9A-Fa-f]{8}$').hasMatch(value) ? int.parse(value.substring(1), radix: 16) : null;
}

/// One thing the client draws at [at], or grows up from there: an entity or a
/// click box.
sealed class HoloPiece {
  const HoloPiece(this.at, {this.yaw = 0, this.pitch = 0});

  final Place at;
  final double yaw, pitch;
}

/// A piece with a style: [scale] and [move] are of its own space, and [ticks]
/// is how long the client glides to a new place.
sealed class HoloDisplay extends HoloPiece {
  const HoloDisplay(super.at, {super.yaw, super.pitch, required this.style, this.scale = const Place(1, 1, 1), this.move = Place.zero, this.ticks = 0});

  final HoloStyle style;
  final Place scale, move;
  final int ticks;

  /// The same at another place.
  HoloDisplay placed(Place at, {required Place scale, required Place move});
}

/// Coloured text, its rows parted by line breaks. It stands on [at].
final class HoloText extends HoloDisplay {
  const HoloText(super.at, this.text, {super.yaw, super.pitch, required super.style, super.scale, super.move, super.ticks});

  final String text;

  @override
  HoloText placed(Place at, {required Place scale, required Place move}) =>
      HoloText(at, text, yaw: yaw, pitch: pitch, style: style, scale: scale, move: move, ticks: ticks);
}

/// How a displayed item is posed.
enum HoloItemPose { none, gui, head }

final class HoloItem extends HoloDisplay {
  const HoloItem(super.at, this.item, {super.yaw, super.pitch, required super.style, super.scale, super.move, super.ticks, this.pose = HoloItemPose.none});

  final WindowItem item;
  final HoloItemPose pose;

  @override
  HoloItem placed(Place at, {required Place scale, required Place move}) =>
      HoloItem(at, item, pose: pose, yaw: yaw, pitch: pitch, style: style, scale: scale, move: move, ticks: ticks);
}

/// A block of [scale] with its lowest corner at [move] from [at].
final class HoloBlock extends HoloDisplay {
  const HoloBlock(super.at, this.block, {super.yaw, super.pitch, required super.style, super.scale, super.move, super.ticks});

  final String block;

  @override
  HoloBlock placed(Place at, {required Place scale, required Place move}) =>
      HoloBlock(at, block, yaw: yaw, pitch: pitch, style: style, scale: scale, move: move, ticks: ticks);
}

final class HoloEntity extends HoloPiece {
  const HoloEntity(super.at, this.entity, {super.yaw});

  final String entity;
}

/// A box nobody sees that takes clicks.
final class HoloBox extends HoloPiece {
  const HoloBox(super.at, this.width, this.height);

  final double width, height;
}
