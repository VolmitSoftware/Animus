import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/gui_layout.dart';
import 'package:animus_editor/logic/gui/play/action_run.dart' show GuiClick;
import 'package:animus_editor/logic/gui/play/window_visit.dart';
import 'package:animus_editor/logic/npc/boss_bar.dart';
import 'package:animus_editor/logic/npc/hire_window.dart';
import 'package:animus_editor/logic/npc/shop_look.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/mc/npc/npc_picture.dart';
import 'package:animus_editor/mc/npc/spell_sparks.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/screens/preview/npc_subject.dart';
import 'package:block_stage/block_stage.dart';
import 'package:test/test.dart';

NpcSubject _npc(JsonMap more) => NpcSubject('town/guard', <String, Object?>{'type': 'minecraft:player', 'id': 'guard', 'name': 'Guard', ...more}, null);

JsonMap _module(String key, JsonMap values) => <String, Object?>{
  'modules': <String, Object?>{key: values},
};

void main() {
  group('the boss bar of an NPC', () {
    StageEvent? bar(JsonMap bar, {double health = 5}) => bossBarEvent(<String, Object?>{'name': '&aGuard', 'bossBar': bar}, health: health, maximum: 20);

    test('should be full, purple and named like it without more', () {
      expect(bar(const <String, Object?>{})!.values, <String, Object?>{'id': 'npc', 'title': '§aGuard', 'color': 'purple', 'style': 'solid', 'progress': 1.0});
    });
    test('should follow the health when asked to', () {
      expect(bar(const <String, Object?>{'progress': 'health'})!.values['progress'], .25);
      expect(bar(const <String, Object?>{'progress': .5})!.values['progress'], .5);
    });
    test('should be absent without the field', () => expect(bossBarEvent(const <String, Object?>{'name': 'Guard'}, health: 1, maximum: 1), isNull));
  });

  group('the hiring window', () {
    final JsonMap npc = <String, Object?>{
      'name': '&aGuard',
      ..._module('animus:hire', const <String, Object?>{
        'price': 1250.5,
        'items': <Object?>[
          <String, Object?>{'id': 'minecraft:golden_apple', 'count': 2},
        ],
        'durationMinutes': 90,
      }),
    };
    WindowVisit open() => WindowVisit.gui('hire', hireWindow(npc), find: (DocumentKind kind, String id) => null);

    test('should have the slots of the server', () {
      final ChestLayout window = open().chest!;
      expect(
        <int>[
          for (final ChestCell each in window.cells)
            if (each.itemId != 'minecraft:gray_stained_glass_pane') each.slot,
        ],
        <int>[4, 11, 13, 15, 20, 22, 24],
      );
      expect(window.cells[11].itemId, 'minecraft:gold_ingot');
      expect(window.cells[11].icon['lore'], <String>['&7Price per hire:', ' &#FFB3D61,250.5', ' &f2x Golden Apple']);
      expect(window.cells[13].icon['lore'], <String>['&7Each hire lasts &f1h 30m']);
    });
    test('should say so and close when somebody hires', () {
      final WindowVisit visit = open()..click(20, GuiClick.left);
      expect(visit.open, isFalse);
      expect(visit.events.first.values['text'], '&aHired &aGuard&a for 1h 30m&7, &f1h 30m &7left');
    });
  });

  group('how an NPC shows its shop', () {
    final JsonMap npc = <String, Object?>{
      'type': 'minecraft:villager',
      ..._module('animus:shop', const <String, Object?>{
        'shop': 'town:bakery',
        'style': 'native',
        'villager': <String, Object?>{'profession': 'minecraft:farmer', 'level': 3},
      }),
    };
    test('should count for its own shop only', () {
      expect(shopLookOf(npc, 'town:bakery'), (style: 'native', villager: (profession: 'minecraft:farmer', level: 3)));
      expect(shopLookOf(npc, 'town:smithy'), (style: null, villager: null));
    });
    test('should leave out the villager on another body', () {
      expect(shopLookOf(<String, Object?>{...npc, 'type': 'minecraft:player'}, 'town:bakery').villager, isNull);
    });
  });

  test('should colour what rises from the hands of an evoker by its spell', () {
    List<StageThing> sparks(String type, String spell) {
      final NpcLook look = NpcLook.fromDefinition(<String, Object?>{
        'type': type,
        'name': '',
        'evoker': <String, Object?>{'spell': spell},
      });
      return spellSparks('spell', look, motionOf(look));
    }

    expect((sparks('minecraft:evoker', 'wololo').single as ParticleSource).look.colour, 0xFFB27F33);
    expect((sparks('minecraft:evoker', 'fangs').single as ParticleSource).births(0), hasLength(2));
    expect(sparks('minecraft:evoker', 'none'), isEmpty);
  });

  test('should show the player who looks on an NPC that mirrors', () {
    final NpcSubject npc = _npc(<String, Object?>{
      'equipment': const <String, Object?>{
        'main_hand': <String, Object?>{'id': 'minecraft:stick'},
      },
      ..._module('animus:mirror', const <String, Object?>{'name': true, 'equipment': true}),
    });
    expect(npc.mirrors, (skin: true, name: true, equipment: true));
    expect(npc.look.name, isNot('Guard'));
    expect(npc.look.equipment, isEmpty);
    expect(_npc(_module('animus:mirror', const <String, Object?>{'enabled': false})).mirrors.skin, isFalse);
  });

  test('should take no skin from the name while that module is off', () {
    expect(_npc(_module('animus:skin', const <String, Object?>{'fromName': true})).skinFromName, isTrue);
    expect(_npc(_module('animus:skin', const <String, Object?>{'enabled': false, 'fromName': true})).skinFromName, isFalse);
  });
}
