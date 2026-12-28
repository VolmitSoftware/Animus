import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/combat_forms.dart';
import '../../../logic/npc/route_usage.dart' show RouteUserPlace, routeUserPlace;
import '../../../logic/words.dart' show inSentence;
import '../../../model/document_kind.dart';
import '../../../parts/form/ordered_rows.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/form/vector_field.dart';
import '../../../parts/map/map_field.dart';
import '../../../parts/numbered_words.dart';
import '../../../parts/pick/name_picker.dart' show WorldPicker;
import 'combat_form.dart';

/// The NPC on a small map, with the name it goes by.
(String, double, double)? _npcOf(FileContext file) {
  final (double, double, double)? at = file.kind == DocumentKind.npc ? routeUserPlace(file.document.json).origin : null;
  return at == null ? null : (file.editor.actions.nameOf(file.kind, file.id), at.$1, at.$3);
}

/// A new place after [last], or where the NPC stands.
JsonMap _fresh(FileContext file, {JsonMap? last}) {
  final RouteUserPlace? npc = last == null && file.kind == DocumentKind.npc ? routeUserPlace(file.latest.document.json) : null;
  return <String, Object?>{...newCombatLocation(near: last, origin: npc?.origin), 'world': ?npc?.world};
}

/// The world of a place and its numbers.
class SpotForm extends StatelessWidget {
  const SpotForm(this.file, this.path, {this.depth = 0, super.key});

  final FileContext file;
  final String path;
  final int depth;

  @override
  Widget build(BuildContext context) => WorkProperties(depth: depth, children: <Widget>[
        SettingRow(
          file,
          '$path.world',
          label: 'World',
          control: (String id) => WorldPicker(id: id, label: 'World', value: asString(file.at('$path.world')), onChanged: (String? world) => file.edit('$path.world', world, step: 'change world')),
        ),
        VectorRow(file, path, label: 'Position'),
      ]);
}

/// One place that may be missing, on a small map.
class SpotRow extends StatelessWidget implements SettingPlace {
  const SpotRow(this.form, this.place, {super.key});

  final ModuleForm form;
  final String place;

  @override
  Iterable<String> get places => <String>[form.at(place)];

  static const BoxStyle _start = BoxStyle(display: BoxDisplay.flex);
  static const BoxStyle _map = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(6)));

  void _put(JsonMap? next, String step, {bool held = false}) => form.write(place, next, step, coalesce: held ? form.at(place) : null);
  JsonMap get _latest => asMap(form.readLatest(place));

  @override
  Widget build(BuildContext context) {
    final Object? raw = form.read(place);
    if (raw != null && raw is! JsonMap) return form.kept(place);
    final String label = form.words(place).label, name = inSentence(label);
    final (double, double)? at = combatLocationXZ(raw);
    const String tip = 'Where it runs to.';
    if (raw == null) {
      return SettingRow(
        form.file,
        form.at(place),
        label: label,
        tip: tip,
        control: (String id) => StyledBox(styles: const <BoxStyle>[
          _start
        ], children: <Widget>[
          Button(id: id, label: 'Set $name', icon: ArcaneIcon.mapPin(size: IconSize.sm), variant: ButtonVariant.outline, size: ButtonSize.sm, onPressed: () => _put(_fresh(form.file), 'set $name')),
        ]),
      );
    }
    // The place itself is the Position row below, which problems jump to.
    return StyledBox(children: <Widget>[
      WorkProperty(
        label: label,
        tip: tip,
        control: StyledBox.text(placeWords(raw), styles: const <BoxStyle>[BoxStyle(tabularFigures: true)]),
        tools: <Widget>[IconButton(icon: ArcaneIcon.x(size: IconSize.sm), tooltip: 'Remove $name', size: ButtonSize.iconSm, onPressed: () => _put(null, 'remove $name'))],
      ),
      if (at != null)
        StyledBox(styles: const <BoxStyle>[
          _map
        ], children: <Widget>[
          MapField(
            id: 'map-return',
            label: label,
            origin: _npcOf(form.file),
            points: <MapPoint>[MapPoint(label, at.$1, at.$2)],
            onMoved: (int _, double x, double z) => _put(placeCombatLocation(_latest, x, z), 'move $name'),
            onNudged: (int _, double dx, double dz) => _put(nudgeCombatLocation(_latest, dx, dz), 'move $name', held: true),
            onRemoved: (int _) => _put(null, 'remove $name'),
          ),
        ]),
      SpotForm(form.file, form.at(place), depth: 1),
    ]);
  }
}

