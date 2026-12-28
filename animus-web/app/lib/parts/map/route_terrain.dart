/// Terrain under the route map: the surface tiles under it, as pictures for
/// the ground below the lines, and what the editor knows there for snapping
/// placed points onto a standable block and flagging points and legs.
/// Tiles load lazily: the whole grid while it needs at most
/// [routeTerrainMaxTiles], else the tiles along the route (the NPC, every
/// point and the legs between them), at most [routeTerrainMaxTiles].
library;

import 'dart:async';

import '../../host/pixels.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/npc/route_model.dart';
import '../../logic/plural.dart';
import '../../logic/terrain/terrain_data.dart';
import '../../logic/terrain/terrain_path.dart';
import '../../logic/terrain/terrain_snap.dart';
import '../../logic/terrain/terrain_volume.dart';
import '../../mc/terrain/terrain_tile_image.dart';
import '../../services/model_pack.dart';
import '../../services/terrain/terrain_assets.dart';
import '../../services/terrain/terrain_client.dart';
import '../../services/terrain/terrain_link.dart';

/// The most tiles the grid loads.
const int routeTerrainMaxTiles = 64;

/// How far beside the route a wide grid loads terrain, blocks.
const int routeTerrainCorridor = 24;

/// A tile of ground: its lowest block and its picture from above.
typedef RouteTile = ({int x, int z, Pixels picture});

/// The route editor's terrain: surface tiles in view, plus the block window
/// of the 3D view when it is open.
final class RouteTerrain implements TerrainLookup {
  RouteTerrain(this._pack, this._onChanged) {
    TerrainLink.addListener(_linkChanged);
  }

  final ModelPack _pack;
  final void Function() _onChanged;

  /// Raised whenever what the grid draws or checks may have changed, so a
  /// map that skips rebuilds can tell.
  int revision = 0;

  void _changed() {
    revision++;
    _onChanged();
  }

  final Map<(int, int), TerrainSurfaceTile> _tiles = <(int, int), TerrainSurfaceTile>{};
  final Map<String, Pixels> _pictures = <String, Pixels>{};
  final Set<(int, int)> _asked = <(int, int)>{};
  String? _covered;
  String? _world;
  TerrainClient? _client = TerrainLink.client;

  TerrainVolume? _volume;

  /// Block states from the 3D view, which win over the surface.
  TerrainVolume? get volume => _volume;
  set volume(TerrainVolume? next) {
    if (identical(next, _volume)) return;
    _volume = next;
    revision++;
  }

  /// True when the grid is too wide to fill and terrain loads along the
  /// route only.
  bool alongPath = false;

  /// True when even the route needs more than [routeTerrainMaxTiles].
  bool truncated = false;

  void dispose() => TerrainLink.removeListener(_linkChanged);

  void _linkChanged() {
    final TerrainClient? client = TerrainLink.client;
    if (!identical(client, _client)) {
      _client = client;
      _asked.clear();
      _covered = null;
    }
    _changed();
  }

  bool get available => TerrainLink.client != null && _world != null;

  /// Starts loading the tiles under [bounds] in [world], or along [path]
  /// when the grid is wider than the cap.
  void cover(String? world, RouteBounds bounds, TerrainPath path) {
    if (world != _world) {
      _world = world;
      _tiles.clear();
      _asked.clear();
      _covered = null;
      _volume = null;
      revision++;
    }
    final TerrainClient? client = TerrainLink.client;
    if (client == null || world == null) return;
    final String key = '${bounds.minX},${bounds.minZ},${bounds.maxX},${bounds.maxZ}|${path.signature}';
    if (key == _covered) return;
    _covered = key;
    final ({List<(int, int)> tiles, bool alongPath, bool truncated}) grid =
        terrainGridTiles(path, bounds.minX, bounds.minZ, bounds.maxX, bounds.maxZ, radius: routeTerrainCorridor, maxTiles: routeTerrainMaxTiles);
    alongPath = grid.alongPath;
    truncated = grid.truncated;
    for (final (int tx, int tz) in grid.tiles) {
      if (!_asked.add((tx, tz))) continue;
      unawaited(() async {
        final TerrainAssets assets = await TerrainAssets.load(_pack);
        final TerrainSurfaceTile? tile = await client.surface(world, tx, tz);
        if (world != _world) return;
        if (tile == null) {
          _asked.remove((tx, tz));
          return;
        }
        _pictures[tile.hash] ??= Pixels(terrainTileSize, terrainTileSize, terrainTileRgba(tile, assets.colorOf));
        _tiles[(tx, tz)] = tile;
        _changed();
      }().catchError((Object _) {
        if (world == _world) _asked.remove((tx, tz));
      }));
    }
  }

  @override
  TerrainColumn? column(int x, int z) => _tiles[(terrainFloorDiv(x, terrainTileSize), terrainFloorDiv(z, terrainTileSize))]?.at(x, z);

