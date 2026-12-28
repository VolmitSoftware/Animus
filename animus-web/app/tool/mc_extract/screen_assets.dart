/// Writes `screen/` of a pack: one sheet with the windows of the client and
/// what else it draws flat on the screen, and the list of its sprites.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'jar_assets.dart';

const String _textures = 'assets/minecraft/textures/gui';
const int _sheetWidth = 512;

const List<String> _barColours = <String>['pink', 'blue', 'red', 'green', 'yellow', 'purple', 'white'];

/// Named by their path below `gui/sprites/`.
final List<String> _sprites = <String>[
  for (final String part in <String>['background', 'progress']) ...<String>[
    for (final String colour in _barColours) 'boss_bar/${colour}_$part',
    for (final int notches in <int>[6, 10, 12, 20]) 'boss_bar/notched_${notches}_$part',
  ],
  'container/slot_highlight_back',
  'container/slot_highlight_front',
  'container/villager/discount_strikethrough',
  'container/villager/experience_bar_background',
  'container/villager/experience_bar_current',
  'container/villager/out_of_stock',
  'container/villager/scroller',
  'container/villager/scroller_disabled',
  'container/villager/trade_arrow',
  'container/villager/trade_arrow_out_of_stock',
  'tooltip/background',
  'tooltip/frame',
  'widget/button',
  'widget/button_highlighted',
];

/// The used corner of the large textures, by their path below `gui/`.
const Map<String, (int, int)> _windows = <String, (int, int)>{
  'container/generic_54': (176, 222),
  'container/hopper': (176, 133),
  'container/dispenser': (176, 166),
  'container/villager': (276, 166),
};

final class _Sprite {
  _Sprite(this.name, this.image, {this.border, this.stretches = false});

  final String name;
  final img.Image image;

  /// Left, top, right and bottom of a sprite that grows between them.
  final List<int>? border;
  final bool stretches;
  int x = 0, y = 0;
}

final class ScreenAssets {
  const ScreenAssets(this.jar);

  final JarAssets jar;

  void write(Directory pack) {
    final Directory output = Directory('${pack.path}/screen')..createSync(recursive: true);
    final List<_Sprite> sprites = <_Sprite>[
      for (final String name in _sprites) _sprite(name),
      for (final MapEntry<String, (int, int)>(key: String name, value: (int width, int height)) in _windows.entries)
        _Sprite(name, img.copyCrop(_read(name), x: 0, y: 0, width: width, height: height)),
    ];
    final img.Image sheet = _pack(sprites);
    File('${output.path}/sprites.png').writeAsBytesSync(img.encodePng(sheet, level: 9));
    File('${output.path}/sprites.json').writeAsStringSync(
      jsonEncode(<String, List<int>>{
        for (final _Sprite each in sprites) each.name: <int>[each.x, each.y, each.image.width, each.image.height, ...?each.border, if (each.stretches) 1],
      }),
    );
  }

  /// In rows, the tall ones first.
  static img.Image _pack(List<_Sprite> sprites) {
    final List<_Sprite> sorted = <_Sprite>[...sprites]
      ..sort((_Sprite a, _Sprite b) {
        final int taller = b.image.height.compareTo(a.image.height);
        return taller != 0 ? taller : a.name.compareTo(b.name);
      });
    int x = 0, y = 0, row = 0;
    for (final _Sprite each in sorted) {
      if (x + each.image.width > _sheetWidth) {
        x = 0;
        y += row + 1;
        row = 0;
      }
      each
        ..x = x
        ..y = y;
      x += each.image.width + 1;
      row = math.max(row, each.image.height);
    }
    final img.Image sheet = img.Image(width: _sheetWidth, height: y + row, numChannels: 4);
    for (final _Sprite each in sprites) {
      img.compositeImage(sheet, each.image, dstX: each.x, dstY: each.y, blend: img.BlendMode.direct);
    }
    return sheet;
  }

  img.Image _read(String path) {
    final Uint8List? bytes = jar.bytes('$_textures/$path.png');
    if (bytes == null) throw StateError('The jar has no $path');
    return img.decodePng(bytes)!.convert(format: img.Format.uint8, numChannels: 4);
  }

  _Sprite _sprite(String name) {
    final img.Image image = _read('sprites/$name');
    final String? about = jar.text('$_textures/sprites/$name.png.mcmeta');
    final Map<String, Object?> json = about == null ? const <String, Object?>{} : jsonDecode(about) as Map<String, Object?>;
    final Map<String, Object?>? scaling = (json['gui'] as Map<String, Object?>?)?['scaling'] as Map<String, Object?>?;
    if (scaling == null || scaling['type'] != 'nine_slice') return _Sprite(name, image);
    return _Sprite(
      name,
      image,
      border: switch (scaling['border']) {
        final int all => <int>[all, all, all, all],
        final Map<String, Object?> sides => <int>[
          for (final String side in <String>['left', 'top', 'right', 'bottom']) sides[side]! as int,
        ],
        _ => throw FormatException('The border of $name'),
      },
      stretches: scaling['stretch_inner'] == true,
    );
  }
}
