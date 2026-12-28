import 'dart:io';
import 'dart:math' as math;

import 'package:animus_editor/logic/npc/route_model.dart';
import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/mc/npc/npc_picture.dart';
import 'package:animus_editor/mc/npc/route_lines.dart';
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:animus_editor/services/model_pack.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

import 'support/figure_models.dart';
import 'support/memory_host.dart';
import 'support/pictures.dart';
import 'support/small_pack.dart';

/// Beside the form at 1600, in the low band of a narrow window, on a phone,
/// and in the tall column.
const List<(double, double)> _sizes = <(double, double)>[(526, 395), (700, 240), (356, 267), (340, 875)];

/// The home view of [picture] on a stage of [w] by [h] pixels.
StageController _home(NpcPicture picture, double yaw, double w, double h, {ModelPack? models}) {
  final StageController stage = StageController(models: models)..resize(w, h);
  return stage
    ..stand('npc', picture.things)
    ..aim(stage.corners(picture.things, yaw: yaw + 160), yaw: yaw + 160, fresh: true);
}

/// The box of all corners that are drawn, in parts of the stage.
({double left, double top, double right, double bottom}) _drawn(StageController stage, double w, double h) {
  double left = 1, top = 1, right = 0, bottom = 0;
  void take(double x, double y) {
    left = math.min(left, x / w);
    right = math.max(right, x / w);
    top = math.min(top, y / h);
    bottom = math.max(bottom, y / h);
  }

  final StageFrame view = stage.frame;
  for (final StageThing thing in stage.stage.things) {
    if (thing is Figure) {
      for (final FigurePart part in thing.parts) {
        final Matrix4 at = thing.place * part.matrix;
        for (int quad = 0; quad < part.mesh.quadCount; quad++) {
          for (int corner = 0; corner < 4; corner++) {
            final ScreenPoint point = view.locate(at.apply(part.mesh.corner(quad, corner)))!;
            take(point.x, point.y);
          }
        }
      }
    } else {
      for (final ScreenPoint point in view.find(thing.key)?.corners ?? const <ScreenPoint>[]) {
        take(point.x, point.y);
      }
    }
  }
  return (left: left, top: top, right: right, bottom: bottom);
}

/// A route of [count] points around a square about 30 blocks across.
RouteSpec _route(int count) => RouteSpec(<String, Object?>{
      'points': <Object?>[
        for (int point = 0; point < count; point++) <String, Object?>{'x': 15 * math.cos(point * 2 * math.pi / count) + point % 3 - 12, 'y': 64, 'z': 15 * math.sin(point * 2 * math.pi / count)},
      ],
    });

