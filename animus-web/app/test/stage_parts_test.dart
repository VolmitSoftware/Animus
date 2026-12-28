import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:animus_editor/parts/stage/stage_notes.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

import 'support/pictures.dart';

final List<FigurePart> _parts = figureOf(still(body('minecraft:zombie'))).parts;

Figure _post(String key, {Vector3 at = Vector3.zero}) => Figure(key, place: Matrix4.translation(at), parts: _parts);

/// A canvas that has the textures of the things in [here] only.
final class _Canvas implements StageHost {
  final Set<String> here = <String>{};
  int touches = 0;

  @override
  void touch() => touches++;

  @override
  bool ready(Iterable<StageThing> things) => things.every((StageThing thing) => here.contains(thing.key));
}

/// A stage of 400 x 300 px that shows one post.
StageController _stage() {
  final StageController stage = StageController()..resize(400, 300);
  _show(stage, <StageThing>[_post('npc')], fresh: true);
  return stage;
}

void _show(StageController stage, List<StageThing> things, {bool fresh = false}) => stage
  ..stand('npc', things)
  ..aim(stage.corners(things, yaw: 160), yaw: 160, fresh: fresh);

void main() {
  group('the view', () {
    test('should turn, move and zoom by key, go home with 0, and leave other keys alone', () {
      final StageController stage = _stage();
      final Eye home = stage.camera.eye;
      int heard = 0;
      stage.addListener(() => heard++);
      expect(stage.key('Enter'), isFalse);
      expect(heard, 0);
      for (final (String key, bool shift) in <(String, bool)>[('ArrowLeft', false), ('ArrowUp', true), ('+', false), ('-', false)]) {
        final Eye before = stage.camera.eye;
        expect(stage.key(key, shift: shift), isTrue, reason: key);
        expect(stage.camera.eye, isNot(before), reason: key);
      }
      expect(stage.touched, isTrue);
      expect(stage.key('0'), isTrue);
      expect(stage.camera.eye, sameView(home));
      expect(stage.touched, isFalse);
      expect(heard, 5);
    });

    test('should fit an untouched view to a new size and keep one that was moved', () {
      final StageController stage = _stage();
      final Eye home = stage.camera.eye;
      stage.resize(120, 300);
      expect(stage.camera.eye, isNot(home));
      stage.key('ArrowLeft');
      final Eye moved = stage.camera.eye;
      stage.resize(400, 300);
      expect(stage.camera.eye, sameView(moved));
      stage.resize(0, 300);
      expect(stage.widthPx, 400, reason: 'a box that is not laid out yet has no size');
    });

    test('should keep the subject inside the stage, beside what covers it', () {
      final StageController stage = _stage();
      final (double left, double top, double width, double height) = stage.subjectBox!;
      expect(<double>[left, top], everyElement(greaterThan(0)));
      expect(left + width, lessThan(400));
      expect(top + height, lessThan(300));
      stage.resize(400, 300, right: 200);
      final (double shiftedLeft, _, double shiftedWidth, _) = stage.subjectBox!;
      expect(shiftedLeft + shiftedWidth, lessThan(200));
    });

    test('should stay where it is for a change nobody sees, follow a larger one, and not one that was turned', () {
      final StageController stage = _stage();
      final Eye home = stage.camera.eye;
      _show(stage, <StageThing>[_post('npc', at: const Vector3(0.001, 0, 0))]);
      expect(stage.camera.eye, sameView(home));
      final List<StageThing> two = <StageThing>[_post('npc'), _post('npc/2', at: const Vector3(3, 0, 0))];
      _show(stage, two);
      final Eye wide = stage.camera.eye;
      expect(wide, isNot(home));
      stage.key('ArrowLeft');
      final Eye turned = stage.camera.eye;
      _show(stage, <StageThing>[_post('npc')]);
      expect(stage.camera.eye, sameView(turned));
      stage.reset();
      expect(stage.camera.eye, sameView(home));
    });

    test('should never go under the ground, and turn up at once when it lies on it', () {
      final StageController stage = _stage();
      for (int press = 0; press < 40; press++) {
        stage.key('ArrowDown');
        stage.key('ArrowUp', shift: true);
      }
      stage.turnBy(0, -4000);
      expect(stage.camera.eye.place.y, greaterThanOrEqualTo(0.1 - 1e-6));
      final double low = stage.rig.eye.pitch;
      stage.turnBy(0, 10);
      expect(stage.rig.eye.pitch, greaterThan(low));
    });

    test('should come close and go far, and no further', () {
      final StageController stage = _stage();
      for (int step = 0; step < 100; step++) {
        stage.zoomBy(400);
      }
      expect(stage.rig.distance, closeTo(64, 1e-6));
      for (int step = 0; step < 100; step++) {
        stage.zoomBy(-400);
      }
      expect(stage.rig.distance, closeTo(0.75, 1e-6));
    });

    test('should find what is under a place, and nothing beside it', () {
      final StageController stage = _stage();
      final ScreenPoint middle = stage.locate(const Vector3(0, 0.9, 0))!;
      expect(stage.pick(middle.x, middle.y)?.key, 'npc');
      expect(stage.pick(4, 4), isNull);
    });
  });

  group('a view from the front, the side or above', () {
    test('should show the same block as large near by as far away', () {
      final StageController stage = _stage()..side = StageSide.front;
      double wide(double z) => (stage.locate(Vector3(1, 1, z))!.x - stage.locate(Vector3(0, 1, z))!.x).abs();
      expect(wide(4), closeTo(wide(-4), 1e-6));
      expect(stage.locate(const Vector3(0, 0, 3))!.y, closeTo(stage.locate(const Vector3(0, 0, -3))!.y, 1e-6));
    });

    test('should look at the face, from the right and down on the head', () {
      final StageController stage = _stage();
      for (final (StageSide side, double yaw, double pitch) in <(StageSide, double, double)>[(StageSide.front, 180, 0), (StageSide.side, 270, 0), (StageSide.top, 180, 90)]) {
        stage.side = side;
        expect(stage.camera.eye.yaw % 360, closeTo(yaw, 1e-6), reason: side.label);
        expect(stage.camera.eye.pitch, closeTo(pitch, 1e-6), reason: side.label);
        final ScreenPoint chest = stage.locate(const Vector3(0, 1.1, 0))!;
        expect(stage.pick(chest.x, chest.y)?.key, 'npc', reason: side.label);
        expect(stage.stage.things.where((StageThing each) => each.key.startsWith('grid')), isNotEmpty, reason: side.label);
      }
    });

    test('should end when the picture is turned, and with 0', () {
      final StageController stage = _stage();
      final Eye home = stage.camera.eye;
      stage.side = StageSide.side;
      stage.zoomBy(-200);
      expect(stage.side, StageSide.side);
      stage.turnBy(10, 10);
      expect(stage.side, isNull);
      expect(stage.camera.eye.tall, isNull);
      expect(stage.camera.eye.yaw % 360, closeTo(273.2, 1e-6));
      expect(stage.stage.things.map((StageThing each) => each.key), <String>['npc']);
      stage
        ..side = StageSide.top
        ..key('0');
      expect(stage.side, isNull);
      expect(stage.camera.eye, sameView(home));
    });
  });

  group('a subject that walks', () {
    test('should stay where it is on the picture and in the view that 0 goes to', () {
      final StageController stage = _stage();
      const Vector3 head = Vector3(0, 1.6, 0), way = Vector3(0, 0, 7.25);
      final ScreenPoint before = stage.locate(head)!;
      final Eye home = stage.camera.eye;
      stage
        ..stand('npc', <StageThing>[_post('npc', at: way)])
        ..carry(way);
      expect(stage.locate(head + way)!.x, closeTo(before.x, 1e-6));
      expect(stage.locate(head + way)!.y, closeTo(before.y, 1e-6));
      stage
        ..key('ArrowLeft')
        ..reset();
      expect(stage.camera.eye.place.z, closeTo(home.place.z + 7.25, 1e-6));
      expect(stage.subjectBox!.$1, greaterThan(0));
    });
  });

  group('things on the stage', () {
    test('should replace a group and leave the others', () {
      final StageController stage = StageController()
        ..stand('npc', <StageThing>[_post('npc'), _post('npc/hat')])
        ..stand('npcs', <StageThing>[_post('npcs')])
        ..stand('npc', <StageThing>[_post('npc')]);
      expect(<String>[for (final StageThing thing in stage.stage.things) thing.key], <String>['npc', 'npcs']);
      stage.stand('npc', const <StageThing>[]);
      expect(stage.stage['npc'], isNull);
    });

    test('should keep the old things and the view until the textures of the new ones are here', () {
      final _Canvas canvas = _Canvas()..here.add('npc');
      final StageController stage = _stage()..host = canvas;
      final Eye before = stage.rig.eye;
      final Figure next = _post('npc/new', at: const Vector3(5, 0, 0));
      _show(stage, <StageThing>[next], fresh: true);
      expect(stage.waits, isTrue);
      expect(stage.stage['npc/new'], isNull);
      expect(stage.rig.eye, sameView(before));
      stage.settle();
      expect(stage.stage['npc/new'], isNull);
      canvas.here.add('npc/new');
      stage.settle();
      expect(stage.stage['npc/new'], same(next));
      expect(stage.stage['npc'], isNull);
      expect(stage.rig.eye, isNot(before));
    });

    test('should show them without a texture when somebody no longer waits', () {
      final StageController stage = _stage()..host = _Canvas();
      stage.stand('npc', <StageThing>[_post('npc/new')]);
      stage.settle(anyway: true);
      expect(stage.stage['npc/new'], isNotNull);
      expect(stage.waits, isFalse);
    });

    test('should stand on grass under the sky, on the ground of a server, or in nothing', () {
      final StageController stage = _stage();
      expect(stage.stage.sky?.dayTime, 6000);
      stage.dayTime = 18000;
      expect(stage.stage.sky?.dayTime, 18000);
      stage.bare = true;
      expect(stage.stage.sky, isNull);
      expect(stage.stage.ground, isNull);
    });

    test('should rest at the first moment while motion is reduced', () {
      final StageController stage = _stage()..calm = true;
      stage.clock.advance(1);
      expect(stage.clock.ticks, 0);
      stage.calm = false;
      stage.clock.advance(1);
      expect(stage.clock.ticks, greaterThan(0));
    });
  });

  group('StageNotes', () {
    test('should show a new note once typing paused and drop one that no longer holds at once', () async {
      final StageController stage = StageController();
      final StageNotes notes = StageNotes(stage, pause: const Duration(milliseconds: 5));
      addTearDown(notes.dispose);
      notes.frame(<String>['No model']);
      expect(stage.notes, isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(stage.notes, <String>['No model']);
      notes.frame(<String>[]);
      expect(stage.notes, isEmpty);
    });

    test('should name the item and the reason', () {
      expect(stageItemNote('diamond_swordd', 'no item definition for diamond_swordd'), contains('has no such item'));
      expect(stageTextureNote('entity/cow', runtime: false, inPack: true), 'Texture entity/cow failed to load and is drawn white. Reload to retry.');
    });
  });
}
