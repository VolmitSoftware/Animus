import 'dart:js_interop';
import 'dart:math' as math;

import 'package:animus_editor/host/pixels.dart';
import 'package:animus_editor/host/slots.dart';
import 'package:arcane_ui_jaspr/arcane_ui_jaspr.dart' show KeptNode;
import 'package:jaspr/jaspr.dart';
import 'package:web/web.dart' as web;

import '../image_decoding.dart' show pictureCanvas;
import '../styled.dart';

/// The lines and shapes of a map or a timeline. The canvas has a pixel for
/// each of the screen, and one frame paints however many changes came in.
class DrawingBox extends StatefulComponent {
  const DrawingBox(this.drawing, {super.key});

  final Drawing drawing;

  @override
  State<DrawingBox> createState() => _DrawingBoxState();
}

class _DrawingBoxState extends State<DrawingBox> {
  web.HTMLCanvasElement? _canvas;
  web.ResizeObserver? _sizes;
  double _width = 0, _height = 0;
  int? _frame;

  /// The ground as a canvas, which a frame can scale. Pixels it cannot.
  Pixels? _groundOf;
  web.HTMLCanvasElement? _ground;

  web.Element _make() => _canvas = styled('canvas', const <String, String>{'display': 'block', 'position': 'absolute', 'inset': '0', 'width': '100%', 'height': '100%', 'pointer-events': 'none'}) as web.HTMLCanvasElement
    ..setAttribute('aria-hidden', 'true');

  void _attach(web.Element canvas) {
    _sizes = web.ResizeObserver(((JSArray<web.ResizeObserverEntry> _, web.ResizeObserver _) => _measure()).toJS)..observe(canvas);
    _measure();
  }

  void _measure() {
    final web.HTMLCanvasElement? canvas = _canvas;
    if (!mounted || canvas == null) return;
    final double width = canvas.clientWidth.toDouble(), height = canvas.clientHeight.toDouble();
    if (width != _width || height != _height) {
      _width = width;
      _height = height;
      if (width > 0 && height > 0) component.drawing.onSize?.call(width, height);
    }
    _paintSoon();
  }

  void _paintSoon() => _frame ??= web.window.requestAnimationFrame(((double _) {
        _frame = null;
        _paint();
      }).toJS);

  @override
  void didUpdateComponent(DrawingBox oldComponent) {
    super.didUpdateComponent(oldComponent);
    final Drawing now = component.drawing, before = oldComponent.drawing;
    if (!identical(now.shapes, before.shapes) || now.view != before.view || !identical(now.ground?.image, before.ground?.image) || now.ground?.x != before.ground?.x || now.ground?.y != before.ground?.y) _paintSoon();
  }

  @override
  void dispose() {
    _sizes?.disconnect();
    if (_frame case final int frame) web.window.cancelAnimationFrame(frame);
    super.dispose();
  }

  void _paint() {
    final web.HTMLCanvasElement? canvas = _canvas;
    if (!mounted || canvas == null || _width <= 0 || _height <= 0) return;
    final double sharp = web.window.devicePixelRatio;
    final int width = (_width * sharp).round(), height = (_height * sharp).round();
    if (canvas.width != width) canvas.width = width;
    if (canvas.height != height) canvas.height = height;
    final web.CanvasRenderingContext2D out = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
    out
      ..setTransform(sharp.toJS, 0, 0, sharp, 0, 0)
      ..clearRect(0, 0, _width, _height)
      ..lineCap = 'round'
      ..lineJoin = 'round';
    final Drawing drawing = component.drawing;
    _paintGround(out, drawing);
    for (final DrawnShape shape in drawing.shapes) {
      _draw(out, drawing.view, shape);
    }
  }

  void _paintGround(web.CanvasRenderingContext2D out, Drawing drawing) {
    final DrawnGround? ground = drawing.ground;
    if (ground == null) return;
    if (!identical(_groundOf, ground.image)) {
      _groundOf = ground.image;
      _ground = pictureCanvas(ground.image);
    }
    final (double x, double y) = _at(drawing.view, ground.x, ground.y);
    out
      ..imageSmoothingEnabled = false
      ..drawImage(_ground!, x, y, ground.width * drawing.view.scale, ground.height * drawing.view.scale);
  }

