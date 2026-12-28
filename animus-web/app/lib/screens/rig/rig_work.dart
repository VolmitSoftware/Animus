import 'dart:math' as math;
import 'dart:typed_data';

import 'package:arcane_ui/arcane_ui.dart' show PageWindow;
import 'package:block_stage/block_stage.dart' show StageHit, StageThing, Vector3;

import '../../frame/editor_scope.dart' hide Place;
import '../../frame/file/file_editor.dart' show FileContext;
import '../../logic/diagnostic_text.dart' show problemSentence;
import '../../logic/gui/gui_json.dart' show JsonStep, asDouble, asMap;
import '../../logic/motion/movement.dart' show MovementSettings, maximumSpeed;
import '../../logic/motion/place.dart';
import '../../logic/offline/document_fixes.dart' show parseJsonPath;
import '../../logic/rig_edit.dart';
import '../../logic/rig_gizmo_edit.dart';
import '../../logic/rig_sampler.dart' hide Vector3;
import '../../mc/npc/npc_look.dart';
import '../../mc/npc/npc_picture.dart';
import '../../mc/rig/rig_picture.dart';
import '../../mc/rigs/mc_body_sizes.g.dart' show mcBodySizes;
import '../../mc/scene/figure_models.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/stage/clip_play.dart';
import '../../parts/stage/playback.dart';
import '../../parts/stage/stage_controller.dart';
import '../../parts/stage/stage_pictures.dart';
import '../../state/workspace_repository.dart' show WorkspaceSnapshot;
import '../preview/npc_subject.dart';
import 'rig_open.dart';

/// What is picked in a rig and how it is shown, for parts of the page that
/// follow it.
typedef RigPicks = ({String? bone, String? alone, int? track, (int, int)? key, int? event, GizmoMode mode, TrackTarget channel, String body, bool playing, bool idle, double speed, String? fault, String notes, String folded, String? fresh});

/// What the stage, the timeline and the dock of one rig share. It stays while
/// the page is open, so an animation opens with the view and the bone that
/// the one before had.
final class RigWork {
  RigWork._(this._editor, this.rigId);

  static final Expando<Map<String, RigWork>> _kept = Expando<Map<String, RigWork>>('rigs');

  static RigWork of(Editor editor, String rigId) {
    final Map<String, RigWork> all = _kept[editor] ??= <String, RigWork>{};
    // Files of another workspace can have the same ids.
    return all['${editor.store.workspace?.id} $rigId'] ??= RigWork._(editor, rigId);
  }

  final Editor _editor;
  final String rigId;

  PageWindow get window => _editor.window;

  late final StagePictures _pictures = StagePictures(_editor, stage.touch);
  late final StageController stage = StageController(models: _editor.models, pictures: (String id) => _pictures.of(id))..moment = _moment;
  late final Playback player = Playback()..addListener(_playerMoved);

  /// What plays; null when nothing does, or it cannot.
  Clip? get clip => _clips[player];
  static final Expando<Clip> _clips = Expando<Clip>('clips');

  late final ClipPlay _play = ClipPlay(player);
  bool _started = false, _wasPlaying = false, _idle = false;
  String? _bone, _alone, _under;
  Set<String>? _shownBones;
  int? _track, _event;
  (int, int)? _key;
  GizmoMode _mode = GizmoMode.move;
  TrackTarget _channel = TrackTarget.rotation;
  String _body = 'minecraft:player';
  String? _fault;
  String _notes = '';

  AnimusDocument? _rigDocument, _animationDocument;
  JsonMap _rig = const <String, Object?>{};
  JsonMap? _animation;
  Clip? _idleClip;

  /// The clip whose end led to the idle one.
  Clip? _ended;
  Rig? _bones;
  Object? _shown;
  (String?, String)? _framed;
  FigureModels? _models;
  bool _waits = false;
  int _pages = 0;

  /// Copies that a handle changes while it is dragged.
  JsonMap? _dragRig, _dragAnimation;

  Map<String, BonePose> poses = const <String, BonePose>{};

  /// Where the feet are. They leave the middle while the rig walks.
  Vector3 _feet = Vector3.zero;

  /// Where [pose] has its joint on the stage.
  Vector3 placeOf(BonePose pose) => originOf(pose.model) + _feet;

  RigPicks get picks => (bone: _bone, alone: _alone, track: _track, key: _key, event: _event, mode: _mode, channel: _channel, body: _body, playing: player.playing, idle: _idle, speed: player.speed, fault: _fault, notes: _notes, folded: _folded.join('\n'), fresh: _fresh);

