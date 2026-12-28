import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import 'screens/cast/cast.dart';
import 'support/page.dart';

/// Every number of a form while it is typed and after the field was left.
void main() {
  late TestPage page;

  tearDown(() => page.close());

  Object? scale() => asMap(page.guard['attributes'])['scale'];
  PageFind field(String name) => page.driver.field(name);

  /// One key after the other, as a person types.
  void write(String name, String text) {
    field(name).focus();
    for (int length = 1; length <= text.length; length++) {
      field(name).edit(text.substring(0, length));
      page.driver.pump();
    }
  }

  test('should not keep the first digits of a number that turns out wrong', () async {
    page = await openGuard(tab: 'look', more: <String, Object?>{'attributes': <String, Object?>{'scale': 2}});
    write('Scale', '99');
    expect(field('Scale').value, '99');
    page.driver.text('At most 16').mustExist();
    expect(scale(), 2, reason: 'the 9 of 99 was never meant');
    field('Find a setting').focus();
    await page.settle();
    expect(field('Scale').value, '2');
    page.driver.text('At most 16').mustExist();
    field('Scale').focus();
    page.driver.pump();
    page.driver.text('At most 16').mustBeGone();
  });

  test('should take a wrong number that is put right', () async {
    page = await openGuard(tab: 'look');
    write('Scale', '99');
    expect(scale(), isNull);
    field('Scale').edit('9');
    await page.settle();
    page.driver.text('At most 16').mustBeGone();
    expect(scale(), 9);
    expect(field('Scale').value, '9');
  });

  test('should let Undo end what is being typed', () async {
    page = await openGuard(tab: 'look');
    write('Scale', '3.5');
    await page.settle();
    page.driver.run(page.editor.actions.undo);
    await page.settle();
    expect(scale(), isNull);
    expect(field('Scale').value, '');
  });

  test('should round a place only after it was left', () async {
    page = await openGuard();
    write('Position X', '1.23456789');
    expect(field('Position X').value, '1.23456789');
    field('Name').focus();
    await page.settle();
    expect(field('Position X').value, '1.23');
    expect(asMap(page.guard['position'])['x'], 1.23456789);
    write('Position X', '1.2x');
    page.driver.text('Not a number').mustExist();
    field('Position Y').focus();
    await page.settle();
    expect(field('Position X').value, '1.23');
    page.driver.text('Not a number').mustExist();
  });

  test('should take a tenth of a step with Alt in every field with fractions', () async {
    page = await openGuard(tab: 'look');
    field('Scale').press('Alt+ArrowUp');
    await page.settle();
    expect(scale(), 1.01);
    field('Scale').press('Alt+ArrowDown');
    field('Scale').press('Alt+ArrowDown');
    await page.settle();
    expect(scale(), .99);
  });
}
