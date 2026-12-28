import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/screens/town/town_place.dart';
import 'package:test/test.dart';

TownSpot _spot(String id, double x, double z, {double y = 64, String world = 'world', double yaw = 0}) =>
    (id: id, world: world, place: Place(x, y, z), yaw: yaw);

void main() {
  test('nobody makes no town', () {
    expect(TownPlan(const <TownSpot>[]).spots, isEmpty);
  });

  test('the world with the most characters comes first, and those without a world stand in it', () {
    final TownPlan plan = TownPlan(<TownSpot>[_spot('a', 0, 0, world: 'nether'), _spot('b', 0, 0), _spot('c', 3, 0), _spot('d', 6, 0, world: '')]);
    expect(plan.worlds, <String>['world', 'nether']);
    expect(plan.world, 'world');
    expect(plan.spots.map((TownSpot each) => each.id), <String>['b', 'c', 'd']);
  });

  test('another world can be asked for, and one that is gone falls back', () {
    final List<TownSpot> all = <TownSpot>[_spot('a', 0, 0, world: 'nether'), _spot('b', 0, 0), _spot('c', 3, 0)];
    expect(TownPlan(all, world: 'nether').spots.single.id, 'a');
    expect(TownPlan(all, world: 'moon').world, 'world');
  });

  test('the ground lies at the most common height; who is higher gets grass, who is lower comes up', () {
    final TownPlan plan = TownPlan(<TownSpot>[
      _spot('a', 0, 0),
      _spot('b', 3, 0),
      _spot('slab', 6, 0, y: 64.5),
      _spot('tower', 9, 0, y: 80),
      _spot('cellar', 12, 0, y: 40),
    ]);
    expect(plan.ground, 64);
    expect(plan.raised.map((TownSpot each) => each.id), <String>['tower']);
    expect(plan.liftOf('cellar'), 24);
    expect(plan.liftOf('tower'), 0);
    expect(plan.liftOf('slab'), 0);
  });

  test('it starts before the one in the middle of the biggest group, turned to it', () {
    final TownPlan plan = TownPlan(<TownSpot>[_spot('far', 900, 0), _spot('west', -10, 0), _spot('middle', 0, 1), _spot('east', 10, 0)]);
    expect(plan.first, 'middle');
    final TownStand start = plan.start!;
    expect(start.place.x, closeTo(0, 1e-9));
    // It faces south, so before it is further south.
    expect(start.place.z, greaterThan(3));
    expect(wrapDegrees(start.yaw).abs(), closeTo(180, 1e-9));
  });

  test('on the land of a server everybody is where he is', () {
    final TownPlan plan = TownPlan(<TownSpot>[_spot('a', 0, 0), _spot('b', 3, 0), _spot('tower', 9, 0, y: 80), _spot('cellar', 12, 0, y: 40)], plain: false);
    expect(plan.raised, isEmpty);
    expect(plan.liftOf('cellar'), 0);
    expect(plan.before('cellar')!.place.y, 40);
  });

  test('nobody stands where the player is put', () {
    final TownPlan plan = TownPlan(<TownSpot>[_spot('seller', 0, 0), _spot('buyer', 0, townBefore)]);
    final TownStand before = plan.before('seller')!;
    expect(before.place.flatDistance(const Place(0, 64, townBefore)), greaterThan(0.9));
    expect(before.place.flatDistance(const Place(0, 64, 0)), closeTo(townBefore, 1e-9));
  });
}
