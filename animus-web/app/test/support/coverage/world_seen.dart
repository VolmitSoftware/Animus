/// What a person sees of a hologram or a floating menu, and what each press
/// does.
library;

import 'dart:typed_data';

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/holo_piece.dart';
import 'package:animus_editor/logic/gui/menu_layout.dart';
import 'package:animus_editor/logic/gui/play/action_run.dart';
import 'package:animus_editor/logic/gui/play/hologram_visit.dart';
import 'package:animus_editor/logic/gui/play/menu_visit.dart';
import 'package:animus_editor/logic/gui/play/window_visit.dart' show FindDocument;
import 'package:animus_editor/logic/gui/play/world_visit.dart';
import 'package:animus_editor/logic/gui/window_item.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/mc/gui/holo_things.dart';
import 'package:animus_editor/mc/scene/figure_models.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:block_stage/block_stage.dart';

import '../figure_models.dart';
import '../screen_font.dart';
import 'windows_seen.dart';

/// Where an item can be, each with a size of its own.
const List<String> _places = <String>[
  'thirdperson_righthand', 'thirdperson_lefthand', 'firstperson_righthand', 'firstperson_lefthand', 'head', 'gui', 'ground', 'fixed', 'on_shelf', //
];

final FigureModels seenModels = testModels(
  display: <String, Object?>{
    for (final (int at, String place) in _places.indexed) place: <String, Object?>{'scale': List<num>.filled(3, .5 + at / 20)},
  },
  items: const <String, Object?>{
    'player_head': <String, Object?>{
      'model': <String, Object?>{
        'type': 'minecraft:special',
        'base': 'minecraft:block/sand',
        'model': <String, Object?>{'type': 'minecraft:player_head'},
      },
    },
  },
);

final GameFont _font = testLetters().letters;

final class _Air implements BlockVolume {
  const _Air();

  @override
  StageBlock? blockAt(int x, int y, int z) => null;
}

/// A shadow lies on something.
final Ground _lawn = Ground(
  blocks: const _Air(),
  box: const BlockBox(40, 0, 40, 41, 1, 41),
  plain: const GroundPlain(tile: <double>[0, 0, 1, 1]),
);

final Expando<int> _corners = Expando<int>('corners');

int _bytes(Uint8List bytes) {
  int hash = 17;
  for (final int each in bytes) {
    hash = (hash * 31 + each) & 0x3FFFFFFF;
  }
  return hash;
}

int _mesh(Mesh mesh) => _corners[mesh] ??= _bytes(mesh.vertices);

String _draw(MeshDraw draw) => <Object?>[
  for (final (int at, Mesh mesh) in draw.meshes.indexed) '${_mesh(mesh)}@${Object.hashAll(draw.matrices[at].storage)}',
  draw.texture,
  draw.light?.sky,
  draw.light?.block,
  draw.tint,
  draw.ink,
  draw.plate,
  draw.glint,
  draw.mixed,
  draw.through,
  draw.glow,
].join(' ');

/// The picture of [things] from [eye] at [time], without a canvas.
String stageSeen(Iterable<StageThing> things, {required Eye eye, double time = 0}) {
  final Stage stage = Stage(font: _font)..ground = _lawn;
  things.forEach(stage.put);
  final StageFrame frame = StageFrame.of(stage, eye: eye, time: time, width: 800, height: 600);
  return <Object?>[
    ...frame.solids.map(_draw),
    ...frame.mixed.map(_draw),
    ...frame.through.map(_draw),
    if (frame.shadows case final Mesh shadows) _mesh(shadows),
    for (final LineDraw line in frame.lines) '${Object.hashAll(line.ends)} ${line.colour}',
    for (final ParticleBatch batch in frame.particles) '${batch.texture} ${_bytes(batch.bytes)}',
    for (final Drawn drawn in frame.drawn) '${drawn.key} ${drawn.text}',
  ].join('\n');
}

/// The pieces at the tick of each of [_ticks], read again when the stage does.
Iterable<Map<String, HoloPiece>> _overTime(WorldVisit visit) sync* {
  Map<String, HoloPiece> pieces = visit.pieces;
  Object stamp = visit.stamp;
  for (int tick = 0; tick <= _ticks.last; tick++) {
    if (visit.passTo(tick) || visit.stamp != stamp) {
      pieces = visit.pieces;
      stamp = visit.stamp;
    }
    if (_ticks.contains(tick)) yield pieces;
  }
}

String _pieces(WorldVisit visit, Eye eye, [Map<String, HoloPiece>? shown]) {
  final Map<String, HoloPiece> pieces = shown ?? visit.pieces;
  final HoloPicture picture = holoPicture(pieces, key: 'it', models: seenModels, time: visit.tick.toDouble(), headSkin: (String player) => 'skin of $player');
  return <Object?>[
    stageSeen(picture.things, eye: eye, time: visit.tick.toDouble()),
    ...picture.notes,
    for (final MapEntry<String, HoloPiece> each in pieces.entries)
      switch (each.value) {
        final HoloDisplay piece => piece.ticks,
        // The stage frames it under the pointer.
        final HoloBox box => '${each.key} ${box.at} ${box.width} ${box.height}',
        HoloEntity() => '',
      },
  ].join('\n');
}

String _after(WorldVisit visit, Eye eye) => <Object?>[
  _pieces(visit, eye),
  eventsSeen(visit.events),
  playerSeen(visit.player),
  visit.id,
  visit.session,
  if (visit.window?.chest case final Object _) windowSeen(visit.window!),
].join('\n');

