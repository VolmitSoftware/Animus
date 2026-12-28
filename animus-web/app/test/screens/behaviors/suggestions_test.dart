import 'package:animus_editor/logic/inspect/behavior_language.dart';
import 'package:animus_editor/logic/inspect/inspect_schemas.dart';
import 'package:animus_editor/logic/inspect/schema_fields.dart' show FieldOption;
import 'package:animus_editor/logic/suggest/field_profile.dart';
import 'package:animus_editor/parts/text/guide_field.dart';
import 'package:animus_editor/parts/text/guide_names.dart';
import 'package:arcane_ui_test/arcane_ui_test.dart';
import 'package:test/test.dart';

import '../../support/page.dart';

/// Keeps what is typed, as a screen does.
class _Held extends StatefulWidget {
  const _Held({required this.held, this.profile = FieldProfile.none, this.suggestions = const <FieldOption>[], this.lines = 1});

  final List<String> held;
  final FieldProfile profile;
  final List<FieldOption> suggestions;
  final int lines;

  @override
  State<_Held> createState() => _HeldState();
}

class _HeldState extends State<_Held> {
  @override
  Widget build(BuildContext context) => GuideField(
        label: 'Words',
        value: widget.held.last,
        profile: widget.profile,
        suggestions: widget.suggestions,
        lines: widget.lines,
        onChanged: (String next) => setState(() => widget.held.add(next)),
      );
}

final BehaviorNames _names = BehaviorNames(
  scope: ExpressionScope(language: InspectSchemas.embedded.catalog.expressions, variables: const <String, String>{'count': 'integer', 'greeting': 'string'}, contextKeys: const <String>['projectile']),
  variableScopes: const <String, String>{'count': 'player'},
);

void main() {
  for (final double width in const <double>[1440, 390]) {
    group('at $width px', () {
      late PageDriver page;
      late List<String> held;

      void show(String value, {FieldProfile profile = FieldProfile.none, List<FieldOption> suggestions = const <FieldOption>[], int lines = 1}) {
        held = <String>[value];
        page = drawPart(GuideNames(behavior: _names, child: _Held(held: held, profile: profile, suggestions: suggestions, lines: lines)), width: width);
      }

      void wait() => page.pump(const Duration(milliseconds: 200));

      tearDown(() => page.dispose());

      test('should offer a variable and write it when a name of an expression is typed', () {
        show('', profile: FieldProfile.behaviorExpression);
        page.field('Words').tap();
        page.role('listbox').mustBeGone();
        page.type('cou');
        page.role('listbox', 'Names and functions').mustExist();
        page.press('Tab');
        expect(held.last, 'count');
        page.role('listbox').mustBeGone();
        page.mustBeSound();
      });

      test('should go through the places of a function when Tab is pressed', () {
        show('', profile: FieldProfile.behaviorExpression);
        page.field('Words').tap();
        page.type('fla');
        page.role('option', RegExp(r'^flag\(')).tap();
        expect(held.last, startsWith('flag('));
        page.type("'met'");
        wait();
        page.press('Tab');
        page.type(' && true');
        expect(held.last, "flag('met') && true");
      });

      test('should show what follows when a word that has parts was taken', () {
        show('', profile: FieldProfile.behaviorTemplate);
        page.field('Words').tap();
        page.type('Hi {{ play');
        page.press('Tab');
        expect(held.last, startsWith('Hi {{ player.'));
        wait();
        page.role('listbox').mustExist();
      });

      test('should close the list and keep the text when Escape is pressed', () {
        show('', profile: FieldProfile.richText);
        page.field('Words').tap();
        page.type('<re');
        page.role('listbox', 'Tags').mustExist();
        page.press('Escape');
        page.role('listbox').mustBeGone();
        expect(held.last, '<re');
        page.type('d');
        page.role('listbox').mustExist();
      });

      test('should offer names on request when nothing was typed', () {
        show('', profile: FieldProfile.behaviorExpression);
        page.field('Words').tap();
        page.press('Control+Space');
        page.role('listbox').mustExist();
        page.press('Enter');
        expect(held.last, isNotEmpty);
      });

      test('should offer whole values under the field and take other words as well', () {
        show('', suggestions: const <FieldOption>[FieldOption('town:baker'), FieldOption('town:smith', description: 'Smith')]);
        page.field('Words').tap();
        page.type('town');
        page.role('option', 'town:smith Smith').mustExist();
        page.press('Enter');
        expect(held.last, 'town');
        page.press('ArrowDown');
        page.press('ArrowDown');
        page.press('Enter');
        expect(held.last, 'town:smith');
      });

      test('should mark a name that nothing knows when the word is finished', () {
        show('', profile: FieldProfile.behaviorExpression);
        page.field('Words').tap();
        page.type('cuont');
        expect(page.field('Words').semantics.invalid, isFalse);
        page.type(' > 1');
        expect(page.field('Words').semantics.invalid, isTrue);
      });
    });
  }
}
