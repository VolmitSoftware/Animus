import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/mc/npc/npc_seat.dart';
import 'package:block_stage/block_stage.dart' show Vector3;
import 'package:test/test.dart';

NpcLook _look(String type, {double scale = 1, bool baby = false, Map<String, Object?> more = const <String, Object?>{}}) => NpcLook.fromDefinition(<String, Object?>{
      'type': type,
      'name': 'Body',
      'baby': baby,
      'attributes': <String, Object?>{'minecraft:scale': scale},
      ...more,
    });

void main() {
  test('A camel carries its rider 2.375 blocks up, a big one higher', () {
    expect(seatOn(_look('minecraft:camel'), const Vector3(1, 2, 3), 0), const Vector3(1, 4.375, 3));
    expect(seatOn(_look('minecraft:camel', scale: 2), Vector3.zero, 90)!.y, closeTo(4.75, 1e-9));
  });

  test('A young one is lower', () {
    expect(seatOn(_look('minecraft:camel', baby: true), Vector3.zero, 0)!.y, closeTo(1.425, 1e-9));
  });

  test('Nothing rides a body that has none', () {
    expect(seatOn(_look('minecraft:no_such_body'), Vector3.zero, 0), isNull);
    expect(seatOn(_look('minecraft:item_display'), Vector3.zero, 0), isNull);
  });
}
