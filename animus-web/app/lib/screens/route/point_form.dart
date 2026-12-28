import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/route_fields.dart';
import '../../logic/npc/route_model.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/form/choice_field.dart';
import '../../parts/form/number_field.dart';
import '../../parts/form/setting_group.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/form/vector_field.dart';
import '../../parts/pick/file_picker.dart';
import '../../parts/pick/name_picker.dart';
import '../../parts/pick/pick_field.dart';
import '../../state/editor_store.dart';
import '../../state/library.dart';
import 'route_work.dart';
import 'wait_field.dart';

/// The place that is picked on the map, in the dock.
class PickedPoint extends StatelessWidget {
  const PickedPoint(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<(RouteSpot?, int)>(
        read: (Editor editor) => (RouteWork.of(file).picked(asMap(file.at(r'$'))), RouteWork.of(file).terrain?.revision ?? 0),
        also: file,
        builder: (BuildContext context, Editor editor, (RouteSpot?, int) now) {
          final RouteSpot? spot = now.$1;
          if (spot == null) {
            final bool none = asList(file.at(r'$.points')).isEmpty;
            return WorkEmpty(title: none ? 'No points yet' : 'No point is picked');
          }
          final RouteSpec spec = RouteSpec(asMap(file.at(r'$')));
          return WorkScroll(
            child: StyledBox(children: <Widget>[
              StyledBox(styles: const <BoxStyle>[_name], children: <Widget>[WorkHeading(spotName(spec, spot))]),
              PointForm(file, spot, warnings: RouteWork.of(file).terrain?.warnings(spec)[spot] ?? const <String>[], key: ValueKey<RouteSpot>(spot)),
            ]),
          );
        },
      );

  static const BoxStyle _name = BoxStyle(padding: Insets.only(top: Length.px(4), left: Length.px(4), right: Length.px(4)));
}

/// Everything about one place of a route. Points count from 1 on the page,
/// while the file counts from 0.
class PointForm extends StatelessWidget {
  const PointForm(this.file, this.spot, {this.depth = 0, this.warnings = const <String>[], super.key});

  final FileContext file;
  final RouteSpot spot;
  final int depth;

  /// What the ground there has against the place and the way on from it.
  final List<String> warnings;

  String get _place => '\$.${spot.$1}[${spot.$2}]';

  @override
  Widget build(BuildContext context) {
    final RouteSpec spec = RouteSpec(asMap(file.at(r'$')));
    final JsonMap node = asMap(file.at(_place));
    final bool guide = spot.$1 == 'guides', step = !guide && node.containsKey('recording'), wander = spec.order == 'wander';
    final RouteEdits edits = RouteEdits(file);
    final bool leaves = node.containsKey('teleport') || node.containsKey('next') || node.containsKey('weight');
    return StyledBox(children: <Widget>[
      WorkProperties(depth: depth, children: <Widget>[
        if (step) ..._recorded(node),
        if (!guide) WaitRow(file, '$_place.waitTicks', placeholder: waitText(spec.waitTicks).replaceAll(' s', '')),
        if (!step) _Position(file, _place, warning: warnings.isEmpty ? null : warnings.join('. ')),
        if (!guide && !step) ...<Widget>[
          if (!wander || node.containsKey('jitter'))
            NumberRow(file, '$_place.jitter', label: 'Spread', tip: "Each arrival lands up to this many blocks from the point. Empty uses the route's.", min: 0, max: routeMaxJitter.toDouble(), whole: true, unit: 'blocks', placeholder: "Route's"),
          ChoiceRow<String>(
            file,
            '$_place.style',
            label: 'Style',
            tip: "How the NPC moves on the way to this point. Empty uses the route's.",
            standard: '',
            options: <Pick<String>>[const Pick<String>.unset('', "Route's style"), ...stylePicks],
          ),
          if (!wander || node.containsKey('speed'))
            NumberRow(file, '$_place.speed', label: 'Speed from here', tip: 'The route walks at this speed from this point on, until another point sets one.', min: 1, max: 5, step: .5, unit: 'blocks/s', placeholder: 'Same'),
        ],
        if (step && node.containsKey('jitter'))
          SettingRow(file, '$_place.jitter', label: 'Spread', named: false, control: (String _) => Button.outline(label: 'Remove spread', size: ButtonSize.sm, onPressed: () => file.latest.edit('$_place.jitter', null, step: 'remove spread'))),
      ]),
      if (!guide && (!wander || leaves))
        SettingGroup(
          file,
          label: 'On arrival',
          id: 'arrival',
          depth: depth,
          startsOpen: leaves,
          paths: <String>['$_place.teleport', '$_place.weight', '$_place.next'],
          also: (spec.order, spec.points.length),
          marks: () => <Widget>[
            if (<String>['teleport', 'weight', 'next'].where(node.containsKey).length case final int set when set > 0) WorkCount(set, label: 'Set $set'),
          ],
          summary: () => leaves ? null : 'Not set',
          rows: () => <Widget>[
            if (!step && (!wander || node.containsKey('teleport'))) TeleportRow(file, _place),
            if (spec.order == 'random' || node.containsKey('weight'))
              NumberRow(file, '$_place.weight', label: 'Weight', tip: 'How likely the random order picks this point next, against the others.', min: 1, max: routeMaxWeight.toDouble(), whole: true, standard: 1),
            if (spec.order == 'sequence' || node.containsKey('next')) NextPoints(file, spot.$2),
          ],
        ),
      GroupActs(<Widget>[
        if (step)
          Button.outline(
            label: 'Make a position',
            size: ButtonSize.sm,
            onPressed: () {
              final (double x, double y, double z) = edits.end();
              edits.write(routeStepToPosition(edits.route, spot.$2, x, y, z), 'make step a position');
            },
          )
        else if (!guide && !wander)
          Button.outline(
            label: 'Make a recording step',
            size: ButtonSize.sm,
            onPressed: () => edits.write(routePointToStep(edits.route, spot.$2, recordingLengths(file.editor).keys.firstOrNull ?? ''), 'make point a recording step'),
          ),
        Button.ghost(label: 'Remove ${spotName(spec, spot).toLowerCase()}', icon: ArcaneIcon.trash2(size: IconSize.sm), size: ButtonSize.sm, onPressed: () => edits.remove(spot)),
      ]),
    ]);
  }

