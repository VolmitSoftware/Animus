/// Files on a stage that no page shows, as their previews draw them.
library;

import 'dart:math' as math;

import 'package:block_stage/block_stage.dart' show Bounds3, StageThing, Vector3;
import 'package:mcp_link/mcp_link.dart';

import '../frame/editor_scope.dart' hide Place;
import '../logic/gui/gui_json.dart';
import '../logic/gui/gui_text.dart' show guiPlainText;
import '../logic/gui/text_animation.dart' show workspaceAnimations;
import '../logic/npc/group_merge.dart' show groupRefusedFields;
import '../logic/npc/group_model.dart' show npcGroups;
import '../logic/npc/npc_ids.dart';
import '../logic/npc/npc_appearance.dart' show bodyLabel;
import '../logic/npc/route_model.dart';
import '../logic/recording/recording_route.dart' show recordingPathOf;
import '../logic/rig_sampler.dart' show Clip, LoopMode;
import '../mc/npc/figure_drawing.dart' show UndrawnItem;
import '../mc/npc/npc_marks.dart' show BesideSpot, besideSpot;
import '../mc/npc/npc_picture.dart' show NpcPicture;
import '../mc/npc/route_lines.dart';
import '../mc/theatre/sample_person.dart';
import '../model/animus_document.dart';
import '../model/document_kind.dart';
import '../parts/stage/stage_controller.dart';
import '../parts/stage/stage_notes.dart' show stageItemNote;
import '../screens/hologram/hologram_stage.dart';
import '../screens/menu/menu_stage.dart';
import '../screens/preview/npc_figure.dart';
import '../screens/preview/npc_subject.dart';
import '../state/workspace_repository.dart';

/// What of a file is asked for. Without [player] the file's own preview
/// decides whether one stands beside it.
typedef DrawnPart = ({String? animation, String? page, int? variant, bool? player});

final class StageDrawing {
  StageDrawing(this.stage, {required this.close, this.pass = _stands, this.facts = const <String, Object?>{}, this.notes = _nothing});

  final StageController stage;

  /// Goes to a moment, in ticks.
  final void Function(double tick) pass;
  final void Function() close;
  final Json facts;

  /// What the picture leaves out.
  final List<String> Function() notes;

  static void _stands(double _) {}
  static List<String> _nothing() => const <String>[];

  List<String> get allNotes => <String>{...notes(), for (final UndrawnItem each in stage.undrawn) stageItemNote(each.item, each.reason)}.toList();
}

/// The files of [workspace] as they may be drawn: an NPC that wears the skin
/// of an account would make the preview ask the server for it.
WorkspaceSnapshot unaskedFiles(Editor editor, WorkspaceSnapshot workspace) => workspace.next(documents: <AnimusDocument>[
      for (final AnimusDocument each in workspace.documents)
        each.kind == DocumentKind.npc || each.kind == DocumentKind.group ? _with(each, _unasked(editor, each.json)) : each,
    ]);

AnimusDocument _with(AnimusDocument document, Object? json) => identical(json, document.json)
    ? document
    : AnimusDocument(kind: document.kind, id: document.id, path: document.path, source: document.source, json: json, diagnostics: document.diagnostics);

const String _skinModule = 'animus:skin';

/// The account whose skin [npc] wears, when no picture of it is here.
String? _account(Editor editor, JsonMap npc) {
  if (asMap(asMap(npc['modules'])[_skinModule])['fromName'] != true || npc['skin'] is String) return null;
  final String name = guiPlainText(asString(npc['name']) ?? '').trim();
  return editor.skins.forKey('name:${name.toLowerCase()}') == null ? name : null;
}

Object? _unasked(Editor editor, Object? json) {
  if (json is! JsonMap) return json;
  if (json['values'] case final JsonMap values) return _account(editor, values) == null ? json : <String, Object?>{...json, 'values': _unasked(editor, values)};
  if (_account(editor, json) == null) return json;
  final JsonMap modules = asMap(json['modules']);
  return <String, Object?>{
    ...json,
    'modules': <String, Object?>{
      ...modules,
      _skinModule: <String, Object?>{...asMap(modules[_skinModule]), 'fromName': false},
    },
  };
}

