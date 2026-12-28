/// What a person sees and reads when they test a behavior.
library;

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/inspect/behavior_facts.dart' show samplePlayerUuid;
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/offline/dry_run.dart';
import 'package:animus_editor/logic/offline/new_documents.dart' show newRig, newRigAnimation, AnimationStarter;
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/logic/rig_edit.dart' show setKeyframe;
import 'package:animus_editor/logic/rig_sampler.dart' show BonePose, TrackTarget;
import 'package:animus_editor/mc/gui/screen/hud_state.dart';
import 'package:animus_editor/mc/npc/npc_picture.dart';
import 'package:animus_editor/mc/npc/npc_skin.dart';
import 'package:animus_editor/mc/npc/npc_with_rig.dart';
import 'package:animus_editor/mc/theatre/event_effects.dart';
import 'package:animus_editor/mc/theatre/npc_actor.dart';
import 'package:animus_editor/mc/theatre/npc_theatre.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/display_name.dart' show idDocumentName;
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/parts/stage/playback.dart' show PlayMark;
import 'package:animus_editor/screens/preview/npc_subject.dart';
import 'package:animus_editor/screens/test/test_plan.dart';
import 'package:animus_editor/screens/test/test_play.dart';
import 'package:animus_editor/screens/test/test_run.dart' show TestStart, testStarts;
import 'package:animus_editor/state/workspace_repository.dart' show WorkspaceSnapshot;
import 'package:block_stage/block_stage.dart' hide Stage;

import 'world_seen.dart';

final JsonMap _rig = newRig('town:cart');

JsonMap _point(num x, num z) => <String, Object?>{'x': x, 'y': 64, 'z': z};

JsonMap _recording(num yaw) => <String, Object?>{
  'schemaVersion': 1,
  'playback': 'once',
  'durationTicks': 40,
  'origin': <String, Object?>{'x': 1, 'y': 64, 'z': 0},
  'frames': <Object?>[
    <Object?>[0, 0, 0, 0, yaw, 10, 1],
    <Object?>[20, 1, 0, 0, yaw, 10, 3],
    <Object?>[40, 1, 0, 1, 180, 0, 1],
  ],
};

/// [animation] with an end that is not how the rig stands by itself.
JsonMap _ending(JsonMap animation) => setKeyframe(animation, 'head', TrackTarget.translation, 14, <Object?>[0, 1, 0]);

/// The files around the behavior.
final Map<(DocumentKind, String), JsonMap> _files = <(DocumentKind, String), JsonMap>{
  (DocumentKind.rig, 'town:cart'): _rig,
  (DocumentKind.animation, 'town:cart/bob'): _ending(newRigAnimation('town:cart/bob', 'town:cart', _rig, durationTicks: 14, loop: 'once')),
  (DocumentKind.animation, 'town:cart/wave'): newRigAnimation('town:cart/wave', 'town:cart', _rig, starter: AnimationStarter.wave, durationTicks: 30),
  (DocumentKind.route, 'round'): <String, Object?>{
    'speed': 2,
    'points': <Object?>[_point(2, 0), _point(2, 2)],
  },
  (DocumentKind.route, 'back'): <String, Object?>{
    'speed': 2,
    'points': <Object?>[_point(-2, 0)],
  },
  (DocumentKind.recording, 'dance'): _recording(90),
  (DocumentKind.recording, 'bow'): _recording(-90),
};

AnimusDocument _document(DocumentKind kind, String id, JsonMap json) =>
    AnimusDocument(kind: kind, id: id, path: '', source: '', json: json, diagnostics: const <Diagnostic>[]);

final WorkspaceSnapshot _town = WorkspaceSnapshot(
  id: 'town',
  name: 'Town',
  generation: 1,
  documents: <AnimusDocument>[for (final MapEntry<(DocumentKind, String), JsonMap> each in _files.entries) _document(each.key.$1, each.key.$2, each.value)],
);

NpcSubject _npc({required bool rigged}) => NpcSubject('baker', <String, Object?>{
  'type': 'minecraft:player',
  'name': 'Baker',
  'position': const <String, Object?>{'world': 'minecraft:overworld', 'x': 0, 'y': 64, 'z': 0, 'yaw': 0, 'pitch': 0},
  'poses': const <String, Object?>{
    'left': <String, Object?>{'yaw': 90, 'pitch': 0},
    'right': <String, Object?>{'yaw': -90, 'pitch': 20},
  },
  'anchors': <String, Object?>{
    'door': <String, Object?>{..._point(2, 0), 'yaw': 90},
    'window': <String, Object?>{..._point(0, 2), 'yaw': 180},
  },
  'modules': const <String, Object?>{
    'animus:navigation': <String, Object?>{'enabled': true, 'route': 'round'},
  },
  if (rigged) 'rig': const <String, Object?>{'id': 'town:cart'},
}, _town);

/// Only a rig plays animations, and only a body wears and holds something.
final NpcSubject _body = _npc(rigged: false), _cart = _npc(rigged: true);

const Place _viewer = Place(0, 1.62, 3);
const Eye _eye = Eye(Vector3(1.5, 2, 6), yaw: 180);

/// Ticks after an event at which the stage is looked at.
const List<int> _after = <int>[0, 1, 4, 12, 30];

/// The most pictures of one test.
const int _most = 40;

