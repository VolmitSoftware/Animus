import 'dart:math' as math;

import 'package:block_stage/block_stage.dart';

import '../../frame/editor_scope.dart' hide Place;
import '../../host/slots.dart' show StagePoint;
import '../../logic/gui/gui_json.dart';
import '../../logic/gui/text_animation.dart' show workspaceAnimations;
import '../../logic/motion/effect_place.dart';
import '../../logic/motion/place.dart';
import '../../logic/quest/quest_marks.dart' show QuestMark;
import '../../logic/terrain/terrain_path.dart' show TerrainPath;
import '../../mc/npc/bound_hologram.dart';
import '../../mc/npc/npc_picture.dart' show placeOf, vectorOf;
import '../../mc/scene/figure_models.dart';
import '../../mc/theatre/event_effects.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/gui/head_skins.dart';
import '../../parts/stage/stage_controller.dart';
import '../../parts/stage/stage_pictures.dart';
import '../../parts/stage/stage_terrain.dart';
import '../../state/workspace_repository.dart';
import '../preview/worn_skin.dart';
import 'town_figure.dart';
import 'town_person.dart';
import 'town_place.dart';
import 'town_run.dart';

/// The town as the player sees it: he walks on the land, and everybody stands
/// where the run has him.
final class TownView {
  TownView(this._editor) {
    stage
      ..walker = walker
      ..clock.rate = 0;
  }

  final Editor _editor;

  /// So many have their texts, their holograms and marks; as many more as
  /// [_most] allows are bodies only.
  static const int _whole = 24, _most = 60;

  /// Blocks around the player that a server is asked for, and how far he goes
  /// before it is asked again.
  static const int _radius = 24;
  static const double _further = 8;

  late final StagePictures _pictures = StagePictures(_editor, stage.touch);
  late final StageController stage = StageController(models: _editor.models, pictures: (String id) => _pictures.of(id));
  late final WalkRig walker = WalkRig(feet: Vector3.zero, solids: _solids);
  late final StageTerrain terrain = StageTerrain(_editor.models, stage.touch, radius: _radius);
  late final WornSkin _skin = WornSkin(_editor, _dressed);

  TownRun? _run;
  final Map<TownPerson, TownFigure> _figures = <TownPerson, TownFigure>{};
  Set<String> _drawn = <String>{};
  int _skins = 0;
  Vector3 _origin = Vector3.zero;
  Place? _asked;

  /// Skins have arrived.
  void _dressed() {
    _skins++;
    stage.touch();
  }

  void follow() => _editor.skins.addListener(_dressed);
  void leave() => _editor.skins.removeListener(_dressed);

  /// Shows [run], with the player where it has him.
  void show(TownRun run) {
    _run = run;
    _figures.clear();
    _pictures.files = run.files;
    _corner = run.feet;
    _origin = _zero(run);
    walker.stand(vectorOf(run.feet) - _origin, yaw: run.yaw, pitch: run.pitch);
    _asked = null;
  }

  /// Where the town began. An edit that moves somebody leaves the rest where
  /// it is.
  Place _corner = Place.zero;

  /// The place in the world where the stage has its zero. The grass lies at
  /// it, and a server's land has whole blocks.
  Vector3 _zero(TownRun run) =>
      Vector3(_corner.x.floorToDouble(), terrain.ground == null ? run.plan.ground : run.plan.ground.floorToDouble(), _corner.z.floorToDouble());

  // --- the land --------------------------------------------------------------------

  void _lands(TownRun run) {
    final Place at = run.feet;
    if (_asked == null || at.flatDistance(_asked!) > _further) {
      _asked = at;
      terrain.show(run.world.isEmpty ? null : run.world, _origin, path: TerrainPath.point(at.x, at.y, at.z));
    }
    final Ground? land = terrain.ground;
    final Vector3 zero = _zero(run);
    if (!identical(land, stage.land) || zero != _origin) {
      final bool turns = zero != _origin || (land == null) != (stage.land == null);
      final Vector3 feet = walker.feet + _origin - zero;
      stage.land = land;
      run.plain = land == null;
      _origin = zero;
      _ground = null;
      if (turns) walker.stand(land == null ? Vector3(feet.x, 0, feet.z) : _above(land, feet));
    }
    // While more of it comes, the old blocks lead the way.
    if (land == null || terrain.voxels != null) run.land = terrain.voxels;
    final (List<TownSpot>, FigureModels?) grass = (run.plan.raised, stage.figures);
    if (_ground == grass) return;
    _ground = grass;
    stage.stand('grass', <StageThing>[
      if (grass.$2 case final FigureModels models)
        for (final (int at, TownSpot each) in grass.$1.indexed) _patch('grass/$at', models, vectorOf(each.place) - _origin),
    ]);
  }

