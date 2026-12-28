import 'dart:convert';

import 'package:block_stage/block_stage.dart';

import '../../frame/editor_scope.dart';
import '../../host/slots.dart' show StagePoint;
import '../../logic/gui/holo_piece.dart';
import '../../logic/gui/play/action_run.dart' show GuiClick;
import '../../logic/gui/play/world_visit.dart';
import '../../logic/gui/text_animation.dart' show animationReferences;
import '../../logic/offline/stage_event.dart';
import '../../mc/gui/holo_things.dart';
import '../../mc/gui/screen/hud_state.dart';
import '../../mc/scene/figure_models.dart';
import '../../mc/theatre/event_effects.dart';
import '../../mc/theatre/sample_person.dart';
import '../stage/playback.dart';
import '../stage/stage_controller.dart';
import '../stage/stage_pictures.dart';
import 'head_skins.dart';

/// A place on a stage that takes a press, for the keyboard and for the ring
/// around it.
typedef StageSpot = ({String id, String label, Iterable<Vector3> corners});

/// A hologram or a floating menu on a stage while somebody tries it. One clock
/// drives all of it: texts, motions, waits and effects.
abstract class WorldStage<V extends WorldVisit> {
  /// [still] waits for somebody to press Play.
  WorldStage(this.editor, this.changed, {required bool still}) : _wants = !still {
    stage
      ..clock.rate = 0
      ..moment = _moment;
    clock.addListener(_passed);
    editor.skins.addListener(stage.touch);
  }

  final Editor editor;

  /// Runs when what the page says about it has changed.
  final void Function() changed;

  late final StagePictures _pictures = StagePictures(editor, stage.touch);
  late final StageController stage = StageController(models: editor.models, pictures: (String id) => _pictures.of(id));
  final Playback clock = Playback();

  static const String key = 'visit';

  V? _visit;
  V get visit => _visit!;
  Map<String, HoloPiece> _pieces = const <String, HoloPiece>{};
  HoloGlide _glide = HoloGlide();
  Object? _stamp;
  FigureModels? _models;
  bool _waits = false, _glides = false, _opens = false;

  /// What of the file the picture leaves out.
  List<String> notes = const <String>[];

  /// The person lets the time pass; [_plays] is whether it does. It stands
  /// still by itself while nothing moves.
  bool _wants, _plays = false;

  /// Where the presses were, for the events that followed.
  final List<Vector3> _sources = <Vector3>[];
  Vector3 _pressed = Vector3.zero;

  /// Opens what the file says now at [tick].
  V begin(int tick);

  /// Takes the view to it.
  void aim({bool fresh = false});

  /// Puts what stands around it on the stage at [tick].
  void around(double tick);

  /// The middle of what was opened, and that of the player.
  Vector3 get middle;
  Vector3 get player;

  /// The places that take a press.
  List<StageSpot> get spots;

  void dispose() {
    editor.skins.removeListener(stage.touch);
    clock.dispose();
  }

  /// Shows the file anew. A [fresh] one is another file, which starts at 0.
  void show({bool fresh = false}) {
    if (fresh) _toStart();
    _open();
    aim(fresh: fresh);
    stage.touch();
    _go();
  }

  void _open() {
    _visit = begin(clock.tick.floor());
    _sources.clear();
    _glide = HoloGlide();
    _read();
  }

  void _read() {
    _pieces = visit.pieces;
    _stamp = visit.stamp;
    notes = <String>[
      ...holoPicture(_pieces, key: key, models: stage.figures).notes,
      for (final String each in animationReferences(jsonEncode(visit.json), visit.id))
        if (!visit.animations.containsKey(each)) 'The text animation $each is not in this workspace.',
    ];
  }

  Map<String, HoloPiece> get pieces => _pieces;

  /// What was opened as things of the stage, where they come to rest.
  List<StageThing> holoThings() => holoPicture(_pieces, key: key, models: stage.figures, time: 0, headSkin: _head).things;

  /// The corners of the piece in [slot] where it comes to rest, whether or not
  /// the stage has drawn it yet.
  List<Vector3> cornersOf(String slot) {
    final HoloPiece? piece = _pieces[slot];
    if (piece == null) return const <Vector3>[];
    final Eye eye = stage.camera.eye;
    return stage.corners(holoPicture(<String, HoloPiece>{slot: piece}, key: key, models: stage.figures, time: 0, headSkin: _head).things, yaw: eye.yaw, pitch: eye.pitch);
  }

  bool get _breathes => _pieces.values.any((HoloPiece each) => each is HoloEntity);

  /// Whether it moves for as long as it plays.
  bool get timed => visit.timed || _breathes;

  /// Whether the player is no longer where they opened it.
  bool get strays => false;

  // --- the time ----------------------------------------------------------------

