import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/npc/named_places.dart';
import '../../../logic/npc/npc_display.dart' show shownNumber;
import '../../../parts/form/ordered_rows.dart' show OrderedItem;
import '../../../parts/form/setting_row.dart';
import '../../../parts/gui/named_rows.dart';
import '../../../parts/pick/name_picker.dart';
import '../../../parts/row_fact.dart';
import 'place_rows.dart';

/// The most places that one NPC can name of a kind.
const int _most = 64;

/// Directions that a behavior turns the NPC to, by their name.
class FacingRows extends StatelessWidget implements SettingPlace {
  const FacingRows(this.file, {super.key});

  final FileContext file;

  @override
  Iterable<String> get places => const <String>[r'$.poses'];

  @override
  Widget build(BuildContext context) => NamedRows(
        file,
        r'$.poses',
        label: 'Named facings',
        noun: 'facing',
        nothing: 'No named facings',
        max: _most,
        refuses: (String to) => placeNameProblem(to, null, ''),
        blank: (JsonMap now) => _last(withNewFacing(now, asDouble(file.latest.at(r'$.position.yaw')) ?? 0)),
        item: (String name, Object? value) {
          final JsonMap place = asMap(value);
          final double? yaw = asDouble(place['yaw']);
          final String path = childPath(r'$.poses', name);
          return OrderedItem(
            name,
            marks: <Widget>[if (yaw != null) RowFact('${compassWord(yaw)}, ${shownNumber(yaw, digits: 1)}°')],
            body: () => WorkProperties(depth: 1, children: <Widget>[
              AngleRow(file, '$path.yaw', label: 'Facing', compass: true),
              AngleRow(file, '$path.pitch', label: 'Head tilt', min: -90, max: 90, standard: 0),
            ]),
          );
        },
      );
}

/// Places that a behavior sends the NPC to, by their name.
class AnchorRows extends StatelessWidget implements SettingPlace {
  const AnchorRows(this.file, {super.key});

  final FileContext file;

  @override
  Iterable<String> get places => const <String>[r'$.anchors'];

  @override
  Widget build(BuildContext context) => NamedRows(
        file,
        r'$.anchors',
        label: 'Anchors',
        noun: 'anchor',
        nothing: 'No anchors',
        max: _most,
        refuses: (String to) => placeNameProblem(to, null, ''),
        blank: (JsonMap now) => _last(withNewAnchor(now, _here())),
        item: (String name, Object? value) {
          final JsonMap place = asMap(value);
          final String path = childPath(r'$.anchors', name);
          return OrderedItem(
            name,
            marks: <Widget>[RowFact(<String>[for (final String axis in const <String>['x', 'y', 'z']) shownNumber(asDouble(place[axis]) ?? 0)].join(' ') + (asString(place['world']) == null ? '' : ', ${place['world']}'))],
            body: () => WorkProperties(depth: 1, children: <Widget>[
              AxesRow(file, path, label: 'Position'),
              SettingRow(
                file,
                '$path.world',
                label: 'World',
                control: (String id) => WorldPicker(id: id, label: 'World', value: asString(place['world']), required: false, placeholder: "The NPC's world", onChanged: (String? world) => file.edit('$path.world', world, step: 'change world of an anchor')),
              ),
            ]),
          );
        },
      );

  ({num x, num y, num z}) _here() {
    final JsonMap position = asMap(file.latest.at(r'$.position'));
    return (x: asDouble(position['x']) ?? 0.5, y: asDouble(position['y']) ?? 64, z: asDouble(position['z']) ?? 0.5);
  }
}

/// The name and the value that were added to [places].
(String, Object?) _last(JsonMap places) => (places.keys.last, places.values.last);