  (List<TownSpot>, FigureModels?)? _ground;

  /// Where a player at [feet] has room in [land]: out of the blocks he would
  /// stand in.
  static Vector3 _above(Ground land, Vector3 feet) {
    Vector3 at = feet;
    for (int tries = 0; tries < 48; tries++) {
      double top = at.y;
      final Bounds3 body = Bounds3(at + const Vector3(-.3, .01, -.3), at + const Vector3(.3, 1.8, .3));
      for (final Bounds3 each in land.solidsIn(body)) {
        if (_meet(each, body)) top = math.max(top, each.max.y);
      }
      if (top == at.y) break;
      at = Vector3(at.x, top, at.z);
    }
    return at;
  }

  static bool _meet(Bounds3 a, Bounds3 b) =>
      a.min.x < b.max.x && a.max.x > b.min.x && a.min.y < b.max.y && a.max.y > b.min.y && a.min.z < b.max.z && a.max.z > b.min.z;

  /// Grass three blocks wide under somebody who stands in the air at [feet].
  static Figure _patch(String key, FigureModels models, Vector3 feet) {
    final ModelPieces grass = models.block('grass_block');
    return Figure(
      key,
      place: Matrix4.translation(Vector3(feet.x.floorToDouble() - 1, feet.y - 1, feet.z.floorToDouble() - 1)),
      pressable: false,
      parts: <FigurePart>[
        for (int x = 0; x < 3; x++)
          for (int z = 0; z < 3; z++) ...grass.parts('$x/$z', Matrix4.translation(Vector3(x * 1.0, 0, z * 1.0))),
      ],
    );
  }

  static const double _far = 4096;

  /// What the player bumps into. Where no block is known, and on a seat, the
  /// air carries him.
  Iterable<Bounds3> _solids(Bounds3 area) {
    final Vector3 feet = walker.feet;
    Bounds3 floor(double top) => Bounds3(Vector3(-_far, top - 1, -_far), Vector3(_far, top, _far));
    if (_run?.seat != null) return <Bounds3>[floor(feet.y)];
    if (stage.land case final Ground land) {
      return <Bounds3>[...land.solidsIn(area), if (land.surfaceBelow(feet.x, feet.z, feet.y + 1) == null) floor(feet.y)];
    }
    return <Bounds3>[
      floor(0),
      for (final TownSpot each in _run?.plan.raised ?? const <TownSpot>[])
        if (vectorOf(each.place) - _origin case final Vector3 at)
          Bounds3(Vector3(at.x.floorToDouble() - 1, at.y - 1, at.z.floorToDouble() - 1), Vector3(at.x.floorToDouble() + 2, at.y, at.z.floorToDouble() + 2)),
    ];
  }

  // --- the player ------------------------------------------------------------------

  /// Tells the run where the player has gone, or puts him where it sends him.
  void meets(TownRun run) {
    if (run.sent case final TownStand to) {
      run.sent = null;
      final Vector3 at = vectorOf(to.place) - _origin;
      walker.stand(stage.land == null ? at : _above(stage.land!, at), yaw: to.yaw, pitch: 0);
      run
        ..yaw = to.yaw
        ..feet = placeOf(walker.feet + _origin);
      return;
    }
    final Eye eye = walker.eye;
    run
      ..yaw = wrapDegrees(eye.yaw)
      ..pitch = eye.pitch.clamp(-90, 90)
      ..sneaks = walker.sneaks;
    if (run.seat == null) run.feet = placeOf(walker.feet + _origin);
  }

  /// Walks to somebody, up to where a press reaches him.
  void walkTo(TownPerson person) => walker.walkTo(vectorOf(person.place + Place(0, person.tall * .7, 0)) - _origin);

  // --- the picture ------------------------------------------------------------------

