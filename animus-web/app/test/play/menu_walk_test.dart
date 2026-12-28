import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/play/menu_visit.dart';
import 'package:animus_editor/logic/gui/play/menu_walk.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

MenuVisit _menu([JsonMap more = const <String, Object?>{}]) => MenuVisit('town:hub', <String, Object?>{
  'offset': const <Object?>[0, 1.6, 2.5],
  'components': const <Object?>[],
  ...more,
}, find: (DocumentKind kind, String id) => null);

void _rest(MenuVisit visit) {
  for (int tick = visit.tick + 1; !visit.idle; tick++) {
    expect(tick, lessThan(1000));
    visit.passTo(tick);
  }
}

void main() {
  test('should take the player a stretch away while the menu stays', () {
    final MenuVisit visit = _menu();
    final Place before = visit.origin!;
    visit.walkAway();
    expect(visit.idle, isFalse);
    _rest(visit);
    expect(visit.walk.feet.z, closeTo(-MenuWalk.stretch, 1e-9));
    expect(visit.origin, before);
    expect(visit.open, isTrue);
  });

  test('should go along with a player it follows', () {
    final MenuVisit visit = _menu(const <String, Object?>{'followPlayer': true, 'maxDistance': 1.5})..walkAway();
    _rest(visit);
    expect(visit.open, isTrue);
    expect(visit.origin!.z, closeTo(2.5 - MenuWalk.stretch, 1e-9));
  });

  test('should put a player back who may not leave', () {
    final MenuVisit visit = _menu(const <String, Object?>{'lockPosition': true})..walkAway();
    visit.passTo(1);
    expect(visit.walk.feet, isNot(Place.zero));
    _rest(visit);
    expect(visit.walk.feet.length, lessThanOrEqualTo(.1));
  });

  test('should be there at once with the time at rest', () {
    final MenuVisit visit = _menu(const <String, Object?>{'maxDistance': 0})
      ..step()
      ..walkAway(atOnce: true);
    expect(visit.open, isFalse);
    expect(visit.events.single.kind, 'close');
    expect((_menu()..walkAway(atOnce: true)).walk.feet.z, closeTo(-MenuWalk.stretch, 1e-9));
  });

  test('should close behind the distance that the server allows', () {
    // From the menu, 2.5 blocks ahead: sqrt(3 * 3 + 2.5 * 2.5 + 1.6 * 1.6).
    final MenuVisit visit = _menu(const <String, Object?>{'maxDistance': 3})..walkAway();
    bool did = false;
    for (int tick = 1; visit.open; tick++) {
      expect(tick, lessThan(60));
      if (visit.idle) visit.walkAway();
      did = visit.passTo(tick);
    }
    expect(did, isTrue);
    expect(visit.events.last.kind, 'close');
    expect(visit.walk.feet.z, inInclusiveRange(-1.7, -1.1));
    visit.reopen();
    expect(visit.open, isTrue);
    expect(visit.walk.feet, Place.zero);
  });
}
