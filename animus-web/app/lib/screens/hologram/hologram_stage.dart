import 'package:block_stage/block_stage.dart' hide StageFrame;

import '../../host/slots.dart' show StagePoint;
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/gui_text.dart' show guiPlainText;
import '../../logic/gui/holo_piece.dart';
import '../../logic/gui/hologram_layout.dart' show hologramSlack;
import '../../logic/gui/play/action_run.dart' show GuiClick;
import '../../logic/gui/play/hologram_visit.dart';
import '../../logic/motion/place.dart';
import '../../logic/npc/group_model.dart' show npcGroups;
import '../../mc/npc/npc_neighbours.dart' show NpcPlace;
import '../../mc/npc/npc_picture.dart';
import '../../mc/npc/npc_skin.dart';
import '../../mc/npc/npc_with_rig.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/game_colors.dart';
import '../../parts/gui/tried_window.dart' show windowsOf;
import '../../parts/gui/world_stage.dart';
import '../../parts/stage/stage_neighbours.dart' show npcPlaces;
import '../../parts/stage/stage_pictures.dart';
import '../../parts/stage/stage_terrain.dart';
import '../../state/editor_store.dart' show StoreLibrary;
import '../../state/workspace_repository.dart';
import '../preview/npc_figure.dart' show StageLayers;
import '../preview/npc_subject.dart';
import '../preview/worn_skin.dart';

/// Which lines of a hologram show.
typedef ShownPart = ({String? page, int? variant});

/// Who a hologram hangs over, and where from its feet.
typedef _Below = ({NpcSubject npc, Vector3 lift});

/// A hologram where its file has it: over the land of the server, or over a
/// lawn, with the NPC below it or a player beside it.
final class HologramStage extends WorldStage<HologramVisit> {
  HologramStage(super.editor, super.changed, {required super.still});

  late final StageTerrain terrain = StageTerrain(editor.models, _moved, radius: _layers.radius)..on = _layers.terrain;
  late final WornSkin _skin = WornSkin(editor, stage.touch);

  StageLayers get _layers => StageLayers.of(editor);

  String? _id;
  JsonMap _json = const <String, Object?>{};
  Map<String, JsonMap> _animations = const <String, JsonMap>{};
  ShownPart _part = (page: null, variant: null);

  _Below? _below;
  NpcRig? _rig;
  NpcPicture? _figure;

  /// Without a choice a player stands where no NPC does.
  bool? _beside;
  bool get playerBeside => _beside ?? _below == null;

  set playerBeside(bool value) {
    _beside = value;
    aim();
    stage.touch();
    changed();
  }

  /// How high it hangs over the lawn, and how far beside it the player is.
  static const double _high = 2, _aside = 1.2;

  /// How far below a hologram its NPC may stand, and how far off.
  static const double _deep = 4, _off = 1;

  void open(String id, JsonMap json, {required ShownPart part, required Map<String, JsonMap> animations, required WorkspaceSnapshot? files}) {
    final bool fresh = id != _id;
    _id = id;
    _json = json;
    _part = part;
    _animations = animations;
    _below = _over(files) ?? _near(files);
    final NpcSubject? npc = _below?.npc;
    _rig = npc?.rig?.json is JsonMap ? NpcRig(npc!.rig!.json! as JsonMap, resources: npc.files!.resources, textureId: StagePictures.nameOf) : null;
    _opens = true;
    terrain.show(asString(asMap(json['anchor'])['world']), _world);
    _opens = false;
    show(fresh: fresh);
  }

  bool _opens = false;

  @override
  HologramVisit begin(int tick) {
    final Vector3 at = _anchor;
    return HologramVisit(
      _id!,
      _json,
      find: windowsOf(editor),
      animations: _animations,
      page: _part.page,
      variant: _part.variant,
      tick: tick,
      at: Place(at.x, at.y, at.z),
    );
  }

  @override
  void dispose() {
    terrain.dispose();
    super.dispose();
  }

  // --- where it is -------------------------------------------------------------

  /// The land has changed, so everything has another place.
  void _moved() {
    if (_opens || _id == null) return;
    show();
    changed();
  }

  Vector3 get _written {
    final List<Object?> at = asList(asMap(_json['anchor'])['position']);
    double axis(int index) => asDouble(at.elementAtOrNull(index)) ?? 0;
    return Vector3(axis(0), axis(1), axis(2));
  }