  @override
  String? state(int x, int y, int z) => _volume?.stateAt(x, y, z);

  /// The standable y for a point placed at [x], [z], near [nearY]; null
  /// without terrain there.
  int? snap(double x, double z, double nearY) => available ? terrainSnapY(this, x.floor(), z.floor(), nearY.round()) : null;

  /// [route] with node [index] of [key] at [x], [z] and, when the terrain
  /// there is known, on its standable block.
  JsonMap placed(JsonMap route, String key, int index, double x, double z) {
    final JsonMap moved = moveRouteNode(route, key, index, x, z);
    final RouteSpec spec = RouteSpec(route);
    final List<RouteEntry> entries = key == 'guides' ? spec.guides : spec.points;
    final RouteEntry? node = index < entries.length ? entries[index] : null;
    final int? y = node is RouteNode ? snap(x, z, node.y) : null;
    return y == null ? moved : setRouteNodeField(moved, key, index, 'y', y);
  }

  /// The loaded tiles inside [bounds], one pixel per block.
  List<RouteTile> tiles(RouteBounds bounds) => available
      ? <RouteTile>[
          for (final TerrainSurfaceTile tile in _tiles.values)
            if (tile.minX < bounds.maxX && tile.minX + terrainTileSize > bounds.minX && tile.minZ < bounds.maxZ && tile.minZ + terrainTileSize > bounds.minZ)
              (x: tile.minX, z: tile.minZ, picture: _pictures[tile.hash]!),
        ]
      : const <RouteTile>[];

  /// Each placed point's problem, by its index in `points` or `guides`.
  Map<(String, int), TerrainIssue> issues(RouteSpec spec) {
    if (!available) return const <(String, int), TerrainIssue>{};
    final Map<(String, int), TerrainIssue> out = <(String, int), TerrainIssue>{};
    for (final (String key, List<RouteEntry> entries) in <(String, List<RouteEntry>)>[('points', spec.points), ('guides', spec.guides)]) {
      for (int index = 0; index < entries.length; index++) {
        if (entries[index] case final RouteNode node) {
          final TerrainIssue? issue = terrainCheckPoint(this, node.x.floor(), node.y.round(), node.z.floor());
          if (issue != null) out[(key, index)] = issue;
        }
      }
    }
    return out;
  }

  /// Links whose straight walk over the surface is too steep, with where.
  Map<(int, int), (int, int, int)> steepLinks(RouteSpec spec) {
    if (!available || spec.order == 'wander') return const <(int, int), (int, int, int)>{};
    return <(int, int), (int, int, int)>{
      for (final (int a, int b) in spec.links)
        if (terrainSteepStep(this, spec.positionOf(a)!.x.floor(), spec.positionOf(a)!.z.floor(), spec.positionOf(b)!.x.floor(), spec.positionOf(b)!.z.floor())
            case final (int, int, int) step)
          (a, b): step,
    };
  }

  /// What the ground has against each place, and against the way on from it.
  Map<(String, int), List<String>> warnings(RouteSpec spec) {
    final Map<(String, int), List<String>> out = <(String, int), List<String>>{
      for (final MapEntry<(String, int), TerrainIssue> issue in issues(spec).entries) issue.key: <String>['${issue.value.text[0].toUpperCase()}${issue.value.text.substring(1)}'],
    };
    for (final MapEntry<(int, int), (int, int, int)> link in steepLinks(spec).entries) {
      final (int from, int to) = link.key;
      final (int x, int z, int up) = link.value;
      final int points = spec.points.length;
      (out[from < points ? ('points', from) : ('guides', from - points)] ??= <String>[]).add('The way to ${to < points ? 'point' : 'guide'} ${to + 1} ${up > 0 ? 'climbs' : 'drops'} ${countOf(up.abs(), 'block')} at $x, $z');
    }
    return out;
  }

  /// The grid's line about its terrain, or null.
  String? note() {
    if (_world == null) return null;
    final String absence = TerrainLink.absence;
    if (absence.isNotEmpty) return absence;
    if (truncated) return 'Terrain shows along the start of the route and at every point: the whole route needs more than $routeTerrainMaxTiles tiles.';
    if (alongPath) return 'Terrain shows along the route: the grid is too wide to fill.';
    return null;
  }
}

/// Where the 3D view centres: the picked point, the first point, the NPC.
(double, double, double) routeFocus(RouteSpec spec, (String, int)? picked, (double, double, double)? origin) {
  if (picked != null) {
    final List<RouteEntry> entries = picked.$1 == 'guides' ? spec.guides : spec.points;
    final RouteEntry? entry = picked.$2 < entries.length ? entries[picked.$2] : null;
    if (entry is RouteNode) return (entry.x, entry.y, entry.z);
  }
  final RouteNode? first = spec.placed.firstOrNull;
  if (first != null) return (first.x, first.y, first.z);
  return origin ?? (0, 64, 0);
}
