import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:animus_editor/host/slots.dart';
import 'package:animus_editor/mc/gui/screen/screen_art.dart';
import 'package:animus_editor/mc/gui/screen/screen_sheet.dart';
import 'package:animus_editor/parts/gui/head_skins.dart';
import 'package:animus_editor/parts/gui/screen_controller.dart';
import 'package:animus_editor/services/skin_images.dart' show LoadedSkin;
import 'package:arcane_ui_jaspr/arcane_ui_jaspr.dart' show KeptNode;
import 'package:jaspr/jaspr.dart';
import 'package:web/web.dart' as web;

import '../image_decoding.dart' show pictureCanvas;
import '../stage/item_icons.dart';
import '../styled.dart';
import 'screen_painter.dart';

/// The canvas of a window of the game. It is painted when something changed,
/// and with the ticks of the game while a letter scrambles or an item shimmers.
class ScreenBox extends StatefulComponent {
  const ScreenBox(this.view, {super.key});

  final ScreenView view;

  @override
  State<ScreenBox> createState() => _ScreenBoxState();
}

class _ScreenBoxState extends State<ScreenBox> {
  static final Expando<web.HTMLCanvasElement> _sheets = Expando<web.HTMLCanvasElement>('screen sprites');

  final List<void Function()> _stops = <void Function()>[];
  late ScreenController _screen = component.view.controller;
  late final ItemIcons _icons = ItemIcons.of(component.view.models);
  late final HeadSkins _heads = component.view.heads;
  web.HTMLCanvasElement? _canvas;
  int? _frame;
  Timer? _next;

  @override
  void initState() {
    super.initState();
    _follow();
    _icons.addListener(_soon);
    _heads.addListener(_soon);
  }

  void _follow() {
    _screen
      ..onChange = _soon
      ..pack.addListener(_soon);
    unawaited(_screen.pack.load());
  }

  void _leave() => _screen
    ..onChange = null
    ..pack.removeListener(_soon);

  @override
  void didUpdateComponent(ScreenBox oldComponent) {
    super.didUpdateComponent(oldComponent);
    if (!identical(component.view.controller, _screen)) {
      _leave();
      _screen = component.view.controller;
      _follow();
      _screen.density = web.window.devicePixelRatio;
    }
    _soon();
  }

  web.Element _make() => _canvas = styled('canvas', const <String, String>{
    'display': 'block',
    'position': 'absolute',
    'inset': '0',
    'width': '100%',
    'height': '100%',
  }) as web.HTMLCanvasElement..setAttribute('aria-hidden', 'true');

  void _attach(web.Element canvas) {
    final web.ResizeObserver sizes = web.ResizeObserver(((JSArray<web.ResizeObserverEntry> _, web.ResizeObserver _) => _paint()).toJS)..observe(canvas);
    _stops.add(() => sizes.disconnect());
    // The slot around the canvas has no box, and the spots lie beside it.
    web.Element? around = canvas.parentElement;
    while (around != null && web.window.getComputedStyle(around).display == 'contents') {
      around = around.parentElement;
    }
    if (around == null) return;
    final web.Element room = around;
    void hear(String name, void Function(web.Event event) handler, {bool passive = true, bool first = false}) {
      final JSFunction listener = handler.toJS;
      room.addEventListener(name, listener, web.AddEventListenerOptions(passive: passive, capture: first));
      _stops.add(() => room.removeEventListener(name, listener, web.EventListenerOptions(capture: first)));
    }

    void point(web.Event event) {
      _screen.point(_placeOf(event));
    }

    hear('pointermove', point);
    hear('pointerdown', point);
    // A finger leaves with its release, and the words it asked for stay.
    hear('pointerleave', (web.Event event) {
      if ((event as web.PointerEvent).pointerType != 'touch') _screen.point(null);
    });
    // The page hears of the press without the keys that were held.
    hear('click', first: true, (web.Event event) {
      final web.MouseEvent press = event as web.MouseEvent;
      if (press.detail > 0) _screen.shift = press.shiftKey;
    });
    hear('contextmenu', passive: false, (web.Event event) {
      final web.MouseEvent press = event as web.MouseEvent;
      final (double x, double y) = _placeOf(event);
      _screen.shift = press.shiftKey;
      if (_screen.onRight?.call(x, y) ?? false) event.preventDefault();
    });
    hear('wheel', passive: false, (web.Event event) {
      final web.WheelEvent wheel = event as web.WheelEvent;
      final double rows = wheel.deltaMode == web.WheelEvent.DOM_DELTA_PIXEL ? wheel.deltaY / 40 : wheel.deltaY;
      if (_screen.onWheel?.call(rows) ?? false) event.preventDefault();
    });
    _watchDensity();
  }

