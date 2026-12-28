import 'dart:convert';
import 'dart:io';

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'moves.dart';

/// The quest of the examples, with its healer and its farmer.
Future<TestPage> openQuest({String tab = 'quest', bool advanced = true, double width = 1440, JsonMap Function(JsonMap json)? change, Map<String, Object?> files = const <String, Object?>{}}) {
  final JsonMap json = asMap(jsonDecode(File('../../examples/quests/town/herbs.json').readAsStringSync()));
  return TestPage.open(
    files: filesOf(<String, Object?>{
      'npcs/town/healer.json': npcOf('Healer'),
      'npcs/town/farmer.json': npcOf('Farmer'),
      'quests/town/herbs.json': change?.call(json) ?? json,
      ...files,
    }),
    at: '/quest/town%3Aherbs?tab=$tab',
    advanced: advanced,
    width: width,
  );
}

JsonMap questOf(TestPage page) => asMap(page.json(DocumentKind.quest, 'town:herbs'));
JsonMap stageOf(TestPage page, int index) => asMap(asList(questOf(page)['stages'])[index]);
JsonMap objectiveOf(TestPage page, int stage, int index) => asMap(asList(stageOf(page, stage)['objectives'])[index]);

Future<void> typeIn(TestPage page, String field, String text) async {
  page.driver.field(field)
    ..edit(text)
    ..press('Enter');
  await page.settle();
}

Future<void> pick(TestPage page, String field, String option) async {
  page.driver.button(field).tap();
  await page.settle();
  page.driver.dialog().option(RegExp('^$option')).tap();
  await page.settle();
}

Future<void> openRow(TestPage page, Pattern name) async {
  final PageFind row = page.driver.button(name).first;
  if (!row.isExpanded) row.tap();
  await page.settle();
}

