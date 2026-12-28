import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_outline.dart';
import '../../logic/page/editor_mode.dart';
import '../../logic/plural.dart';
import '../../parts/form/json_field.dart' show FaultLine;
import '../../parts/form/value_rows.dart' show MutedLine;

/// A behavior in plain sentences, for somebody who has no use for its parts:
/// each routine with what starts it and what it does. It is read only.
class BehaviorSentences extends StatelessWidget {
  const BehaviorSentences(this.file, {super.key});

  final FileContext file;

  static const BoxStyle _page = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(4), minWidth: Length.zero);
  static const BoxStyle _lines = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(4), minWidth: Length.zero, padding: Insets.only(left: Length.px(8), right: Length.px(8), top: Length.px(4), bottom: Length.px(12)));
  static const BoxStyle _line = BoxStyle(minWidth: Length.zero, wordBreaking: WordBreaking.breakWord);
  static const BoxStyle _top = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(8), align: BoxAlign.start, padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(8)));

  /// Deeper levels stand no further in: a phone has no room for them.
  static final List<BoxStyle> _depths = <BoxStyle>[for (int depth = 0; depth <= 6; depth++) BoxStyle(padding: Insets.only(left: Length.px(16.0 * depth)))];

  @override
  Widget build(BuildContext context) {
    final JsonMap behavior = asMap(file.document.json);
    final int errors = file.report.errors, warnings = file.report.warnings;
    return StyledBox(tag: BoxTag.section, semantics: const BoxSemantics(label: 'What it does'), styles: const <BoxStyle>[
      _page
    ], children: <Widget>[
      if (errors > 0 || warnings > 0 || behavior['server'] == true)
        StyledBox(styles: const <BoxStyle>[
          _top
        ], children: <Widget>[
          if (errors > 0) FaultLine(countOf(errors, 'problem')) else if (warnings > 0) FaultLine(countOf(warnings, 'warning'), tone: WorkTone.warning),
          if (behavior['server'] == true) const MutedLine('Runs on the server, not on an NPC'),
        ]),
      for (final OutlinePart part in behaviorOutline(behavior, names: file.editor.actions.nameOf)) _part(part),
      StyledBox(styles: const <BoxStyle>[
        _top
      ], children: <Widget>[
        Button(label: 'Edit in Advanced', variant: ButtonVariant.outline, size: ButtonSize.sm, onPressed: () => file.editor.view.setMode(EditorMode.advanced)),
      ]),
    ]);
  }

  static Widget _part(OutlinePart part) => StyledBox(children: <Widget>[
        WorkHeading(part.title),
        StyledBox(semantics: const BoxSemantics(role: BoxRole.list), styles: const <BoxStyle>[
          _lines
        ], children: <Widget>[
          if (part.runs case final String runs) MutedLine(runs),
          if (part.lines.isEmpty) const MutedLine('No steps yet'),
          for (final OutlineLine line in part.lines)
            StyledBox.text(line.text, semantics: const BoxSemantics(role: BoxRole.listItem), styles: <BoxStyle>[_line, _depths[line.depth.clamp(0, _depths.length - 1)]]),
        ]),
      ]);
}
