@TestOn('vm')
library;

import 'package:animus_editor_site/slots/safe_slot.dart';
import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';

/// Fails while it starts with 'start', and while it changes to 'change'.
class _Faulty extends StatefulComponent {
  const _Faulty(this.item);

  final String item;

  @override
  State<_Faulty> createState() => _FaultyState();
}

class _FaultyState extends State<_Faulty> {
  @override
  void initState() {
    super.initState();
    if (component.item == 'start') throw StateError('No start');
  }

  @override
  void didUpdateComponent(_Faulty oldComponent) {
    super.didUpdateComponent(oldComponent);
    if (component.item == 'change') throw StateError('No change');
  }

  @override
  Component build(BuildContext context) => Component.text(component.item);
}

class _Page extends StatefulComponent {
  const _Page();

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  String item = 'start';

  void show(String next) => setState(() => item = next);

  @override
  Component build(BuildContext context) => div(<Component>[const Component.text('Beside'), SafeSlot(_Faulty(item))]);
}

void main() {
  testComponents('should leave the place empty and the page alive when a drawing fails', (ComponentTester tester) async {
    tester.pumpComponent(const _Page());
    expect(find.text('Beside'), findsOneComponent);
    final _PageState page = (find.byType(_Page).evaluate().single as StatefulElement).state as _PageState;
    for (final String item in <String>['bread', 'change', 'apple']) {
      page.show(item);
      await tester.pump();
      expect(find.text('Beside'), findsOneComponent);
      expect(find.text(item), item == 'change' ? findsNothing : findsOneComponent);
    }
  });
}
