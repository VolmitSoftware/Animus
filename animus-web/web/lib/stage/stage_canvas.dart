import 'dart:js_interop';

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:block_stage/block_stage.dart';
import 'package:block_stage/web.dart' show StageLoop, StagePainter, StagePicture;
import 'package:web/web.dart' as web;

import '../styled.dart';
import 'stage_textures.dart';

/// What takes the canvas while it is the stage that came last.
abstract interface class CanvasGuest {
  StageController get stage;

  /// The canvas is here: put it on the page.
  void take(web.HTMLCanvasElement canvas);

  /// The canvas goes to another stage: keep its picture.
  void keepStill();

  /// The browser has no canvas that can draw 3D.
  void refuse();

  /// The browser took the picture away, or gave it back.
  void lose({required bool lost});

  /// Right before a picture. True while the things on the stage go on moving.
  bool before(double ticks);

  /// The picture is on the canvas.
  void after(StageFrame frame);
}

/// What draws, and what brings its textures.
typedef StageTools = ({StageLoop loop, StagePainter painter, StageTextures textures});

/// The one canvas that every stage draws on. A browser allows few of them, and
/// each would hold all textures. The stage that came last has it; the one below
/// shows its last picture until it gets the canvas back.
final class StageCanvas {
  final List<CanvasGuest> _guests = <CanvasGuest>[];
  web.HTMLCanvasElement? _canvas;
  StagePainter? _painter;
  StageLoop? _loop;
  StageTextures? _textures;

  /// How many canvases were made and not given back. More than one only after
  /// a loss.
  int made = 0;

  bool isWith(CanvasGuest guest) => identical(_guests.lastOrNull, guest);

  void enter(CanvasGuest guest) {
    _guests.lastOrNull?.keepStill();
    _guests.add(guest);
    _give(guest);
  }

  void leave(CanvasGuest guest) {
    final bool had = isWith(guest);
    _guests.remove(guest);
    if (!had) return;
    _canvas?.remove();
    if (_guests.lastOrNull case final CanvasGuest below) {
      _give(below);
    } else {
      _loop?.seen = false;
    }
  }

  /// [guest] shows another stage.
  void change(CanvasGuest guest) {
    if (isWith(guest)) _give(guest);
  }

  /// Makes a new canvas in place of a lost one.
  void startAgain() {
    if (!(_painter?.lost ?? false)) return;
    _loop?.dispose();
    _canvas?.remove();
    _painter = null;
    if (_guests.lastOrNull case final CanvasGuest guest) _give(guest);
  }

  /// The steps before a picture of [stage] at [ticks]. [settle] puts on it what
  /// waited for its textures. True while it goes on moving.
  static bool prepare(StageTextures textures, StageController stage, double ticks, {void Function()? settle}) {
    textures
      ..pictures = stage.pictures
      ..follow(stage.models);
    final bool moves = stage.moment?.call(ticks) ?? false;
    settle?.call();
    textures.bring(stage.stage);
    return moves;
  }

  int _asked = 0;

  /// The canvas was made for a picture, and no stage has it.
  bool _lent = false;

  /// What the stage in front shows, as a file. Null without one.
  Future<StagePicture>? shown() => _guests.isEmpty || (_painter?.lost ?? true) ? null : _loop!.picture();

  /// [stage] in its own size and view, as a file. The page keeps what it shows.
  /// Null in a browser that cannot draw it.
  Future<StagePicture?> picture(StageController stage) async {
    if (_painter == null) {
      _open();
      _lent = _painter != null;
    }
    final StagePainter? painter = _painter;
    final StageTextures? textures = _textures;
    if (painter == null || textures == null || painter.lost) return null;
    void bring() {
      final Pixels? Function(String id)? shown = textures.pictures;
      prepare(textures, stage, stage.clock.ticks);
      textures.pictures = shown;
    }

    stage.models?.addListener(bring);
    _asked++;
    Set<String> failed = const <String>{};
    try {
      final StagePicture file = await painter.pictureOf(() {
        bring();
        failed = textures.failed.toSet();
        return StageFrame.of(stage.stage, eye: stage.camera.eye, time: stage.clock.ticks, width: stage.widthPx, height: stage.heightPx);
      });
      return StagePicture(file.png, file.width, file.height, <String>{...file.missing, ...failed});
    } finally {
      stage.models?.removeListener(bring);
      if (--_asked == 0 && _lent) _close();
    }
  }

  void _close() {
    _lent = false;
    made--;
    _loop?.dispose();
    _painter?.dispose();
    _loop = null;
    _painter = null;
    _textures = null;
    _canvas = null;
  }

  void _give(CanvasGuest guest) {
    if (_painter == null) _open();
    _lent = false;
    final StagePainter? painter = _painter;
    if (painter == null) return guest.refuse();
    _loop!
      ..stage = guest.stage.stage
      ..rig = guest.stage.camera
      ..clock = guest.stage.clock
      ..before = guest.before
      ..after = guest.after;
    guest.take(_canvas!);
    if (painter.lost) guest.lose(lost: true);
  }

  void _open() {
    final web.HTMLCanvasElement canvas = styled('canvas', const <String, String>{'position': 'absolute', 'inset': '0', 'width': '100%', 'height': '100%', 'display': 'block'}) as web.HTMLCanvasElement;
    canvas.setAttribute('aria-hidden', 'true');
    final StagePainter? painter;
    try {
      painter = StagePainter.on(canvas);
    } on Object catch (error) {
      web.console.warn('The 3D view did not start: $error'.toJS);
      return;
    }
    if (painter == null) return;
    made++;
    _canvas = canvas;
    _painter = painter;
    final StageLoop loop = _loop = StageLoop(painter: painter, stage: Stage(), rig: OrbitRig());
    _textures = StageTextures(painter, loop.touch);
    void tell({required bool lost}) {
      if (identical(_canvas, canvas)) _guests.lastOrNull?.lose(lost: lost);
    }

    canvas
      ..addEventListener('webglcontextlost', ((web.Event _) => tell(lost: true)).toJS)
      ..addEventListener('webglcontextrestored', ((web.Event _) => tell(lost: false)).toJS);
  }

  /// Null while [guest] does not have the canvas.
  StageTools? toolsFor(CanvasGuest guest) => _painter == null || !isWith(guest) ? null : (loop: _loop!, painter: _painter!, textures: _textures!);
}
