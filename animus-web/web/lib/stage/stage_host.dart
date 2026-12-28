import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:animus_editor/host/slots.dart';
import 'package:animus_editor/mc/npc/figure_drawing.dart' show UndrawnItem;
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:animus_editor/parts/stage/stage_notes.dart';
import 'package:animus_editor/services/model_pack.dart';
import 'package:arcane_ui/arcane_ui.dart' show SlotRegistry;
import 'package:arcane_ui_jaspr/arcane_ui_jaspr.dart' show KeptNode;
import 'package:block_stage/block_stage.dart';
import 'package:jaspr/jaspr.dart';
import 'package:web/web.dart' as web;

import '../slots/safe_slot.dart';
import '../styled.dart';
import 'item_icons.dart';
import 'stage_canvas.dart';
import 'stage_input.dart';
import 'walk_control.dart';

/// A note waits until typing pauses, as the problems of a field do.
const Duration typingPause = Duration(milliseconds: 800);

/// The browser side of the 3D stage and of the pictures of items.
void registerStage(SlotRegistry<Component> slots, StageCanvas canvas) {
  slots
    ..register(stageSlot, (StageView view) => SafeSlot(StagePlace(view, canvas)))
    ..register(itemIconSlot, (ItemIconView view) => SafeSlot(ItemIconBox(view)));
}

class StagePlace extends StatefulComponent {
  const StagePlace(this.view, this.canvas, {super.key});

  final StageView view;
  final StageCanvas canvas;

  @override
  State<StagePlace> createState() => _StagePlaceState();
}

class _StagePlaceState extends State<StagePlace> implements CanvasGuest, StageHost {
  @override
  late StageController stage = component.view.controller;
  late StageNotes _notes = StageNotes(stage, pause: typingPause);
  web.HTMLElement? _box;
  web.HTMLCanvasElement? _still;
  web.ResizeObserver? _sizes;
  web.IntersectionObserver? _sight;
  JSFunction? _onScreen;
  WalkControl? _walk;
  late int _starts = stage.starts;
  bool _inSight = true, _paints = false;

  /// Since when things wait for their textures. Until then the old ones stay.
  double? _since;
  Timer? _enough;
  static const Duration _longest = Duration(milliseconds: 1500);

  @override
  void initState() {
    super.initState();
    _follow();
  }

  void _follow() {
    stage
      ..host = this
      ..addListener(_changed);
    stage.models?.addListener(_packMoved);
    unawaited(stage.models?.load().then<void>((ModelPackData _) {}, onError: (Object _) {}));
  }

  void _leave() {
    if (identical(stage.host, this)) stage.host = null;
    stage.removeListener(_changed);
    stage.models?.removeListener(_packMoved);
    _notes.dispose();
  }

  @override
  void didUpdateComponent(StagePlace oldComponent) {
    super.didUpdateComponent(oldComponent);
    if (identical(component.view.controller, stage)) return;
    _leave();
    stage = component.view.controller;
    _notes = StageNotes(stage, pause: typingPause);
    _starts = stage.starts;
    _follow();
    component.canvas.change(this);
    _measure();
  }

  web.Element _make() => _box = styled('div', const <String, String>{
        'position': 'absolute',
        'inset': '0',
        'overflow': 'hidden',
        'isolation': 'isolate',
        'touch-action': 'pan-y',
        'user-select': 'none',
        '-webkit-user-select': 'none',
        'cursor': 'grab',
      })
        ..setAttribute('data-stage', '');

  void _attach(web.Element _) {
    final web.HTMLElement box = _box!;
    final bool walks = component.view.onWalk != null;
    walks ? _walk = WalkControl(box, () => component.view) : StageInput(box, () => component.view);
    // The picture has its new size before the page shows it.
    _sizes = web.ResizeObserver(((JSArray<web.ResizeObserverEntry> _, web.ResizeObserver _) {
      if (_measure()) _paintNow();
    }).toJS)
      ..observe(box);
    _sight = web.IntersectionObserver(((JSArray<web.IntersectionObserverEntry> entries, web.IntersectionObserver _) {
      _inSight = entries.toDart.last.isIntersecting;
      _wake();
    }).toJS)
      ..observe(box);
    // One finger scrolls the page up and down, where there is one to scroll.
    if (!walks) _onScreen = ((web.Event _) => box.style.setProperty('touch-action', web.document.fullscreenElement?.contains(box) ?? false ? 'none' : 'pan-y')).toJS;
    if (_onScreen case final JSFunction listener) web.document.addEventListener('fullscreenchange', listener);
    _measure();
    component.canvas.enter(this);
  }

  @override
  void dispose() {
    _leave();
    _sizes?.disconnect();
    _sight?.disconnect();
    _enough?.cancel();
    _walk?.dispose();
    if (_onScreen case final JSFunction listener) web.document.removeEventListener('fullscreenchange', listener);
    component.canvas.leave(this);
    super.dispose();
  }

  void _changed() {
    if (_starts == stage.starts) return;
    _starts = stage.starts;
    component.canvas.startAgain();
  }

  /// The models came, or one of their textures.
  void _packMoved() {
    _wake();
    touch();
  }

  /// Nothing is painted while nobody looks, or while the models are not here.
  void _wake() => component.canvas.toolsFor(this)?.loop.seen = _inSight && (stage.models == null || stage.models!.data != null);