  /// Its anchor in the world: over the NPC that takes it along, or as written.
  Vector3 get _world => switch (_below) {
    (:final NpcSubject npc, :final Vector3 lift) => Vector3(npc.home.$1, npc.home.$2, npc.home.$3) + lift,
    null => _written,
  };

  /// The place in the world where the stage has its zero.
  Vector3 get _origin {
    final Vector3 at = _world;
    final double foot = terrain.ground != null ? at.y.floorToDouble() : _below?.npc.home.$2 ?? at.y - _high;
    return Vector3(at.x.floorToDouble(), foot, at.z.floorToDouble());
  }

  Vector3 get _anchor => _world - _origin;

  /// The first NPC that shows it as its own.
  _Below? _over(WorkspaceSnapshot? files) {
    if (files == null) return null;
    for (final AnimusDocument each in files.documents) {
      if (each.kind != DocumentKind.npc || !_mayBind(asMap(each.json))) continue;
      final NpcSubject npc = NpcSubject(each.id, asMap(each.json), files);
      final JsonMap bound = _bound(npc.json);
      if (bound['id'] != _id) continue;
      final List<Object?> offset = asList(bound['offset']);
      double axis(int index, double otherwise) => asDouble(offset.elementAtOrNull(index)) ?? otherwise;
      return (npc: npc, lift: Vector3(axis(0, 0), axis(1, _tall(npc) + _overHead), axis(2, 0)));
    }
    return null;
  }

  static const double _overHead = 0.6;

  static JsonMap _bound(JsonMap npc) => asMap(asMap(asMap(npc['modules'])['animus:gui'])['hologram']);
  bool _mayBind(JsonMap npc) => _bound(npc)['id'] == _id || npcGroups(npc).isNotEmpty;
  static double _tall(NpcSubject npc) => npcPicture(npc.look, motionOf(npc.look)).height;

  /// The NPC it was hung over.
  _Below? _near(WorkspaceSnapshot? files) {
    final String? world = asString(asMap(_json['anchor'])['world']);
    if (files == null || world == null) return null;
    final Vector3 at = _written;
    NpcPlace? below;
    double nearest = _off;
    for (final NpcPlace each in npcPlaces(editor.store.library(DocumentKind.npc))) {
      if (each.world != world || each.y > at.y || at.y - each.y > _deep) continue;
      final double off = Vector3(each.x - at.x, 0, each.z - at.z).length;
      if (off >= nearest) continue;
      nearest = off;
      below = each;
    }
    final AnimusDocument? file = below == null ? null : files.document(DocumentKind.npc, below.id);
    if (file == null) return null;
    final NpcSubject npc = NpcSubject(file.id, asMap(file.json), files);
    return (npc: npc, lift: at - Vector3(npc.home.$1, npc.home.$2, npc.home.$3));
  }

  // --- who is there ------------------------------------------------------------

  double get _yaw => asDouble(_json['yaw']) ?? 0;

  /// To the right of whoever reads it.
  Vector3? get _stand {
    final Vector3 at = _anchor, side = vectorOf(lookAlong(_yaw - 90, 0)) * _aside;
    final Vector3 foot = Vector3(at.x + side.x, 0, at.z + side.z);
    final Ground? land = terrain.ground;
    if (land == null) return foot;
    final BlockHit? hit = land.meets(Ray3(Vector3(foot.x, at.y + 1, foot.z), const Vector3(0, -1, 0)), furthest: 16);
    return hit == null ? null : Vector3(foot.x, at.y + 1 - hit.distance, foot.z);
  }

  static const double _middle = 1;

  @override
  Vector3 get player => (_stand ?? _anchor) + const Vector3(0, _middle, 0);

  @override
  Vector3 get middle => _anchor;

  List<StageThing> _person(double tick) {
    final Vector3? at = playerBeside ? _stand : null;
    if (at == null) return const <StageThing>[];
    final Vector3 way = _anchor - at - const Vector3(0, 1.62, 0);
    final double pitch = Eye.towards(Vector3.zero, way).pitch;
    return person(at, body: _yaw + 50, head: _yaw + 90, pitch: pitch, tick: tick);
  }

  List<StageThing> _npc(double tick) {
    final NpcSubject? npc = _below?.npc;
    if (npc == null) return const <StageThing>[];
    final Vector3 feet = Vector3(npc.home.$1, npc.home.$2, npc.home.$3) - _origin;
    final NpcSkinChoice skin = _skin.choose(npc);
    final NpcPicture picture = _figure = npcWithRig(
      npc.look,
      motionOf(npc.look).copyWith(place: Place(feet.x, feet.y, feet.z)),
      models: stage.figures,
      skin: skin,
      rig: _rig,
      time: tick,
    );
    return picture.things;
  }

