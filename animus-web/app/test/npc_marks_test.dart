import 'package:animus_editor/logic/quest/quest_marks.dart';
import 'package:animus_editor/mc/npc/npc_marks.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

final class _Stone implements BlockVolume {
  const _Stone(this.more);

  final List<(int, int, int)> more;

  static const StageBlock _stone = StageBlock.solid(<BlockQuad>[]);

  @override
  StageBlock? blockAt(int x, int y, int z) => y < 0 || more.contains((x, y, z)) ? _stone : null;
}

/// Stone below zero, with [more] of it.
Ground _ground([List<(int, int, int)> more = const <(int, int, int)>[]]) => Ground(blocks: _Stone(more), box: const BlockBox(-4, -2, -4, 4, 4, 4));

void main() {
  group('The player beside', () {
    test('Stands to the right of whoever looks at the figure, turned to it', () {
      final BesideSpot spot = besideSpot(Vector3.zero, yaw: 0, width: 0.6)!;
      expect(spot.feet.x, closeTo(1.2, 1e-9));
      expect(spot.feet.z, closeTo(0, 1e-9));
      expect(spot.yaw % 360, closeTo(90, 1e-9));
    });

    test('Keeps clear of a wide body', () {
      expect(besideSpot(Vector3.zero, yaw: 0, width: 5)!.feet.x, closeTo(3.1, 1e-9));
    });

    test('Takes the other side when somebody stands there', () {
      final BesideSpot spot = besideSpot(Vector3.zero, yaw: 0, width: 0.6, others: const <Vector3>[Vector3(1.4, 0, 0.2)])!;
      expect(spot.feet.x, closeTo(-1.2, 1e-9));
      expect(spot.yaw % 360, closeTo(270, 1e-9));
    });

    test('Stands on the land, and not inside of a block', () {
      const Vector3 feet = Vector3(0.5, 0, 0.5);
      expect((besideSpot(feet, yaw: 0, width: 0.6, land: _ground())!.feet - const Vector3(1.7, 0, 0.5)).length, lessThan(1e-9));
      final BesideSpot up = besideSpot(feet, yaw: 0, width: 0.6, land: _ground(<(int, int, int)>[(1, 0, 0), (1, 0, 1)]))!;
      expect((up.feet - const Vector3(1.7, 1, 0.5)).length, lessThan(1e-9), reason: 'a step up');
      final BesideSpot left = besideSpot(feet, yaw: 0, width: 0.6, land: _ground(<(int, int, int)>[for (int y = 0; y < 4; y++) (1, y, 0)]))!;
      expect(left.feet.x, closeTo(-0.7, 1e-9), reason: 'a wall to the right');
    });
  });

  group('Its feet', () {
    test('Have no mark on the ground', () {
      expect(footCross('cross', const Vector3(0.5, 0.04, 0.5), _ground()), isEmpty);
    });

    test('Have a cross above and below it', () {
      expect(footCross('cross', const Vector3(0.5, 0.5, 0.5), _ground()), hasLength(1));
      expect(footCross('cross', const Vector3(0.5, -0.3, 0.5), _ground()), hasLength(1));
    });
  });

  test('The hit box is as wide and high as the body, with the reach around it', () {
    final List<StageThing> lines = hitBoxLines('hit', const Vector3(1, 2, 3), width: 0.6, height: 1.8, colour: 0xFF123456);
    final StageLines box = lines.first as StageLines, reach = lines.last as StageLines;
    expect(Bounds3.around(_ends(box)), const Bounds3(Vector3(0.7, 2, 2.7), Vector3(1.3, 3.8, 3.3)).nearly);
    for (final Vector3 each in _ends(reach)) {
      expect((each - const Vector3(1, 2.02, 3)).length, closeTo(4.5, 1e-4));
    }
  });

  test('The mark of a quest floats 0.75 over the body, 1.6 times as big as a name', () {
    final WorldText mark = questMarkText('mark', QuestMark.offer, Vector3.zero, 1.8);
    expect(mark.place.y, closeTo(2.55, 1e-9));
    expect(mark.transform!.axisX.length, closeTo(1.6, 1e-9));
    expect(mark.plate, 0);
    expect(mark.rows.single.single.text, '!');
  });

  test('The arc of the facing has its middle where it looks', () {
    final StageLines arc = facingArc('facing', Vector3.zero, yaw: 90, width: 0.6, colour: 0xFF000000);
    final Vector3 tip = facingTip(Vector3.zero, yaw: 90, width: 0.6);
    expect(tip.x, lessThan(-0.6));
    expect(tip.z, closeTo(0, 1e-9));
    expect(_ends(arc).map((Vector3 each) => (each - tip).length).reduce((double a, double b) => a < b ? a : b), lessThan(0.05));
  });

  group('The facing under a pointer', () {
    const Eye eye = Eye(Vector3(0, 3, 6), yaw: 180, pitch: 20);

    test('Is the way to that place on the ground', () {
      for (final Vector3 at in const <Vector3>[Vector3(-2, 0, 0), Vector3(1, 0, -1), Vector3(0, 0, 2)]) {
        final Ray3 ray = Ray3(eye.place, at - eye.place);
        expect(facingTo(Vector3.zero, ray), closeTo(switch (at.x) { -2 => 90, 1 => -135, _ => 0 }, 1e-6));
      }
    });

    test('Is the way to the horizon above it', () {
      expect(facingTo(Vector3.zero, Ray3(eye.place, const Vector3(0, 0.3, -1))).abs(), closeTo(180, 0.1));
    });
  });
}

Iterable<Vector3> _ends(StageLines lines) sync* {
  for (int i = 0; i < lines.ends.length; i += 3) {
    yield Vector3(lines.ends[i], lines.ends[i + 1], lines.ends[i + 2]);
  }
}

extension on Bounds3 {
  Matcher get nearly => predicate((Object? other) => other is Bounds3 && (other.min - min).length < 1e-5 && (other.max - max).length < 1e-5, 'about $min to $max');
}
