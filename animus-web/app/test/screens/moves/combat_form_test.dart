import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/screens/npc/combat/item_map_row.dart' show commonWeapons;
import 'package:test/test.dart';

import '../../support/page.dart';
import 'moves.dart';

const String combat = 'animus:combat', health = 'animus:health';

Future<TestPage> openCombat({JsonMap modules = const <String, Object?>{}, JsonMap more = const <String, Object?>{}, JsonMap files = const <String, Object?>{}, bool advanced = false, double width = 1440}) => TestPage.open(
      files: filesOf(<String, Object?>{'npcs/town/guard.json': npcOf('Guard', modules: modules, more: more), ...files}),
      at: '/npc/town%2Fguard?tab=combat',
      advanced: advanced,
      width: width,
    );

JsonMap npc(TestPage page) => asMap(page.json(DocumentKind.npc, 'town/guard'));
JsonMap modulesOf(TestPage page) => asMap(npc(page)['modules']);
JsonMap fights(TestPage page) => asMap(modulesOf(page)[combat]);

Future<void> turn(TestPage page, String name) async {
  page.driver.flip(name);
  await page.settle();
}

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

const JsonMap fighter = <String, Object?>{
  combat: <String, Object?>{'enabled': true},
};

void main() {
  test('more items than the common weapons can have a damage of their own', () async {
    final TestPage page = await openCombat(advanced: true, modules: <String, Object?>{
      combat: <String, Object?>{
        'enabled': true,
        'melee': <String, Object?>{
          'weaponDamage': <String, Object?>{for (final String each in commonWeapons.skip(1)) each: 4},
        },
      },
    });
    await openGroup(page, 'Melee');
    JsonMap damage() => asMap(asMap(fights(page)['melee'])['weaponDamage']);
    page.driver.button('Add weapon').tap();
    await page.settle();
    expect(damage().keys.last, commonWeapons.first);
    await page.driver.until(() => page.editor.names.itemIds.isNotEmpty);
    for (final String item in <String>['Feather', 'Mace']) {
      page.driver.button('Add weapon').tap();
      await page.settle();
      page.driver.focused.edit(item);
      await page.settle();
      page.driver.focused.press('Enter');
      await page.settle();
    }
    expect(damage(), hasLength(commonWeapons.length + 1));
    expect(damage().keys.last, 'minecraft:feather');
    page.driver.text('That item is in the list already').mustExist();
    await page.close();
  });

  test('Simple asks whether it fights, whom, and whether it can be hurt', () async {
    final TestPage page = await openCombat();
    page.driver.role('combobox', 'Who it fights').mustBeGone();
    page.driver.field('Max health').mustBeGone();
    await turn(page, 'Fights');
    expect(fights(page), <String, Object?>{'enabled': true});
    page.driver.role('combobox', 'Who it fights').choose('Monsters');
    await page.settle();
    expect(fights(page), <String, Object?>{
      'enabled': true,
      'targets': <String, Object?>{
        'categories': <Object?>['monsters'],
      },
    });
    page.driver.mustBeSound();
    await page.close();
  });

  test('switching off keeps other settings and drops an empty module', () async {
    final TestPage page = await openCombat(modules: <String, Object?>{
      combat: <String, Object?>{
        'enabled': true,
        'melee': <String, Object?>{'reach': 4},
      },
      health: <String, Object?>{'killable': true},
    });
    await turn(page, 'Fights');
    expect(fights(page), <String, Object?>{
      'enabled': false,
      'melee': <String, Object?>{'reach': 4},
    });
    await turn(page, 'Can be hurt');
    expect(modulesOf(page).keys, <String>[combat]);
    await page.close();
  });

  test('a preset over custom targets acts at once and Undo brings them back', () async {
    const JsonMap custom = <String, Object?>{
      'types': <Object?>['minecraft:creeper'],
    };
    final TestPage page = await openCombat(modules: <String, Object?>{
      combat: <String, Object?>{'enabled': true, 'targets': custom},
    });
    expect(page.driver.role('combobox', 'Who it fights').value, 'Custom');
    page.driver.role('combobox', 'Who it fights').choose('Players');
    await page.settle();
    expect(asMap(fights(page)['targets'])['categories'], <Object?>['players']);
    page.driver.text('Replaced the custom targets').mustExist();
    page.driver.text('Undo').first.tap();
    await page.settle();
    expect(fights(page)['targets'], custom);
    await page.close();
  });

  test('Max health counts in hearts and leaves with the text', () async {
    final TestPage page = await openCombat(modules: const <String, Object?>{
      health: <String, Object?>{'killable': true},
    });
    page.driver.text('10 hearts').mustExist();
    await typeIn(page, 'Max health', '40');
    expect(asMap(modulesOf(page)[health]), <String, Object?>{'killable': true, 'maximumHealth': 40});
    page.driver.text('20 hearts').mustExist();
    await typeIn(page, 'Max health', '');
    expect(asMap(modulesOf(page)[health]), <String, Object?>{'killable': true});
    await page.close();
  });

  test('Revive clears the death of an NPC', () async {
    final TestPage page = await openCombat(modules: const <String, Object?>{
      health: <String, Object?>{'killable': true, 'dead': true, 'maximumHealth': 30},
    });
    await page.press('Revive');
    expect(asMap(modulesOf(page)[health]), <String, Object?>{'killable': true, 'maximumHealth': 30});
    page.driver.button('Revive').mustBeGone();
    await page.close();
  });

  test('Advanced shows a group for each part of both modules', () async {
    final TestPage page = await openCombat(advanced: true, modules: <String, Object?>{
      ...fighter,
      health: <String, Object?>{'killable': true},
    });
    for (final String group in <String>['Targets', 'Ignores', 'Avoids', 'Finding targets', 'Melee', 'Ranged', 'Weapons', 'Pursuit', 'Avoidance', 'Guard', 'Squad', 'Greetings', 'Damage', 'Death and drops', 'Respawn', 'Attributes']) {
      page.driver.button(RegExp('^$group')).mustExist();
    }
    page.driver.mustBeSound();
    await page.close();
  });

  test('a number of an attack goes in with its section and out with it', () async {
    final TestPage page = await openCombat(advanced: true, modules: fighter);
    await openGroup(page, 'Melee');
    await typeIn(page, 'Reach', '4.5');
    expect(fights(page)['melee'], <String, Object?>{'reach': 4.5});
    await typeIn(page, 'Reach', '');
    expect(fights(page), <String, Object?>{'enabled': true});
    await page.close();
  });

  test('the return point takes the place of the NPC', () async {
    final TestPage page = await openCombat(advanced: true, modules: fighter);
    await openGroup(page, 'Avoidance');
    await page.press('Set return point');
    expect(asMap(asMap(fights(page)['avoidance'])['returnPoint'])['world'], 'world');
    page.driver.mustBeSound();
    await page.close();
  });

  test('keys that no row knows stay and can be edited', () async {
    final TestPage page = await openCombat(advanced: true, modules: const <String, Object?>{
      combat: <String, Object?>{'enabled': true, 'mystery': 3},
    });
    expect(page.driver.tab(RegExp('^Combat')).words, 'Combat 1');
    page.driver.text(RegExp('mystery', caseSensitive: false)).first.mustExist();
    await turn(page, 'Fights');
    expect(fights(page)['mystery'], 3);
    await page.close();
  });

  test('Remove combat acts at once and can be undone', () async {
    final TestPage page = await openCombat(advanced: true, modules: fighter);
    await page.press('Remove combat');
    expect(npc(page).containsKey('modules'), isFalse);
    page.driver.text('Undo').first.tap();
    await page.settle();
    expect(modulesOf(page), fighter);
    await page.close();
  });

  test('a module of a trait group shows where it is from and copies in', () async {
    final TestPage page = await openCombat(
      more: <String, Object?>{
        'groups': <Object?>['guards'],
      },
      files: <String, Object?>{
        'groups/guards.json': <String, Object?>{
          'schemaVersion': 1,
          'revision': 1,
          'id': 'guards',
          'values': <String, Object?>{'modules': fighter},
        },
      },
    );
    expect(page.driver.isOn('Fights'), isTrue);
    page.driver.role('group', 'Who it fights').text('Attackers only').mustExist();
    await page.press('Set Fights here');
    expect(modulesOf(page), fighter);
    page.driver.role('combobox', 'Who it fights').mustExist();
    await page.close();
  });

  test('Find a setting opens the group of a hit in Advanced', () async {
    final TestPage page = await openCombat(advanced: true, modules: fighter);
    await typeIn(page, 'Find a setting', 'leash');
    page.driver.field(RegExp('^Leash|^Territory|^Chase')).mustExist();
    await page.close();
  });

  test('the tab reads at the width of a phone', () async {
    final TestPage page = await openCombat(advanced: true, width: 390, modules: <String, Object?>{
      ...fighter,
      health: <String, Object?>{'killable': true},
    });
    await openGroup(page, 'Targets');
    page.driver.mustBeSound();
    await page.close();
  });
}
