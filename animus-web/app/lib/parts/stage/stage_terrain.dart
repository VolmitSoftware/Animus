/// Terrain for one stage: whether it shows, its radius, the blocks loaded
/// along a path (a place by default) and what the stage says about it: one
/// short line under the canvas and the details for its tip. Only without a
/// paired server does the stage keep its grass patch silently. A failed
/// load is remembered for its place and not retried until [retry], a new
/// client or another place.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:block_stage/block_stage.dart' show Bounds3, Ground, Vector3;

import '../../logic/motion/voxel.dart' show VoxelWorld;
import '../../logic/terrain/terrain_access.dart';
import '../../logic/terrain/terrain_path.dart';
import '../../services/model_pack.dart';
import '../../services/terrain/terrain_client.dart';
import '../../services/terrain/terrain_link.dart';
import 'terrain_window.dart';

final class StageTerrain {
  StageTerrain(this._pack, this._changed, {this.radius = 16}) {
    TerrainLink.addListener(_linkChanged);
    _pack.addListener(_packChanged);
  }

  final ModelPack _pack;
  final void Function() _changed;
  late final TerrainWindow _window = TerrainWindow(_pack);
  bool on = true;
  int radius;
  TerrainWindowResult? result;
  bool loading = false;
  String? _failure;
  bool _failedWithoutPack = false;
  String? _place;
  String? _world;
  (String, Vector3, TerrainPath?)? _at;
  TerrainClient? _client = TerrainLink.client;

  void dispose() {
    TerrainLink.removeListener(_linkChanged);
    _pack.removeListener(_packChanged);
    _window.cancel();
  }

  /// The model pack arrived after a failed load (the stage's Retry): try
  /// the terrain again.
  void _packChanged() {
    if (_failedWithoutPack && _pack.data != null) retry();
  }

  /// True when the stage can offer the Terrain switch: a paired server
  /// whose terrain this pairing may read.
  bool get available => TerrainLink.client != null;

  /// A new or lost client reloads the window; other status changes only
  /// redraw the line.
  void _linkChanged() {
    final TerrainClient? client = TerrainLink.client;
    if (!identical(client, _client)) {
      _client = client;
      _place = null;
      _failure = null;
      _again();
    }
    _changed();
  }

  void _again() {
    final (String, Vector3, TerrainPath?)? at = _at;
    if (at != null) show(at.$1, at.$2, path: at.$3);
  }

  /// Turns the terrain on or off.
  void toggle(bool value) {
    on = value;
    _place = null;
    _again();
    _changed();
  }

  /// Loads the terrain within [value] blocks.
  void setRadius(int value) {
    if (value == radius) return;
    radius = value;
    _again();
    _changed();
  }

  /// Forgets a failed load and tries its place again.
  void retry() {
    _failure = null;
    _failedWithoutPack = false;
    _place = null;
    _again();
    _changed();
  }

  /// Loads the blocks along [path] in [world] (the place [origin] when
  /// null) when they are not loaded yet. The land's origin is the block that
  /// holds [origin].
  void show(String? world, Vector3 origin, {TerrainPath? path}) {
    _at = world == null ? null : (world, origin, path);
    _world = world;
    final TerrainClient? client = TerrainLink.client;
    if (!on || client == null || world == null) {
      _window.cancel();
      if (result != null || loading) {
        result = null;
        loading = false;
        _place = null;
        _changed();
      }
      return;
    }
    final TerrainPath along = path ?? TerrainPath.point(origin.x, origin.y, origin.z);
    final String place = '$world|${origin.x}|${origin.y}|${origin.z}|${along.signature}|$radius';
    // The same place again, loaded, loading or failed: nothing to do. A
    // failure stays until Retry, so a missing pack is asked for once.
    if (place == _place) return;
    _place = place;
    loading = true;
    _failure = null;
    unawaited(_window
        .load(client, world, terrainPathPlan(along, radius: radius), origin: (origin.x.floor(), origin.y.floor(), origin.z.floor()), onPart: (TerrainWindowResult part) {
      if (place != _place) return;
      result = part;
      _changed();
    }).then((TerrainWindowResult? loaded) {
      if (loaded == null || place != _place) return;
      result = loaded;
      loading = false;
      _changed();
    }, onError: (Object error) {
      if (place != _place) return;
      _failure = '$error';
      _failedWithoutPack = _pack.failure != null;
      loading = false;
      _changed();
    }));
  }

  /// What the stage says about its terrain: [near] names what to stand
  /// near ("this NPC"). Null with the terrain off or nothing to say.
  TerrainLine? line({String near = 'this NPC'}) {
    // Without the model pack the stage says so itself.
    if (!on || _pack.failure != null) return null;
    // The footer has the state of the connection.
    if (TerrainLink.absence == terrainOffline) return null;
    final TerrainWindowResult? shown = result;
    final String? world = _world;
    return terrainLine(
      TerrainFacts(
        absence: TerrainLink.absence,
        failure: _failure,
        loading: loading && shown == null,
        worldUnloaded: world != null && (TerrainLink.client?.worldUnloaded(world) ?? false),
        chunks: shown?.chunks ?? 0,
        unloaded: shown?.unloaded ?? 0,
        forbidden: shown?.forbidden ?? 0,
        truncated: shown?.truncated ?? false,
        fullStates: shown?.fullStates ?? true,
      ),
      near: near,
    );
  }

  /// Whether the server gave any of it. A world that is not loaded and chunks
  /// out of reach come as nothing at all.
  bool get _landed => on && (result?.volume.chunks.isNotEmpty ?? false);

  /// The land that shows, or null for grass.
  Ground? get ground => _landed ? result!.ground : null;

  /// The same for what walks there, once all of it has come.
  VoxelWorld? get voxels => _landed && !loading ? result!.voxels : null;

  /// Where the stage camera may pan: the loaded chunks, relative to the
  /// stage origin, with room around them; null without terrain.
  Bounds3? get bounds {
    final TerrainWindowResult? shown = on ? result : null;
    final (String, Vector3, TerrainPath?)? at = _at;
    if (shown == null || at == null || shown.volume.chunks.isEmpty) return null;
    const double room = 32;
    double minX = -room, minZ = -room, maxX = room, maxZ = room;
    for (final (int cx, int cz) in shown.volume.chunks) {
      minX = math.min(minX, cx * 16 - at.$2.x);
      minZ = math.min(minZ, cz * 16 - at.$2.z);
      maxX = math.max(maxX, cx * 16 + 16 - at.$2.x);
      maxZ = math.max(maxZ, cz * 16 + 16 - at.$2.z);
    }
    return Bounds3(Vector3(minX, -room * 2, minZ), Vector3(maxX, room * 2, maxZ));
  }
}