  /// Bones whose children do not show in the tree.
  final Set<String> _folded = <String>{};

  /// The bone that was just added, which gets its name first.
  String? _fresh;

  String? get bone => _bone;

  /// The bone under the pointer.
  String? get under => _under;

  /// The bone that shows without the rest of the rig, with those that hang
  /// from it.
  String? get alone => _alone;
  bool shows(String bone) => _shownBones?.contains(bone) ?? true;

  GizmoMode get mode => _mode;
  int? get track => _track;

  /// The rig and the animation on the stage, with a drag that goes on.
  JsonMap get rig => _dragRig ?? _rig;
  JsonMap? get animation => _dragAnimation ?? _animation;
  bool get drags => _dragRig != null || _dragAnimation != null;

  /// The playhead in ticks. It rests at the end while the idle animation
  /// takes over.
  double get time => _idle ? _ticksOf(_animation) : player.tick;

  /// How long the open animation is, in ticks.
  double get length => _ticksOf(_animation);

  static double _ticksOf(JsonMap? animation) => switch (animation?['durationTicks']) { final num ticks => ticks.toDouble(), _ => 0 };

  final List<void Function()> _followers = <void Function()>[];

  /// Follows the playhead, which moves with every frame.
  void follow(void Function() listener) => _followers.add(listener);

  void leave(void Function() listener) => _followers.remove(listener);

  void _change(void Function() edit) => _editor.view.change(edit);

  /// A page with this rig is there; it plays only as long.
  void attach() => _pages++;

  void detach() {
    if (--_pages > 0) return;
    // Nobody can see the playback, so nothing is told about its end.
    _builds = true;
    player.pause();
    _builds = false;
    _wasPlaying = false;
    _idle = false;
  }

  /// Takes what the files say now. Drawn anew only when that is new.
  void show(RigOpen open) {
    _lead(open);
    final AnimusDocument? rig = open.rigDocument, animation = open.animation?.document;
    final Map<String, Uint8List>? resources = _editor.store.workspace?.resources;
    final AnimusDocument? idle = _idleOf(open);
    final Object inputs = (identityHashCode(rig), identityHashCode(animation), identityHashCode(idle), identityHashCode(resources));
    if (inputs == _shown) return;
    _shown = inputs;
    final bool other = animation?.id != _animationDocument?.id;
    _rigDocument = rig;
    _animationDocument = animation;
    _rig = open.rigJson;
    _animation = open.animationJson;
    _idleClip = _clipOf(idle?.json);
    _bones = _rigOf(_rig);
    final Clip? clip = _clipOf(_animation);
    // The page is being built from this, so the parts that follow the stage
    // and the playhead hear of it afterwards.
    _builds = true;
    if (other) {
      _load(clip);
      _play.clear();
      _feet = Vector3.zero;
      _idle = false;
      _track = null;
      _key = null;
      _event = null;
    } else if (!_idle) {
      _load(clip, keeps: true);
    }
    _keepPicks();
    _compose();
    _aim();
    _builds = false;
    _editor.window.afterBuild(_tell);
  }

  // Places that somebody asked to see.

  int? _led;

  /// Picks the bone, the keyframe or the event that a problem or a search
  /// leads to, and turns to its settings.
  void _lead(RigOpen open) {
    final int asked = _editor.reveal.asked;
    if (_led == asked) return;
    for (final FileContext? file in <FileContext?>[open.animation, open.rig]) {
      final String? wanted = file == null ? null : _editor.reveal.wanted(file.kind, file.id);
      final List<JsonStep>? steps = wanted == null ? null : parseJsonPath(wanted);
      if (steps == null || steps.isEmpty) continue;
      _led = asked;
      final String? dock = switch (steps) {
        ['bones', int _, ...] => 'bone',
        ['bones' || 'sockets' || 'animations', ...] => 'bones',
        ['tracks' || 'events', int _, ...] => 'keyframe',
        _ => null,
      };
      if (dock == null) return;
      _editor.window.afterBuild(() {
        switch (steps) {
          case ['bones', final int at, ...] when at < bonesOf(_rig).length:
            pickBone('${bonesOf(_rig)[at]['id']}');
          case ['tracks', final int track, 'keyframes', final int key, ...]:
            pickKey(track, key);
          case ['tracks', final int track, ...]:
            pickTrack(track);
          case ['events', final int event, ...]:
            pickEvent(event);
        }
        _editor.actions.showDock(dock);
      });
      return;
    }
  }

