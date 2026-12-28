import 'dart:async';

import 'package:arcane_ui/workbench.dart' show WorkTone;

import '../../frame/editor_scope.dart';
import '../../frame/editor_view.dart' show NewFile;
import '../../logic/plural.dart';
import '../../logic/rig_edit.dart';
import '../../logic/rig_gizmo_edit.dart';
import '../../logic/rig_sampler.dart';
import '../../logic/rig_view.dart';
import '../../model/animus_document.dart' show AnimusDocument;
import '../../model/document_kind.dart';
import '../../state/editor_store.dart';
import 'event_words.dart';
import 'rig_open.dart';
import 'rig_work.dart';
import 'timeline_scale.dart' show tickOf;

/// Every edit of a rig and its animations. Each builds on the newest files,
/// so that keys held down add up, and each is one step of Undo.
final class RigEdits {
  RigEdits(RigOpen open)
      : editor = open.editor,
        rigId = open.rigId,
        animationId = open.animation?.id,
        work = open.work;

  final Editor editor;
  final String rigId;
  final String? animationId;
  final RigWork work;

  static JsonMap _map(Object? json) => json is JsonMap ? json : const <String, Object?>{};

  JsonMap get rig => _map(editor.store.shown(DocumentKind.rig, rigId)?.json);
  JsonMap? get animation => switch (animationId) {
        final String id => _map(editor.store.shown(DocumentKind.animation, id)?.json),
        null => null,
      };

  String get _name => nameOfAnimation(editor, animationId ?? '');

  void _commit(String step, {JsonMap? rig, Map<String, JsonMap> animations = const <String, JsonMap>{}, String? coalesce}) => unawaited(editor.store.commit(
        documents: <DocumentChange>[
          if (rig != null) DocumentChange(DocumentKind.rig, rigId, encodeDocument(rig)),
          for (final MapEntry<String, JsonMap> each in animations.entries) DocumentChange(DocumentKind.animation, each.key, encodeDocument(each.value)),
        ],
        label: step,
        coalesce: coalesce,
      ));

  /// Why [change] cannot be made, or null once it is.
  String? _try(void Function() change) {
    try {
      change();
      return null;
    } on RigEditException catch (refused) {
      return refused.message;
    } on FormatException catch (refused) {
      return refused.message;
    }
  }

  bool _said(String? refused) {
    if (refused != null) editor.toasts.say(refused, tone: WorkTone.warning);
    return refused == null;
  }

  String? tryRig(String step, JsonMap Function(JsonMap rig) change, {String? coalesce}) => _try(() => _commit(step, rig: change(rig), coalesce: coalesce == null ? null : '$rigId $coalesce'));

  /// Says why when the edit is refused. Answers whether it was made.
  bool editRig(String step, JsonMap Function(JsonMap rig) change, {String? coalesce}) => _said(tryRig(step, change, coalesce: coalesce));

  String? tryAnimation(String step, JsonMap Function(JsonMap animation) change, {String? coalesce}) => _try(() {
        final JsonMap? json = animation;
        if (json != null) _commit(step, animations: <String, JsonMap>{animationId!: change(json)}, coalesce: coalesce == null ? null : '$animationId $coalesce');
      });

  bool editAnimation(String step, JsonMap Function(JsonMap animation) change, {String? coalesce}) => _said(tryAnimation(step, change, coalesce: coalesce));

  // Bones.

  Map<String, JsonMap> _each(JsonMap Function(JsonMap animation) change) => <String, JsonMap>{for (final AnimusDocument each in animationsOf(editor, rigId)) each.id: change(_map(each.json))};

  /// Adds a bone under [parent] and picks it.
  void addUnder(String? parent) {
    final String id = freeBoneId(rig, 'bone');
    if (editRig('add bone', (JsonMap json) => addBone(json, id, parent: parent))) work.pickFresh(id);
  }

  /// Renames a bone here and in the tracks of every animation. Answers why
  /// it cannot.
  String? rename(String from, String to) {
    final String? refused = _try(() => _commit('rename $from', rig: renameBone(rig, from, to), animations: _each((JsonMap json) => renameTrackBone(json, from, to))));
    if (refused == null && work.bone == from) work.pickBone(to);
    return refused;
  }

  void reparent(String bone, String? parent) => editRig('move $bone', (JsonMap json) => reparentBone(json, bone, parent));

  /// Deletes a bone with its tracks; the bones under it move up.
  void delete(String bone) {
    final JsonMap json = rig;
    final JsonMap? entry = boneById(json, bone);
    if (entry == null) return;
    final Map<String, JsonMap> animations = _each((JsonMap each) => each);
    final ({int tracks, int animations}) keyed = boneTracks(animations.values, bone);
    if (!_said(_try(() => _commit('delete $bone', rig: deleteBone(json, bone), animations: _each((JsonMap each) => dropTrackBone(each, bone)))))) return;
    if (work.bone == bone) work.pickBone(parentOf(entry));
    editor.toasts.undoable(keyed.tracks == 0 ? 'Deleted $bone' : 'Deleted $bone and ${countOf(keyed.tracks, 'track')} in ${countOf(keyed.animations, 'animation')}');
  }

