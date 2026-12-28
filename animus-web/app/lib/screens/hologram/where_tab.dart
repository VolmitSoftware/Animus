import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/file/file_editor.dart';
import '../../logic/gui/gui_expression.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/hologram_lines.dart' show shownCoordinate;
import '../../mc/npc/npc_neighbours.dart' show NpcPlace;
import '../../model/document_kind.dart';
import '../../parts/face.dart';
import '../../parts/form/setting_row.dart';
import '../../parts/gui/gui_rows.dart';
import '../../parts/gui/place_rows.dart';
import '../../parts/pick/name_picker.dart';
import '../../parts/pick/pick_field.dart';
import '../../parts/stage/stage_neighbours.dart' show npcPlaces;
import '../../state/editor_store.dart';
import '../../state/library.dart';

/// How far over the feet of an NPC a hologram hangs, which is over its name.
const double aboveNpc = 2.5;

/// Where a hologram hangs, who sees it, and how often it is drawn again.
class WhereTab extends StatelessWidget {
  const WhereTab(this.file, this.names, {super.key});

  final FileContext file;
  final ExpressionNames names;

  @override
  Widget build(BuildContext context) => StyledBox(children: <Widget>[
        openGroup(file, 'Where', const <String>[r'$.anchor', r'$.yaw', r'$.pitch', r'$.viewDistance', r'$.show'], () => <Widget>[
              if (!file.finding) AboveNpc(file),
              SettingRow(
                file,
                r'$.anchor.world',
                control: (String id) => WorldPicker(id: id, label: 'World', value: asString(file.at(r'$.anchor.world')), onChanged: (String? world) => file.latest.edit(r'$.anchor.world', world ?? '', step: 'change the world')),
              ),
              PlaceRow(file, r'$.anchor.position', label: 'Position', step: 0.5, world: true),
              _angle(r'$.yaw', 180),
              _angle(r'$.pitch', 90),
              NumberRow(file, r'$.viewDistance', unit: 'blocks', min: 1, standard: 48),
              GuiTextRow.condition(file, r'$.show', names: names),
            ]),
        if (file.advanced) _refresh(),
      ]);

  /// Copied from a player it has many digits. The field shows two of them.
  Widget _angle(String path, double most) => NumberRow(
        file,
        path,
        unit: '°',
        min: -most,
        max: most,
        step: 5,
        standard: 0,
        read: (double value) => shownCoordinate(value)!.toDouble(),
      );

  Widget _refresh() {
    final FileContext tidy = file.tidy(r'$.refresh');
    return partGroup(
      tidy,
      'Refresh',
      const <String>[r'$.refreshTicks', r'$.refresh'],
      () => <Widget>[
        NumberRow(tidy, r'$.refreshTicks', unit: 'ticks', whole: true, min: 1, max: 200, standard: 10),
        NumberRow(tidy, r'$.refresh.contentTicks', unit: 'ticks', whole: true, min: 0, placeholder: 'As Redraw'),
        NumberRow(tidy, r'$.refresh.visibilityTicks', unit: 'ticks', whole: true, min: 0, placeholder: 'As Redraw'),
        if (file.at(r'$.refresh.motionTicks') != null) NumberRow(tidy, r'$.refresh.motionTicks', unit: 'ticks', whole: true, min: 0, note: 'Not used yet'),
      ],
      depth: 0,
      startsOpen: file.at(r'$.refreshTicks') != null || asMap(file.at(r'$.refresh')).isNotEmpty,
    );
  }
}

/// Hangs the hologram over an NPC, once. It names the NPC for as long as it
/// hangs there.
class AboveNpc extends StatelessWidget {
  const AboveNpc(this.file, {super.key});

  final FileContext file;

  @override
  Widget build(BuildContext context) => Watch<List<LibraryEntry>>(
        read: (Editor editor) => editor.store.library(DocumentKind.npc),
        also: file.part(r'$.anchor'),
        builder: (BuildContext context, Editor editor, List<LibraryEntry> npcs) {
          final List<NpcPlace> places = npcPlaces(npcs);
          if (places.isEmpty) return const StyledBox();
          final JsonMap anchor = asMap(file.at(r'$.anchor'));
          final List<Object?> at = asList(anchor['position']);
          bool near(int axis, double value) => ((asDouble(at.elementAtOrNull(axis)) ?? double.infinity) - value).abs() < 0.01;
          final NpcPlace? now = places.where((NpcPlace each) => each.world == anchor['world'] && near(0, each.x) && near(1, each.y + aboveNpc) && near(2, each.z)).firstOrNull;
          LibraryEntry entryOf(NpcPlace place) => npcs.firstWhere((LibraryEntry each) => each.id == place.id);
          return WorkProperty(
            label: 'Above NPC',
            tip: 'Moves the hologram over the NPC once. It stays there when the NPC walks away. Text that goes along belongs to the Look tab of the NPC.',
            control: PickField<String>(
              label: 'Above NPC',
              placeholder: 'Pick an NPC',
              value: now?.id,
              shown: now?.name,
              leading: now == null ? null : FileFace(entryOf(now)),
              picks: () => <Pick<String>>[for (final NpcPlace each in places) Pick<String>(each.id, each.name, leading: FileFace(entryOf(each)), detail: file.advanced ? each.id : null, words: <String>[each.id])],
              onPicked: (String id) {
                final NpcPlace place = places.firstWhere((NpcPlace each) => each.id == id);
                final FileContext latest = file.latest;
                latest.edit(
                  r'$.anchor',
                  <String, Object?>{
                    ...asMap(latest.at(r'$.anchor')),
                    'world': place.world,
                    'position': <Object?>[jsonNumber(place.x), jsonNumber(place.y + aboveNpc), jsonNumber(place.z)],
                  },
                  step: 'move over ${place.name}',
                );
              },
            ),
          );
        },
      );
}