  AnimusDocument? _idleOf(RigOpen open) {
    final Object? id = animationNames(open.rigJson)['idle'];
    return id is! String || id == open.animation?.id ? null : open.animations.where((AnimusDocument each) => each.id == id).firstOrNull;
  }

  /// Lets go of what is no longer in the files.
  void _keepPicks() {
    if (_bone != null && boneById(_rig, _bone!) == null) _bone = null;
    if (_alone != null && boneById(_rig, _alone!) == null) _alone = null;
    _shownBones = _alone == null ? null : <String>{_alone!, ...subtree(_rig, _alone!)};
    if (!_started) {
      _started = _rigDocument != null;
      _bone = switch (bonesOf(_rig).firstOrNull?['id']) {
        final String id => id,
        _ => null,
      };
    }
    final JsonMap? animation = _animation;
    final List<JsonMap> tracks = animation == null ? const <JsonMap>[] : tracksOf(animation);
    if (_track != null && _track! >= tracks.length) _track = null;
    if (_key case (final int track, final int key) when track >= tracks.length || key >= keyframesOf(tracks[track]).length) _key = null;
    if (_event != null && _event! >= (animation == null ? 0 : eventsOf(animation).length)) _event = null;
  }

  static Rig? _rigOf(JsonMap json) {
    try {
      return Rig.fromJson(json);
    } on Object {
      return null;
    }
  }

  static Clip? _clipOf(Object? json) {
    if (json is! JsonMap || json.isEmpty) return null;
    try {
      return Clip.fromJson(json);
    } on Object {
      return null;
    }
  }

  // Drawing.

  static String _why(AnimusDocument? document) {
    final Diagnostic? first = document?.diagnostics.where((Diagnostic each) => each.severity == DiagnosticSeverity.error).firstOrNull;
    return first == null ? '' : '. ${problemSentence(first, document!.kind, advanced: true)}';
  }

  /// Takes [clip] from its start, at rest, or where the playhead is.
  void _load(Clip? clip, {bool keeps = false}) {
    _clips[player] = clip;
    if (!keeps || clip == null) player.seek(0);
    player.refit(length: clip?.durationTicks, loops: clip?.loop == LoopMode.loop, turns: clip?.loop == LoopMode.pingpong);
  }

  /// The clip as a drag that goes on has it.
  Clip? get _now => _dragAnimation == null ? clip : _clipOf(_dragAnimation);

  RigPicture _pictureOf(Map<String, BonePose> poses) =>
      rigPicture(rig, poses, models: stage.figures, resources: _editor.store.workspace?.resources ?? const <String, Uint8List>{}, textureId: StagePictures.nameOf, equipment: socketSampleItems, place: _feet, only: _shownBones);

  bool get _showsBody => rig['body'] == 'shown' && _alone == null;

  List<StageThing> _bodyAt(double ticks) {
    final NpcLook look = NpcLook.fromDefinition(<String, Object?>{'type': _body});
    return npcThings(look, motionOf(look).copyWith(place: Place(_feet.x, _feet.y, _feet.z)), key: 'body', models: stage.figures, time: ticks);
  }

  /// Draws the rig as it stands at the playhead.
  void _compose() {
    final Rig? bones = _dragRig == null ? _bones : _rigOf(_dragRig!);
    if (bones == null) {
      _fault = 'The rig cannot be drawn${_why(_rigDocument)}';
      poses = const <String, BonePose>{};
      stage
        ..stand('rig', const <StageThing>[])
        ..stand('body', const <StageThing>[]);
      return;
    }
    final Clip? clip = _now;
    _fault = _animation != null && clip == null ? 'The animation cannot be played${_why(_animationDocument)}' : null;
    poses = _play.poses(bones, clip, idle: _idleClip, before: _idle ? _ended : null);
    _models = stage.figures;
    final RigPicture picture = _pictureOf(poses);
    _notes = picture.notes.join(' ');
    _waits = picture.waits;
    stage
      ..stand('rig', picture.things, undrawn: picture.undrawn)
      ..stand('body', _showsBody ? _bodyAt(stage.clock.ticks) : const <StageThing>[]);
  }

  bool _moment(double ticks) {
    if (_waits || !identical(stage.figures, _models)) {
      final bool arrives = !identical(stage.figures, _models);
      _compose();
      _aim(fresh: arrives && !stage.touched);
    }
    final List<StageThing> left = _play.left(ticks);
    stage.stand('events', left);
    if (!_showsBody || _bones == null) return left.isNotEmpty;
    stage.stand('body', _bodyAt(ticks));
    return true;
  }