  (double, double) _at(DrawnView view, double x, double y) => view.toBox(x, y, _width, _height);

  static String _color(int argb) => '#${(argb & 0xffffff).toRadixString(16).padLeft(6, '0')}${((argb >> 24) & 0xff).toRadixString(16).padLeft(2, '0')}';

  void _stroke(web.CanvasRenderingContext2D out, int color, double width, List<double>? dashes) => out
    ..strokeStyle = _color(color).toJS
    ..lineWidth = width
    ..setLineDash(<JSNumber>[for (final double each in dashes ?? const <double>[]) each.toJS].toJS)
    ..stroke();

  void _fill(web.CanvasRenderingContext2D out, int? color) {
    if (color == null) return;
    out
      ..fillStyle = _color(color).toJS
      ..fill();
  }

  void _draw(web.CanvasRenderingContext2D out, DrawnView view, DrawnShape shape) {
    switch (shape) {
      case DrawnLine(:final List<(double, double)> points):
        if (points.isEmpty) return;
        out.beginPath();
        for (final (int index, (double px, double py)) in points.indexed) {
          final (double x, double y) = _at(view, px, py);
          index == 0 ? out.moveTo(x, y) : out.lineTo(x, y);
        }
        if (shape.closed) out.closePath();
        _fill(out, shape.fill);
        _stroke(out, shape.color, shape.width, shape.dashes);
      case DrawnArrow():
        final (double x1, double y1) = _at(view, shape.x1, shape.y1);
        final (double x2, double y2) = _at(view, shape.x2, shape.y2);
        out
          ..beginPath()
          ..moveTo(x1, y1)
          ..lineTo(x2, y2);
        _stroke(out, shape.color, shape.width, null);
        if (math.sqrt(math.pow(x2 - x1, 2) + math.pow(y2 - y1, 2)) < shape.tip) return;
        final double turn = math.atan2(y2 - y1, x2 - x1);
        final double x = shape.middle ? (x1 + x2) / 2 + math.cos(turn) * shape.tip / 2 : x2;
        final double y = shape.middle ? (y1 + y2) / 2 + math.sin(turn) * shape.tip / 2 : y2;
        out
          ..beginPath()
          ..moveTo(x, y)
          ..lineTo(x - shape.tip * math.cos(turn - 0.45), y - shape.tip * math.sin(turn - 0.45))
          ..lineTo(x - shape.tip * math.cos(turn + 0.45), y - shape.tip * math.sin(turn + 0.45))
          ..closePath();
        _fill(out, shape.color);
      case DrawnCircle():
        final (double x, double y) = _at(view, shape.x, shape.y);
        out
          ..beginPath()
          ..arc(x, y, math.max(0, shape.pixels ? shape.radius : shape.radius * view.scale), 0, math.pi * 2);
        _fill(out, shape.fill);
        if (shape.width > 0) _stroke(out, shape.color, shape.width, shape.dashes);
      case DrawnRect():
        final (double x, double y) = _at(view, shape.x, shape.y);
        out
          ..beginPath()
          ..rect(x, y, shape.width * view.scale, shape.height * view.scale);
        _fill(out, shape.fill);
        if (shape.line > 0) _stroke(out, shape.color, shape.line, null);
      case DrawnText():
        final (double x, double y) = _at(view, shape.x, shape.y);
        out
          ..font = '${shape.size}px Inter, system-ui, sans-serif'
          ..textAlign = shape.centered ? 'center' : 'left'
          ..textBaseline = 'middle';
        if (shape.halo case final int halo) {
          out
            ..setLineDash(<JSNumber>[].toJS)
            ..strokeStyle = _color(halo).toJS
            ..lineWidth = 3
            ..strokeText(shape.text, x + shape.dx, y + shape.dy);
        }
        out
          ..fillStyle = _color(shape.color).toJS
          ..fillText(shape.text, x + shape.dx, y + shape.dy);
    }
  }

  @override
  Component build(BuildContext context) => KeptNode(_make, onShown: _attach);
}
