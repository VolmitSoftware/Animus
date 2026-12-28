/// What a person sees of an NPC on its stage, and what clicks on it do.
library;

import 'package:animus_editor/logic/gui/gui_json.dart';
import 'package:animus_editor/logic/gui/play/action_run.dart' show GuiClick;
import 'package:animus_editor/logic/gui/play/window_visit.dart';
import 'package:animus_editor/logic/motion/body_motion.dart';
import 'package:animus_editor/logic/motion/look_close.dart';
import 'package:animus_editor/logic/motion/place.dart';
import 'package:animus_editor/logic/motion/rig_show.dart';
import 'package:animus_editor/logic/motion/route_run.dart';
import 'package:animus_editor/logic/npc/boss_bar.dart';
import 'package:animus_editor/logic/npc/default_skins.dart';
import 'package:animus_editor/logic/npc/gaze.dart';
import 'package:animus_editor/logic/npc/npc_health.dart';
import 'package:animus_editor/logic/npc/npc_ranges.dart';
import 'package:animus_editor/logic/npc/route_model.dart';
import 'package:animus_editor/logic/offline/stage_event.dart';
import 'package:animus_editor/logic/rig_sampler.dart' hide Vector3;
import 'package:animus_editor/mc/gui/holo_things.dart' show HoloPicture;
import 'package:animus_editor/mc/npc/bound_hologram.dart';
import 'package:animus_editor/mc/npc/npc_look.dart';
import 'package:animus_editor/mc/npc/npc_picture.dart';
import 'package:animus_editor/mc/npc/npc_seat.dart';
import 'package:animus_editor/mc/npc/npc_skin.dart';
import 'package:animus_editor/mc/npc/npc_with_rig.dart';
import 'package:animus_editor/mc/npc/route_lines.dart';
import 'package:animus_editor/mc/npc/spell_sparks.dart';
import 'package:animus_editor/model/animus_document.dart';
import 'package:animus_editor/model/document_kind.dart';
import 'package:animus_editor/screens/preview/npc_script.dart';
import 'package:animus_editor/screens/preview/npc_subject.dart';
import 'package:animus_editor/state/workspace_repository.dart';
import 'package:block_stage/block_stage.dart' hide StageFrame;

import 'town_seen.dart';
import 'way_kinds.dart' show WayLand, recordingOf, runSeen, wayFrom;
import 'windows_seen.dart' show eventsSeen, windowSeen, windowTried;
import 'world_seen.dart';

/// Ticks at which a body that moves is compared.
const List<int> _ticks = <int>[0, 10, 40];

const Eye _front = Eye(Vector3(2, 2, 6), yaw: 160, pitch: 8), _far = Eye(Vector3(4, 40, 4), yaw: 180, pitch: 80);

/// Somebody who comes close and goes away again, and an NPC next to it.
Place _viewer(int tick) => switch (tick) {
  < 10 => const Place(3, 2.4, 3),
  < 60 => const Place(-7, 1.6, 3),
  _ => const Place(90, 1.6, 0),
};
const Place _neighbour = Place(-2, 1.44, -4);