  void setSocket(String slot, String? bone) => editRig('change socket', (JsonMap json) {
        final JsonMap next = cloneJson(json);
        final JsonMap sockets = _map(next['sockets']);
        final JsonMap map = <String, Object?>{...sockets}..remove(slot);
        if (bone != null) map[slot] = bone;
        map.isEmpty ? next.remove('sockets') : next['sockets'] = map;
        return next;
      });

  void setBody({required bool shown}) => editRig('change body', (JsonMap json) => cloneJson(json)..['body'] = shown ? 'shown' : 'hidden');

  // Animations.

  /// Opens the New dialog for an animation of this rig.
  void newOne() => editor.actions.newFile(NewFile(kind: DocumentKind.animation, folder: rigId));

  /// Makes the animation [id], which a name of the rig stands for already.
  void makeAnimation(String id) {
    _commit('new animation', animations: <String, JsonMap>{id: newAnimation(id, rigId)});
    editor.actions.open(DocumentKind.animation, id, replace: true);
  }

  /// Names an animation, so that behaviors can play it. Answers the name.
  String? addName(String animation) {
    final JsonMap names = animationNames(rig);
    final String name = freeAnimationName(rig, names.containsKey('idle') ? 'walk' : 'idle');
    return editRig('add animation name', (JsonMap json) => setAnimationName(json, name, animation)) ? name : null;
  }

  void setName(String name, String animation) => editRig('change $name', (JsonMap json) => setAnimationName(json, name, animation));

  String? renameName(String from, String to) => tryRig('rename $from', (JsonMap json) => renameAnimationName(json, from, to));

  void removeName(String name) {
    if (editRig('remove $name', (JsonMap json) => removeAnimationName(json, name))) editor.toasts.undoable('Removed the name $name');
  }

  // Tracks and keyframes.

  /// Keys the picked bone at the playhead: on its track for the channel, or
  /// on a new one with the blend [track].
  void addKey({Blend? track}) {
    work.hold();
    final String? bone = work.bone;
    final JsonMap? json = animation;
    final BonePose? pose = bone == null ? null : work.poses[bone];
    if (bone == null || json == null || pose == null) return;
    final TrackTarget target = work.picks.channel;
    final Blend blend = target == TrackTarget.visible ? Blend.replace : track ?? Blend.replace;
    final int? on = track != null ? null : trackFor(json, bone, target, preferred: work.track);
    final double time = work.time;
    final Object value;
    if (target == TrackTarget.visible) {
      final Object? own = on == null ? null : trackValueAt(tracksOf(json)[on], time);
      value = own is bool ? own : pose.ownVisible;
    } else {
      value = cleanVector(ownTrackValue(json, on, target, trackBlend(json, on, blend), time, pose));
    }
    final bool made = editAnimation(
      'add keyframe to $bone',
      (JsonMap now) => track != null ? addTrack(now, bone, target, blend, time, value) : setKeyframe(now, bone, target, time, value, track: on, blend: blend),
    );
    if (!made) return;
    final int landed = on ?? tracksOf(json).length;
    final List<JsonMap> tracks = tracksOf(animation!);
    if (landed >= tracks.length) return;
    final int key = keyframesOf(tracks[landed]).indexWhere((JsonMap each) => each['tick'] == tickValue(time));
    key < 0 ? work.pickTrack(landed, dock: 'keyframe') : work.pickKey(landed, key, dock: 'keyframe');
  }

  /// Moves a keyframe to a free tick and follows it. Answers its new place,
  /// or null when the tick is taken.
  int? moveKey(int track, int key, double to, {String? coalesce, bool says = false}) {
    final List<JsonMap> keys = keyframesOf(tracksOf(animation!)[track]);
    if (keys.indexed.any(((int, JsonMap) each) => each.$1 != key && tickOf(each.$2) == to)) {
      if (says) editor.toasts.say('Tick ${trimmedNumber(to)} has a keyframe already', tone: WorkTone.warning);
      return null;
    }
    final int landed = keys.indexed.where(((int, JsonMap) each) => each.$1 != key && tickOf(each.$2) < to).length;
    if (!editAnimation('move keyframe', (JsonMap json) => moveKeyframe(json, track, key, to), coalesce: coalesce)) return null;
    work.pickKey(track, landed, tick: to, dock: 'keyframe');
    return landed;
  }

  /// The same value and curve again at [to].
  void copyKey(int track, int key, double to) {
    if (!editAnimation('copy keyframe', (JsonMap json) => copyKeyframe(json, track, key, to))) return;
    work.pickKey(track, keyframesOf(tracksOf(animation!)[track]).indexWhere((JsonMap each) => tickOf(each) == tickValue(to)), tick: to);
  }

  /// A track goes with its last keyframe.
  void removeKey(int track, int key) {
    final JsonMap entry = tracksOf(animation!)[track];
    if (editAnimation('remove keyframe', (JsonMap json) => removeKeyframe(json, track, key))) {
      work.pickTrack(keyframesOf(entry).length > 1 ? track : null);
      editor.toasts.undoable('Removed the keyframe at tick ${trimmedNumber(tickOf(keyframesOf(entry)[key]))}');
    }
  }

