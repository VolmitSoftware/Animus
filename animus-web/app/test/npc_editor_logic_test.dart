import 'dart:convert';

import 'package:animus_editor/logic/data_folder.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/npc/npc_appearance.dart';
import 'package:animus_editor/logic/npc/npc_catalog.dart';
import 'package:animus_editor/logic/npc/pack_model.dart';
import 'package:animus_editor/logic/npc/route_model.dart';
import 'package:animus_editor/logic/shared_schemas.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

AnimusDocument _document(DocumentKind kind, String id, String path, Object? json) =>
    validateSource(DocumentLocation(kind, id), path, jsonEncode(json), SharedSchemas.embedded);

Map<String, Object?> _npc(String id, {String? skin}) => <String, Object?>{
  'schemaVersion': 2,
  'revision': 1,
  'uuid': 'fe531426-31bc-5660-9207-b3d3078c2305',
  'id': id,
  'group': 'town',
  'name': id,
  'type': 'minecraft:player',
  'spawned': true,
  'position': <String, Object?>{'world': 'world', 'x': 0, 'y': 64, 'z': 0, 'yaw': 0, 'pitch': 0},
  'skin': ?skin,
};

void main() {
  group('humanizeKey', () {
    test('should split camel case and underscores into a sentence', () {
      expect(humanizeKey('waitTicks'), 'Wait ticks');
      expect(humanizeKey('main_hand'), 'Main hand');
      expect(humanizeKey('lineOfSight'), 'Line of sight');
      expect(humanizeKey('wander.radius'), 'Wander radius');
    });

    test('should keep acronyms and namespaced keys readable', () {
      expect(humanizeKey('uuid'), 'UUID');
      expect(humanizeKey('id'), 'Id');
      expect(humanizeKey('npcs'), 'NPCs');
      expect(humanizeKey('animus:combat'), 'animus:combat');
      expect(humanizeKey('x'), 'x');
    });
  });

  group('route keyboard edits', () {
    final Map<String, Object?> route = <String, Object?>{
      'points': <Object?>[
        <String, Object?>{'x': 0, 'y': 64, 'z': 0, 'waitTicks': 10},
      ],
    };

    test('should nudge a point on x and z and keep its other fields', () {
      final JsonMap moved = nudgeRouteNode(route, 'points', 0, 0.25, -1);
      expect(asList(moved['points']).single, <String, Object?>{'x': 0.25, 'y': 64, 'z': -1, 'waitTicks': 10});
    });

    test('should leave the route alone for an index outside the list', () {
      expect(nudgeRouteNode(route, 'points', 3, 1, 1), same(route));
    });
  });

  group('workspace lookups', () {
    test('should offer only behaviors an NPC can run', () {
      final List<AnimusDocument> documents = <AnimusDocument>[
        _document(DocumentKind.behavior, 'town:greet', 'behaviors/town/greet.json', <String, Object?>{'id': 'town:greet'}),
        _document(DocumentKind.behavior, 'town:clock', 'behaviors/town/clock.json', <String, Object?>{'id': 'town:clock', 'server': true}),
      ];
      expect(npcBehaviorIds(documents), <String>['town:greet']);
    });
  });

  group('appearance', () {
    test('should offer players every pose, other living bodies standing and sitting, the rest standing', () {
      expect(npcPoses, <String>['standing', 'sneaking', 'sleeping', 'swimming', 'sitting', 'crawling', 'bellyflop', 'spinning']);
      expect(posesFor('minecraft:player'), npcPoses);
      expect(posesFor('minecraft:villager'), <String>['standing', 'sitting']);
      expect(posesFor('minecraft:mannequin'), <String>['standing', 'sitting']);
      expect(posesFor('minecraft:ender_dragon'), <String>['standing']);
      expect(posesFor('minecraft:item_display'), <String>['standing']);
      expect(posesFor('mymod:drake'), <String>['standing']);
    });

    test('should name the fields a horse cannot show after a player becomes one', () {
      final JsonMap converted = <String, Object?>{
        ..._npc('steed', skin: 'a' * 64),
        'type': 'minecraft:horse',
        'pose': 'sleeping',
        'armorStand': <String, Object?>{'small': true},
        'llama': <String, Object?>{'chest': true},
        'horse': <String, Object?>{'color': 'black'},
        'equipment': <String, Object?>{
          'main_hand': <String, Object?>{'id': 'minecraft:iron_sword'},
          'saddle': <String, Object?>{'id': 'minecraft:saddle'},
        },
      };
      expect(<String>[for (final MisplacedField field in misplacedBodyFields(converted, 'minecraft:horse')) field.field], <String>['skin', 'pose', 'armorStand', 'llama']);
      expect(<String>[for (final MisplacedField field in misplacedBodyFields(converted, 'minecraft:horse')) field.reason], <String>[
        'Skins show only on player bodies.',
        'The sleeping pose shows only on player bodies.',
        'Only for armor stand bodies.',
        'Only for llama bodies.',
      ]);
      expect(misplacedBodyFields(_npc('hero', skin: 'a' * 64), 'minecraft:player'), isEmpty);
      expect(misplacedBodyFields(<String, Object?>{'pose': 'standing'}, 'minecraft:frog'), isEmpty);
      expect(misplacedBodyFields(<String, Object?>{'pose': 'sitting'}, 'minecraft:horse'), isEmpty, reason: 'a horse sits');
      expect(<String>[for (final MisplacedField field in misplacedBodyFields(<String, Object?>{'pose': 'sitting'}, 'minecraft:item_display')) field.reason],
          <String>['The sitting pose shows only on living bodies other than the ender dragon.']);
    });

    test('should offer each body only the traits it shows', () {
      expect(traitsFor('minecraft:player'), <String>['glowing', 'teamColor', 'usingItem', 'listed', 'gravity']);
      expect(traitsFor('minecraft:armor_stand'), <String>['glowing', 'teamColor', 'gravity']);
      expect(traitsFor('minecraft:turtle'), <String>['glowing', 'teamColor', 'baby', 'gravity']);
      expect(traitsFor('minecraft:ender_dragon'), <String>['glowing', 'teamColor', 'gravity']);
    });

    test('should check body settings against the shared schema', () {
      List<String> problems(Map<String, Object?> extra) => <String>[
            for (final Diagnostic problem in _document(DocumentKind.npc, 'steed', 'npcs/town/steed.json', <String, Object?>{..._npc('steed'), ...extra}).diagnostics)
              if (problem.severity == DiagnosticSeverity.error) problem.path,
          ];
      expect(problems(<String, Object?>{'type': 'minecraft:horse', 'horse': <String, Object?>{'color': 'chestnut', 'markings': 'white'}}), isEmpty);
      expect(problems(<String, Object?>{'type': 'minecraft:horse', 'skin': 'a' * 64}), isNotEmpty);
      expect(problems(<String, Object?>{'horse': <String, Object?>{'color': 'chestnut'}}), isNotEmpty);
      expect(problems(<String, Object?>{'type': 'minecraft:llama', 'llama': <String, Object?>{'variant': 'pink'}}), isNotEmpty);
      expect(problems(<String, Object?>{'type': 'minecraft:frog', 'frog': <String, Object?>{'variant': 'cold'}}), isEmpty);
    });

    test('should read and write hologram line text in either form', () {
      final List<Object?> lines = <Object?>[
        'Hi',
        <String, Object?>{'text': 'There', 'marginTop': 0.2},
      ];
      expect(<String>[for (final Object? line in lines) hologramLineText(line)], <String>['Hi', 'There']);
      expect(setHologramLineText(lines, 1, 'Friend')[1], <String, Object?>{'text': 'Friend', 'marginTop': 0.2});
      expect(setHologramLineText(lines, 0, 'Hello')[0], 'Hello');
    });

    test('should read and write armor stand angles', () {
      final JsonMap stand = <String, Object?>{
        'head': <Object?>[10, 0, 0],
      };
      expect(partAngles(stand, 'head'), <double>[10, 0, 0]);
      expect(partAngles(stand, 'leftArm'), isNull);
    });

    test('should check owner UUIDs as the server does', () {
      expect(validOwner('0f6a3b8e-6a55-4b1e-9d8a-1f2e3d4c5b6a'), isTrue);
      expect(validOwner('0F6A3B8E-6A55-4B1E-9D8A-1F2E3D4C5B6A'), isFalse);
      expect(validOwner('steve'), isFalse);
    });
  });

  group('pack modules', () {
    test('should refuse the animus module name and malformed names', () {
      expect(packModuleNameProblem('animus', const <String>[]), isNotNull);
      expect(packModuleNameProblem('Economy', const <String>[]), isNotNull);
      expect(packModuleNameProblem('economy', const <String>['economy']), isNotNull);
      expect(packModuleNameProblem('economy', const <String>[]), isNull);
    });
  });
}
