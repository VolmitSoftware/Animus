/// An NPC while behaviors act on it: what the events up to a tick have made of
/// its file, its arms and its words, and where it goes.
library;

import 'dart:math' as math;

import '../../logic/gui/gui_json.dart';
import '../../logic/motion/body_motion.dart';
import '../../logic/motion/look_close.dart' show Facing, lookCloseModule;
import '../../logic/motion/movement.dart' show GaitLook;
import '../../logic/motion/place.dart';
import '../../logic/motion/rig_playback.dart';
import '../../logic/motion/rig_show.dart' show RigOrder;
import '../../logic/motion/speech.dart';
import '../../logic/npc/npc_attributes.dart' show attributeNamespace, attributesField;
import '../../logic/offline/stage_event.dart';
import '../../logic/recording/recording_play.dart';
import '../../logic/rig_sampler.dart' show LoopMode;
import '../npc/npc_look.dart' show NpcPose;

/// Where a walk is some ticks after it began.
final class TheatreWay {
  const TheatreWay(this.at, {this.look, this.lasts, this.show, this.begins = 0});

  final Place Function(double since) at;

  /// The pose and the gait it goes in, where a style gives them.
  final GaitLook Function(double since)? look;

  /// The tick it ends on; null when it goes on.
  final int? lasts;

  /// A recording that leads the body from tick [begins] on.
  final RecordingShow? show;
  final int begins;
}

/// The way that [event] sends the NPC on from [from]; null when it is not
/// known.
typedef TheatreWays = TheatreWay? Function(StageEvent event, Place from);

/// Whom or what an NPC is turned to: the player who started the behavior, a
/// place in the world, or a direction.
typedef TheatreTurn = ({bool player, Place? at, Facing? facing});

/// What the events have made of an NPC at one tick.
final class NpcAct {
  const NpcAct({required this.definition, this.speech, this.swing, this.hurt = 0, this.using, this.pose, this.gait});

  /// Its file with the name, skin, equipment, attributes and pose it was
  /// given. The same object for as long as nothing of it changes.
  final JsonMap definition;
  final String? speech;
  final ArmSwing? swing;
  final double hurt;
  final ItemUse? using;

  /// Those a recording gives it.
  final NpcPose? pose;
  final Gait? gait;

  /// [motion] with what the events do to it.
  BodyMotion on(BodyMotion motion) =>
      motion.copyWith(swing: swing, hurt: hurt, using: using, speech: speech, pose: pose ?? motion.pose, gait: gait ?? motion.gait);
}

final class NpcTheatre {
  /// [npc] is its UUID in the events; those of others are left out.
  NpcTheatre(this.definition, {this.npc, this.ways}) : _files = <JsonMap>[definition] {
    final JsonMap position = asMap(definition['position']);
    home = Place(asDouble(position['x']) ?? 0, asDouble(position['y']) ?? 0, asDouble(position['z']) ?? 0);
    _legs = <({int from, TheatreWay way})>[(from: 0, way: TheatreWay((double _) => home, lasts: 0))];
  }

  final JsonMap definition;
  final String? npc;
  final TheatreWays? ways;

  /// Where its file has it.
  late final Place home;

  /// Those it was given, in order.
  final List<StageEvent> events = <StageEvent>[];

  /// What a rig is asked to play.
  final List<RigOrder> orders = <RigOrder>[];

  /// The file after each change, and the tick of the change.
  final List<JsonMap> _files;
  final List<int> _changes = <int>[];
  late final List<({int from, TheatreWay way})> _legs;

  static const Map<String, NpcPose> _poses = <String, NpcPose>{
    'wake': NpcPose.standing,
    'stand': NpcPose.standing,
    'sneak': NpcPose.sneaking,
    'sleep': NpcPose.sleeping,
    'sit': NpcPose.sitting,
  };

  /// Whether [event] happens to this one, and to no other NPC.
  bool isOf(StageEvent event) => npc == null || event.npc.isEmpty || event.npc == npc;

  /// Its file as the last change left it.
  JsonMap get file => _files.last;

  /// From [tick] on it has the [file].
  void change(int tick, JsonMap file) {
    _files.add(file);
    _changes.add(tick);
  }

  /// From [tick] on it goes [way].
  void lead(int tick, TheatreWay way) => _legs.add((from: tick, way: way));

