import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/motion/body_motion.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/mc/theatre/npc_theatre.dart';
import 'package:test/test.dart';

final String _bakerSkin = 'a' * 64, _millerSkin = 'b' * 64;

final JsonMap _npc = <String, Object?>{
  'type': 'minecraft:player',
  'name': 'Baker',
  'skin': _bakerSkin,
  'position': <String, Object?>{'x': 10, 'y': 64, 'z': 10, 'yaw': 90},
  'equipment': <String, Object?>{
    'main_hand': <String, Object?>{'id': 'minecraft:bread', 'count': 1},
  },
  'attributes': <String, Object?>{'scale': 1.5},
  'poses': <String, Object?>{
    'oven': <String, Object?>{'yaw': 180, 'pitch': 20},
  },
};

NpcTheatre theatre(List<(int, String, JsonMap)> events, {TheatreWays? ways}) {
  final NpcTheatre made = NpcTheatre(_npc, npc: 'n', ways: ways);
  for (final (int tick, String kind, JsonMap values) in events) {
    made.apply(StageEvent(tick, 'n', kind, values));
  }
  return made;
}

NpcLook look(NpcTheatre theatre, double tick) => NpcLook.fromDefinition(theatre.at(tick).definition);

void main() {
  test('should leave the file alone until something happens', () {
    final NpcTheatre still = theatre(const <(int, String, JsonMap)>[]);
    expect(identical(still.at(5).definition, _npc), isTrue);
    expect(still.at(5).on(const BodyMotion()), const BodyMotion());
    expect(still.placeAt(9), const Place(10, 64, 10));
  });

  test('should change name and skin, and give them back', () {
    final NpcTheatre changed = theatre(<(int, String, JsonMap)>[
      (2, 'set-appearance', <String, Object?>{'name': 'Miller', 'reset': false}),
      (4, 'set-appearance', <String, Object?>{'skin': _millerSkin, 'reset': false}),
      (6, 'set-appearance', <String, Object?>{'reset': true}),
    ]);
    expect((look(changed, 1).name, look(changed, 1).skin), ('Baker', _bakerSkin));
    expect((look(changed, 3).name, look(changed, 3).skin), ('Miller', _bakerSkin));
    expect((look(changed, 5).name, look(changed, 5).skin), ('Miller', _millerSkin));
    expect((look(changed, 6).name, look(changed, 6).skin), ('Baker', _bakerSkin));
    expect(identical(changed.at(3).definition, changed.at(3.5).definition), isTrue, reason: 'one change is worked out once');
  });

  test('should change what it holds and how large it is', () {
    final NpcTheatre changed = theatre(const <(int, String, JsonMap)>[
      (1, 'set-equipment', <String, Object?>{'slot': 'head', 'item': 'minecraft:iron_helmet'}),
      (2, 'set-equipment', <String, Object?>{'slot': 'main_hand'}),
      (3, 'set-attribute', <String, Object?>{'attribute': 'scale', 'value': 2}),
      (4, 'set-attribute', <String, Object?>{'attribute': 'scale'}),
    ]);
    expect(look(changed, 1).equipment.keys, <NpcSlot>[NpcSlot.mainHand, NpcSlot.head]);
    expect(look(changed, 2).equipment.keys, <NpcSlot>[NpcSlot.head]);
    expect(<double>[look(changed, 2).scale, look(changed, 3).scale, look(changed, 4).scale], <double>[1.5, 2, 1.5]);
  });

  test('should show gestures for as long as the client does, and poses until the next', () {
    final NpcTheatre acts = theatre(const <(int, String, JsonMap)>[
      (0, 'animate', <String, Object?>{'animation': 'swing_offhand'}),
      (10, 'animate', <String, Object?>{'animation': 'hurt'}),
      (20, 'animate', <String, Object?>{'animation': 'sit'}),
      (30, 'animate', <String, Object?>{'animation': 'use_item'}),
      (40, 'animate', <String, Object?>{'animation': 'stop_using_item'}),
      (50, 'animate', <String, Object?>{'animation': 'stand'}),
    ]);
    BodyMotion at(double tick) => acts.at(tick).on(const BodyMotion());
    expect(at(3).swing, const ArmSwing(.5, hand: SwingHand.off));
    expect(at(6).swing, isNull);
    expect(at(12).hurt, 8);
    expect(at(20).hurt, 0);
    expect(look(acts, 25).pose, NpcPose.sitting);
    expect(at(33).using, const ItemUse(3));
    expect(at(40).using, isNull);
    expect(look(acts, 50).pose, NpcPose.standing);
  });

  test('should say a sentence over its head for its time, the new one in place of the old', () {
    final NpcTheatre says = theatre(const <(int, String, JsonMap)>[
      (0, 'say', <String, Object?>{'text': 'Only in the chat'}),
      (5, 'say', <String, Object?>{'text': 'Welcome', 'bubbleTicks': 40}),
      (15, 'say', <String, Object?>{'text': 'Come in', 'bubbleTicks': 10}),
    ]);
    expect(
      <String?>[
        for (final double tick in const <double>[0, 5, 14.9, 15, 24.9, 25]) says.at(tick).speech,
      ],
      <String?>[null, 'Welcome', 'Welcome', 'Come in', 'Come in', null],
    );
  });

  test('should keep the acts of another NPC out', () {
    final NpcTheatre own = NpcTheatre(_npc, npc: 'n')..apply(const StageEvent(0, 'other', 'animate', <String, Object?>{'animation': 'sit'}));
    expect(identical(own.at(5).definition, _npc), isTrue);
  });

  test('should walk straight to a place, stop where it is told to, and be somewhere else after a teleport', () {
    final NpcTheatre walks = theatre(const <(int, String, JsonMap)>[
      (
        10,
        'navigate',
        <String, Object?>{
          'at': <double>[20, 64, 10],
          'speed': 2,
        },
      ),
      (30, 'stop-navigation', <String, Object?>{}),
      (
        40,
        'teleport',
        <String, Object?>{
          'target': 'npc',
          'at': <double>[0, 70, 0],
        },
      ),
    ]);
    expect(walks.placeAt(10), const Place(10, 64, 10));
    expect(walks.placeAt(20).x, closeTo(11, 1e-9), reason: 'two blocks a second');
    expect(walks.placeAt(35).x, closeTo(12, 1e-9));
    expect(walks.placeAt(40), const Place(0, 70, 0));
  });

  test('should follow the way of a file from where it stands', () {
    final NpcTheatre walks = theatre(const <(int, String, JsonMap)>[
      (0, 'navigate', <String, Object?>{'route': 'round'}),
      (8, 'play-recording', <String, Object?>{'recording': 'gone'}),
    ], ways: (StageEvent event, Place from) => event.values['route'] == 'round' ? TheatreWay((double since) => from + Place(since, 0, 0)) : null);
    expect(walks.placeAt(4), const Place(14, 64, 10));
    expect(walks.placeAt(20), const Place(18, 64, 10), reason: 'a recording that is not here leaves it where it is');
  });

  test('should tell where it is turned to in a tick', () {
    final NpcTheatre turns = theatre(const <(int, String, JsonMap)>[
      (1, 'look', <String, Object?>{'player': 'p'}),
      (2, 'pose', <String, Object?>{'pose': 'oven'}),
      (
        3,
        'look',
        <String, Object?>{
          'at': <double>[10, 64, 20],
        },
      ),
      (4, 'pose', <String, Object?>{'pose': 'nobody'}),
    ]);
    expect(turns.turnsAt(0), isEmpty);
    expect(turns.turnsAt(1).single.player, isTrue);
    expect(turns.turnsAt(2).single.facing, (yaw: 180.0, pitch: 20.0));
    expect(turns.turnsAt(3).single.at, const Place(10, 64, 20));
    expect(turns.turnsAt(4), isEmpty);
  });

  test('should change whom it looks at by itself', () {
    final NpcTheatre looks = theatre(const <(int, String, JsonMap)>[
      (1, 'look-close', <String, Object?>{'enabled': true, 'range': 6}),
      (9, 'look-close', <String, Object?>{'enabled': false}),
    ]);
    JsonMap module(double tick) => asMap(asMap(looks.at(tick).definition['modules'])['animus:look-close']);
    expect(module(0), isEmpty);
    expect(module(1)['range'], 6);
    expect(module(9)['enabled'], isFalse);
  });

  test('should hand the animations of a rig on as orders', () {
    final NpcTheatre rig = theatre(const <(int, String, JsonMap)>[
      (3, 'play-animation', <String, Object?>{'animation': 'wave', 'speed': 2, 'layer': 1}),
      (9, 'stop-animation', <String, Object?>{'fadeTicks': 5}),
    ]);
    expect(<int>[for (final ({int tick, Object give}) order in rig.orders) order.tick], <int>[3, 9]);
  });
}
