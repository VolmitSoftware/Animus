import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart' show WorkSize;

import '../../logic/gui/gui_json.dart';
import '../../logic/plural.dart';
import '../../parts/form/setting_row.dart' show SettingPlace;
import '../../parts/form/value_rows.dart' show MutedLine;
import 'npc_values.dart';

/// Says what trait groups give to an object whose rows show the values of the
/// file alone.
class TakenLine extends StatelessWidget implements SettingPlace {
  const TakenLine(this.path, this.words, {super.key});

  /// Nothing when nobody gives something. [steps] is the way to the object.
  static List<Widget> of(NpcValues values, String path, List<String> steps, {Set<String> without = const <String>{}}) {
    final Object? own = steps.fold<Object?>(values.own, (Object? at, String step) => asMap(at)[step]);
    final Set<String> givers = <String>{};
    final List<String> names = <String>[];
    for (final String key in asMap(values.shared(steps)).keys) {
      if (without.contains(key) || asMap(own)[key] != null) continue;
      if (values.giver(<String>[...steps, key]) case final String giver) givers.add(giver);
      names.add(humanizeKey(key));
    }
    return names.isEmpty ? const <Widget>[] : <Widget>[TakenLine(path, '${names.join(', ')} taken from ${namesLine(givers.toList())}')];
  }

  final String path, words;

  @override
  Iterable<String> get places => <String>[path];

  static const BoxStyle _line = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset), vertical: Length.px(4)));

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[_line], children: <Widget>[MutedLine(words)]);
}
