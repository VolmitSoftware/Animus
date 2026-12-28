import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../frame/reveal.dart' show fieldId;
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/route_fields.dart';
import '../../logic/npc/route_model.dart';
import '../../parts/form/on_off.dart';
import 'route_work.dart';

/// Over the map: what a press does, more points, and the order of the walk.
class RouteTools extends StatelessWidget {
  const RouteTools(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<RouteTool>(
        read: (Editor editor) => RouteWork.of(file).tool(RouteSpec(asMap(file.at(r'$')))),
        also: (file.key, file.part(r'$'), file.advanced, file.phone),
        builder: (BuildContext context, Editor editor, RouteTool tool) => _bar(tool),
      );

  Widget _bar(RouteTool tool) {
    final RouteEdits edits = RouteEdits(file);
    final RouteSpec spec = RouteSpec(asMap(file.at(r'$')));
    final bool random = spec.order == 'random', guides = random && file.advanced;
    final String? full = RouteEdits.full(spec);
    WorkTool kind(RouteTool each, String label, IconData icon) => WorkTool(label, icon: icon, pressed: tool == each, words: !file.phone, priority: 6, onPressed: () => edits.work.use(each));
    return WorkBar(
      label: 'Route tools',
      tools: WorkTools(<WorkTool>[
        kind(RouteTool.select, 'Select', ArcaneIcon.mousePointer2),
        kind(RouteTool.point, 'Add points', ArcaneIcon.mapPin),
        if (guides) kind(RouteTool.guide, 'Add guides', ArcaneIcon.diamond),
        WorkTool('Add at end', icon: ArcaneIcon.plus, words: !file.phone, startsGroup: true, priority: 4, disabledBecause: full, onPressed: edits.addAtEnd),
        if (guides) WorkTool('Add guide at end', priority: -1, disabledBecause: RouteEdits.full(spec, guide: true), onPressed: () => edits.addAtEnd(guide: true)),
        if (spec.order != 'wander') WorkTool('Add recording step', icon: ArcaneIcon.film, priority: 1, disabledBecause: full, onPressed: edits.addStep),
      ]),
      end: file.phone ? const <Widget>[] : <Widget>[OrderChoice(file), if (spec.order == 'sequence') LoopSwitch(file)],
    );
  }
}

/// The ways a route can go through its points.
class OrderChoice extends StatelessWidget {
  const OrderChoice(this.file, {super.key});

  final FileContext file;

  static const BoxStyle _box = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(6), padding: Insets.symmetric(horizontal: Length.px(6)));
  static const BoxStyle _select = BoxStyle(width: Length.px(148));

  @override
  Widget build(BuildContext context) => StyledBox(id: fieldId(file.full(r'$.order')), styles: const <BoxStyle>[
        _box
      ], children: <Widget>[
        StyledBox.text('Order', semantics: BoxSemantics.decoration, styles: <BoxStyle>[BoxStyle(color: WorkColors.of(context).muted)]),
        StyledBox(styles: const <BoxStyle>[_select], children: <Widget>[orderSelect(file, id: '${fieldId(file.full(r'$.order'))}-field')]),
      ]);
}

Widget orderSelect(FileContext file, {required String id}) => ArcaneSelect(
      id: id,
      ariaLabel: 'Order',
      fullWidth: true,
      value: RouteSpec(asMap(file.at(r'$'))).order,
      options: <ArcaneSelectOption>[for (final String order in routeOrders) ArcaneSelectOption(value: order, label: routeOrderLabels[order]!)],
      onChanged: (String next) => RouteEdits(file).order(next),
    );

class LoopSwitch extends StatelessWidget {
  const LoopSwitch(this.file, {super.key});

  final FileContext file;

  static const BoxStyle _box = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(6), padding: Insets.only(right: Length.px(4)));

  @override
  Widget build(BuildContext context) => StyledBox(id: fieldId(file.full(r'$.loop')), styles: const <BoxStyle>[
        _box
      ], children: <Widget>[
        StyledBox.text('Loop', semantics: BoxSemantics.decoration, styles: <BoxStyle>[BoxStyle(color: WorkColors.of(context).muted)]),
        OnOff(value: file.at(r'$.loop') == true, label: 'Loop', onChanged: (bool on) => file.latest.edit(r'$.loop', on ? true : null, step: 'change loop')),
      ]);
}
