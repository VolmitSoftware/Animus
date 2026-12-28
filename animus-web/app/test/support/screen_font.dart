import 'dart:typed_data';

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/mc/gui/screen/screen_font.dart';
import 'package:animus_editor/mc/gui/screen/screen_sheet.dart';
import 'package:block_stage/block_stage.dart' show GameFont;

const Map<int, String> _narrow = <int, String>{1: "!',.:;i|", 2: '`l', 3: '"()*I[]t{}', 4: '<>fk', 6: '@~'};

/// The letters of ASCII as wide as in the game. Each is a plain bar with a
/// row left out in its middle.
({GameFont letters, Pixels sheet}) testLetters() {
  const int across = 8, side = 16;
  final String chars = String.fromCharCodes(<int>[for (int rune = 33; rune < 127; rune++) rune]);
  final List<int> widths = <int>[
    for (final String char in chars.split('')) _narrow.entries.where((MapEntry<int, String> each) => each.value.contains(char)).firstOrNull?.key ?? 5,
  ];
  const int width = across * side;
  final int height = ((chars.length + 1) / across).ceil() * side;
  final Uint8List rgba = Uint8List(width * height * 4);
  for (int index = 0; index < chars.length; index++) {
    final int left = (index + 1) % across * side, top = (index + 1) ~/ across * side;
    for (int y = 0; y < 7; y++) {
      for (int x = 0; x < widths[index]; x++) {
        if (y != 3) rgba[((top + y) * width + left + x) * 4 + 3] = 255;
      }
    }
  }
  return (
    letters: GameFont.fromJson(<String, Object?>{
      'width': width,
      'height': height,
      'spaces': <String, Object?>{' ': 4},
      'groups': <Object?>[
        <String, Object?>{
          'ascent': 7,
          'height': 8,
          'cell': <Object?>[8, 8],
          'chars': chars,
          'widths': widths,
        },
      ],
    }),
    sheet: Pixels(width, height, rgba),
  );
}

ScreenFont testFont() {
  final ({GameFont letters, Pixels sheet}) font = testLetters();
  return ScreenFont(font.letters, font.sheet);
}

/// A sheet with [room] pixels around a window of 176 by 168.
ScreenSheet testSheet({(double, double)? pointer, int room = 100}) =>
    ScreenSheet(testFont(), left: -room, top: -room, right: 176 + room, bottom: 168 + room, pointer: pointer);
