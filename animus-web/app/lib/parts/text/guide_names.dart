import 'package:arcane_ui/arcane_ui.dart';

import '../../logic/gui/gui_expression.dart';
import '../../logic/suggest/field_profile.dart';

/// The names that the expressions in a part of the page can use: the
/// variables of a behavior, the entry of a list in a window. A field below
/// takes them from here when it is given none.
class GuideNames extends InheritedWidget {
  const GuideNames({this.behavior, this.gui, required super.child, super.key});

  final BehaviorNames? behavior;
  final ExpressionNames? gui;

  static GuideNames? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<GuideNames>();

  @override
  bool updateShouldNotify(GuideNames oldWidget) => !identical(behavior, oldWidget.behavior) || !identical(gui, oldWidget.gui);
}