void main() {
  group('home framing', () {
    test('should show the Innkeeper large in the tall column, no edge nearer than 6 percent', () async {
      final MemoryHost host = MemoryHost(folder: siteFolder);
      final ModelPack letters = ModelPack(host.files, host.decodeImage);
      await letters.load();
      final NpcPicture innkeeper = still(body('minecraft:player', <String, Object?>{
        'name': 'Innkeeper',
        'hologram': <String, Object?>{'lines': <Object?>['&6Innkeeper']},
        'nameplate': <String, Object?>{'visible': false},
      }));
      final StageController stage = _home(innkeeper, 0, 340, 720, models: letters);
      final ({double left, double top, double right, double bottom}) box = _drawn(stage, 340, 720);
      expect((box.bottom - box.top) * 720, greaterThan(480));
      expect(<double>[box.left, box.top, 1 - box.right, 1 - box.bottom], everyElement(greaterThan(0.06)));
      final double block = stage.locate(const Vector3(0, 0.4, 0))!.y - stage.locate(const Vector3(0, 1.4, 0))!.y;
      expect(block, greaterThan(200));
    }, skip: File('$siteFolder/$packFolder/effects/font.json').existsSync() ? false : 'The letters of the game are not in this copy');

    test('should keep an armoured stand with a shield whole at every size and facing', () {
      for (final double yaw in <double>[0, -32, 45, 90, 150]) {
        final NpcLook look = lookOf(<String, Object?>{
          'type': 'minecraft:armor_stand',
          'name': 'Dummy',
          'nameplate': const <String, Object?>{'visible': false},
          'position': <String, Object?>{'world': 'world', 'x': 0, 'y': 64, 'z': 0, 'yaw': yaw},
          'armorStand': const <String, Object?>{'arms': true, 'leftArm': <double>[-10, 0, -10], 'rightArm': <double>[-15, 0, 10]},
          'equipment': const <String, Object?>{
            'main_hand': <String, Object?>{'id': 'minecraft:iron_sword'},
            'head': <String, Object?>{'id': 'minecraft:leather_helmet'},
            'chest': <String, Object?>{'id': 'minecraft:leather_chestplate'},
          },
        });
        final NpcPicture picture = still(look, models: testModels());
        for (final (double w, double h) in _sizes) {
          final ({double left, double top, double right, double bottom}) box = _drawn(_home(picture, yaw, w, h), w, h);
          expect(<double>[box.left, box.top, 1 - box.right, 1 - box.bottom], everyElement(greaterThan(0.05)), reason: '$w x $h, yaw $yaw');
          expect(math.max(box.bottom - box.top, box.right - box.left), greaterThan(0.6), reason: '$w x $h, yaw $yaw: it still fills the view');
        }
      }
    });

    test('should show bodies larger than any mob whole, and zoom out from there', () {
      for (final Map<String, Object?> giant in const <Map<String, Object?>>[
        <String, Object?>{'type': 'minecraft:slime', 'name': 'Big Slime', 'slime': <String, Object?>{'size': 127}},
        <String, Object?>{'type': 'minecraft:player', 'name': 'Giant', 'attributes': <String, Object?>{'scale': 16}},
        <String, Object?>{'type': 'minecraft:ender_dragon', 'name': 'Dragon', 'attributes': <String, Object?>{'scale': 4}},
      ]) {
        final NpcPicture picture = still(lookOf(giant));
        for (final (double w, double h) in _sizes) {
          final StageController stage = _home(picture, 0, w, h);
          final ({double left, double top, double right, double bottom}) box = _drawn(stage, w, h);
          expect(<double>[box.left, box.top, 1 - box.right, 1 - box.bottom], everyElement(greaterThan(0.03)), reason: '${giant['name']}, $w x $h');
          final double far = stage.rig.distance;
          stage.zoomBy(200);
          expect(stage.rig.distance, greaterThan(far), reason: '${giant['name']}, $w x $h');
        }
      }
    });
  });

  group('a route around a figure', () {
    test('should have a ring and a number for each point, guides in their own colour, and the links between', () {
      final RouteSpec spec = RouteSpec(const <String, Object?>{
        'points': <Object?>[
          <String, Object?>{'x': 2, 'y': 64, 'z': 0},
          <String, Object?>{'x': -2, 'y': 64, 'z': 1},
        ],
        'guides': <Object?>[<String, Object?>{'x': 0, 'y': 64, 'z': -2}],
      });
      final List<StageThing> things = routeLines(spec, const Vector3(0, 64, 0));
      final StageLines points = things.whereType<StageLines>().singleWhere((StageLines each) => each.key == 'route/points');
      expect(points.colour, routePointColour);
      expect(points.ends.length, 2 * 24 * 6);
      expect(things.whereType<StageLines>().map((StageLines each) => each.key), containsAll(<String>['route/guides', 'route/links']));
      final List<WorldText> numbers = things.whereType<WorldText>().toList();
      expect(numbers.map((WorldText text) => text.rows.single.single.text), <String>['1', '2', '3']);
      expect(numbers.every((WorldText text) => !text.pressable), isTrue);
    });

    test('should show the numbers of a long one only near the viewer', () {
      final Stage stage = Stage();
      routeLines(_route(34), const Vector3(0, 64, 0)).forEach(stage.put);
      StageFrame from(double away) => StageFrame.of(stage, eye: OrbitRig(yaw: 160, pitch: 30, distance: away).eye, time: 0, width: 600, height: 400);
      int numbers(StageFrame frame) => frame.drawn.where((Drawn each) => each.kind == DrawnKind.text).length;
      expect(numbers(from(12)), greaterThan(0));
      expect(numbers(from(80)), 0);
    });
  });
}
