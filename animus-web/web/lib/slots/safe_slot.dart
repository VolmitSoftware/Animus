import 'package:jaspr/jaspr.dart';

/// Leaves the place of [child] empty when it fails to start or to change.
/// Without this Jaspr stops drawing the whole page.
class SafeSlot extends StatelessComponent {
  const SafeSlot(this.child, {super.key});

  final Component child;

  @override
  StatelessElement createElement() => _SafeElement(this);

  @override
  Component build(BuildContext context) => child;
}

class _SafeElement extends StatelessElement {
  _SafeElement(SafeSlot super.component);

  @override
  Element? updateChild(Element? child, Component? newComponent, ElementSlot newSlot) {
    try {
      return super.updateChild(child, newComponent, newSlot);
    } on Object catch (error, trace) {
      binding.reportBuildError(this, error, trace);
      return super.updateChild(child, null, newSlot);
    }
  }
}