List<int> _ticksOf(TestPlay play) {
  final List<int> ticks = <int>{
    0,
    play.length,
    for (final StageEvent event in play.events)
      for (final int after in _after) event.tick + after,
  }.toList()..sort();
  return ticks.length <= _most ? ticks : <int>[...ticks.take(_most - 1), ticks.last];
}

String _pose(BonePose pose) => '${pose.translation} ${pose.rotation} ${pose.scale} ${pose.visible}';

/// The figure with all that happens around it.
Iterable<String> _stage(TestPlay play) sync* {
  for (final int tick in _ticksOf(play)) {
    final double now = tick.toDouble();
    Place feet = Place.zero;
    Vector3 size = const Vector3(.6, 1.8, .6);
    if (play.subject case final NpcSubject subject) {
      final NpcAct act = play.theatre.at(now);
      final NpcSubject npc = NpcSubject(subject.id, act.definition, subject.files);
      final ActorStand stand = play.actor.at(now, clock: now, idles: false, viewer: _viewer, tall: size.y, mob: false);
      final NpcPicture picture = npcWithRig(
        npc.look,
        act
            .on(motionOf(npc.look))
            .copyWith(
              place: stand.place,
              bodyYaw: stand.body,
              headYaw: stand.head,
              headPitch: stand.pitch,
              walkPhase: stand.walkPhase,
              walkSpeed: stand.walkSpeed,
            ),
        models: seenModels,
        skin: NpcSkinChoice(textureId: 'skin of ${npc.json['skin']}', slim: false),
        time: now,
      );
      feet = stand.place;
      size = Vector3(picture.width, picture.height, picture.width);
      yield stageSeen(picture.things, eye: _eye, time: now);
      for (final MapEntry<String, BonePose> each in (play.rig?.posesAt(now) ?? const <String, BonePose>{}).entries) {
        yield '${each.key} ${_pose(each.value)}';
      }
    }
    final List<StageThing> effects = effectsAt(
      now,
      play.events,
      key: 'fx',
      theatre: play.subject == null ? null : play.theatre,
      feet: feet,
      size: size,
      viewer: _viewer,
    );
    if (effects.isNotEmpty) yield stageSeen(effects, eye: _eye, time: now);
    yield _hud(HudState.of(play.events, now, player: samplePlayerUuid));
    if (openedAt(play.session!, now)?.event.values case final JsonMap opened) yield '${opened['kind']} ${opened['id']}';
  }
}

String _hud(HudState hud) => <Object?>[hud.title, hud.subtitle, hud.actionBar, ...hud.bars, hud.board].join(' | ');

/// The chat, in its words for one or the other editor.
Iterable<String> _words(TestPlay play, {required bool plain}) sync* {
  final DryRunSession session = play.session!;
  final JsonMap behavior = asMap(play.behavior!.json);
  for (final DryRunRun run in session.runs) {
    for (final DryRunStep step in run.steps) {
      yield '${step.tick} ${stepLine(step, behavior, idDocumentName, said: (String words) => '<> $words')}';
      if (step.sample case final JsonMap sample) yield '${checkWords(step, behavior, idDocumentName)} $sample';
    }
    for (final StageEvent event in run.events) {
      if (event.kind == 'choices') yield '${event.values['options']}';
    }
  }
  if (!plain) yield '${session.state}';
}

/// Everything about one test.
String _tested(JsonMap json, DryRunInputs inputs) {
  final AnimusDocument document = _document(DocumentKind.behavior, '${json['id']}', json);
  final bool server = json['server'] == true;
  TestPlay play(NpcSubject? subject, {required bool plain}) =>
      TestPlay(document, inputs, subject: subject, find: (DocumentKind kind, String id) => _files[(kind, id)], names: idDocumentName, plain: plain);
  final TestPlay simple = play(server ? null : _body, plain: true), rigged = play(server ? null : _cart, plain: false);
  return <Object?>[
    ..._words(simple, plain: true),
    ..._words(rigged, plain: false),
    for (final PlayMark mark in simple.marks) '${mark.tick} ${mark.words} ${mark.tone.name}',
    simple.length,
    ..._stage(simple),
    if (!server && rigged.theatre.orders.isNotEmpty) ..._stage(rigged),
  ].join('\n');
}

String behaviorSeen(JsonMap json) {
  final List<String> out = <String>[];
  for (final TestStart start in testStarts(<AnimusDocument>[_document(DocumentKind.behavior, '${json['id']}', json)])) {
    out.add('${start.label} ${start.click}');
    DryRunSession session(DryRunInputs inputs) => dryRun(asMap(json), inputs);
    bool assumes = false;
    for (final bool holds in const <bool>[true, false]) {
      if (!holds && !assumes) break;
      DryRunInputs inputs = DryRunInputs.start(start.trigger);
      // Another branch may assume something of its own.
      for (int round = 0; round < 3; round++) {
        for (final DryRunRun run in session(inputs).runs) {
          for (final DryRunStep step in run.steps) {
            if (step.assumption == null) continue;
            assumes = true;
            inputs = inputs.withAssumption(step.path, holds);
          }
        }
      }
      final DryRunSession first = session(inputs);
      final DryRunStep? question = first.unanswered;
      out.add(_tested(json, inputs));
      // What is kept for the next time.
      if (first.state.isNotEmpty) out.add(_tested(json, inputs.withTrigger(start.trigger)));
      for (final DryRunOption option in question?.options ?? const <DryRunOption>[]) {
        out.add(_tested(json, inputs.withAnswer(question!.dialogue!, option.id)));
      }
    }
  }
  return out.join('\n--\n');
}
