import '../../logic/gui/gui_json.dart' show asMap;
import '../../logic/rig_edit.dart';

/// Arguments the form of an event leaves out while they are not set: an
/// animation has no player who set it off, so the server refuses them or has
/// no use for them.
const Set<String> playerArguments = <String>{'audience', 'at', 'atPlayer', 'player'};

/// What a new event starts with, so that it is valid as soon as it is there.
JsonMap starterArguments(String capability) => capability == 'animus:spawn-particle'
    ? <String, Object?>{'particle': 'minecraft:flame', 'count': 4}
    : <String, Object?>{'sound': 'minecraft:entity.iron_golem.step'};

String capabilityLabel(String capability) => capability == 'animus:spawn-particle' ? 'Particle' : 'Sound';

/// "Sound entity.iron_golem.step", for its mark on the timeline.
String eventSummary(JsonMap event) {
  final String capability = '${event['capability']}';
  final Object? what = asMap(event['arguments'])[requiredArgument(capability)];
  return '${capabilityLabel(capability)} ${what == null || what == '' ? 'not set' : '$what'.replaceFirst('minecraft:', '')}';
}
