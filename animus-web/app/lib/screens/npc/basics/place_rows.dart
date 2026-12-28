import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../../frame/editor_scope.dart';
import '../../../frame/file/file_editor.dart';
import '../../../logic/gui/gui_json.dart';
import '../../../logic/offline/new_documents.dart' show NpcSpot;
import '../../../logic/suggest/completion_sources.dart' show RegistryKind;
import '../../../logic/terrain/terrain_data.dart';
import '../../../logic/terrain/terrain_snap.dart';
import '../../../model/animus_document.dart';
import '../../../parts/form/setting_row.dart';
import '../../../parts/form/value_rows.dart' show MutedLine;
import '../../../parts/form/vector_field.dart';
import '../../../parts/pick/name_picker.dart';
import '../../../services/terrain/terrain_client.dart';
import '../../../services/terrain/terrain_link.dart';
import '../../../state/live_session.dart';

/// The rows of blocks that are read under and over the feet.
const int _below = 6, _height = 12;

double? _round(Object? value, int digits) => value is num ? double.parse(value.toStringAsFixed(digits)) : null;

/// The way that [yaw] looks: 0 is south and 90 is west.
String compassWord(double yaw) => const <String>['South', 'Southwest', 'West', 'Northwest', 'North', 'Northeast', 'East', 'Southeast'][((yaw % 360) / 45).round() % 8];

/// The world of `position`.
class WorldRow extends StatelessWidget implements SettingPlace {
  const WorldRow(this.file, {super.key});

  final FileContext file;

  @override
  Iterable<String> get places => const <String>[r'$.position.world'];

  @override
  Widget build(BuildContext context) => Watch<(bool,)>(
        read: (Editor editor) => (editor.names.sources.paired && !editor.names.sources.complete.contains(RegistryKind.world),),
        also: (file.key, file.part(r'$.position.world'), file.problemsAt(r'$.position.world').length, file.advanced),
        builder: (BuildContext context, Editor editor, (bool,) now) => SettingRow(
          file,
          r'$.position.world',
          warning: now.$1 ? 'Not checked: the server did not list its worlds' : null,
          control: (String id) => WorldPicker(id: id, label: 'World', value: asString(file.at(r'$.position.world')), onChanged: (String? world) => file.edit(r'$.position.world', world, step: 'change world')),
        ),
      );
}

/// Where its feet are, with what the ground of the server says about it.
class PositionRow extends StatefulWidget implements SettingPlace {
  const PositionRow(this.file, {super.key});

  final FileContext file;

  @override
  Iterable<String> get places => const <String>[r'$.position'];

  @override
  State<PositionRow> createState() => _PositionRowState();
}

class _PositionRowState extends State<PositionRow> {
  static const List<String> _axes = <String>['x', 'y', 'z'];

  /// The place that [_spot] was read for: the world and the block of the feet.
  String? _for;
  TerrainSpot? _spot;
  bool _asking = false;

  FileContext get _file => widget.file;

  @override
  void initState() => TerrainLink.addListener(_linkChanged);

  @override
  void dispose() => TerrainLink.removeListener(_linkChanged);

  void _linkChanged() {
    if (!mounted) return;
    setState(() {
      _for = null;
      _spot = null;
    });
  }

  /// Reads the ground at the feet once for each block.
  void _read(TerrainClient client, String world, int x, int y, int z) {
    final String place = '$world|$x|$y|$z';
    if (place == _for) return;
    _for = place;
    _spot = null;
    unawaited(_load(client, place, world, x, y, z));
  }

  Future<void> _load(TerrainClient client, String place, String world, int x, int y, int z) async {
    try {
      final (TerrainSurfaceTile?, TerrainSlice?) read = await (
        client.surface(world, terrainFloorDiv(x, terrainTileSize), terrainFloorDiv(z, terrainTileSize)),
        client.slice(world, terrainFloorDiv(x, 16), terrainFloorDiv(z, 16), y - _below, _height),
      ).wait;
      if (mounted && _for == place) setState(() => _spot = TerrainSpot(read.$1, read.$2));
    } on Object {
      // Without an answer nothing is said about the ground.
    }
  }

  ({TerrainIssue issue, int? ground})? _stand(JsonMap position) {
    final TerrainClient? client = TerrainLink.client;
    final String world = asString(position['world']) ?? '';
    final double? x = asDouble(position['x']), y = asDouble(position['y']), z = asDouble(position['z']);
    if (client == null || world.isEmpty || x == null || y == null || z == null) return null;
    _read(client, world, x.floor(), y.floor(), z.floor());
    return switch (_spot) {
      null => null,
      final TerrainSpot spot => terrainStand(spot, x, y, z),
    };
  }

  static String _says(TerrainIssue issue, int? ground) => <String>[
        switch (issue) {
          TerrainIssue.inside => 'Its feet are inside a block',
          TerrainIssue.below => 'It stands below the ground',
          TerrainIssue.floating => 'No floor within $terrainMaxHover blocks under it',
          TerrainIssue.water => 'It stands in water',
        },
        if (ground != null) 'The ground here is at Y $ground',
      ].join('. ');

  void _write(List<double?> next) {
    final JsonMap latest = asMap(_file.latest.at(r'$.position'));
    // Shown to two places, so a number that nobody touched keeps the rest.
    final Map<String, Object?> moved = <String, Object?>{
      for (final (int at, String axis) in _axes.indexed)
        if (next[at] != null && next[at] != _round(latest[axis], 2)) '\$.position.$axis': jsonNumber(next[at]!),
    };
    if (moved.isNotEmpty) _file.editAll(moved, step: 'move', coalesce: r'$.position');
  }