/// Ticks at which a picture that moves is compared.
const List<int> _ticks = <int>[0, 10, 40];

String hologramSeen(JsonMap json, {required FindDocument find, Map<String, JsonMap> animations = const <String, JsonMap>{}}) {
  HologramVisit visit({int? variant, String? page}) =>
      HologramVisit('town:sign', json, find: find, animations: animations, variant: variant, page: page, at: const Place(0, .5, 0));
  const Eye near = Eye(Vector3(1, 2, 4), yaw: 180), far = Eye(Vector3(0, 2, 40), yaw: 180);
  final List<String> out = <String>[];
  for (int variant = -1; variant < asList(json['variants']).length; variant++) {
    final HologramVisit shown = visit(variant: variant < 0 ? null : variant);
    out
      ..add('${shown.shows}')
      ..add(_pieces(shown, far));
    for (final Map<String, HoloPiece> pieces in _overTime(shown)) {
      out.add(_pieces(shown, near, pieces));
    }
    if (!shown.presses) continue;
    for (final GuiClick how in GuiClick.values) {
      final HologramVisit pressed = visit(variant: variant < 0 ? null : variant)
        ..click(how)
        ..click(how)
        ..passTo(60)
        ..click(how)
        ..passTo(180);
      out.add(_after(pressed, near));
    }
  }
  return out.join('\n--\n');
}

/// Two menus that lead to the one that is looked at.
JsonMap _leading(String to) => <String, Object?>{
  'offset': <Object?>[0, 1.6, 2.5],
  'components': <Object?>[
    <String, Object?>{
      'id': 'go',
      'offset': <Object?>[0, 0, 0],
      'data': <String, Object?>{
        'type': 'button',
        'icon': <String, Object?>{'type': 'text', 'text': 'To $to'},
        'actions': <Object?>[
          <String, Object?>{'type': 'navigate', 'target': to, 'mode': 'push'},
        ],
      },
    },
  ],
};

enum _Has { all, nothing, noRoom }

String menuSeen(JsonMap json, {required FindDocument find, Map<String, JsonMap> animations = const <String, JsonMap>{}}) {
  JsonMap? all(DocumentKind kind, String id) => switch (id) {
    'town:hub' => json,
    'town:middle' => _leading('hub'),
    _ => find(kind, id),
  };
  MenuVisit visit({int seed = 1, _Has has = _Has.all}) {
    final MenuVisit made = MenuVisit('town:hub', json, find: all, animations: animations, seed: seed);
    switch (has) {
      case _Has.all:
        break;
      case _Has.nothing:
        made.player
          ..money = 0
          ..levels = 0;
        for (final WindowItem item in made.player.bag.nonNulls.toList()) {
          made.player.remove(item, made.player.count(item));
        }
      case _Has.noRoom:
        noRoom(made.player);
    }
    return made;
  }

  const Place eye = Place(0, 1.62, 0);
  const Eye player = Eye(Vector3(0, 1.62, 0)), beside = Eye(Vector3(2, 3, 1), yaw: 50, pitch: 35);
  void look(MenuVisit visit, MenuPlane plane) => visit.look(eye, plane.centre - eye);
  final List<String> out = <String>[];
  final MenuVisit rests = visit();
  for (final Map<String, HoloPiece> pieces in _overTime(rests)) {
    out
      ..add(_pieces(rests, player, pieces))
      ..add(_pieces(rests, beside, pieces));
  }
  final MenuVisit leaves = visit();
  for (int tick = 1; tick <= 120 && leaves.open; tick++) {
    if (leaves.idle) leaves.walkAway();
    leaves.passTo(tick);
    out.add('${leaves.open} ${leaves.walk.feet} ${leaves.origin}');
  }
  for (final (int index, MenuPlane plane) in visit().planes.indexed) {
    final MenuVisit over = visit();
    look(over, plane);
    for (int tick = 1; tick <= 40; tick++) {
      over.passTo(tick);
      if (tick < 12 || tick == 40) out.add(_pieces(over, player));
    }
    // Beside the middle, to find the rim of what takes the press.
    for (final (double x, double y) in const <(double, double)>[(.45, 0), (0, .45), (-.45, -.45)]) {
      over.look(eye, plane.centre + Place(plane.width * x, plane.height * y, 0) - eye);
      out.add('$index ${over.aimed?.key} ${plane.width} ${plane.height} ${plane.centre}');
    }
    for (final (GuiClick how, _Has has, int luck) in <(GuiClick, _Has, int)>[
      for (final GuiClick how in GuiClick.values) (how, _Has.all, 1),
      (GuiClick.left, _Has.nothing, 5),
      (GuiClick.left, _Has.noRoom, 1),
    ]) {
      final MenuVisit pressed = visit(seed: luck, has: has);
      look(pressed, plane);
      for (final int until in const <int>[1, 60, 180]) {
        pressed
          ..click(how)
          ..passTo(until);
        out.add(_after(pressed, player));
        if (!pressed.open) break;
      }
    }
    // Come to from two others, for the ways back.
    final MenuVisit third = MenuVisit('town:start', _leading('middle'), find: all, animations: animations);
    look(third, third.planes.single);
    third
      ..click(GuiClick.left)
      ..click(GuiClick.left);
    look(third, plane);
    third.click(GuiClick.left);
    out.add(_after(third, player));
    look(third, plane);
    third.click(GuiClick.left);
    out.add(_after(third, player));
  }
  return out.join('\n--\n');
}