  void _passed() {
    if (_visit == null || _opens) return;
    if (clock.playing != _plays) {
      _plays = _wants = clock.playing;
      changed();
    }
    final double now = clock.tick;
    final bool again = now.floor() < visit.tick;
    if (again) _open();
    final bool did = visit.passTo(now.floor()) || again;
    final bool other = did || visit.stamp != _stamp;
    if (other) _read();
    final bool glides = _glide.moves(now);
    if (other || glides || _glides || _breathes || _effects(now).isNotEmpty) stage.touch();
    _glides = glides;
    if (did) changed();
    if (clock.playing && !_goesOn(now)) _rest();
  }

  bool _goesOn(double now) =>
      _wants && timed || !visit.idle || visit.hovers || _glide.moves(now) || _effects(now).isNotEmpty || HudState.of(visit.events, now).moving;

  /// Lets the time pass until everything that was set off is over.
  void _go() {
    if (_plays || !_goesOn(clock.tick)) return;
    _plays = true;
    clock.play(editor.window);
  }

  void _rest() {
    _plays = false;
    clock.pause();
  }

  /// From the start once more.
  void again() {
    _toStart();
    _open();
    aim();
    stage.touch();
    _go();
    changed();
  }

  void _toStart() {
    _opens = true;
    clock.seek(0);
    _opens = _plays = false;
  }

  // --- the player ----------------------------------------------------------------

  /// Does [work] for a press at [at], and what comes of it.
  void act(void Function() work, {Vector3? at}) {
    _pressed = at ?? middle;
    work();
    _sound();
    _read();
    stage.touch();
    _go();
    changed();
  }

  void _sound() {
    while (_sources.length < visit.events.length) {
      _sources.add(_pressed);
    }
  }

  /// The player looks elsewhere. With the time at rest all of it is there at
  /// once.
  void looked(void Function() settle) {
    if (!visit.hovers) return;
    if (_wants) return _go();
    settle();
    _read();
    stage.touch();
  }

  /// The pointer is at [point], or has left. Answers whether a press there
  /// does something.
  bool point(StagePoint? point);

  /// The pointer went down at [point].
  void hold(StagePoint point) {}

  /// Presses what is at [point]. False when nothing is.
  bool press(StagePoint point, {bool right = false});

  /// Presses the spot [id].
  void pressSpot(String id, GuiClick how);

  /// The keyboard is at the spot [id].
  void lookAt(String? id) {}

  Ray3 rayAt(StagePoint point) {
    final StageFrame view = stage.view;
    return view.eye.rayThrough(point.x, point.y, view.width, view.height);
  }

  /// The slot of the piece under [point] and the row of its text.
  ({String slot, int? row})? pieceAt(StagePoint point) {
    final StageHit? hit = stage.pick(point.x, point.y);
    return hit == null || !hit.key.startsWith('$key/') ? null : (slot: hit.key.substring(key.length + 1), row: hit.row);
  }

  // --- the picture ---------------------------------------------------------------

  List<StageThing> _effects(double now) {
    _sound();
    final List<StageEvent> events = visit.events;
    return <StageThing>[
      for (int at = events.length - 1; at >= 0 && events[at].tick > now - effectTicks; at--)
        if (events[at].tick > now - effectLength(events[at]))
          ...eventEffects(
            events[at],
            key: 'fx/$at',
            at: events[at].kind == 'spawn-particle' ? (events[at].values['atPlayer'] == true ? player : middle) : _sources[at],
          ),
    ];
  }

  /// A player with their feet at [feet], as `player`.
  List<StageThing> person(
    Vector3 feet, {
    required double body,
    required double head,
    required double pitch,
    required double tick,
    ({double phase, double speed})? legs,
  }) => samplePerson(feet, models: stage.figures, body: body, head: head, pitch: pitch, tick: tick, legs: legs);

  /// Whether the server is asked for the skins of player heads, which is for a
  /// page and not for a picture.
  bool looksUpHeads = false;

  String? _head(String player) {
    final HeadSkins heads = HeadSkins.of(editor);
    return (looksUpHeads ? heads.of(player) : heads.known(player))?.textureId;
  }

  bool _moment(double _) {
    if (_visit == null) return false;
    final double now = clock.tick;
    stage.clock.seek(now);
    final bool arrives = !identical(stage.figures, _models), waited = _waits;
    final HoloPicture picture = holoPicture(_glide.at(_pieces, now), key: key, models: _models = stage.figures, time: now, headSkin: _head);
    _waits = picture.waits;
    stage
      ..stand(key, picture.things, undrawn: picture.undrawn)
      ..stand('fx', _effects(now));
    around(now);
    if (arrives || waited && !_waits) aim(fresh: arrives && !stage.touched);
    return false;
  }
}