  @override
  void around(double tick) => stage
    ..land = terrain.ground
    ..reach = terrain.bounds
    ..stand('player', _person(tick))
    ..stand('npc', _npc(tick), undrawn: _figure?.undrawn ?? const <Never>[])
    ..stand('press', <StageThing>[
      if (_boxOf(_down ?? _aimed) case final Bounds3 box)
        StageLines.box('press', box, colour: _down == null ? GameColors.box : GameColors.pressed, width: _down == null ? 1.5 : 3),
    ]);

  @override
  void aim({bool fresh = false}) {
    final double yaw = _yaw + 168;
    final List<StageThing> own = holoThings();
    stage.aim(
      <Vector3>[
        ...stage.corners(<StageThing>[...own, ..._person(0), ..._npc(0)], yaw: yaw, pitch: 4),
        _anchor - Vector3(0, _anchor.y, 0),
      ],
      yaw: yaw,
      pitch: 4,
      subject: stage.corners(own, yaw: yaw, pitch: 4),
      fresh: fresh,
    );
  }

  // --- the player --------------------------------------------------------------

  Map<String, HoloBox> get _boxes => <String, HoloBox>{
    for (final MapEntry<String, HoloPiece> each in pieces.entries)
      if (each.value case final HoloBox box) each.key: box,
  };

  static Bounds3 _bounds(HoloBox box, [double slack = 0]) {
    final double half = box.width / 2 + slack;
    return Bounds3(vectorOf(box.at) - Vector3(half, slack, half), vectorOf(box.at) + Vector3(half, box.height + slack, half));
  }

  Bounds3? _boxOf(String? slot) => switch (_boxes[slot]) {
    final HoloBox box => _bounds(box),
    null => null,
  };

  String? _aimed, _down;

  /// The box that the press of a player along [ray] counts for, and where.
  ({String slot, Vector3 at})? _hit(Ray3 ray) {
    ({String slot, Vector3 at})? nearest;
    double least = double.infinity;
    _boxes.forEach((String slot, HoloBox box) {
      final double? far = ray.meets(_bounds(box, hologramSlack));
      if (far == null || far >= least) return;
      least = far;
      nearest = (slot: slot, at: ray.at(ray.meets(_bounds(box)) ?? far));
    });
    return nearest;
  }

  void _light({String? aimed, String? down}) {
    if (aimed == _aimed && down == _down) return;
    _aimed = aimed;
    _down = down;
    stage.touch();
  }

  @override
  bool point(StagePoint? point) {
    final String? over = point == null ? null : _hit(rayAt(point))?.slot;
    _light(aimed: over);
    return over != null;
  }

  @override
  void hold(StagePoint point) => _light(aimed: _aimed, down: _hit(rayAt(point))?.slot);

  @override
  bool press(StagePoint point, {bool right = false}) {
    final ({String slot, Vector3 at})? hit = _hit(rayAt(point));
    _light(aimed: hit?.slot);
    if (hit == null) return false;
    act(
      () => visit.click(GuiClick.of(shift: point.shift, right: right)),
      at: hit.at,
    );
    return true;
  }

  @override
  void pressSpot(String id, GuiClick how) => act(() => visit.click(how), at: _boxOf(id)?.center);

  @override
  void lookAt(String? id) => _light(aimed: id);

  @override
  List<StageSpot> get spots {
    final List<String> rows = switch (pieces['text']) {
      final HoloText text => <String>[for (final String row in text.text.split('\n')) guiPlainText(row).trim()],
      _ => const <String>[],
    };
    String label(int? row) {
      final String words = row == null ? rows.where((String each) => each.isNotEmpty).join(', ') : rows.elementAtOrNull(row) ?? '';
      return words.isEmpty ? (row == null ? 'the hologram' : 'line ${row + 1}') : words;
    }

    return <StageSpot>[
      for (final MapEntry<String, HoloBox> each in _boxes.entries)
        (id: each.key, label: label(each.key.contains(':') ? int.tryParse(each.key.split(':').last) : null), corners: _bounds(each.value).corners),
    ];
  }

  /// The line of the shown lines under [point].
  int? lineAt(StagePoint point) => switch (pieceAt(point)) {
    (:final String slot, :final int? row) => visit.lineAt(row: row, slot: slot),
    null => null,
  };
}
