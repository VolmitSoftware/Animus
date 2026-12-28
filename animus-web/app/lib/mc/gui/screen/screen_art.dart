import 'dart:math' as math;

import '../../../host/pixels.dart';
import 'screen_font.dart';

/// A part of a picture and where it lands, in pixels of the game.
typedef Patch = ({int fromX, int fromY, int fromWidth, int fromHeight, int x, int y, int width, int height});

/// One picture of the client's windows on the sheet of all of them.
final class ScreenSprite {
  const ScreenSprite(this.x, this.y, this.width, this.height, {this.border, this.stretches = false});

  factory ScreenSprite.fromJson(List<Object?> json) => ScreenSprite(
    json[0]! as int,
    json[1]! as int,
    json[2]! as int,
    json[3]! as int,
    border: json.length < 8 ? null : (left: json[4]! as int, top: json[5]! as int, right: json[6]! as int, bottom: json[7]! as int),
    stretches: json.length > 8 && json[8] == 1,
  );

  final int x, y, width, height;

  /// What keeps its size when the picture grows, or null for one that does not.
  final ({int left, int top, int right, int bottom})? border;

  /// Whether the middle is stretched and not repeated.
  final bool stretches;

  /// The parts of the sheet that fill [across] by [down], as
  /// `GuiGraphicsExtractor.blitNineSlicedSprite` lays them: the corners stay,
  /// the edges and the middle are repeated or stretched.
  List<Patch> grown(int across, int down) {
    final ({int left, int top, int right, int bottom})? edges = border;
    if (edges == null) return <Patch>[part(0, 0, width, height, 0, 0)];
    final int left = math.min(edges.left, across ~/ 2), right = math.min(edges.right, across ~/ 2);
    final int top = math.min(edges.top, down ~/ 2), bottom = math.min(edges.bottom, down ~/ 2);
    final List<(int, int, int, int)> columns = <(int, int, int, int)>[
      (0, left, 0, left),
      (left, width - left - right, left, across - left - right),
      (width - right, right, across - right, right),
    ];
    final List<(int, int, int, int)> rows = <(int, int, int, int)>[
      (0, top, 0, top),
      (top, height - top - bottom, top, down - top - bottom),
      (height - bottom, bottom, down - bottom, bottom),
    ];
    final List<Patch> patches = <Patch>[];
    for (final (int fromY, int tall, int toY, int high) in rows) {
      for (final (int fromX, int broad, int toX, int wide) in columns) {
        if (broad <= 0 || tall <= 0 || wide <= 0 || high <= 0) continue;
        if (stretches) {
          patches.add((fromX: x + fromX, fromY: y + fromY, fromWidth: broad, fromHeight: tall, x: toX, y: toY, width: wide, height: high));
          continue;
        }
        for (int stepY = 0; stepY < high; stepY += tall) {
          for (int stepX = 0; stepX < wide; stepX += broad) {
            patches.add(part(fromX, fromY, math.min(broad, wide - stepX), math.min(tall, high - stepY), toX + stepX, toY + stepY));
          }
        }
      }
    }
    return patches;
  }

  /// A part of this picture in its own size.
  Patch part(int fromX, int fromY, int across, int down, int toX, int toY) =>
      (fromX: x + fromX, fromY: y + fromY, fromWidth: across, fromHeight: down, x: toX, y: toY, width: across, height: down);
}

/// What the windows of the game are drawn from.
final class ScreenArt {
  const ScreenArt(this.sheet, this.sprites, this.font);

  static Map<String, ScreenSprite> spritesOf(Map<String, Object?> json) => <String, ScreenSprite>{
    for (final MapEntry<String, Object?>(:String key, :Object? value) in json.entries) key: ScreenSprite.fromJson(value! as List<Object?>),
  };

  final Pixels sheet;
  final Map<String, ScreenSprite> sprites;
  final ScreenFont font;
}