/// An NPC, a trait group, a skin, a rig or an animation on a figure.
StageDrawing figureDrawing(Editor editor, AnimusDocument document, DrawnPart part) {
  final WorkspaceSnapshot files = unaskedFiles(editor, editor.store.workspace!);
  final (NpcSubject npc, AnimusDocument? wearer) = _subject(editor, document, files);
  final NpcFigure figure = NpcFigure(editor, () {}, alone: true)..show(npc);
  figure.player.pause();
  final StageDrawing drawing = StageDrawing(
    figure.stage,
    close: figure.dispose,
    pass: (double tick) {
      figure.player.seek(_within(figure.clip, tick));
      figure.stage.clock.seek(tick);
    },
    facts: <String, Object?>{},
    notes: () => <String>[
      if (!figure.picture!.presentable) 'No server shows ${npc.look.type.isEmpty ? 'an NPC without a body' : 'the body ${bodyLabel(npc.look.type)}'}.',
      ...figure.picture!.notes,
      for (final AnimusDocument? each in <AnimusDocument?>[document, wearer])
        if (each != null && _account(editor, asMap(each.json)) != null) 'The skin of the account ${_account(editor, asMap(each.json))} is only in the preview of the editor.',
    ],
  );
  final String? animation = document.kind == DocumentKind.animation ? document.id : part.animation;
  final List<String> animations = <String>[for (final AnimusDocument each in npc.animations) each.id];
  if (animation != null) {
    if (!animations.contains(animation)) {
      drawing.close();
      throw Refusal(animations.isEmpty ? 'No animations here: it has no rig, or its rig has none.' : 'No animation $animation for this rig. There are ${animations.join(', ')}.');
    }
    figure.pick(animation);
  }
  if (part.player ?? false) _standBeside(figure.stage, npc, figure.picture!);
  drawing.facts.addAll(<String, Object?>{
    'wornBy': ?wearer?.path,
    'animation': ?figure.animation,
    if (animations.isNotEmpty) 'animations': animations,
    if (npc.look.isPlayer && document.kind != DocumentKind.rig && document.kind != DocumentKind.animation) 'skin': figure.skin.words(npc),
  });
  return drawing;
}

/// Who shows [document], and the NPC that wears a trait group.
(NpcSubject, AnimusDocument?) _subject(Editor editor, AnimusDocument document, WorkspaceSnapshot files) {
  final JsonMap json = asMap(files.document(document.kind, document.id)?.json);
  final String? Function(String id) npcOf = NpcIds.of(editor.store).fileOf;
  NpcSubject body(JsonMap values) => NpcSubject(document.id, <String, Object?>{'type': 'minecraft:player', 'nameplate': const <String, Object?>{'visible': false}, ...values}, files);
  switch (document.kind) {
    case DocumentKind.npc:
      return (NpcSubject(document.id, json, files, npcOf: npcOf), null);
    case DocumentKind.group:
      final AnimusDocument? wearer = files.documents.where((AnimusDocument each) => each.kind == DocumentKind.npc && npcGroups(asMap(each.json)).contains(document.id)).firstOrNull;
      if (wearer != null) return (NpcSubject(wearer.id, asMap(wearer.json), files, group: (document.id, json), npcOf: npcOf), wearer);
      return (
        body(<String, Object?>{
          for (final MapEntry<String, Object?> each in asMap(json['values']).entries)
            if (!groupRefusedFields.contains(each.key)) each.key: each.value,
        }),
        null,
      );
    case DocumentKind.skin:
      return (body(<String, Object?>{'skin': document.id}), null);
    default:
      return (body(<String, Object?>{'rig': <String, Object?>{'id': document.kind == DocumentKind.rig ? document.id : asString(json['rig']) ?? ''}}), null);
  }
}

/// Where [tick] is in [clip], which may go round.
double _within(Clip? clip, double tick) {
  final double length = clip?.durationTicks ?? 0;
  if (length <= 0) return 0;
  final double round = tick % (2 * length);
  return switch (clip!.loop) {
    LoopMode.loop => tick % length,
    LoopMode.pingpong => round > length ? 2 * length - round : round,
    LoopMode.once || LoopMode.hold => math.min(tick, length),
  };
}

