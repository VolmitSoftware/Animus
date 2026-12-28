import 'dart:convert';
import 'dart:typed_data';

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';

import '../../support/page.dart';

/// Files of a workspace by their place in the data folder.
Map<String, Uint8List> filesOf(Map<String, Object?> json) => <String, Uint8List>{for (final MapEntry<String, Object?> each in json.entries) each.key: utf8.encode(jsonEncode(each.value))};

/// An NPC in the overworld with [modules].
JsonMap npcOf(String name, {double x = 10.5, double y = 64, double z = 20.5, JsonMap modules = const <String, Object?>{}, JsonMap more = const <String, Object?>{}}) => <String, Object?>{
      'schemaVersion': 2,
      'revision': 1,
      'uuid': '00000000-0000-4000-8000-${name.codeUnits.fold(1, (int sum, int each) => sum * 31 % 999983 + each).toString().padLeft(12, '0')}',
      'id': name.toLowerCase(),
      'group': 'town',
      'name': name,
      'type': 'minecraft:player',
      'spawned': true,
      'position': <String, Object?>{'world': 'world', 'x': x, 'y': y, 'z': z, 'yaw': 0, 'pitch': 0},
      if (modules.isNotEmpty) 'modules': modules,
      ...more,
    };

JsonMap pointAt(num x, num y, num z) => <String, Object?>{'x': x, 'y': y, 'z': z};

/// Points in a row, ten blocks apart.
JsonMap routeOf(int points, {JsonMap more = const <String, Object?>{}}) => <String, Object?>{
      'schemaVersion': 1,
      'revision': 1,
      'id': 'market',
      'points': <Object?>[
        for (int index = 0; index < points; index++) pointAt(index * 10, 64, 0),
      ],
      ...more,
    };

extension MovesPage on TestPage {
  /// Gives a map its place on the page: its middle is the middle of [area].
  Future<void> placeMap(String id, {double width = 600, double height = 300}) async {
    driver.place(id, BoxArea(0, 0, width, height));
    await settle();
  }

  Future<void> press(String button) async {
    driver.button(button).tap();
    await settle();
  }
}

/// Four seconds that walk a loop, with a sword in the hand after one.
JsonMap recordingOf(String id, {JsonMap more = const <String, Object?>{}}) => <String, Object?>{
      'schemaVersion': 1,
      'revision': 1,
      'id': id,
      'recordedBy': '8667ba71-b85a-4004-af54-457a9734eed7',
      'world': 'world',
      'origin': <String, Object?>{'x': 100.5, 'y': 64, 'z': -20.5, 'yaw': 90, 'pitch': 0},
      'sampleTicks': 2,
      'durationTicks': 80,
      'frames': <Object?>[
        <num>[0, 0, 0, 0, 90, 0, 1],
        <num>[20, 1.5, 0, 0.25, 92.5, -3, 5],
        <num>[40, 3.2, 0, 0.1, 179.5, -3, 5],
        <num>[60, 3.2, 0.42, 0.1, -175.5, 10, 33],
        <num>[80, 0, 0, 0, 90, 0, 1],
      ],
      'events': <Object?>[
        <String, Object?>{
          'tick': 20,
          'type': 'equipment',
          'slot': 'main_hand',
          'item': <String, Object?>{'id': 'minecraft:iron_sword'}
        },
        <String, Object?>{'tick': 40, 'type': 'swing'},
      ],
      ...more,
    };
