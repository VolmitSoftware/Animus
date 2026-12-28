import 'dart:convert';
import 'dart:typed_data';

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'stage_page.dart';

/// The town of the golem with [change] made to its rig or its walk.
Map<String, Uint8List> _town({void Function(JsonMap rig)? rig, void Function(JsonMap walk)? walk}) {
  final Map<String, Uint8List> files = townOf('rig_editor');
  for (final (String end, void Function(JsonMap)? change) in <(String, void Function(JsonMap)?)>[('rigs/town/golem.json', rig), ('golem/walk.json', walk)]) {
    if (change == null) continue;
    final String path = files.keys.firstWhere((String each) => each.endsWith(end));
    final JsonMap json = asMap(jsonDecode(utf8.decode(files[path]!)));
    change(json);
    files[path] = utf8.encode(jsonEncode(json));
  }
  files['npcs/town/wearer.json'] = utf8.encode(jsonEncode(npcOf('town/wearer', 'Wearer', more: <String, Object?>{
    'rig': <String, Object?>{'id': 'town:golem', 'animation': 'town:golem/walk'},
  })));
  return files;
}

JsonMap _bone(JsonMap rig, int at) => asMap(asList(rig['bones'])[at]);
JsonMap _track(JsonMap walk, int at) => asMap(asList(walk['tracks'])[at]);

final Map<String, Map<String, Uint8List> Function()> _broken = <String, Map<String, Uint8List> Function()>{
  'a parent that is not there': () => _town(rig: (JsonMap rig) => _bone(rig, 1)['parent'] = 'nobody'),
  'a bone before its parent': () => _town(rig: (JsonMap rig) => rig['bones'] = asList(rig['bones']).reversed.toList()),
  'a number for an id': () => _town(rig: (JsonMap rig) => _bone(rig, 0)['id'] = 7),
  'a pivot of two numbers': () => _town(rig: (JsonMap rig) => _bone(rig, 0)['pivot'] = <num>[0, 1]),
  'a rotation of words': () => _town(rig: (JsonMap rig) => _bone(rig, 0)['rotation'] = <String>['a', 'b', 'c']),
  'no bones': () => _town(rig: (JsonMap rig) => rig['bones'] = <Object?>[]),
  'bones that are no list': () => _town(rig: (JsonMap rig) => rig['bones'] = 'none'),
  'a bone that is a word': () => _town(rig: (JsonMap rig) => asList(rig['bones'])[0] = 'root'),
  'a track without keyframes': () => _town(walk: (JsonMap walk) => _track(walk, 0)['keyframes'] = <Object?>[]),
  'a track with no list of keyframes': () => _town(walk: (JsonMap walk) => _track(walk, 0).remove('keyframes')),
  'a keyframe of one number': () => _town(walk: (JsonMap walk) => asMap(asList(_track(walk, 0)['keyframes'])[0])['value'] = <num>[1]),
  'a keyframe with a word for its tick': () => _town(walk: (JsonMap walk) => asMap(asList(_track(walk, 0)['keyframes'])[0])['tick'] = 'soon'),
  'a length of nothing': () => _town(walk: (JsonMap walk) => walk['durationTicks'] = 0),
  'a number for the bone of a track': () => _town(walk: (JsonMap walk) => _track(walk, 0)['bone'] = 7),
  'tracks that are no list': () => _town(walk: (JsonMap walk) => walk['tracks'] = 7),
};

void main() {
  for (final MapEntry<String, Map<String, Uint8List> Function()> each in _broken.entries) {
    test('The pages of a rig stand with ${each.key}', () async {
      final DrawnStages drawn = DrawnStages();
      final TestPage page = await TestPage.open(files: each.value(), at: '/rig/town:golem', advanced: true, slots: drawn.slots);
      page.driver.byId('file-name').mustExist();
      for (final String at in const <String>['/animation/town:golem%2Fwalk', '/npc/town%2Fwearer', '/rig/town:golem']) {
        await page.go(at);
        expect(page.driver.faults, isEmpty, reason: at);
        for (final String tab in const <String>['Bones', 'Bone', 'Keyframe', 'Preview', 'Problems']) {
          final PageFind found = page.driver.tab(RegExp('^$tab( |\$)'));
          if (!found.exists || found.isDisabled) continue;
          found.tap();
          await page.settle();
          expect(page.driver.faults, isEmpty, reason: '$at, $tab');
        }
      }
      await page.close();
    });
  }
}
