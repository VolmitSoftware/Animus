import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/npc/npc_health.dart';
import 'package:test/test.dart';

NpcHealth _health(JsonMap module, {JsonMap attributes = const <String, Object?>{}}) => NpcHealth(<String, Object?>{
      'attributes': attributes,
      'modules': <String, Object?>{'animus:health': module},
    });

void main() {
  test('Nobody hurts an NPC that cannot be killed', () {
    expect(NpcHealth(const <String, Object?>{}).hit(0), HitOutcome.nothing);
    expect(_health(const <String, Object?>{'killable': false}).hit(0), HitOutcome.nothing);
    expect(_health(const <String, Object?>{'killable': true, 'sources': <String>['mobs']}).hit(0), HitOutcome.nothing);
    expect(_health(const <String, Object?>{'killable': true, 'dead': true}).hit(0), HitOutcome.nothing);
  });

  test('A hand takes one point, and none right after a hit', () {
    final NpcHealth health = _health(const <String, Object?>{'killable': true, 'maximumHealth': 3, 'showHealth': true});
    expect(health.hit(0), HitOutcome.hurt);
    expect(health.words('Guard'), 'Guard 2/3');
    expect(health.hit(9), HitOutcome.nothing);
    expect(health.hit(10), HitOutcome.hurt);
    expect(health.hit(20), HitOutcome.dies);
    expect(health.words('Guard'), 'Guard 0/3');
    expect(health.hit(21), HitOutcome.hurt);
    expect(health.left, 2, reason: 'it came back whole');
  });

  test('Its most comes from the module, else from the attribute, else 20', () {
    expect(_health(const <String, Object?>{'maximumHealth': 5}, attributes: const <String, Object?>{'minecraft:max_health': 40}).most, 5);
    expect(_health(const <String, Object?>{}, attributes: const <String, Object?>{'minecraft:max_health': 40}).most, 40);
    expect(_health(const <String, Object?>{}).most, 20);
  });

  test('It comes back after its delay unless it is gone for good', () {
    expect(_health(const <String, Object?>{'killable': true}).returnsAfter, 100);
    expect(_health(const <String, Object?>{'respawn': <String, Object?>{'delayTicks': 40}}).returnsAfter, 40);
    expect(_health(const <String, Object?>{'respawn': <String, Object?>{'afterDeath': 'permadeath'}}).returnsAfter, isNull);
  });
}