void _standBeside(StageController stage, NpcSubject npc, NpcPicture picture) {
  final double yaw = (npc.mount ?? npc).look.yawDeg;
  final BesideSpot? spot = besideSpot(picture.feet, yaw: yaw, width: picture.width);
  if (spot == null) return;
  stage
    ..stand('beside', samplePerson(spot.feet, key: 'beside', models: stage.figures, body: spot.yaw))
    ..aim(stage.corners(stage.stage.things.toList(), yaw: yaw + _aside), yaw: yaw + _aside, fresh: true);
}

/// How far to its side a figure is seen from.
const double _aside = 160;

StageDrawing hologramDrawing(Editor editor, AnimusDocument document, DrawnPart part) {
  final WorkspaceSnapshot files = unaskedFiles(editor, editor.store.workspace!);
  final JsonMap json = asMap(document.json);
  final List<String> pages = <String>[for (final Object? each in asList(json['pages'])) ?asString(asMap(each)['id'])];
  if (part.page != null && !pages.contains(part.page)) throw Refusal(pages.isEmpty ? 'This hologram has no pages.' : 'No page ${part.page}. There are ${pages.join(', ')}.');
  _checkVariant(json, part.variant);
  final HologramStage stage = HologramStage(editor, () {}, still: true);
  // The land would be asked from the server.
  stage.terrain.on = false;
  stage.open(document.id, json, part: (page: part.page, variant: part.variant), animations: workspaceAnimations(files.documents), files: files);
  if (part.player case final bool beside) stage.playerBeside = beside;
  return StageDrawing(stage.stage, close: stage.dispose, pass: stage.clock.seek, facts: <String, Object?>{'page': ?stage.visit.pageId}, notes: () => stage.notes);
}

/// Refuses a [variant] that [json] does not have.
void _checkVariant(JsonMap json, int? variant) {
  final int count = asList(json['variants']).length;
  if (variant != null && variant >= count) throw Refusal(count == 0 ? 'This file has no variants.' : 'No variant $variant. The last is ${count - 1}.');
}

StageDrawing menuDrawing(Editor editor, AnimusDocument document, DrawnPart part) {
  final MenuStage stage = MenuStage(editor, () {}, still: true)
    ..open(document.id, asMap(document.json), animations: workspaceAnimations(editor.store.workspace!.documents));
  // The player who opened it is seen from beside.
  if (part.player ?? false) stage.stage.turnBy(0, 0);
  return StageDrawing(
    stage.stage,
    close: stage.dispose,
    pass: stage.clock.seek,
    notes: () => <String>[...stage.notes, if (!stage.visit.open) 'The menu has closed by then.'],
  );
}

/// A route or the path of a recording over a lawn, its lowest point on the
/// ground.
StageDrawing routeDrawing(Editor editor, AnimusDocument document, DrawnPart part) {
  final JsonMap json = document.kind == DocumentKind.recording ? recordingPathOf(document.json) ?? const <String, Object?>{} : asMap(document.json);
  final RouteSpec route = RouteSpec(json);
  final List<RouteNode> nodes = route.placed;
  if (nodes.isEmpty) throw Refusal('${document.path} has no point with a place yet.');
  final Vector3 origin = Vector3(nodes.first.x.floorToDouble(), nodes.map((RouteNode each) => each.y).reduce(math.min), nodes.first.z.floorToDouble());
  Vector3 at(RouteNode node) => Vector3(node.x, node.y, node.z) - origin;
  final StageController stage = StageController(models: editor.models);
  final List<StageThing> lines = routeLines(route, origin, numbers: false);
  stage
    ..stand('route', lines)
    ..stand('beside', part.player ?? false ? samplePerson(at(nodes.first), key: 'beside', models: stage.figures) : const <StageThing>[])
    ..aim(<Vector3>[for (final RouteNode each in nodes) ...Bounds3(at(each) - const Vector3(1, 0, 1), at(each) + const Vector3(1, 1, 1)).corners], yaw: _aside, pitch: _over, fresh: true)
    ..moment = (double _) {
      stage.stand('numbers', readableNumbers(route, origin, eye: stage.camera.eye, high: stage.heightPx, locate: stage.locate));
      return false;
    };
  return StageDrawing(stage, close: () {});
}

/// How steep a route is looked down on.
const double _over = 35;