  /// Puts everything where it is at [now], the tick of the run and a part of
  /// the next one.
  void draw(TownRun run, double now) {
    final double part = (now - run.tick).clamp(0, 1).toDouble();
    walker.calm = stage.calm;
    stage
      ..clock.seek(now)
      ..dayTime = run.time + part;
    _lands(run);
    if (run.seat case final TownSeat seat) {
      if (seat.on.seatSeen(part) case final Place at) walker.stand(vectorOf(at) - _origin);
    }
    final Map<TownPerson, double> away = <TownPerson, double>{
      for (final TownPerson each in run.people)
        if (each.shows) each: each.distance,
    };
    final List<TownPerson> near = away.keys.toList()..sort((TownPerson a, TownPerson b) => away[a]!.compareTo(away[b]!));
    _figures.removeWhere((TownPerson each, TownFigure _) => !run.people.contains(each));
    final Map<String, QuestMark> marks = run.quests.marks;
    final Set<String> drawn = <String>{};
    for (final (int at, TownPerson each) in near.take(_most).indexed) {
      final TownFigure figure = _figures[each] ??= TownFigure(_editor, each, _skin, _dressed);
      drawn.add(figure.key);
      stage.stand(
        figure.key,
        figure.things(
          now,
          part,
          origin: _origin,
          models: stage.figures,
          land: stage.land,
          skins: _skins,
          whole: at < _whole,
          mark: marks[each.local],
          headSkin: _head,
        ),
      );
    }
    for (final String each in _drawn.difference(drawn)) {
      stage.stand(each, const <StageThing>[]);
    }
    _drawn = drawn;
    stage
      ..stand('fx', _effects(run))
      ..stand('hologram', _hanging(run, now));
  }

  String? _head(String player) => HeadSkins.of(_editor).of(player)?.textureId;

  Iterable<StageThing> _effects(TownRun run) sync* {
    for (final TownEffect each in run.effects) {
      final TownPerson? of = each.of;
      final Vector3 at = each.event.values['at'] != null
          ? vectorOf(each.at)
          : vectorOf(effectPlace(each.at, of?.tall ?? 1.8, height: asDouble(each.event.values['height'])));
      yield* eventEffects(
        each.event,
        key: 'fx/${each.id}',
        at: at - _origin,
        size: of == null ? const Vector3(.6, 1.8, .6) : Vector3(of.wide, of.tall, of.wide),
      );
    }
  }

  // --- holograms with a place of their own -------------------------------------------

  (WorkspaceSnapshot, String)? _hung;
  List<(Vector3, BoundHologram)> _holograms = const <(Vector3, BoundHologram)>[];

  Iterable<StageThing> _hanging(TownRun run, double now) sync* {
    if (_hung != (run.files, run.world)) {
      _hung = (run.files, run.world);
      _pictures.files = run.files;
      _holograms = _own(run);
    }
    for (final (int at, (Vector3 place, BoundHologram hologram)) in _holograms.indexed) {
      if ((place - vectorOf(run.feet)).length > townViewDistance) continue;
      yield* hologram.at(now, feet: place - _origin, height: 0, key: 'hologram/$at', models: stage.figures, headSkin: _head).things;
    }
  }

  static List<(Vector3, BoundHologram)> _own(TownRun run) {
    final Set<String> bound = <String>{for (final TownPerson each in run.people) ?each.npc.hologram?.id};
    final Map<String, JsonMap> animations = workspaceAnimations(run.files.documents);
    return <(Vector3, BoundHologram)>[
      for (final AnimusDocument each in run.files.documents)
        if (each.kind == DocumentKind.hologram && !bound.contains(each.id))
          if (asMap(asMap(each.json)['anchor']) case final JsonMap anchor when anchor['world'] == run.world)
            if (asList(anchor['position']) case <Object?>[final num x, final num y, final num z])
              (
                Vector3(x.toDouble(), y.toDouble(), z.toDouble()),
                BoundHologram(each.id, asMap(each.json), find: run.find, animations: animations, offset: Place.zero),
              ),
    ];
  }

  /// Who is under a place of the picture.
  TownPerson? personAt(StagePoint point) {
    final StageHit? hit = stage.pick(point.x, point.y);
    if (hit == null || hit.key.isEmpty) return null;
    for (final TownFigure each in _figures.values) {
      if (hit.key == each.key || hit.key.startsWith('${each.key}/')) return each.person;
    }
    return null;
  }

  /// Whom a press with a key means: the nearest one ahead, or one further away
  /// who is much closer to the middle of the picture.
  TownPerson? before(TownRun run) {
    final Vector3 eye = vectorOf(run.eye), ahead = walker.eye.forward;
    TownPerson? best;
    double least = double.infinity;
    for (final TownPerson each in run.people) {
      if (!each.shows) continue;
      final Vector3 way = vectorOf(each.place + Place(0, each.tall / 2, 0)) - eye;
      final double aside = math.acos(way.normalized.dot(ahead).clamp(-1, 1)) / degree;
      if (aside > _aside) continue;
      final double far = way.length * (1 + aside / 15);
      if (far < least) (best, least) = (each, far);
    }
    return best;
  }

  static const double _aside = 35;
}
