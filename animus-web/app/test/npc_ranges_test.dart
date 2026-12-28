import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/npc/npc_ranges.dart';
import 'package:test/test.dart';

JsonMap _npc(JsonMap modules, [JsonMap more = const <String, Object?>{}]) => <String, Object?>{'type': 'minecraft:player', 'modules': modules, ...more};

void main() {
  Map<String, double> ranges(JsonMap npc) => <String, double>{for (final NpcRange each in npcRanges(npc)) each.label: each.blocks};

  test('should have none for an NPC that has no use for a distance', () => expect(npcRanges(const <String, Object?>{'type': 'minecraft:player'}), isEmpty));

  test('should take what the file says, and else what the server does', () {
    expect(
      ranges(
        _npc(
          <String, Object?>{
            'animus:look-close': <String, Object?>{'enabled': true},
            'animus:mount': <String, Object?>{'enabled': true, 'entity': 'minecraft:camel', 'range': 12},
            'animus:navigation': <String, Object?>{
              'pause': <String, Object?>{'playerRange': 3},
            },
          },
          <String, Object?>{
            'bossBar': const <String, Object?>{},
            'viewers': <String, Object?>{'range': 20},
            'hologram': <String, Object?>{'viewRange': 40},
          },
        ),
      ),
      <String, double>{'Look range': 10, 'Pause range': 3, 'Mount range': 12, 'Viewer range': 20, 'Text range': 40, 'Boss bar range': 64},
    );
  });

  test('should leave out what is off', () {
    expect(
      ranges(
        _npc(
          <String, Object?>{
            'animus:look-close': <String, Object?>{'enabled': false, 'range': 5},
            'animus:mount': <String, Object?>{'enabled': true, 'vehicle': 'horse'},
            'animus:navigation': <String, Object?>{
              'pause': <String, Object?>{'playerRange': 0},
            },
          },
          <String, Object?>{'viewers': const <String, Object?>{}},
        ),
      ),
      isEmpty,
    );
  });

  test('should round a dragged one to half a block within its bounds', () {
    final NpcRange look = npcRanges(_npc(<String, Object?>{'animus:look-close': const <String, Object?>{}})).single;
    expect(look.settled(7.3), 7.5);
    expect(look.settled(0.2), 1);
    expect(look.settled(400), 64);
  });
}