/// The NPC with the values [json] among [files]. [npcOf] finds the file of
/// another one by its id.
String npcSeen(JsonMap json, WorkspaceSnapshot files, {String? Function(String id)? npcOf}) {
  final NpcSubject npc = NpcSubject('town/guard', json, files, npcOf: npcOf), turns = npc.mount ?? npc;
  final NpcLook look = npc.look;
  final LookClose? attention = LookClose.of(turns.json);
  final NpcRig? rig = npc.rig?.json is JsonMap ? NpcRig(npc.rig!.json! as JsonMap) : null;
  final NpcSkinInfo? skin = NpcSkinInfo.fromDocument(npc.skin?.json);
  final BoundHologram? hologram = switch (npc.hologram) {
    (:final String id, :final JsonMap json, :final Place? offset) => BoundHologram(id, json, offset: offset, find: _findIn(files)),
    null => null,
  };
  final NpcSkinChoice worn = npc.mirrors.skin && look.isPlayer
      ? NpcSkinChoice.steve
      : look.skin == null && !npc.skinFromName
      ? npcDefaultSkinChoice(npc.uuid)
      : NpcSkinChoice(textureId: look.skin ?? 'skin of ${npc.json['name']}', slim: skin?.slim ?? false, cape: skin?.capeUrl);
  final Gaze gaze = Gaze();
  final List<Object?> out = <Object?>[npc.rides, npc.world, npc.home, look.isPlayer];
  for (int tick = 0; tick <= 400; tick++) {
    final Turned turned = gaze.at(
      tick.toDouble(),
      home: (yaw: turns.look.yawDeg, pitch: turns.look.pitchDeg),
      look: attention,
      mob: !turns.look.isPlayer,
      eye: const Place(0, 1.44, 0),
      viewer: _viewer(tick),
      others: tick < 200 ? const <Place>[_neighbour] : const <Place>[],
    );
    if (attention != null) out.add(turned);
    if (!_ticks.contains(tick)) continue;
    BodyMotion motion = motionOf(look).copyWith(bodyYaw: turned.body, headYaw: turned.head, headPitch: turned.pitch);
    if (npc.mount case final NpcSubject mount) {
      final NpcPicture carrier = npcPicture(mount.look, motionOf(mount.look), key: 'mount', models: seenModels, time: tick.toDouble());
      out.add(stageSeen(carrier.things, eye: _front, time: tick.toDouble()));
      final Vector3? seat = seatOn(mount.look, Vector3.zero, turned.body);
      motion = motion.copyWith(place: seat == null ? null : placeOf(seat), pose: NpcPose.sitting);
    }
    final NpcPicture picture = npcWithRig(
      look,
      motion,
      models: seenModels,
      skin: worn,
      time: tick.toDouble(),
      rig: rig,
      bones: _bones(npc, rig, tick.toDouble()),
      faint: true,
    );
    final HoloPicture? over = hologram?.at(tick.toDouble(), feet: picture.feet, height: picture.height, key: 'hologram', models: seenModels);
    out
      ..add(stageSeen(<StageThing>[...picture.things, ...spellSparks('spell', look, motion), ...?over?.things], eye: _front, time: tick.toDouble()))
      ..addAll(picture.notes)
      ..addAll(picture.undrawn)
      ..add('${picture.feet} ${picture.width} ${picture.height} ${picture.presentable}');
  }
  // Some poses differ only on the way.
  final BodyMotion walks = motionOf(look).copyWith(walkPhase: 2, walkSpeed: .5);
  out.add(
    stageSeen(
      npcThings(look, walks, models: seenModels, skin: worn, time: 5),
      eye: _front,
      time: 5,
    ),
  );
  out.addAll(npcRanges(json).map((NpcRange each) => '${each.label} ${each.blocks}'));
  if (bossBarEvent(json, health: 5, maximum: 20) case final StageEvent bar) out.add(eventsSeen(<StageEvent>[bar]));
  if (npc.route case final JsonMap route) out.add(stageSeen(routeLines(RouteSpec(route), Vector3.zero), eye: _far));
  final JsonMap modules = asMap(json['modules']), navigation = asMap(modules['animus:navigation']);
  if (json['movement'] != null) out.addAll(movementSeen(json));
  if (navigation['points'] != null) {
    out.addAll(runSeen(RouteRun(npc.route!, npc: json, from: wayFrom(npc.route!), land: const WayLand(), reusable: false, recording: recordingOf)));
  }
  if (json['viewers'] != null || <String>['animus:schedule', 'animus:home', 'animus:navigation'].any(modules.containsKey)) out.addAll(townSeen(json, files));
  return out.followedBy(_clicked(npc, files)).join('\n');
}

FindDocument _findIn(WorkspaceSnapshot files) =>
    (DocumentKind kind, String id) => switch (files.document(kind, id)?.json) {
      final JsonMap json => json,
      _ => null,
    };

Map<String, BonePose>? _bones(NpcSubject npc, NpcRig? rig, double tick) => rig?.rig == null
    ? null
    : RigShow(rig!.rig!, (String id) {
        final Object? clip = npc.animations.where((AnimusDocument each) => each.id == id).firstOrNull?.json;
        return clip is JsonMap ? Clip.fromJson(clip) : null;
      }).posesAt(tick);

/// What a click with each button does, and hits until it falls.
Iterable<Object?> _clicked(NpcSubject npc, WorkspaceSnapshot files) sync* {
  final Map<String, JsonMap> quests = <String, JsonMap>{
    for (final AnimusDocument each in files.documents)
      if (each.kind == DocumentKind.quest) each.id: asMap(each.json),
  };
  NpcScript? press({required bool attack, HitOutcome hit = HitOutcome.nothing, String? health}) =>
      NpcScript.click(npc, attack: attack, find: _findIn(files), names: (DocumentKind kind, String id) => id, quests: quests, hit: hit, health: health);
  Iterable<Object?> told(NpcScript? script) sync* {
    if (script == null) return;
    yield '${script.sits} ${script.hit} ${script.length} ${script.lines}';
    yield eventsSeen(script.events);
    for (final StageEvent event in script.events) {
      final String id = '${event.values['id']}';
      if (event.kind == 'open-shop') {
        if (files.document(DocumentKind.shop, id)?.json case final JsonMap json) {
          yield windowSeen(WindowVisit.shop(id, json, find: _findIn(files), npc: npc.json));
        }
      } else if (event.values['window'] case final JsonMap json) {
        yield windowTried(() => WindowVisit.gui(id, json, find: _findIn(files)), clicks: const <GuiClick>[GuiClick.left]);
      }
    }
    if (!script.turns) return;
    for (final int tick in _ticks) {
      yield script.actor.at(tick.toDouble(), clock: tick.toDouble(), idles: false, viewer: _viewer(tick), tall: 1.8, mob: false);
    }
  }

  yield* told(press(attack: false));
  final NpcHealth health = NpcHealth(npc.json);
  for (int hit = 0; hit < 60; hit++) {
    final HitOutcome outcome = health.hit(hit * 5);
    yield outcome;
    if (hit < 2 || outcome == HitOutcome.dies) yield* told(press(attack: true, hit: outcome, health: health.words('Guard')));
    if (outcome != HitOutcome.dies) continue;
    yield 'back after ${health.returnsAfter}';
    return;
  }
}