  Future<void> _useMine(LiveSession session) async {
    setState(() => _asking = true);
    final NpcSpot? spot = await session.adminSpot();
    if (!mounted) return;
    setState(() => _asking = false);
    if (spot == null) {
      _file.editor.toasts.say('The server does not know where you are. Join it with the account that paired this editor', tone: WorkTone.warning);
      return;
    }
    num cut(double value) => jsonNumber(_round(value, 2)!);
    _file.editAll(<String, Object?>{
      r'$.position.world': spot.world,
      r'$.position.x': cut(spot.x),
      r'$.position.y': cut(spot.y),
      r'$.position.z': cut(spot.z),
      r'$.position.yaw': cut(spot.yaw),
    }, step: 'move to you');
  }

  @override
  Widget build(BuildContext context) => Watch<(LiveSession?, bool)>(
        read: (Editor editor) => (editor.session, editor.session?.online ?? false),
        also: (_file.key, _file.part(r'$.position'), _file.problemsAt(r'$.position').map((Diagnostic each) => '${each.path} ${each.message}').join('\n'), _file.advanced, _file.wanted, _spot, _asking, TerrainLink.client),
        builder: (BuildContext context, Editor editor, (LiveSession?, bool) now) => _row(now.$1, online: now.$2),
      );

  Widget _row(LiveSession? session, {required bool online}) {
    final JsonMap position = asMap(_file.at(r'$.position'));
    final ({TerrainIssue issue, int? ground})? stand = _stand(position);
    final int? ground = stand?.ground;
    final bool canStand = ground != null && ground != asDouble(position['y'])?.floor();
    return SettingRow(
      _file,
      r'$.position',
      own: true,
      fault: _axisProblem(),
      warning: stand == null ? null : _says(stand.issue, ground),
      note: session != null && _file.advanced && TerrainLink.client == null ? 'Not checked: no terrain from the server' : null,
      wide: _file.phone,
      control: (String id) => StyledBox(styles: const <BoxStyle>[
        _column
      ], children: <Widget>[
        VectorField(
          id: id,
          label: 'Position',
          step: .5,
          values: <double?>[for (final String axis in _axes) _round(position[axis], 2)],
          settles: (double typed) => _round(typed, 2)!,
          onChanged: _write,
        ),
        if (canStand || session != null)
          StyledBox(styles: const <BoxStyle>[
            _acts
          ], children: <Widget>[
            if (canStand) Button.outline(label: 'Stand on the ground', size: ButtonSize.sm, onPressed: () => _file.edit(r'$.position.y', ground, step: 'stand on the ground')),
            if (session != null) Button.outline(label: 'Use my position', loadingLabel: 'Asking the server', size: ButtonSize.sm, loading: _asking, disabled: !online, onPressed: () => unawaited(_useMine(session))),
          ]),
      ]),
    );
  }

  static const BoxStyle _column = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(WorkSize.gap), minWidth: Length.zero, width: Length.full);
  static const BoxStyle _acts = BoxStyle(display: BoxDisplay.flex, wrap: true, columnGap: Length.px(WorkSize.gap), rowGap: Length.px(WorkSize.gap));

  /// The other parts of the place have rows of their own.
  String? _axisProblem() {
    for (final String axis in _axes) {
      final Diagnostic? found = _file.problemsAt('\$.position.$axis').firstOrNull;
      if (found != null) return problemWords(_file, found);
    }
    return null;
  }
}

/// A number of degrees of `position`, shown to one place.
class AngleRow extends StatelessWidget implements SettingPlace {
  const AngleRow(this.file, this.path, {this.label, this.compass = false, this.min, this.max, this.standard, super.key});

  final FileContext file;
  final String path;
  final String? label;

  /// Says the way that it looks beside the number.
  final bool compass;
  final double? min, max;

  /// What counts while there is none. Without it one is needed.
  final double? standard;

  @override
  Iterable<String> get places => <String>[path];

  @override
  Widget build(BuildContext context) {
    final double? value = asDouble(file.at(path));
    return NumberRow(
      file,
      path,
      label: label,
      min: min,
      max: max,
      step: compass ? 15 : 5,
      unit: '°',
      standard: standard,
      required: standard == null,
      read: (double stored) => _round(stored, 1)!,
      tools: <Widget>[if (compass && value != null) MutedLine(compassWord(value))],
    );
  }
}

/// X, Y and Z of a place whose name has a row of its own.
class AxesRow extends StatelessWidget implements SettingPlace {
  const AxesRow(this.file, this.path, {required this.label, super.key});

  final FileContext file;
  final String path, label;

  @override
  Iterable<String> get places => <String>['$path.x'];

  String? _problem() {
    for (final String axis in const <String>['y', 'z']) {
      final Diagnostic? found = file.problemsAt('$path.$axis').firstOrNull;
      if (found != null) return problemWords(file, found);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final JsonMap place = asMap(file.at(path));
    return SettingRow(
      file,
      '$path.x',
      label: label,
      fault: _problem(),
      wide: file.phone,
      control: (String id) => VectorField(
        id: id,
        label: label,
        step: .5,
        values: <double?>[for (final String axis in const <String>['x', 'y', 'z']) asDouble(place[axis])],
        onChanged: (List<double?> next) => file.editAll(<String, Object?>{
          for (final (int at, String axis) in const <String>['x', 'y', 'z'].indexed)
            if (next[at] case final double number) '$path.$axis': jsonNumber(number),
        }, step: changeStep(label), coalesce: path),
      ),
    );
  }
}
