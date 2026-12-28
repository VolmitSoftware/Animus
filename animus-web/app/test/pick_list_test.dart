import 'package:animus_editor/parts/form/vector_field.dart';
import 'package:animus_editor/parts/pick/pick_field.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import 'support/page.dart';

const List<Pick<String>> picks = <Pick<String>>[
  Pick<String>('town:market', 'Market', group: 'Town', words: <String>['town:market']),
  Pick<String>('town:fish', 'Fish market', group: 'Town', words: <String>['town:fish']),
  Pick<String>('port:gate', 'Gate', group: 'Port', words: <String>['port:gate']),
  Pick<String>('port:marks', 'Marks', group: 'Port', words: <String>['port:marks']),
];

List<String> found(String query) => <String>[for (final Pick<String> pick in findPicks(picks, query)) pick.name];

void main() {
  test('should find by the start of a name, then inside of it, then by its other words', () {
    expect(found(''), <String>['Market', 'Fish market', 'Gate', 'Marks']);
    expect(found('mark'), <String>['Market', 'Marks', 'Fish market']);
    expect(found('port ga'), <String>['Gate']);
    expect(found('nothing'), isEmpty);
  });

  test('should put the one that is called exactly that first', () {
    const List<Pick<String>> worlds = <Pick<String>>[Pick<String>('survival_nether', 'survival_nether'), Pick<String>('survival', 'survival')];
    expect(findPicks(worlds, 'survival').first.value, 'survival');
    expect(findPicks(picks, 'port:gate').first.name, 'Gate');
  });

  for (final int more in <int>[0, 100]) {
    test('should take the row that stands first on Enter, in a list with $more more finds', () {
      final List<Pick<String>> worlds = <Pick<String>>[
        const Pick<String>('survival_nether', 'survival_nether'),
        for (int at = 0; at < more; at++) Pick<String>('survival_$at', 'survival_$at'),
      ];
      for (final (bool free, String expected) in <(bool, String)>[(true, 'survival'), (false, 'survival_nether')]) {
        String? taken;
        final PageDriver driver = drawPart(PickField<String>(label: 'World', picks: () => worlds, typed: (String text) => text, free: free, onPicked: (String next) => taken = next));
        driver.button(RegExp('^World')).tap();
        driver.focused.edit('survival');
        driver.option('Use survival').mustExist();
        driver.focused.press('Enter');
        expect(taken, expected);
        driver.dispose();
      }
    });
  }

  test('should head the groups, and say them in the rows while somebody searches', () {
    final PageDriver driver = drawPart(const PickField<String>(label: 'Shop', picks: _town, onPicked: _take));
    addTearDown(driver.dispose);
    driver.button(RegExp('^Shop')).tap();
    driver.role('group', 'Town').mustExist();
    driver.role('group', 'Port').mustExist();
    driver.focused.type('mark');
    driver.role('group', 'Port').mustBeGone();
    driver.text('Port').mustExist();
    driver.mustBeSound();
  });

  test('should tell a screen reader which find Enter takes, and how many there are', () {
    String? taken;
    final PageDriver driver = drawPart(PickField<String>(label: 'Shop', value: 'port:gate', shown: 'Gate', picks: _town, onPicked: (String next) => taken = next));
    addTearDown(driver.dispose);
    driver.button('Shop, Gate').tap();
    expect(driver.role('combobox').isFocused, isTrue);
    expect(driver.option('Gate').isSelected, isTrue);
    expect(_active(driver), 'Gate');
    driver.press('ArrowDown');
    expect(_active(driver), 'Marks');
    expect(driver.option('Gate').isSelected, isTrue, reason: 'the keys choose nothing yet');
    driver.focused.type('market');
    expect(_active(driver), 'Market Town');
    driver.role('status').text('2 matches').mustExist();
    driver.press('ArrowDown');
    driver.press('Enter');
    expect(taken, 'town:fish');
    expect(driver.focused.name, 'Shop, Gate', reason: 'the focus goes back to the field');
  });

  test('should open a short list without a line to search, with the same keys', () {
    String? taken;
    final PageDriver driver = drawPart(PickField<String>(label: 'Shop', picks: _all, onPicked: (String next) => taken = next));
    addTearDown(driver.dispose);
    driver.button('Shop, Choose').tap();
    driver.role('combobox').mustBeGone();
    expect(_active(driver), 'Market');
    driver.press('g');
    expect(_active(driver), 'Gate');
    driver.press('End');
    driver.press('ArrowUp');
    driver.press('ArrowDown');
    expect(_active(driver), 'Marks');
    driver.press('Enter');
    expect(taken, 'port:marks');
  });

  test('should pass over what cannot be picked', () {
    String? taken;
    final PageDriver driver = drawPart(PickField<String>(
      label: 'Shop',
      picks: () => const <Pick<String>>[Pick<String>('a', 'First', disabled: true, note: 'It is open'), Pick<String>('b', 'Second'), Pick<String>('c', 'Third', disabled: true)],
      onPicked: (String next) => taken = next,
    ));
    addTearDown(driver.dispose);
    driver.button('Shop, Choose').tap();
    expect(_active(driver), 'Second');
    driver.press('ArrowDown');
    expect(_active(driver), 'Second');
    driver.press('Enter');
    expect(taken, 'b');
  });

  test('should build a long list only around the row that the keys are at', () {
    final PageDriver driver = drawPart(PickField<int>(label: 'Sound', picks: () => <Pick<int>>[for (int at = 0; at < 2000; at++) Pick<int>(at, 'sound $at')], value: 700, shown: 'sound 700', onPicked: (int _) {}));
    addTearDown(driver.dispose);
    driver.button('Sound, sound 700').tap();
    expect(driver.option().all, hasLength(lessThan(60)));
    expect(_active(driver), 'sound 700');
    driver.press('ArrowUp');
    expect(_active(driver), 'sound 699');
  });

  test('should read the numbers of a place however they are written', () {
    expect(numbersIn('12 64 -8', 3), <double>[12, 64, -8]);
    expect(numbersIn('12.5, 64, -8.25', 3), <double>[12.5, 64, -8.25]);
    expect(numbersIn('12 64', 3), isNull);
    expect(numbersIn('~ 64 ~', 3), isNull);
  });
}

List<Pick<String>> _all() => picks;
List<Pick<String>> _town() => <Pick<String>>[...picks, for (int at = 0; at < 6; at++) Pick<String>('port:$at', 'Quay $at', group: 'Port')];

/// The row that a screen reader reads, by the name that the focus gives.
String? _active(PageDriver driver) {
  final Iterable<BoxSemantics> all = <BoxSemantics>[for (final StyledBox box in driver.widgets<StyledBox>()) box.semantics, for (final StyledField field in driver.widgets<StyledField>()) field.semantics];
  final String? id = all.map((BoxSemantics each) => each.activeChild).nonNulls.firstOrNull;
  return id == null ? null : driver.byId(id).name;
}

void _take(String value) {}
