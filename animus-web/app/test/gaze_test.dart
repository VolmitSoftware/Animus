import 'package:animus_editor/logic/motion/look_close.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/npc/gaze.dart';
import 'package:test/test.dart';

const Place _eye = Place(0, 1.44, 0);

/// Somebody [yaw] degrees around the NPC, 4 blocks away.
Place _around(double yaw) => _eye + lookAlong(yaw, 0) * 4;

void main() {
  Turned after(Gaze gaze, double ticks, {LookClose? look = const LookClose(), Place? viewer, Iterable<Place> others = const <Place>[], bool mob = false}) =>
      gaze.at(ticks, home: (yaw: 0, pitch: 0), look: look, mob: mob, eye: _eye, viewer: viewer, others: others);

  test('should stand as its file has it without the module', () {
    final Turned turned = Gaze().at(200, home: (yaw: 30, pitch: 12), look: null, mob: false, eye: _eye, viewer: _around(90));
    expect(turned, (body: 30.0, head: 30.0, pitch: 12.0));
  });

  test('should turn only the head to somebody up to 50 degrees aside, and the body after it beyond that', () {
    final Turned near = after(Gaze(), 40, viewer: _around(40));
    expect(near.head, closeTo(40, 0.01));
    expect(near.body, closeTo(0, 0.01));
    final Turned far = after(Gaze(), 100, viewer: _around(120));
    expect(far.head, closeTo(120, 0.01));
    expect(far.body, closeTo(70, 0.01));
  });

  test('should look again every 5 ticks and take 3 more to be there', () {
    final Gaze gaze = Gaze();
    expect(after(gaze, 4.9, viewer: _around(30)).head, 0);
    final double begun = after(gaze, 6, viewer: _around(30)).head;
    expect(begun, inExclusiveRange(1, 29));
    expect(after(gaze, 8, viewer: _around(30)).head, closeTo(30, 0.01));
  });

  test('should leave the body where it is with headOnly', () {
    final Turned turned = after(Gaze(), 100, look: const LookClose(headOnly: true), viewer: _around(120));
    expect(turned.head, closeTo(120, 0.01));
    expect(turned.body, closeTo(0, 0.01));
  });

  test('should turn no faster than its rate', () {
    const LookClose slow = LookClose(turnRate: (yaw: 1, pitch: 1));
    expect(after(Gaze(), 13, look: slow, viewer: _around(90)).head, closeTo(10, 0.01));
  });

  test('should keep its last look when nobody is in range', () {
    final Gaze gaze = Gaze();
    after(gaze, 40, viewer: _around(40));
    expect(after(gaze, 80, viewer: _eye + lookAlong(200, 0) * 11).head, closeTo(40, 0.01));
  });

  test('should look at another NPC when it may and nobody else is near', () {
    const LookClose npcs = LookClose(npcs: true);
    expect(after(Gaze(), 40, look: npcs, others: <Place>[_around(-45) * 2, _around(20)]).head, closeTo(20, 0.01));
    expect(after(Gaze(), 40, others: <Place>[_around(20)]).head, 0);
  });

  test('should look around by itself, each time after the delay', () {
    const LookClose idle = LookClose(randomLook: RandomLook(delayTicks: 20, yaw: (10, 40)));
    final Gaze gaze = Gaze();
    final double first = after(gaze, 12, look: idle).head;
    expect(first, inInclusiveRange(10, 40));
    expect(after(gaze, 20, look: idle).head, first);
    expect(after(gaze, 40, look: idle).head, isNot(closeTo(first, 0.01)));
  });

  test('should hold the head within its limit', () {
    final Turned turned = Gaze().at(60, home: (yaw: 0, pitch: 0), look: const LookClose(headOnly: true), mob: false, eye: _eye, viewer: _around(170), most: 50);
    expect(turned.head, closeTo(50, 0.01));
  });

  test('should begin anew when its file turns it, and when the time goes back', () {
    final Gaze gaze = Gaze();
    after(gaze, 40, viewer: _around(40));
    expect(gaze.at(41, home: (yaw: 90, pitch: 0), look: const LookClose(), mob: false, eye: _eye).head, 90);
    after(gaze, 80, viewer: _around(40));
    expect(after(gaze, 2, viewer: _around(40)).head, 0);
  });
}