  /// A step plays a part of a recording, in seconds.
  List<Widget> _recorded(JsonMap node) {
    final LibraryEntry? entry = file.store.libraryEntry(DocumentKind.recording, asString(node['recording']) ?? '');
    final double? seconds = entry?.summary.seconds;
    double read(double ticks) => ticks / routeTicksPerSecond;
    return <Widget>[
      FileRow(file, '$_place.recording', kind: DocumentKind.recording, label: 'Recording', required: true, tip: "The NPC walks to the part's first frame, plays it once, then goes on from its last frame."),
      NumberRow(file, '$_place.fromTick', label: 'Part from', min: 0, step: .5, unit: 's', standard: 0, read: read, write: secondsToTicks),
      NumberRow(file, '$_place.toTick', label: 'Part to', min: 0, step: .5, unit: 's', placeholder: seconds == null ? 'End' : 'End, ${ticksToSeconds((seconds * routeTicksPerSecond).round())}', read: read, write: secondsToTicks),
    ];
  }
}

final List<Pick<String>> stylePicks = <Pick<String>>[for (final String style in movementStyles) Pick<String>(style, movementStyleLabels[style]!)];

/// X, Y and Z of a place, whose other settings have rows of their own.
class _Position extends StatelessWidget {
  const _Position(this.file, this.place, {this.warning});

  final FileContext file;
  final String place;
  final String? warning;

  static const List<String> _axes = <String>['x', 'y', 'z'];

  @override
  Widget build(BuildContext context) {
    final JsonMap node = asMap(file.at(place));
    final Diagnostic? beside = <Diagnostic>[...file.problemsAt('$place.y'), ...file.problemsAt('$place.z')].firstOrNull;
    return SettingRow(
      file,
      '$place.x',
      label: 'Position',
      fault: beside == null ? null : problemWords(file, beside),
      warning: warning,
      wide: file.phone,
      control: (String id) => VectorField(
        id: id,
        label: 'Position',
        values: <double?>[for (final String axis in _axes) _rounded(asDouble(node[axis]))],
        settles: (double typed) => _rounded(typed)!,
        onChanged: _write,
      ),
    );
  }

  void _write(List<double?> next) {
    final JsonMap latest = asMap(file.latest.at(place));
    // Shown to two places, so a number that nobody touched keeps the rest.
    final Map<String, Object?> moved = <String, Object?>{
      for (final (int at, String axis) in _axes.indexed)
        if (next[at] case final double number when number != _rounded(asDouble(latest[axis]))) '$place.$axis': jsonNumber(number),
    };
    if (moved.isNotEmpty) file.latest.editAll(moved, step: 'change position', coalesce: place);
  }

  static double? _rounded(double? value) => value == null ? null : (value * 100).roundToDouble() / 100;
}

/// Where the NPC is put on arrival, with an optional way to look and world.
class TeleportRow extends StatelessWidget implements SettingPlace {
  const TeleportRow(this.file, this.place, {super.key});

  final FileContext file;

  /// That of the point.
  final String place;

  @override
  Iterable<String> get places => <String>['$place.teleport'];

  static const List<String> _axes = <String>['x', 'y', 'z'];

  String get _path => '$place.teleport';

  void _write(Object? next) => file.latest.edit(_path, next, step: next == null ? 'remove teleport' : 'change teleport', coalesce: next == null ? null : _path);

