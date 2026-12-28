import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/parts/items/item_icon.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'cast.dart';

void main() {
  late TestPage page;

  tearDown(() => page.close());

  Future<void> look({JsonMap more = const <String, Object?>{}, String type = 'minecraft:player', JsonMap files = const <String, Object?>{}, bool advanced = false, double width = 1440}) async =>
      page = await openGuard(more: more, type: type, files: files, tab: 'look', advanced: advanced, width: width);

  JsonMap worn() => asMap(page.guard['equipment']);

  Future<void> choose(String field, String option) async {
    page.driver.field(field).choose(option);
    await page.settle();
  }

  test('should dress it, move a piece with the keyboard and take it off', () async {
    await look();
    await page.press('Main hand, empty');
    await page.pick('Change Main hand, Choose', 'iron sword');
    expect(worn(), <String, Object?>{'main_hand': <String, Object?>{'id': 'minecraft:iron_sword'}});
    page.driver.button('Main hand, Iron sword').press('Alt+ArrowRight');
    await page.settle();
    expect(worn().keys, <String>['off_hand']);
    page.driver.button('Off hand, Iron sword').press('Delete');
    await page.settle();
    expect(page.guard.containsKey('equipment'), isFalse);
    await page.undo();
    await page.undo();
    expect(worn().keys, <String>['main_hand']);
  });

  test('should write the amount, and components in Advanced only', () async {
    await look(more: <String, Object?>{'equipment': <String, Object?>{'off_hand': <String, Object?>{'id': 'minecraft:arrow'}}});
    await page.press('Off hand, Arrow');
    page.driver.field('Off hand, components').mustBeGone();
    await page.typeIn('Off hand, amount', '16');
    expect(asMap(worn()['off_hand'])['count'] ?? asMap(worn()['off_hand'])['amount'], 16);
  });

  test('should say once why an amount does not count', () async {
    await look(more: <String, Object?>{'equipment': <String, Object?>{'off_hand': <String, Object?>{'id': 'minecraft:arrow'}}});
    await page.press('Off hand, Arrow');
    await page.typeIn('Off hand, amount', '500');
    expect(page.driver.text(RegExp('^At most')).count, 1);
  });

  test('should show and write the components as the text of a give command', () async {
    await look(more: <String, Object?>{'equipment': <String, Object?>{'head': <String, Object?>{'id': 'minecraft:leather_helmet', 'components': '[dyed_color=255]'}}}, advanced: true);
    await page.press(RegExp('^Head, Leather helmet'));
    expect(page.driver.field('Head, components').value, '[dyed_color=255]');
    await page.typeIn('Head, components', '[enchantment_glint_override=true]');
    expect(asMap(worn()['head'])['components'], '[enchantment_glint_override=true]');
    expect(page.editor.reports.of(page.editor.store.document(DocumentKind.npc, 'town/guard')!).errors, 0);
    await page.typeIn('Head, components', '');
    expect(worn()['head'], <String, Object?>{'id': 'minecraft:leather_helmet'});
  });

  test('should draw the glint, the model and the color that the components name', () async {
    await look(more: <String, Object?>{
      'equipment': <String, Object?>{
        'main_hand': <String, Object?>{'id': 'minecraft:stick', 'components': '[item_model="minecraft:blaze_rod",enchantments={sharpness:1}]'},
        'head': <String, Object?>{'id': 'minecraft:leather_helmet', 'components': '[dyed_color=255]'},
        'chest': <String, Object?>{'id': 'minecraft:iron_chestplate', 'components': <String, Object?>{'enchantment_glint_override': 'yes'}},
      },
    });
    ItemIcon drawn(String slot) => page.driver.button(RegExp('^$slot, ')).widgets<ItemIcon>().single;
    expect((drawn('Main hand').item, drawn('Main hand').glint), ('minecraft:blaze_rod', true));
    expect((drawn('Head').item, drawn('Head').glint, drawn('Head').dye), ('minecraft:leather_helmet', false, 255));
    expect((drawn('Chest').item, drawn('Chest').glint), ('minecraft:iron_chestplate', false));
  });

  test('should keep what is no slot and name what is wrong', () async {
    await look(more: <String, Object?>{'equipment': <String, Object?>{'chest': 'junk', 'tail': <String, Object?>{'id': 'x'}}});
    page.driver.button(RegExp('^Chest, empty, Chest: expected')).mustExist();
    page.driver.text('Not a slot').mustExist();
    await page.press('Remove tail');
    expect(worn(), <String, Object?>{'chest': 'junk'});
  });

  test('should pose and size it, and write nothing for what the game does anyway', () async {
    await look();
    await choose('Pose', 'Sleeping');
    expect(page.guard['pose'], 'sleeping');
    await choose('Pose', 'Standing');
    expect(page.guard.containsKey('pose'), isFalse);
    await page.typeIn('Scale', '1.5');
    expect(asMap(page.guard['attributes']).values.single, 1.5);
    await page.press(RegExp('^Reset Scale'));
    expect(page.guard.containsKey('attributes'), isFalse);
  });

  test('should offer a horse its own poses and settings', () async {
    await look(type: 'minecraft:horse');
    page.driver.button(RegExp('^Horse')).mustExist();
    await choose('Pose', 'Sitting');
    expect(page.guard['pose'], 'sitting');
    page.driver.text('Using item').mustBeGone();
    page.driver.text('Baby').mustExist();
  });

  test('should bend the limbs of an armor stand', () async {
    await look(type: 'minecraft:armor_stand');
    await page.typeIn('Left arm X', '-45');
    expect(asMap(page.guard['armorStand'])['leftArm'], <num>[-45, 0, 0]);
    await page.press(RegExp('^Reset Left arm'));
    expect(page.guard.containsKey('armorStand'), isFalse);
  });

  test('should write lines above it, and give one some room', () async {
    await look(advanced: true);
    await page.press('Add line');
    page.driver.button(RegExp('^Text style')).isExpanded ? fail('the style opened with the line') : null;
    await page.typeIn('Line 1', '&aBuys fish');
    expect(asMap(page.guard['hologram'])['lines'], <String>['&aBuys fish']);
    await page.typeIn('Space above', '0.5');
    expect(asMap(page.guard['hologram'])['lines'], <Object?>[<String, Object?>{'text': '&aBuys fish', 'marginTop': 0.5}]);
    await page.typeIn('Space above', '0');
    expect(asMap(page.guard['hologram'])['lines'], <String>['&aBuys fish']);
    await page.press('Remove Buys fish');
    expect(page.guard.containsKey('hologram'), isFalse);
    await page.turn('Name shown');
    expect(page.guard['nameplate'], <String, Object?>{'visible': false});
    await page.turn('Name shown');
    expect(page.guard.containsKey('nameplate'), isFalse);
  });

  test('should show what a trait group gives, and set it here', () async {
    await look(
      more: <String, Object?>{'groups': <Object?>['watch']},
      files: <String, Object?>{
        'groups/watch.json': <String, Object?>{
          'schemaVersion': 1,
          'revision': 1,
          'values': <String, Object?>{'glowing': true, 'equipment': <String, Object?>{'head': <String, Object?>{'id': 'minecraft:iron_helmet'}}},
        },
      },
    );
    expect(page.driver.isOn('Glowing'), isTrue);
    expect(page.driver.state('Glowing', 'On').isDisabled, isTrue);
    page.driver.text('Taken from watch').mustExist();
    page.driver.button(RegExp('^Head, Iron helmet')).mustExist();
    await page.press('Set Glowing here');
    expect(page.guard['glowing'], isTrue);
    await page.turn('Glowing');
    expect(page.guard['glowing'], isFalse, reason: 'left out it would glow again');
    expect(page.json(DocumentKind.group, 'watch'), isNotNull);
  });

  test('should show a boss bar with its share of life', () async {
    await look(advanced: true);
    await page.group('Boss bar');
    await page.turn('Boss bar shown');
    await page.typeIn('Title', '&cThe Guard');
    await choose('Color', 'Red');
    page.driver.role('radiogroup', 'Fill').choose('A share');
    await page.settle();
    page.driver.role('checkbox', 'Makes fog').tap();
    await page.settle();
    final JsonMap bar = asMap(page.guard['bossBar']);
    expect(bar['title'], '&cThe Guard');
    expect(bar['color'], 'red');
    expect(bar['progress'], isA<num>());
    expect(bar['flags'], hasLength(1));
    await page.turn('Boss bar shown');
    expect(page.guard.containsKey('bossBar'), isFalse);
  });

  test('should show it only to some', () async {
    await look(advanced: true);
    await page.group('Who sees it');
    page.driver.role('radiogroup', 'Shown to').choose('Only the named');
    await page.settle();
    page.driver.field('Permissions').edit('town.watch\ntown.mayor');
    await page.settle();
    expect(asMap(page.guard['viewers'])['permissions'], <String>['town.watch', 'town.mayor']);
    await page.press('Add Mirrors the viewer');
    expect(asMap(page.guard['modules']).keys, <String>['animus:mirror']);
  });

  test('should fit a phone', () async {
    await look(width: 390, advanced: true);
    await page.press('Head, empty');
    page.driver.button('Change Head, Choose').mustExist();
    page.driver.mustBeSound();
  });
}
