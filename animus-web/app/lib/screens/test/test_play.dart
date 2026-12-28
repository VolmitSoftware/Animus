import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_facts.dart' show sampleFacts;
import '../../logic/motion/rig_show.dart';
import '../../logic/offline/dry_run.dart';
import '../../logic/offline/stage_event.dart';
import '../../logic/rig_sampler.dart' show Clip, Rig;
import '../../mc/theatre/known_ways.dart';
import '../../mc/theatre/npc_actor.dart';
import '../../mc/theatre/npc_theatre.dart';
import '../../model/animus_document.dart';
import '../../model/display_name.dart' show DocumentNames;
import '../../model/document_kind.dart';
import '../../parts/stage/playback.dart' show PlayMark;
import '../preview/npc_subject.dart';
import 'test_plan.dart' as plan;

/// What a behavior does with one NPC for what a person did, worked out to its
/// end. Another moment, answer or edit is another one.
final class TestPlay {
  TestPlay._(this.behavior, this.session, this.subject, this._ways, this.names);

  factory TestPlay(
    AnimusDocument? behavior,
    DryRunInputs? inputs, {
    required NpcSubject? subject,
    required JsonMap? Function(DocumentKind kind, String id) find,
    required DocumentNames names,
    required bool plain,
  }) {
    final KnownWays? ways = subject == null ? null : KnownWays(subject.json, find: find, patrol: subject.route);
    return TestPlay._(
      behavior,
      behavior == null || inputs == null
          ? null
          : dryRun(asMap(behavior.json), inputs, plain: plain, names: names, around: ways?.around ?? const DryRunAround()),
      subject,
      ways,
      names,
    );
  }

  final AnimusDocument? behavior;

  /// Null before anything was run.
  final DryRunSession? session;

  /// Who acts; null for a behavior of the server.
  final NpcSubject? subject;
  final KnownWays? _ways;
  final DocumentNames names;

  late final List<StageEvent> events = session?.events ?? const <StageEvent>[];

  late final NpcTheatre theatre = () {
    final NpcTheatre theatre = NpcTheatre(subject?.json ?? const <String, Object?>{}, npc: sampleFacts['npc.uuid']! as String, ways: _ways?.way);
    if (subject != null) events.forEach(theatre.apply);
    return theatre;
  }();

  late final NpcActor actor = NpcActor(theatre);

  /// Its rig with what it is asked to play; null without one that can be read.
  late final RigShow? rig = () {
    final Object? json = subject?.rig?.json;
    if (json is! JsonMap) return null;
    try {
      return RigShow(
        Rig.fromJson(json),
        _clip,
        orders: theatre.orders,
        walking: (int tick) => tick > 0 && actor.shownAt(tick.toDouble()) != actor.shownAt(tick - 1.0),
      );
    } on Object {
      // Its own file says what is wrong with it.
      return null;
    }
  }();

  final Map<String, Clip?> _clips = <String, Clip?>{};

  Clip? _clip(String id) => _clips.putIfAbsent(id, () {
    final Object? json = subject?.animations.where((AnimusDocument each) => each.id == id).firstOrNull?.json;
    try {
      return json is JsonMap ? Clip.fromJson(json) : null;
    } on Object {
      return null;
    }
  });

  late final int length = switch (session) {
    null => 0,
    final DryRunSession session => plan.playLength(
      session,
      settles: subject == null ? 0 : actor.settles,
      clip: (String animation) => _clip(animation)?.durationTicks.toDouble(),
    ),
  };

  late final List<PlayMark> marks = session == null ? const <PlayMark>[] : plan.playMarks(session!, asMap(behavior!.json), names);
  late final bool rolls = plan.rolls(behavior?.json);
}