  /// Takes the view to all that the animation reaches from its start to its
  /// end, so that it does not breathe with it.
  void _aim({bool fresh = false}) {
    final Rig? bones = _dragRig == null ? _bones : _rigOf(_dragRig!);
    if (bones == null) return;
    final Clip? clip = _now;
    final double length = clip?.durationTicks ?? 0, step = math.max(2, length / 60);
    final (String?, String) subject = (_animationDocument?.id, _showsBody ? _body : '');
    final List<Vector3> points = <Vector3>[
      if (_showsBody) ...stage.corners(_bodyAt(0), yaw: _yaw),
      for (double tick = 0; tick <= length; tick += step)
        if (sampleRig(bones, <Layer>[if (clip != null) Layer(clip)], 0, tick) case final Map<String, BonePose> poses) ...<Vector3>[
          ...stage.corners(_pictureOf(poses).things, yaw: _yaw),
          // Bones that show nothing have handles all the same.
          for (final BonePose pose in poses.values) placeOf(pose),
        ],
    ];
    stage.aim(points, yaw: _yaw, fresh: fresh || _framed != subject);
    _framed = subject;
  }

  static const double _yaw = 160;

  // Playing.

  bool _builds = false;

  void _playerMoved() {
    if (_builds) return;
    if (_wasPlaying && !player.playing && !_idle && clip?.loop == LoopMode.once && player.tick >= clip!.durationTicks) _toIdle();
    _walk();
    _compose();
    _play.pass(stage.clock.ticks, feet: _feet, tall: _tall);
    _tell();
  }

  double get _tall => mcBodySizes[_body]?.height ?? 1.8;

  /// Takes the rig over the ground while the animation it walks with plays, so
  /// that feet that slide are seen.
  void _walk() {
    final double ticks = _play.step();
    if (ticks <= 0 || _idle || animationNames(_rig)['walk'] != _animationDocument?.id) return;
    final Vector3 by = Vector3(0, 0, ticks * (_pace ??= _paceNow()));
    _feet += by;
    stage.carry(by);
  }

  double? _pace;

  /// Blocks a tick, by the first NPC that wears the rig.
  double _paceNow() {
    final WorkspaceSnapshot? files = _editor.store.workspace;
    final AnimusDocument? wearer = files?.documents.where((AnimusDocument each) => each.kind == DocumentKind.npc && asMap(asMap(each.json)['rig'])['id'] == rigId).firstOrNull;
    final NpcSubject? npc = wearer == null ? null : NpcSubject(wearer.id, asMap(wearer.json), files);
    final MovementSettings movement = npc == null ? const MovementSettings() : MovementSettings.of(npc.json);
    return math.min(maximumSpeed, movement.routeSpeed(asDouble(npc?.route?['speed'])) * movement.style.ratioIn(water: false)) / 20;
  }

  void _tell() {
    for (final void Function() each in List<void Function()>.of(_followers)) {
      each();
    }
    if (player.playing == _wasPlaying) return;
    _wasPlaying = player.playing;
    _pace = null;
    _editor.changed();
  }

  /// A server goes back to the idle animation once another one has ended.
  void _toIdle() {
    final Clip? idle = _idleClip;
    if (idle == null) return;
    _ended = clip;
    _idle = true;
    _builds = true;
    _load(idle);
    player.play(_editor.window);
    _builds = false;
    _editor.changed();
  }

  void toggle() {
    if (_idle) {
      _rest();
      player.play(_editor.window);
      return;
    }
    player.toggle(_editor.window);
  }

  /// Plays the open animation from its start.
  void again() {
    if (clip == null) return;
    if (_idle) _rest();
    player.again(_editor.window);
  }

  /// Back from the idle animation to the one that is open, at its start.
  void _rest() {
    _idle = false;
    _load(_clipOf(_animation));
  }

  void seek(double tick) {
    if (_idle) _rest();
    player.seek(tick);
  }

  void setSpeed(double speed) => _change(() => player.speed = speed);

  /// Stands still for an edit at the playhead.
  void hold() {
    if (_idle) {
      seek(_ticksOf(_animation));
    } else if (player.playing) {
      seek(player.tick);
    }
  }

  // Picking.

  /// What the pointer is over; null when that is no bone.
  void point(String? bone) {
    if (bone == _under) return;
    _under = bone;
    _tell();
  }

