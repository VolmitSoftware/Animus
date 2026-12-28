import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' as math;

import 'package:animus_editor/host/slots.dart' show StagePoint, StageView;
import 'package:animus_editor/parts/stage/stage_controller.dart';
import 'package:web/web.dart' as web;

/// The pointer on a stage: a drag turns the view, with Shift or another
/// button it moves it, two fingers zoom, and a press that stays in place
/// picks. Keys come through the page.
final class StageInput {
  StageInput(this._box, this._view) {
    _on('pointerdown', _down);
    _on('pointermove', _move);
    _on('pointerup', _up);
    _on('pointerleave', (web.Event _) => _rest(null));
    _on('pointercancel', _up);
    _on('contextmenu', _menu);
    _on('wheel', _wheel);
    _on('touchstart', _touchStart);
    _on('touchmove', _touchMove);
    _on('touchend', _touchEnd);
    _on('touchcancel', _touchEnd);
  }

  final web.HTMLElement _box;
  final StageView Function() _view;

  /// How far a press may slip and still pick.
  static const double _slip = 4;

  /// Milliseconds after which a finger that rests is a long press.
  static const double _long = 500;

  int? _pointer;
  bool _pans = false, _moved = false, _held = false, _asks = false;
  double _since = 0;
  double _x = 0, _y = 0, _downX = 0, _downY = 0;
  bool _pinches = false;
  double _pinch = 0, _pinchX = 0, _pinchY = 0;

  /// The box goes away together with its listeners.
  void _on(String type, void Function(web.Event event) take) => _box.addEventListener(type, take.toJS, <String, Object?>{'passive': false}.jsify()! as JSObject);

  StageController get _stage => _view().controller;

  StagePoint _point(web.PointerEvent event) {
    final web.DOMRect area = _box.getBoundingClientRect();
    return StagePoint(_number(event, 'clientX') - area.left, _number(event, 'clientY') - area.top, shift: event.shiftKey, control: event.ctrlKey || event.metaKey);
  }

  void _down(web.Event raw) {
    final web.PointerEvent event = raw as web.PointerEvent;
    if (_pointer != null) return;
    _pointer = event.pointerId;
    _x = _downX = _number(event, 'clientX');
    _y = _downY = _number(event, 'clientY');
    _moved = _asks = false;
    _since = event.timeStamp;
    _held = event.button == 0 && (_view().onPress?.call(_point(event)) ?? false);
    _pans = event.button == 1 || event.button == 2 || event.shiftKey;
    _box.setPointerCapture(event.pointerId);
    _box.style.setProperty('cursor', 'grabbing');
  }

  void _move(web.Event raw) {
    final web.PointerEvent event = raw as web.PointerEvent;
    if (_pointer == null) return _rest(event);
    if (event.pointerId != _pointer) return;
    final double x = _number(event, 'clientX'), y = _number(event, 'clientY');
    final double dx = x - _x, dy = y - _y;
    _x = x;
    _y = y;
    if ((x - _downX).abs() + (y - _downY).abs() > _slip) _moved = true;
    if (_held) return _view().onDrag?.call(_point(event));
    if (!_pinches) _pans ? _stage.slideBy(dx, dy) : _stage.turnBy(dx, dy);
  }

  /// The pointer is over the stage without a press, or has left it.
  void _rest(web.PointerEvent? event) {
    final bool Function(StagePoint? point)? point = _view().onPoint;
    if (point == null || _pointer != null || event?.pointerType == 'touch') return;
    _box.style.setProperty('cursor', point(event == null ? null : _point(event)) ? 'pointer' : 'grab');
  }

  void _up(web.Event raw) {
    final web.PointerEvent event = raw as web.PointerEvent;
    if (event.pointerId != _pointer) return;
    _pointer = null;
    _box.style.setProperty('cursor', 'grab');
    final bool ended = event.type == 'pointerup';
    if (_held) {
      _held = false;
      _view().onRelease?.call(ended ? _point(event) : null);
    } else if (ended && !_moved && !_pinches) {
      final void Function(StagePoint point)? second = _view().onSecond;
      if (event.button == 2 || second != null && (_asks || event.pointerType == 'touch' && event.timeStamp - _since >= _long)) {
        second?.call(_point(event));
      } else if (event.button == 0) {
        _view().onPick?.call(_point(event));
      }
    }
  }

  /// A Mac asks for a menu with Ctrl and the first button too, Android with a
  /// long press.
  void _menu(web.Event event) {
    event.preventDefault();
    _asks = _pointer != null;
  }

  /// Without Ctrl or Cmd the wheel scrolls the page, until the stage has the
  /// focus. Pinching a trackpad arrives as a wheel with Ctrl.
  void _wheel(web.Event raw) {
    final web.WheelEvent event = raw as web.WheelEvent;
    if (!event.ctrlKey && !event.metaKey && !_focused) return;
    event.preventDefault();
    // A line of a wheel is 16 pixels, a page 400.
    _stage.zoomBy(_number(event, 'deltaY') * const <double>[1, 16, 400][event.deltaMode]);
  }

  bool get _focused {
    final web.Element? active = web.document.activeElement;
    return active != null && !identical(active, web.document.body) && active.contains(_box);
  }

  void _touchStart(web.Event raw) {
    final web.TouchEvent event = raw as web.TouchEvent;
    if (event.touches.length != 2) return;
    event.preventDefault();
    _pinches = true;
    _pinch = _spread(event);
    final (double x, double y) = _middle(event);
    _pinchX = x;
    _pinchY = y;
  }

  void _touchMove(web.Event raw) {
    final web.TouchEvent event = raw as web.TouchEvent;
    if (event.touches.length != 2) return;
    event.preventDefault();
    final double spread = _spread(event);
    final (double x, double y) = _middle(event);
    if (_pinch > 0) _stage.zoomBy((_pinch - spread) * 2);
    _stage.slideBy(x - _pinchX, y - _pinchY);
    _pinch = spread;
    _pinchX = x;
    _pinchY = y;
  }

  void _touchEnd(web.Event raw) {
    if ((raw as web.TouchEvent).touches.length < 2) _pinches = false;
  }

  /// `package:web` has these as whole numbers; browsers give fractions.
  static double _number(JSObject from, String name) => (from[name]! as JSNumber).toDartDouble;

  static double _spread(web.TouchEvent event) {
    final web.Touch a = event.touches.item(0)!, b = event.touches.item(1)!;
    final double dx = _number(a, 'clientX') - _number(b, 'clientX'), dy = _number(a, 'clientY') - _number(b, 'clientY');
    return math.sqrt(dx * dx + dy * dy);
  }

  static (double, double) _middle(web.TouchEvent event) {
    final web.Touch a = event.touches.item(0)!, b = event.touches.item(1)!;
    return ((_number(a, 'clientX') + _number(b, 'clientX')) / 2, (_number(a, 'clientY') + _number(b, 'clientY')) / 2);
  }
}