/// "world 12, 64, -8".
String placeWords(Object? place) {
  final JsonMap map = asMap(place);
  final String numbers = <String>[for (final String axis in const <String>['x', 'y', 'z']) map[axis] is num ? jsonNumber(((map[axis]! as num) * 100).roundToDouble() / 100).toString() : '?'].join(', ');
  return <String>[?asString(map['world']), numbers].join(' ');
}

/// Several places in an order, on one small map.
class SpotList extends StatefulWidget implements SettingPlace {
  const SpotList(this.form, this.place, {required this.max, super.key});

  final ModuleForm form;
  final String place;
  final int max;

  @override
  Iterable<String> get places => <String>[form.at(place)];

  @override
  State<SpotList> createState() => _SpotListState();
}

class _SpotListState extends State<SpotList> {
  int? _picked;

  static const BoxStyle _map = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(6)));

  ModuleForm get _form => widget.form;
  List<Object?> get _latest => asList(_form.readLatest(widget.place));

  void _put(int index, JsonMap next, {bool held = false}) => _form.file.latest.edit('${_form.at(widget.place)}[$index]', next, step: 'move point', coalesce: held ? '${widget.place}[$index]' : null);

  @override
  Widget build(BuildContext context) {
    final Object? raw = _form.read(widget.place);
    if (raw != null && raw is! List<Object?>) return _form.kept(widget.place);
    final List<Object?> spots = asList(raw);
    final String path = _form.at(widget.place), label = _form.words(widget.place).label;
    // Only a place with both numbers can stand on the map.
    final List<int> shown = <int>[for (final (int index, Object? spot) in spots.indexed) if (combatLocationXZ(spot) != null) index];
    final int picked = _picked == null ? -1 : shown.indexOf(_picked!);
    return StyledBox(children: <Widget>[
      if (shown.isNotEmpty)
        StyledBox(styles: const <BoxStyle>[
          _map
        ], children: <Widget>[
          MapField(
            id: 'map-respawn',
            label: 'Respawn points',
            origin: _npcOf(_form.file),
            picked: picked < 0 ? null : picked,
            points: <MapPoint>[
              for (final int index in shown)
                if (combatLocationXZ(spots[index]) case (final double x, final double z)) MapPoint('Point ${index + 1}', x, z, sign: '${index + 1}'),
            ],
            onPicked: (int? at) => setState(() => _picked = at == null ? null : shown[at]),
            onMoved: (int at, double x, double z) => _put(shown[at], placeCombatLocation(asMap(_latest[shown[at]]), x, z)),
            onNudged: (int at, double dx, double dz) => _put(shown[at], nudgeCombatLocation(asMap(_latest[shown[at]]), dx, dz), held: true),
            onRemoved: (int at) => _form.file.latest.edit(path, _latest.length == 1 ? null : (<Object?>[..._latest]..removeAt(shown[at])), step: 'remove point'),
          ),
        ]),
      OrderedRows(
        _form.file,
        path,
        label: label,
        noun: 'point',
        max: widget.max,
        nothing: 'It comes back where it stands',
        also: _form.file.advanced,
        blank: () => _fresh(_form.file, last: _latest.isEmpty ? null : asMap(_latest.last)),
        item: (int index, Object? spot) => OrderedItem(
          'Point ${index + 1}',
          content: NumberedWords(index + 1, placeWords(spot)),
          body: spot is! JsonMap ? null : () => SpotForm(_form.file, '$path[$index]', depth: 1),
        ),
      ),
    ]);
  }
}