  /// Drops what happened before [tick] and no longer shows, for one that goes
  /// on for hours. No earlier tick can be asked for after that.
  void forget(int tick) {
    final int legs = _legs.lastIndexWhere((({int from, TheatreWay way}) each) => each.from <= tick);
    if (legs > 0) _legs.removeRange(0, legs);
    final int changes = _changes.lastIndexWhere((int each) => each <= tick) + 1;
    _changes.removeRange(0, changes);
    _files.removeRange(0, changes);
    orders.removeWhere((RigOrder each) => each.tick < tick);
    final StageEvent? held = events.where((StageEvent each) => _holds.contains(each.values['animation'])).lastOrNull;
    events.removeWhere((StageEvent each) => each.tick + (asInt(each.values['bubbleTicks']) ?? 0) < tick && !identical(each, held));
  }

  static const Set<String> _holds = <String>{'use_item', 'stop_using_item'};

  /// Takes in what happens next.
  void apply(StageEvent event) {
    if (!isOf(event)) return;
    events.add(event);
    final JsonMap values = event.values;
    switch (event.kind) {
      case 'set-appearance' || 'set-equipment' || 'set-attribute' || 'look-close':
        change(event.tick, _changed(event.kind, values));
      case 'animate' when _poses[values['animation']] != null:
        change(event.tick, <String, Object?>{...file, 'pose': _poses[values['animation']]!.name});
      case 'navigate' || 'play-recording' || 'resume-patrol' || 'stop-navigation' || 'teleport' when event.kind != 'teleport' || values['target'] == 'npc':
        lead(event.tick, _way(event));
      case 'play-animation' || 'stop-animation':
        orders.add((tick: event.tick, give: (RigPlayback playback) => _give(playback, event)));
    }
  }

  JsonMap _changed(String kind, JsonMap values) {
    final JsonMap now = <String, Object?>{...file};
    void put(JsonMap into, String key, Object? value) => value == null ? into.remove(key) : into[key] = value;
    switch (kind) {
      case 'set-appearance' when values['reset'] == true:
        put(now, 'name', definition['name']);
        put(now, 'skin', definition['skin']);
      case 'set-appearance':
        if (values['name'] != null) now['name'] = values['name'];
        if (values['skin'] != null) now['skin'] = values['skin'];
      case 'set-equipment':
        final JsonMap worn = <String, Object?>{...asMap(now['equipment'])};
        put(worn, '${values['slot']}', values['item'] == null ? null : <String, Object?>{'id': values['item'], 'count': 1});
        now['equipment'] = worn;
      case 'set-attribute':
        final String name = '${values['attribute']}', full = '$attributeNamespace$name';
        final JsonMap own = asMap(definition[attributesField]), next = <String, Object?>{...asMap(now[attributesField])}..remove(full);
        put(next, name, values['value'] ?? own[name] ?? own[full]);
        now[attributesField] = next;
      case 'look-close':
        final JsonMap modules = asMap(now['modules']);
        now['modules'] = <String, Object?>{
          ...modules,
          lookCloseModule: <String, Object?>{...asMap(modules[lookCloseModule]), ...values},
        };
    }
    return now;
  }

  TheatreWay _way(StageEvent event) {
    final Place from = placeAt(event.tick.toDouble());
    final JsonMap values = event.values;
    TheatreWay stays(Place at) => TheatreWay((double _) => at, lasts: 0);
    final Place? at = placeOf(values['at']);
    return switch (event.kind) {
          'teleport' => stays(at ?? from),
          'navigate' when at != null => straightWay(from, at, (asDouble(values['speed']) ?? 2) / 20),
          'stop-navigation' => null,
          _ => ways?.call(event, from),
        } ??
        stays(from);
  }

  static TheatreWay straightWay(Place from, Place to, double perTick) {
    final double length = from.distance(to);
    return TheatreWay((double since) => length <= 0 ? to : from.towards(to, (since * perTick / length).clamp(0, 1)), lasts: (length / perTick).ceil());
  }

  static void _give(RigPlayback playback, StageEvent event) {
    final JsonMap values = event.values;
    final int? layer = asInt(values['layer']);
    try {
      if (event.kind == 'stop-animation') return playback.stop(event.tick, layer: layer, fadeTicks: asInt(values['fadeTicks']) ?? 0);
      playback.play(
        '${values['animation']}',
        event.tick,
        speed: asDouble(values['speed']) ?? 1,
        loop: LoopMode.values.where((LoopMode mode) => mode.name == values['loop']).firstOrNull,
        layer: layer ?? 0,
      );
    } on Error {
      // The server refuses it, and the rig plays on.
      return;
    }
  }

  /// `[x, y, z]` as a place.
  static Place? placeOf(Object? at) => switch (at) {
    [final num x, final num y, final num z] => Place(x.toDouble(), y.toDouble(), z.toDouble()),
    _ => null,
  };

