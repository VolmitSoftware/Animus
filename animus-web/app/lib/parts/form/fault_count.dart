import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../logic/plural.dart';

/// How much is wrong with a row: the sign first, so the number does not read
/// as one of the facts beside it.
class FaultCount extends StatelessWidget {
  const FaultCount(this.count, {this.tone = WorkTone.problem, this.label, super.key});

  final int count;
  final WorkTone tone;

  /// Said in place of "2 problems".
  final String? label;

  static List<Widget> of(int errors, int warnings) => <Widget>[
        if (errors > 0) FaultCount(errors),
        if (warnings > 0) FaultCount(warnings, tone: WorkTone.warning),
      ];

  static const BoxStyle _box = BoxStyle(display: BoxDisplay.inlineFlex, align: BoxAlign.center, columnGap: Length.px(4), shrink: 0);

  @override
  Widget build(BuildContext context) => StyledBox(
        tag: BoxTag.span,
        semantics: BoxSemantics(role: BoxRole.img, label: label ?? countOf(count, tone == WorkTone.problem ? 'problem' : 'warning')),
        styles: const <BoxStyle>[_box],
        children: <Widget>[
          Icon.catalogue(tone == WorkTone.problem ? ArcaneIcon.circleX : ArcaneIcon.triangleAlert, size: IconSize.xs, tint: WorkColors.of(context).inkOf(tone)),
          WorkCount(count, tone: tone),
        ],
      );
}