  @override
  Widget build(BuildContext context) {
    final Object? stored = file.at(_path);
    const String tip = 'On arrival the NPC moves here at once, before its wait. A world moves it to that world.';
    if (stored == null) {
      return SettingRow(
        file,
        _path,
        label: 'Teleport to',
        tip: tip,
        control: (String id) => Button.outline(
          id: id,
          label: 'Add',
          semanticLabel: 'Add teleport',
          icon: ArcaneIcon.plus(size: IconSize.sm),
          size: ButtonSize.sm,
          onPressed: () {
            final JsonMap node = asMap(file.latest.at(place));
            _write(<String, Object?>{for (final String axis in _axes) axis: node[axis] ?? 0});
          },
        ),
      );
    }
    final JsonMap to = asMap(stored);
    return StyledBox(children: <Widget>[
      SettingRow(
        file,
        _path,
        label: 'Teleport to',
        tip: tip,
        own: true,
        tools: <Widget>[IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Remove teleport', size: ButtonSize.iconSm, onPressed: () => _write(null))],
        wide: file.phone,
        control: (String id) => VectorField(
          id: id,
          label: 'Teleport to',
          values: <double?>[for (final String axis in _axes) asDouble(to[axis])],
          onChanged: (List<double?> next) => _write(<String, Object?>{...asMap(file.latest.at(_path)), for (final (int at, String axis) in _axes.indexed) axis: jsonNumber(next[at] ?? 0)}),
        ),
      ),
      NumberRow(file, '$_path.yaw', label: 'Facing', step: 15, unit: 'degrees', placeholder: 'Same'),
      NumberRow(file, '$_path.pitch', label: 'Tilt', step: 15, unit: 'degrees', placeholder: 'Same'),
      SettingRow(
        file,
        '$_path.world',
        label: 'World',
        control: (String id) => WorldPicker(id: id, label: 'World', value: asString(to['world']), required: false, placeholder: 'Same', onChanged: (String? world) => file.latest.edit('$_path.world', world, step: 'change teleport')),
      ),
    ]);
  }
}

/// The points that may follow this one, each with its weight.
class NextPoints extends StatelessWidget implements SettingPlace {
  const NextPoints(this.file, this.index, {super.key});

  final FileContext file;
  final int index;

  String get _path => '\$.points[$index].next';

  @override
  Iterable<String> get places => <String>[_path];

  static const BoxStyle _line = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(WorkSize.gap), minWidth: Length.zero);
  static const BoxStyle _to = BoxStyle(grow: 1, basis: Length.zero, minWidth: Length.zero);
  static const BoxStyle _weight = BoxStyle(width: Length.px(56), shrink: 0);

  @override
  Widget build(BuildContext context) {
    final List<Object?> next = asList(file.at(_path));
    final int count = asList(file.at(r'$.points')).length;
    final RouteEdits edits = RouteEdits(file);
    final String? because = next.length >= routeMaxJunctions ? 'At most $routeMaxJunctions next points' : (count < 2 ? 'The route has one point' : null);
    return StyledBox(children: <Widget>[
      SettingRow(
        file,
        _path,
        label: 'Next points',
        tip: next.isEmpty ? 'The NPC walks on to the next point. Add some to pick one of them by weight instead.' : 'One of these follows instead of the next point. The number is its weight.',
        own: true,
        named: false,
        control: (String id) => Button.outline(
          id: id,
          label: 'Add',
          semanticLabel: 'Add next point',
          icon: ArcaneIcon.plus(size: IconSize.sm),
          tooltip: because,
          size: ButtonSize.sm,
          disabled: because != null,
          onPressed: () => edits.write(addRouteJunction(edits.route, index), 'add next point'),
        ),
      ),
      for (final (int at, Object? junction) in next.indexed)
        SettingRow(
          file,
          indexPath(_path, at),
          label: 'Next ${at + 1}',
          named: false,
          tools: <Widget>[
            IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Remove next point ${at + 1}', size: ButtonSize.iconSm, onPressed: () => edits.write(removeRouteJunction(edits.route, index, at), 'remove next point')),
          ],
          control: (String id) => StyledBox(styles: const <BoxStyle>[
            _line
          ], children: <Widget>[
            StyledBox(styles: const <BoxStyle>[
              _to
            ], children: <Widget>[
              PickField<int>(
                id: id,
                label: 'Next point ${at + 1}',
                value: asInt(asMap(junction)['to']),
                shown: asInt(asMap(junction)['to']) == null ? null : 'Point ${asInt(asMap(junction)['to'])! + 1}',
                picks: () => <Pick<int>>[
                  for (int point = 0; point < count; point++)
                    if (point != index) Pick<int>(point, 'Point ${point + 1}'),
                ],
                onPicked: (int to) => edits.write(setRouteJunction(edits.route, index, at, to: to), 'change next point'),
              ),
            ]),
            StyledBox(styles: const <BoxStyle>[
              _weight
            ], children: <Widget>[
              NumberField(
                label: 'Next point ${at + 1}, weight',
                value: asDouble(asMap(junction)['weight']),
                min: 1,
                max: routeMaxWeight.toDouble(),
                whole: true,
                placeholder: '1',
                onChanged: (double? weight) => edits.write(setRouteJunction(edits.route, index, at, weight: weight?.toInt()), 'change next point', coalesce: '$_path[$at].weight'),
              ),
            ]),
          ]),
        ),
    ]);
  }
}