  /// Fine screens have places between two pixels, which `clientX` of the
  /// bindings cannot hold.
  (double, double) _placeOf(web.Event event) {
    final web.DOMRect area = _canvas!.getBoundingClientRect();
    double at(String name) => event.getProperty<JSNumber>(name.toJS).toDartDouble;
    return (at('clientX') - area.left, at('clientY') - area.top);
  }

  /// A window that moves to another screen changes how fine it is.
  void _watchDensity() {
    if (!mounted) return;
    _screen.density = web.window.devicePixelRatio;
    final web.MediaQueryList now = web.window.matchMedia('(resolution: ${web.window.devicePixelRatio}dppx)');
    final JSFunction changed = ((web.Event _) => _watchDensity()).toJS;
    now.addEventListener('change', changed, web.AddEventListenerOptions(once: true));
    _stops.add(() => now.removeEventListener('change', changed));
  }

  @override
  void dispose() {
    _leave();
    _icons.removeListener(_soon);
    _heads.removeListener(_soon);
    _next?.cancel();
    for (final void Function() stop in _stops) {
      stop();
    }
    if (_frame case final int frame) web.window.cancelAnimationFrame(frame);
    super.dispose();
  }

  void _soon() => _frame ??= web.window.requestAnimationFrame(
    ((double _) {
      _frame = null;
      _paint();
    }).toJS,
  );

  web.HTMLCanvasElement? _item(ScreenItem item, int side) {
    final LoadedSkin? skin = item.head == null ? null : _heads.of(item.head!);
    return _icons.picture((item.key, item.glint, item.dye, skin?.textureId), side, skin: skin?.pixels);
  }

  void _paint() {
    final web.HTMLCanvasElement? canvas = _canvas;
    final ScreenArt? art = _screen.art;
    if (!mounted || canvas == null) return;
    final double sharp = web.window.devicePixelRatio;
    final int width = (canvas.clientWidth * sharp).round(), height = (canvas.clientHeight * sharp).round();
    if (width <= 0 || height <= 0) return;
    if (canvas.width != width) canvas.width = width;
    if (canvas.height != height) canvas.height = height;
    final web.CanvasRenderingContext2D ink = canvas.getContext('2d')! as web.CanvasRenderingContext2D..clearRect(0, 0, width, height);
    if (art == null) return;
    _screen.measured(canvas.clientWidth.toDouble(), canvas.clientHeight.toDouble());
    final double now = web.window.performance.now();
    final ScreenSheet sheet = _screen.sheet(tick: now ~/ 50);
    ScreenPainter(
      ink,
      art: art,
      sheet: _sheets[art] ??= pictureCanvas(art.sheet),
      step: (_screen.place.scale * sharp).round().clamp(1, 64),
      left: (_screen.place.left * sharp).round(),
      top: (_screen.place.top * sharp).round(),
      item: _item,
    ).paint(sheet.marks);
    canvas.setAttribute('data-marks', '${sheet.marks.length}');
    _next?.cancel();
    _next = sheet.moves ? Timer(const Duration(milliseconds: 50), _soon) : null;
  }

  @override
  Component build(BuildContext context) => KeptNode(_make, onShown: _attach);
}