  /// The bone whose visual is under a place on the stage.
  String? drawnAt(double x, double y) {
    final StageHit? hit = stage.pick(x, y);
    return switch (hit) {
      StageHit(key: 'rig', :final String part) => boneOfPart(part),
      StageHit(:final String key) when key.startsWith('rig/') => key.substring(4),
      _ => null,
    };
  }

  static const int _twiceMilliseconds = 400;
  final Stopwatch _sincePress = Stopwatch();
  String? _pressed;

  /// Picks [bone], which was pressed on the stage. A second press soon after
  /// shows it alone, or everything again.
  void press(String bone) {
    final bool twice = bone == _pressed && _sincePress.elapsedMilliseconds < _twiceMilliseconds;
    _pressed = twice ? null : bone;
    _sincePress
      ..reset()
      ..start();
    twice ? isolate(_alone == bone ? null : bone) : pickBone(bone, dock: 'bone');
  }

  /// Shows [bone] and what hangs from it without the rest; null shows all.
  void isolate(String? bone) => _change(() {
        _alone = bone;
        _shownBones = bone == null ? null : <String>{bone, ...subtree(_rig, bone)};
        _compose();
      });

  void setMode(GizmoMode mode) => _change(() => _mode = mode);

  void setChannel(TrackTarget channel) => _change(() => _channel = channel);

  void setBody(String body) => _change(() {
        _body = body;
        _compose();
        _aim();
      });

  void fold(String bone, {required bool folded}) => _change(() => folded ? _folded.add(bone) : _folded.remove(bone));

  /// Picks a bone that was just added.
  void pickFresh(String bone) => _change(() {
        _fresh = bone;
        _bone = bone;
        _unfold(bone);
      });

  /// Opens the bones over [bone] in the tree.
  void _unfold(String bone) {
    for (String? over = parentOf(boneById(_rig, bone) ?? const <String, Object?>{}); over != null && _folded.remove(over); over = parentOf(boneById(_rig, over) ?? const <String, Object?>{})) {}
  }

  void pickBone(String? bone, {String? dock}) => _change(() {
        if (bone != _bone) {
          _track = null;
          _key = null;
          _event = null;
        }
        _bone = bone;
        if (bone != null) _unfold(bone);
        _turn(dock);
      });

  /// Null leaves the track. One that is picked brings its bone and channel.
  void pickTrack(int? track, {String? dock}) => _change(() {
        _track = track;
        if (_key?.$1 != track) _key = null;
        if (track != null) {
          _event = null;
          _follow(track);
        }
        _turn(dock);
      });

  void pickKey(int track, int key, {double? tick, String? dock}) {
    _change(() {
      _key = (track, key);
      _track = track;
      _event = null;
      _follow(track);
      _turn(dock);
    });
    if (tick != null) seek(tick);
  }

  void pickEvent(int? event, {double? tick, String? dock}) {
    _change(() {
      _event = event;
      if (event != null) {
        _key = null;
        _track = null;
      }
      _turn(dock);
    });
    if (tick != null) seek(tick);
  }

  void _follow(int track) {
    final List<JsonMap> tracks = tracksOf(_animation ?? const <String, Object?>{});
    if (track >= tracks.length) return;
    final String bone = '${tracks[track]['bone']}';
    if (boneById(_rig, bone) != null) _bone = bone;
    _channel = TrackTarget.values.where((TrackTarget each) => each.name == tracks[track]['target']).firstOrNull ?? _channel;
  }

  /// Turns the dock where it stands beside the work. Over the page it would
  /// cover what was just pressed.
  void _turn(String? dock) {
    if (dock == null || _editor.phone || _editor.narrow) return;
    _editor.view.dockTabs[DocumentKind.rig] = dock;
    _editor.view.dockTabs[DocumentKind.animation] = dock;
  }

  // Dragging.

  void preview({JsonMap? rig, JsonMap? animation}) {
    _dragRig = rig;
    _dragAnimation = animation;
    _compose();
  }

  /// The drag has ended; its last picture stays until the file has it.
  void endPreview() {
    if (!drags) return;
    _dragRig = null;
    _dragAnimation = null;
    _compose();
    _aim();
  }
}

/// Gives the focus to the part [id], which is on the page once an edit shows.
void focusSoon(PageWindow window, String id, {int tries = 4}) => window.afterBuild(() {
      if (window.scrollOf(id) != null) {
        window.focus(id);
      } else if (tries > 1) {
        focusSoon(window, id, tries: tries - 1);
      }
    });
