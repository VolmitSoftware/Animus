import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:animus_editor/host/slots.dart';
import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';

import '../../support/page.dart';

/// Stands for the canvas of a browser: it keeps what the page would draw.
final class DrawnStages {
  DrawnStages() {
    slots.register<StageView>(stageSlot, (StageView view) {
      _views[view.label] = view;
      return const StyledBox();
    });
  }

  final SlotRegistry<Widget> slots = SlotRegistry<Widget>();
  final Map<String, StageView> _views = <String, StageView>{};

  /// The stage with the name [label], as it was built last.
  StageView view(Pattern label) => _views.entries.lastWhere((MapEntry<String, StageView> each) => each.key.contains(label)).value;

  StageController stage(Pattern label) => view(label).controller;

  /// Gives a stage its size, which the canvas of a real page does.
  Future<void> measure(TestPage page, Pattern label, {double width = 800, double height = 500}) async {
    page.driver.run(() => stage(label).resize(width, height));
    await page.settle();
  }
}

/// Both ways the editor is used, for tests of what is there in each.
const List<(String, double, bool)> pages = <(String, double, bool)>[
  ('1440 px, Simple', 1440, false),
  ('1440 px, Advanced', 1440, true),
  ('390 px, Simple', 390, false),
  ('390 px, Advanced', 390, true),
];

/// Files of a workspace by their place in the data folder.
Map<String, Uint8List> filesOf(Map<String, Object?> json) => <String, Uint8List>{for (final MapEntry<String, Object?> each in json.entries) each.key: utf8.encode(jsonEncode(each.value))};

/// The workspace in `test/fixtures` that is called [name].
Map<String, Uint8List> townOf(String name) {
  final Directory folder = Directory('test/fixtures/$name');
  return <String, Uint8List>{
    for (final File file in folder.listSync(recursive: true).whereType<File>()) file.path.substring(folder.path.length + 1): file.readAsBytesSync(),
  };
}

/// An NPC as its file has it.
JsonMap npcOf(String id, String name, {JsonMap more = const <String, Object?>{}}) => <String, Object?>{
      'schemaVersion': 2,
      'revision': 1,
      'uuid': '18724ba3-9166-5c50-82b9-${id.hashCode.toUnsigned(48).toRadixString(16).padLeft(12, '0')}',
      'id': id,
      'group': '',
      'name': name,
      'type': 'minecraft:player',
      'spawned': false,
      'position': <String, Object?>{'world': 'world', 'x': 0.5, 'y': 64, 'z': 0.5, 'yaw': 0, 'pitch': 0},
      ...more,
    };

extension StagePage on TestPage {
  Future<void> press(String button) async {
    driver.button(button).tap();
    await settle();
  }

  /// Opens the menu of a stage and gives back what it lists.
  Future<void> openMenu(String name) async {
    driver.button(name).tap();
    await settle();
  }

  /// Takes the option [name] of the select [label].
  Future<void> choose(String label, String name) async {
    driver.field(label).choose(name);
    await settle();
  }

  Future<void> pick(String entry) async {
    driver.menuItem(entry).tap();
    await settle();
  }
}
