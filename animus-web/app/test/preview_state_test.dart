import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/offline/behavior_memory.dart';
import 'package:test/test.dart';

import 'support/preview.dart';

Object? _answer(PreviewCase entry) {
  final BehaviorMemory memory = BehaviorMemory(now: entry.number('now'));
  final String flags = BehaviorMemory.flags(entry.input['behavior']! as String);
  final List<Object?> seen = <Object?>[];
  for (final JsonMap step in asList(entry.input['steps']).map(asMap)) {
    if (step['do'] == 'later') {
      memory.now += asInt(step['millis'])!;
      continue;
    }
    final String key = BehaviorMemory.key(flags, asString(step['scope'])!, 'met', (npc: asString(step['npc'])!, player: asString(step['player'])));
    if (step['do'] == 'write') {
      final double? ends = asDouble(step['ends']);
      memory.write(key, step['value'], expires: ends == null ? null : memory.now + ends);
      continue;
    }
    final Object? value = memory.read(key);
    seen.add(<String, Object?>{'value': ?value, 'ends': ?memory.expiry(key), 'there': value != null});
  }
  return <String, Object?>{'seen': seen};
}

void main() {
  test('should keep a value for whom the plugin does and as long', () => comparePreview('state', _answer));
}
