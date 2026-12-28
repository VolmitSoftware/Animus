import 'dart:convert';
import 'dart:io';

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'moves.dart';

const String health = 'animus:health';

/// An NPC of the folder with everything set.
Future<TestPage> openHealth(String npc, {bool advanced = true, double width = 1440, JsonMap Function(JsonMap json)? change}) {
  final JsonMap json = asMap(jsonDecode(File('test/fixtures/health_part/npcs/town/$npc.json').readAsStringSync()));
  return TestPage.open(files: filesOf(<String, Object?>{'npcs/town/$npc.json': change?.call(json) ?? json}), at: '/npc/town%2F$npc?tab=combat', advanced: advanced, width: width);
}

JsonMap healthOf(TestPage page, String npc) => asMap(asMap(asMap(page.json(DocumentKind.npc, 'town/$npc'))['modules'])[health]);

Future<void> openGroup(TestPage page, String name) async {
  page.driver.button(RegExp('^$name')).tap();
  await page.settle();
}

Future<void> typeIn(TestPage page, String field, String text) async {
  page.driver.field(field)
    ..edit(text)
    ..press('Enter');
  await page.settle();
}

const List<String> groups = <String>['Targets', 'Ignores', 'Avoids', 'Finding targets', 'Melee', 'Ranged', 'Weapons', 'Pursuit', 'Avoidance', 'Guard', 'Squad', 'Greetings', 'Damage', 'Death and drops', 'Respawn', 'Attributes'];

void main() {
  for (final double width in <double>[1440, 390]) {
    test('every group of a full NPC is sound at ${width.round()} px', () async {
      final TestPage page = await openHealth('sentry', width: width);
      for (final String group in groups) {
        if (!page.driver.button(RegExp('^$group')).isExpanded) await openGroup(page, group);
        page.driver.mustBeSound();
      }
      await page.close();
    });
  }

  test('a drop is added, picked and counted', () async {
    final TestPage page = await openHealth('dummy', change: (JsonMap json) => <String, Object?>{
          ...json,
          'modules': <String, Object?>{
            health: <String, Object?>{'killable': true},
          },
        });
    await openGroup(page, 'Death and drops');
    await page.press('Add drop');
    await typeIn(page, 'Up to', '3');
    final JsonMap drop = asMap(asList(asMap(healthOf(page, 'dummy')['death'])['drops']).single);
    expect(drop['maxCount'], 3);
    await typeIn(page, 'Chance', '0.25');
    page.driver.text(RegExp('1 to 3, 25 %')).first.mustExist();
    await page.close();
  });

  test('components of a drop stay the text of a give command', () async {
    final TestPage page = await openHealth('dummy', change: (JsonMap json) => <String, Object?>{
          ...json,
          'modules': <String, Object?>{
            health: <String, Object?>{
              'killable': true,
              'death': <String, Object?>{
                'drops': <Object?>[
                  <String, Object?>{
                    'item': <String, Object?>{'id': 'minecraft:bone', 'count': 1, 'components': '[enchantment_glint_override=true]'},
                  },
                ],
              },
            },
          },
        });
    await openGroup(page, 'Death and drops');
    page.driver.button(RegExp('^Bone')).tap();
    await page.settle();
    expect(page.driver.field(RegExp('omponents')).value, '[enchantment_glint_override=true]');
    await typeIn(page, 'Item, components', '[unbreakable={}]');
    expect(asMap(asMap(asList(asMap(healthOf(page, 'dummy')['death'])['drops']).single)['item'])['components'], '[unbreakable={}]');
    await page.close();
  });

  test('Stay dead hides where it comes back and keeps it', () async {
    final TestPage page = await openHealth('sentry');
    final JsonMap before = asMap(healthOf(page, 'sentry')['respawn']);
    await openGroup(page, 'Respawn');
    page.driver.field('Delay').mustExist();
    page.driver.role('radiogroup', 'After death').choose('Stay dead');
    await page.settle();
    expect(asMap(healthOf(page, 'sentry')['respawn']), <String, Object?>{...before, 'afterDeath': 'permadeath'});
    page.driver.field('Delay').mustBeGone();
    await page.close();
  });

  test('attacks count until one is taken off, others only when picked', () async {
    final TestPage page = await openHealth('dummy', change: (JsonMap json) => <String, Object?>{
          ...json,
          'modules': <String, Object?>{
            health: <String, Object?>{'killable': true},
          },
        });
    await openGroup(page, 'Damage');
    expect(page.driver.field('Falls').isChecked, isFalse);
    expect(page.driver.field('Players').isChecked, isTrue);
    page.driver.field('Falls').tap();
    await page.settle();
    expect(asList(healthOf(page, 'dummy')['sources']), contains('fall'));
    page.driver.field('Falls').tap();
    await page.settle();
    expect(healthOf(page, 'dummy').containsKey('sources'), isFalse);
    await page.close();
  });

  test('Simple leaves every key alone that it does not show', () async {
    final TestPage page = await openHealth('sentry', advanced: false);
    final JsonMap before = healthOf(page, 'sentry');
    await typeIn(page, 'Max health', '64');
    expect(healthOf(page, 'sentry'), <String, Object?>{...before, 'maximumHealth': 64});
    await page.close();
  });
}
