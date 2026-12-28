import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/page.dart';
import 'town.dart';

const String _at = '/behavior/town%3Aguard';

void main() {
  for (final double width in const <double>[1440, 390]) {
    group('the code of a file at $width px', () {
      late TestPage page;

      PageFind code() => page.driver.field(RegExp('^Code of'));

      JsonMap guardNow() => asMap(page.json(DocumentKind.behavior, 'town:guard'));

      setUp(() async => page = await TestPage.open(files: guardFiles(), at: '$_at?view=code', width: width, advanced: true));

      tearDown(() async {
        expect(page.driver.faults, isEmpty);
        await page.close();
      });

      test('should change nothing until the code is used, and then in one step', () async {
        code().edit(code().value.replaceFirst('Halt!', 'Stop!'));
        await page.settle();
        expect('${guardNow()['routines']}', contains('Halt!'));
        page.driver.button('Use this code').tap();
        await page.settle();
        expect('${guardNow()['routines']}', contains('Stop!'));
        page.driver.button('Undo').last.tap();
        await page.settle();
        expect('${guardNow()['routines']}', contains('Halt!'));
      });

      test('should refuse broken code and name its line', () async {
        final List<String> lines = code().value.split('\n');
        lines[2] = '${lines[2]} oops';
        code().edit(lines.join('\n'));
        await page.settle();
        expect(page.driver.button('Use this code').isDisabled, isTrue);
        page.driver.text('Line 3').first.mustExist();
        page.driver.button('Discard').tap();
        await page.settle();
        expect(code().value, isNot(contains('oops')));
        page.driver.text('Line 3').mustBeGone();
      });

      test('should keep the code that was typed while another view is open', () async {
        code().edit(code().value.replaceFirst('Halt!', 'Stop!'));
        await page.settle();
        await page.go(_at);
        code().mustBeGone();
        await page.go('$_at?view=code');
        expect(code().value, contains('Stop!'));
        expect(page.driver.button('Use this code').isDisabled, isFalse);
      });

      test('should list the problems of the file with their lines', () async {
        code().edit(code().value.replaceFirst('"interaction"', '"dance"'));
        await page.settle();
        page.driver.button('Use this code').tap();
        await page.settle();
        final int line = code().value.split('\n').indexWhere((String each) => each.contains('dance')) + 1;
        page.driver.text(RegExp('^Line $line')).first.mustExist();
      });
    });
  }
}