  void removeWholeTrack(int track) {
    final JsonMap entry = tracksOf(animation!)[track];
    if (!editAnimation('remove track', (JsonMap json) => removeTrack(json, track))) return;
    work.pickTrack(null);
    editor.toasts.undoable('Removed ${trackLabel(entry)} with ${countOf(keyframesOf(entry).length, 'keyframe')}');
  }

  void turnTrack(int from, int to) {
    if (editAnimation('move track', (JsonMap json) => moveTrack(json, from, to))) work.pickTrack(to);
  }

  // Events.

  /// Where an event at [tick] stands among the [others].
  static int _seat(Iterable<JsonMap> others, num tick) => others.where((JsonMap each) => tickOf(each) <= tick).length;

  void addEventHere() {
    work.hold();
    final JsonMap json = animation!;
    final int tick = work.time.round();
    if (editAnimation('add event', (JsonMap now) => addEvent(now, tick, eventCapabilities.first, starterArguments(eventCapabilities.first)))) {
      work.pickEvent(_seat(eventsOf(json), tick), dock: 'keyframe');
    }
  }

  /// Answers the new place of the event.
  int? changeEvent(int index, {int? tick, String? capability, JsonMap? arguments, String step = 'change event', String? coalesce}) {
    final List<JsonMap> events = eventsOf(animation!);
    final JsonMap event = events[index];
    final int to = tick ?? tickOf(event).round();
    final bool made = editAnimation(step, (JsonMap json) => updateEvent(json, index, to, capability ?? '${event['capability']}', arguments ?? _map(event['arguments'])), coalesce: coalesce);
    if (!made) return null;
    final int landed = _seat(<JsonMap>[...events]..removeAt(index), to);
    work.pickEvent(landed, tick: tick?.toDouble(), dock: 'keyframe');
    return landed;
  }

  void removeEventAt(int index) {
    final JsonMap event = eventsOf(animation!)[index];
    if (!editAnimation('remove event', (JsonMap json) => removeEvent(json, index))) return;
    work.pickEvent(null);
    editor.toasts.undoable('Removed the event at tick ${tickOf(event).round()}');
  }

  // The clip.

  void setLoop(LoopMode loop) => editAnimation('change loop of $_name', (JsonMap json) => cloneJson(json)..['loop'] = loop.name);

  /// Cuts what stands behind a shorter end at once.
  void setLength(int ticks) {
    final JsonMap json = animation!;
    if (json['durationTicks'] == ticks) return;
    final ({int keyframes, int events}) beyond = pastEnd(json, ticks);
    final bool cuts = beyond.keyframes + beyond.events > 0;
    if (!editAnimation('change length of $_name', (JsonMap now) => setDuration(now, ticks, trim: cuts))) return;
    if (!cuts) return;
    final String gone = <String>[if (beyond.keyframes > 0) countOf(beyond.keyframes, 'keyframe'), if (beyond.events > 0) countOf(beyond.events, 'event')].join(' and ');
    editor.toasts.undoable('Shortened to ${countOf(ticks, 'tick')}. $gone went');
  }

  // Handles.

  JsonMap _handled(JsonMap rig, JsonMap? animation, String bone, int axis, double amount) => animation == null
      ? restGizmoEdit(rig, bone, work.mode, axis, amount)
      : keyGizmoEdit(animation, bone, work.mode, axis, amount, work.time, track: work.track, pose: work.poses[bone]);

  /// One arrow key on a handle. Steps along one axis are one step of Undo.
  void nudge(int axis, int direction, {required bool fine}) {
    final String? bone = work.bone;
    if (bone == null) return;
    work.hold();
    final GizmoMode mode = work.mode;
    final String coalesce = 'nudge:$bone:${mode.name}:$axis', step = '${mode.label.toLowerCase()} $bone';
    JsonMap change(JsonMap json) => _handled(rig, animation == null ? null : json, bone, axis, mode.nudge(direction, fine: fine));
    animation == null ? editRig(step, change, coalesce: coalesce) : editAnimation(step, change, coalesce: coalesce);
  }

  /// Shows what a drag of a handle does, from the files at its start on.
  void drag(JsonMap rig, JsonMap? animation, String bone, int axis, double amount, Map<String, BonePose> poses) {
    try {
      final JsonMap next = animation == null
          ? restGizmoEdit(rig, bone, work.mode, axis, amount)
          : keyGizmoEdit(animation, bone, work.mode, axis, amount, work.time, track: work.track, pose: poses[bone]);
      work.preview(rig: animation == null ? next : null, animation: animation == null ? null : next);
    } on RigEditException {
      // A press alone on a bone that cannot be scaled says why.
      return;
    }
  }

  /// Writes what a drag has left as one step.
  void drop(String bone) {
    if (!work.drags) return;
    final String step = '${work.mode.label.toLowerCase()} $bone';
    if (animationId == null) {
      _commit(step, rig: work.rig);
    } else {
      _commit(step, animations: <String, JsonMap>{animationId!: work.animation!});
    }
    work.endPreview();
  }
}