  ({int from, TheatreWay way}) _legAt(double tick) => _legs.lastWhere((({int from, TheatreWay way}) leg) => leg.from <= tick, orElse: () => _legs.first);

  /// Where it is in the world at [tick].
  Place placeAt(double tick) {
    final ({int from, TheatreWay way}) leg = _legAt(tick);
    return leg.way.at(tick - leg.from);
  }

  /// The recording that leads it at [tick], and that one's own tick.
  ({RecordingShow show, double tick})? recordedAt(double tick) {
    final ({int from, TheatreWay way}) leg = _legAt(tick);
    final double since = tick - leg.from - leg.way.begins;
    return leg.way.show == null || since < 0 ? null : (show: leg.way.show!, tick: since);
  }

  /// Whether any event moves it.
  bool get goes => _legs.length > 1;

  /// The tick at which the way it goes now ends; null when it goes on.
  int? get ends => _legs.last.way.lasts == null ? null : _legs.last.from + _legs.last.way.lasts!;

  /// When its last walk ends; one without an end is given [most] ticks.
  int arrives({required int most}) => _legs.last.from + math.min(_legs.last.way.lasts ?? most, most);

  /// The turns it is told to do in [tick].
  List<TheatreTurn> turnsAt(int tick) => <TheatreTurn>[
    if (recordedAt(tick.toDouble()) case (:final RecordingShow show, tick: final double at))
      (player: false, at: null, facing: (yaw: show.poseAt(at).yaw, pitch: show.poseAt(at).pitch)),
    for (final StageEvent event in events)
      if (event.tick == tick)
        if (_turn(event) case final TheatreTurn turn) turn,
  ];

  TheatreTurn? _turn(StageEvent event) {
    final JsonMap values = event.values;
    Facing? facing(Object? json) => switch (json) {
      {'yaw': final num yaw} => (yaw: yaw.toDouble(), pitch: asDouble(asMap(json)['pitch']) ?? 0),
      _ => null,
    };
    final TheatreTurn turn = switch (event.kind) {
      'look' => (player: values['player'] != null, at: placeOf(values['at']), facing: null),
      'pose' => (player: false, at: null, facing: facing(asMap(definition['poses'])[values['pose']])),
      'teleport' when values['target'] == 'npc' => (player: false, at: null, facing: facing(values)),
      _ => (player: false, at: null, facing: null),
    };
    return turn.player || turn.at != null || turn.facing != null ? turn : null;
  }

  final RecordedItems _dress = RecordedItems();

  NpcAct at(double tick) {
    int changes = 0;
    while (changes < _changes.length && _changes[changes] <= tick) {
      changes++;
    }
    SpeechBubble? bubble;
    ArmSwing? swing;
    double hurt = 0;
    int? used;
    for (final StageEvent event in events) {
      final double since = tick - event.tick;
      if (since < 0) break;
      switch ((event.kind, event.values['animation'])) {
        case ('say', _) when asInt(event.values['bubbleTicks']) != null:
          bubble = SpeechBubble.said(asString(event.values['text']) ?? '', ticks: asInt(event.values['bubbleTicks'])!, tick: event.tick);
        case ('animate', final String name && ('swing' || 'swing_offhand')):
          swing = since < ArmSwing.ticks ? ArmSwing(since / ArmSwing.ticks, hand: name == 'swing' ? SwingHand.main : SwingHand.off) : null;
        case ('animate', 'hurt'):
          hurt = since < BodyMotion.hurtTicks ? BodyMotion.hurtTicks - since : 0;
        case ('animate', 'use_item'):
          used ??= event.tick;
        case ('animate', 'stop_using_item'):
          used = null;
      }
    }
    JsonMap file = _files[changes];
    final ({int from, TheatreWay way}) leg = _legAt(tick);
    GaitLook? look = leg.way.look?.call(tick - leg.from);
    if (recordedAt(tick) case (:final RecordingShow show, tick: final double at)) {
      final RecordingMoment moment = show.at(at.floor());
      file = _dress.on(file, moment.equipment);
      swing ??= show.swingAt(at);
      final ({NpcPose pose, bool sneaking, bool sprinting, bool gliding}) seen = recordingLook(
        moment.pose.flags,
        NpcPose.parse(file['pose']) ?? NpcPose.standing,
        player: file['type'] == 'minecraft:player',
      );
      look = (pose: seen.pose, gait: recordingGait(seen));
    }
    return NpcAct(
      definition: file,
      pose: look?.pose,
      gait: look?.gait,
      speech: bubble == null || bubble.over(tick.floor()) ? null : bubble.text,
      swing: swing,
      hurt: hurt,
      using: used == null ? null : ItemUse(tick - used),
    );
  }
}