void main() {
  for (final double width in <double>[1440, 768, 390]) {
    for (final String tab in <String>['quest', 'stages', 'rewards']) {
      test('the $tab tab is sound at ${width.round()} px', () async {
        final TestPage page = await openQuest(tab: tab, width: width);
        page.driver.mustBeSound();
        await page.close();
      });
    }
  }

  test('Simple shows what most quests need', () async {
    final TestPage page = await openQuest(advanced: false);
    page.driver.field('Title').mustExist();
    page.driver.field('Turn in').mustBeGone();
    page.driver.button(RegExp('^Messages')).mustBeGone();
    page.driver.text(RegExp('advanced settings are set')).mustExist();
    await page.close();
  });

  test('givers are NPCs by their id, added and removed', () async {
    final TestPage page = await openQuest();
    await pick(page, 'Add giver', 'Farmer');
    expect(questOf(page)['givers'], <String>['healer', 'farmer']);
    await page.press('Remove Healer');
    await page.press('Remove Farmer');
    expect(questOf(page).containsKey('givers'), isFalse);
    await page.close();
  });

  test('a cooldown has its seconds, and once per player leaves nothing', () async {
    final TestPage page = await openQuest();
    await openRow(page, RegExp('^Who and how often'));
    page.driver.role('radiogroup', 'Repeat').choose('After a cooldown');
    await page.settle();
    expect(questOf(page)['repeat'], <String, Object?>{'mode': 'cooldown', 'seconds': 3600});
    await typeIn(page, 'Cooldown', '600');
    expect(asMap(questOf(page)['repeat'])['seconds'], 600);
    page.driver.role('radiogroup', 'Repeat').choose('Once per player');
    await page.settle();
    expect(questOf(page).containsKey('repeat'), isFalse);
    await page.close();
  });

  test('requirements leave with the last one', () async {
    final TestPage page = await openQuest(files: <String, Object?>{
      'quests/town/rats.json': <String, Object?>{'schemaVersion': 1, 'revision': 1, 'id': 'town:rats', 'title': 'Rats', 'stages': <Object?>[]},
    });
    await openRow(page, RegExp('^Who and how often'));
    await pick(page, 'Add quest', 'Rats');
    expect(asMap(questOf(page)['requirements'])['quests'], <String>['town:rats']);
    await typeIn(page, 'Permission', 'quests.town');
    expect(asMap(questOf(page)['requirements'])['permission'], 'quests.town');
    await typeIn(page, 'Permission', '');
    await page.press('Remove Rats');
    expect(questOf(page).containsKey('requirements'), isFalse);
    await page.close();
  });

  test('a giver that no NPC is shows as one that is missing', () async {
    final TestPage page = await openQuest(change: (JsonMap json) => <String, Object?>{...json, 'givers': <Object?>['ghost']});
    page.driver.text(RegExp('no NPC with id ghost', caseSensitive: false)).first.mustExist();
    await page.close();
  });

  test('an NPC that is missing goes by its id, and its row does not repeat the label', () async {
    final TestPage page = await openQuest(change: (JsonMap json) => <String, Object?>{...json, 'turnIn': 'ghost'});
    page.driver.button(RegExp('^Turn in, ghost')).mustExist();
    page.driver.text(RegExp('^No NPC with id ghost')).mustExist();
    await page.close();
  });

  test('the problem of an open objective stands at its field alone', () async {
    final TestPage page = await openQuest(
      tab: 'stages',
      change: (JsonMap json) => <String, Object?>{
        ...json,
        'stages': <Object?>[
          <String, Object?>{
            'objectives': <Object?>[
              <String, Object?>{'type': 'talk', 'npc': 'ghost'}
            ],
          },
        ],
      },
    );
    await openRow(page, RegExp('^Talk to ghost'));
    page.driver.text(RegExp('No NPC with id ghost', caseSensitive: false)).mustExist();
    await page.close();
  });

  test('a message that is emptied goes back to the one of the server', () async {
    final TestPage page = await openQuest();
    await openRow(page, RegExp('^Messages'));
    page.driver.field('Completed').edit('');
    await page.settle();
    page.driver.field('Offer').edit('');
    await page.settle();
    expect(questOf(page).containsKey('messages'), isFalse);
    await page.close();
  });

  test('a stage is added, reads as its first objective, and goes', () async {
    final TestPage page = await openQuest(tab: 'stages');
    await page.press('Add stage');
    expect(asList(questOf(page)['stages']), hasLength(3));
    expect(objectiveOf(page, 2, 0)['type'], 'talk');
    page.driver.button(RegExp('^Stage 3, Talk to')).mustExist();
    page.driver.button(RegExp('^Remove Stage 3, Talk to')).tap();
    await page.settle();
    expect(asList(questOf(page)['stages']), hasLength(2));
    await page.close();
  });

  test('stages change places with the keyboard', () async {
    final TestPage page = await openQuest(tab: 'stages');
    page.driver.button(RegExp('^Stage 2')).first.press('Alt+ArrowUp');
    await page.settle();
    expect(stageOf(page, 0)['description'], startsWith('Bring wheat'));
    await page.close();
  });

  test('the first stage is open, with its objective in words', () async {
    final TestPage page = await openQuest(tab: 'stages');
    expect(page.driver.button(RegExp('^Stage 1')).first.isExpanded, isTrue);
    page.driver.field('Journal text').first.mustExist();
    page.driver.button(RegExp('^Talk to the farmer')).mustExist();
    await page.close();
  });

  test('an objective of each kind can be added', () async {
    final TestPage page = await openQuest(tab: 'stages');
    for (final String kind in <String>['Bring items to an NPC', 'Kill mobs or an NPC', 'Reach a place', 'Have items in the inventory', 'Counted by a behavior', 'Counted by a behavior']) {
      await page.press('Add objective');
      page.driver.menuItem(RegExp('^$kind')).first.tap();
      await page.settle();
    }
    final List<JsonMap> made = <JsonMap>[for (final Object? each in asList(stageOf(page, 0)['objectives'])) asMap(each)];
    expect(made.map((JsonMap each) => each['type']), <String>['talk', 'bring', 'kill', 'reach', 'collect', 'custom', 'custom']);
    expect(made[1]['npc'], anyOf('farmer', 'healer'));
    expect(made.last['id'], 'custom_2');
    page.driver.mustBeSound();
    await page.close();
  });

  test('a kill objective names a mob or an NPC, never both', () async {
    final TestPage page = await openQuest(tab: 'stages');
    await openRow(page, RegExp('^Stage 2'));
    await openRow(page, RegExp('^Defeat 2 zombie'));
    page.driver.role('radiogroup', 'Target').choose('An NPC');
    await page.settle();
    expect(objectiveOf(page, 1, 1).containsKey('entity'), isFalse);
    expect(objectiveOf(page, 1, 1)['npc'], isNotNull);
    page.driver.role('radiogroup', 'Target').choose('Mob type');
    await page.settle();
    expect(objectiveOf(page, 1, 1).containsKey('npc'), isFalse);
    expect(objectiveOf(page, 1, 1)['entity'], 'minecraft:zombie');
    await page.close();
  });

  test('another type keeps what it can, and Undo brings the rest back', () async {
    final TestPage page = await openQuest(tab: 'stages');
    await openRow(page, RegExp('^Stage 2'));
    await openRow(page, RegExp('^Bring 3 wheat'));
    page.driver.role('combobox', 'Type').choose('Have items in the inventory');
    await page.settle();
    expect(objectiveOf(page, 1, 0), <String, Object?>{'type': 'collect', 'item': <String, Object?>{'id': 'minecraft:wheat'}, 'amount': 3});
    page.driver.text(RegExp('Changed to have items')).first.mustExist();
    page.driver.role('status').button('Undo').tap();
    await page.settle();
    expect(objectiveOf(page, 1, 0)['npc'], 'healer');
    await page.close();
  });

  test('rewards are given, counted and taken back', () async {
    final TestPage page = await openQuest(tab: 'rewards');
    await page.press('Add item');
    expect(asList(asMap(questOf(page)['rewards'])['items']), hasLength(2));
    await page.press('Remove Emerald');
    await typeIn(page, 'Money', '12.34567');
    expect(asMap(questOf(page)['rewards'])['money'], 12.3457);
    await typeIn(page, 'Experience', '');
    expect(asMap(questOf(page)['rewards']).containsKey('experience'), isFalse);
    await page.press('Add command');
    page.driver.field('Command').edit('/give {player} diamond 1');
    await page.settle();
    expect(asList(asMap(questOf(page)['rewards'])['commands']).single, <String, Object?>{'command': 'give {player} diamond 1'});
    page.driver.role('radiogroup', 'Run as').choose('Player');
    await page.settle();
    expect(asMap(asList(asMap(questOf(page)['rewards'])['commands']).single)['as'], 'player');
    await page.close();
  });

  test('a flag takes true, a number or text', () async {
    final TestPage page = await openQuest(tab: 'rewards');
    await openRow(page, RegExp('^helped_healer = true'));
    Object? value() => asMap(asList(asMap(questOf(page)['rewards'])['flags']).single)['value'];
    await typeIn(page, 'Value', '3');
    expect(value(), 3);
    await typeIn(page, 'Value', 'soon');
    expect(value(), 'soon');
    await typeIn(page, 'Value', '');
    expect(value(), isNull);
    await page.close();
  });

  test('a quest without rewards has no rewards in the file', () async {
    final TestPage page = await openQuest(tab: 'rewards', change: (JsonMap json) => <String, Object?>{...json, 'rewards': <String, Object?>{'money': 25}});
    await typeIn(page, 'Money', '');
    expect(questOf(page).containsKey('rewards'), isFalse);
    await page.close();
  });

  group('the preview', () {
    test('says the offer and shows the journal of a stage', () async {
      final TestPage page = await openQuest();
      page.driver.text(RegExp('Could you help me with the harvest')).mustExist();
      page.driver.button(RegExp('Stage 1/2')).mustExist();
      page.driver.role('combobox', 'Stage').choose('2 of 2');
      await page.settle();
      page.driver.button(RegExp('Defeat 2 zombie 0/2')).mustExist();
      page.driver.role('combobox', 'Stage').choose('Finished');
      await page.settle();
      page.driver.button(RegExp('^Slot 1, .*Finished')).mustExist();
      page.driver.button(RegExp('^Slot 48, Active')).tap();
      await page.settle();
      page.driver.button(RegExp('^Slot 23, .*No active quests')).mustExist();
      await page.close();
    });

    test('goes from the offer to the pay with a button for each objective', () async {
      final TestPage page = await openQuest();
      page.driver.button('Decline').tap();
      await page.settle();
      page.driver.role('list', 'Chat').text(RegExp('Perhaps another time')).mustExist();
      page.driver.button(RegExp('^Done')).mustBeGone();
      page.driver.button('Accept').tap();
      await page.settle();
      while (page.driver.button(RegExp('^Again')).count == 0) {
        page.driver.button(RegExp('^Done')).at(page.driver.widgets<Button>().where((Button each) => each.label == 'Done').toList().indexWhere((Button each) => each.onPressed != null)).tap();
        await page.settle();
      }
      page.driver.role('list', 'Chat').text(RegExp('Completed')).mustExist();
      page.driver.role('list', 'Chat').text(RegExp('^Gives')).mustExist();
      page.driver.role('combobox', 'Stage').choose('1 of 2');
      await page.settle();
      expect(page.driver.button(RegExp('^Done')).count, isPositive);
      await page.close();
    });

    test('without a giver says how it starts', () async {
      final TestPage page = await openQuest(change: (JsonMap json) => <String, Object?>{...json}..remove('givers'));
      page.driver.text(RegExp('No giver')).mustExist();
      page.driver.button('Accept').mustBeGone();
      page.driver.role('combobox', 'Stage').choose('Not on it');
      await page.settle();
      page.driver.button(RegExp('^Start')).tap();
      await page.settle();
      page.driver.role('list', 'Chat').text(RegExp('Started')).mustExist();
      await page.close();
    });

    test('is the last tab on a phone', () async {
      final TestPage page = await openQuest(width: 390);
      page.driver.tab('Preview').tap();
      await page.settle();
      page.driver.text(RegExp('Could you help me with the harvest')).mustExist();
      page.driver.mustBeSound();
      await page.close();
    });
  });
}