  bool _measure() {
    final web.HTMLElement? box = _box;
    if (box == null) return false;
    final web.DOMRect area = box.getBoundingClientRect();
    if (area.width <= 0 || area.height <= 0 || (area.width == stage.widthPx && area.height == stage.heightPx)) return false;
    stage.resize(area.width, area.height);
    component.canvas.toolsFor(this)?.loop.resize(area.width, area.height);
    return true;
  }

  // The canvas comes and goes.

  @override
  void take(web.HTMLCanvasElement canvas) {
    _box?.insertBefore(canvas, _box!.firstChild);
    stage.fault = null;
    component.canvas.toolsFor(this)!
      ..textures.follow(stage.models)
      ..loop.resize(stage.widthPx, stage.heightPx);
    _wake();
    _paintNow();
    _still?.remove();
    _still = null;
  }

  @override
  void keepStill() {
    final web.HTMLElement? box = _box;
    final web.Element? canvas = box?.querySelector('canvas');
    if (box == null || canvas == null) return;
    // A picture is only there to copy until the browser has shown it.
    _paintNow();
    final web.HTMLCanvasElement drawn = canvas as web.HTMLCanvasElement;
    final web.HTMLCanvasElement still = styled('canvas', const <String, String>{'position': 'absolute', 'inset': '0', 'width': '100%', 'height': '100%', 'display': 'block'}) as web.HTMLCanvasElement
      ..width = drawn.width
      ..height = drawn.height;
    (still.getContext('2d')! as web.CanvasRenderingContext2D).drawImage(drawn, 0, 0);
    box.insertBefore(still, box.firstChild);
    _still = still;
  }

  @override
  void refuse() => stage.fault = StageFault.noWebGl;

  @override
  void lose({required bool lost}) {
    stage.fault = lost ? StageFault.lost : null;
    touch();
  }

  // Drawing, only after something has changed or while something moves.

  @override
  void touch() {
    // What changes while a picture is made is in that picture.
    if (!_paints) component.canvas.toolsFor(this)?.loop.touch();
  }

  @override
  bool ready(Iterable<StageThing> things) => component.canvas.toolsFor(this)?.textures.ready(things) ?? true;

  @override
  bool before(double ticks) {
    final StageTools? tools = component.canvas.toolsFor(this);
    if (tools == null) return false;
    _paints = true;
    try {
      final bool moves = StageCanvas.prepare(tools.textures, stage, ticks, settle: _settle);
      tools.loop
        ..stage = stage.stage
        ..rig = stage.camera;
      return moves;
    } finally {
      _paints = false;
    }
  }

  /// Puts what waited on the stage once it can be drawn, or after a while.
  void _settle() {
    final double now = web.window.performance.now();
    if (!stage.waits) {
      _since = null;
      return;
    }
    if (_since == null) {
      _since = now;
      _enough?.cancel();
      _enough = Timer(_longest, touch);
    }
    stage.settle(anyway: now - _since! >= _longest.inMilliseconds);
    if (!stage.waits) _since = null;
  }

  void _paintNow() {
    final StageTools? tools = component.canvas.toolsFor(this);
    if (tools == null || tools.painter.lost || stage.widthPx <= 0 || stage.models != null && stage.models!.data == null) return;
    before(stage.clock.ticks);
    tools.painter.resize(stage.widthPx, stage.heightPx, web.window.devicePixelRatio.clamp(0, 3).toDouble());
    final StageFrame frame = StageFrame.of(stage.stage, eye: stage.camera.eye, time: stage.clock.ticks, width: stage.widthPx, height: stage.heightPx);
    tools.painter.paint(frame);
    after(frame);
  }

  int _pictures = 0;

  /// Tells what the picture was, for the notes and for checks of the page.
  @override
  void after(StageFrame frame) {
    final StageTools? tools = component.canvas.toolsFor(this);
    final web.HTMLElement? box = _box;
    if (tools == null || box == null) return;
    stage.painted(frame.eye);
    final StageBox? subject = stage.subjectBox;
    box
      ..setAttribute('data-frames', '${++_pictures}')
      ..setAttribute('data-unbuilt', '${tools.painter.textures.missing.length + (stage.waits ? 1 : 0)}')
      ..setAttribute('data-drawn', '${frame.drawn.length}')
      ..setAttribute('data-land', '${stage.land?.parts.where((GroundPart each) => each.meshes != null).length ?? 0}')
      ..setAttribute('data-canvases', '${component.canvas.made}')
      ..setAttribute('data-subject', subject == null ? '' : <double>[subject.$1, subject.$2, subject.$1 + subject.$3, subject.$2 + subject.$4].map((double each) => each.round()).join(' '));
    _tellTexts(box, frame);
    final ModelPack? pack = stage.models;
    _notes.frame(<String>[
      for (final String id in tools.textures.failed) stageTextureNote(id, runtime: stage.pictures?.call(id) != null, inPack: pack?.has(id) ?? false),
      for (final UndrawnItem item in stage.undrawn) stageItemNote(item.item, item.reason),
    ]);
  }

  String _texts = '';

  void _tellTexts(web.HTMLElement box, StageFrame frame) {
    final String now = jsonEncode(<Object?>[
      for (final Drawn each in frame.drawn)
        if (each.text case final String text)
          <String, Object?>{'key': each.key, 'text': text, 'at': each.corners == null ? null : <int>[each.corners!.first.x.round(), each.corners!.first.y.round(), each.corners![2].x.round(), each.corners![2].y.round()]},
    ]);
    if (now == _texts) return;
    _texts = now;
    box.setAttribute('data-texts', now);
  }

  @override
  Component build(BuildContext context) => KeptNode(_make, onShown: _attach);
}
