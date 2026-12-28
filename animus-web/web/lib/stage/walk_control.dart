import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:animus_editor/host/slots.dart' show StagePoint, StageView;
import 'package:animus_editor/parts/stage/walk_keys.dart';
import 'package:web/web.dart' as web;

import '../styled.dart';

/// A stage that somebody walks through: keys and the left thumb walk, a drag
/// and the right thumb look around, and a press that stays in place meets
/// whoever is there.
final class WalkControl {
  WalkControl(this._box, this._view) {
    _box.style.setProperty('touch-action', 'none');
    _on(_box, 'pointerdown', _down);
    _on(_box, 'pointermove', _move);
    _on(_box, 'pointerup', _up);
    _on(_box, 'pointercancel', _up);
    _on(_box, 'pointerleave', (web.Event _) => _rest(null));
    _on(_box, 'contextmenu', (web.Event event) => event.preventDefault());
    _on(web.document, 'keydown', _key);
    _on(web.document, 'keyup', (web.Event event) {
      _keys.up((event as web.KeyboardEvent).code);
      _walk();
    });
    _on(web.window, 'blur', (web.Event _) => _clear());
  }

  final web.HTMLElement _box;
  final StageView Function() _view;
  final WalkKeys _keys = WalkKeys();
  final List<void Function()> _stops = <void Function()>[];
  final Map<int, _Finger> _fingers = <int, _Finger>{};
  web.Element? _ring;

  /// The part of the width where a thumb walks.
  static const double _thumb = .4;

  /// How far a press may slip, and milliseconds after which a finger that
  /// rests is a hit.
  static const double _slip = 4, _long = 500;

  void _on(web.EventTarget target, String type, void Function(web.Event event) take) {
    final JSFunction listener = take.toJS;
    target.addEventListener(type, listener);
    _stops.add(() => target.removeEventListener(type, listener));
  }

  void dispose() {
    _clear();
    for (final void Function() each in _stops) {
      each();
    }
  }

  void _clear() {
    _keys.clear();
    _fingers.clear();
    _ring?.remove();
    _ring = null;
    _walk();
  }

  void _walk() => _view().onWalk?.call(_keys.input);

  /// Letters walk while the focus is anywhere on the stage and its bars. The
  /// other keys belong to a button that has the focus.
  void _key(web.Event raw) {
    final web.KeyboardEvent event = raw as web.KeyboardEvent;
    if (event.ctrlKey || event.metaKey || event.altKey) return;
    final web.Element? active = web.document.activeElement;
    if (active != null && !active.contains(_box)) {
      final bool within = web.document.getElementById(_view().walksIn ?? '')?.contains(active) ?? false;
      if (!within || !event.code.startsWith('Key') || active.matches('input, textarea, select')) return;
    }
    if (_keys.down(event.code, event.timeStamp)) _walk();
  }

  static double _number(JSObject from, String name) => (from[name]! as JSNumber).toDartDouble;

  StagePoint _point(web.PointerEvent event) {
    final web.DOMRect area = _box.getBoundingClientRect();
    return StagePoint(
      _number(event, 'clientX') - area.left,
      _number(event, 'clientY') - area.top,
      shift: event.shiftKey,
      control: event.ctrlKey || event.metaKey,
    );
  }

  void _down(web.Event raw) {
    final web.PointerEvent event = raw as web.PointerEvent;
    final bool touch = event.pointerType == 'touch';
    if (!touch && _fingers.isNotEmpty) return;
    final StagePoint at = _point(event);
    final bool walks = touch && at.x < _box.clientWidth * _thumb && !_fingers.values.any((_Finger each) => each.walks);
    _fingers[event.pointerId] = _Finger(at.x, at.y, since: event.timeStamp, button: event.button, walks: walks, touches: touch);
    _box.setPointerCapture(event.pointerId);
    if (!touch) _box.style.setProperty('cursor', 'grabbing');
  }

  void _move(web.Event raw) {
    final web.PointerEvent event = raw as web.PointerEvent;
    final _Finger? finger = _fingers[event.pointerId];
    if (finger == null) return _rest(event);
    final StagePoint at = _point(event);
    if ((at.x - finger.downX).abs() + (at.y - finger.downY).abs() > _slip) finger.moved = true;
    if (finger.walks) {
      _keys.stick(at.x - finger.downX, at.y - finger.downY);
      if (finger.moved) _show(finger, at);
      _walk();
    } else {
      _view().controller.turnBy(at.x - finger.x, at.y - finger.y);
    }
    finger
      ..x = at.x
      ..y = at.y;
  }

  void _up(web.Event raw) {
    final web.PointerEvent event = raw as web.PointerEvent;
    final _Finger? finger = _fingers.remove(event.pointerId);
    if (finger == null) return;
    if (!finger.touches) _rest(event);
    if (finger.walks) {
      _keys.stick(null, null);
      _ring?.remove();
      _ring = null;
      _walk();
    }
    if (event.type != 'pointerup' || finger.moved) return;
    final bool hits = finger.button == 2 || finger.button == 0 && event.ctrlKey || finger.touches && event.timeStamp - finger.since >= _long;
    if (hits) {
      _view().onSecond?.call(_point(event));
    } else if (finger.button == 0) {
      _view().onPick?.call(_point(event));
    }
  }

  void _rest(web.PointerEvent? event) {
    if (_fingers.isNotEmpty || event?.pointerType == 'touch') return;
    _box.style.setProperty('cursor', _view().onPoint?.call(event == null ? null : _point(event)) ?? false ? 'pointer' : 'grab');
  }

  /// A ring where the thumb came down, and a dot where it is.
  void _show(_Finger finger, StagePoint at) {
    const double wide = WalkKeys.reach * 2;
    final web.Element ring = _ring ??= _box.appendChild(
      styled('div', const <String, String>{
        'position': 'absolute',
        'width': '${wide}px',
        'height': '${wide}px',
        'border-radius': '50%',
        'border': '2px solid rgba(255, 255, 255, .5)',
        'pointer-events': 'none',
        'box-sizing': 'border-box',
      })..appendChild(
        styled('div', const <String, String>{
          'position': 'absolute',
          'width': '32px',
          'height': '32px',
          'border-radius': '50%',
          'background': 'rgba(255, 255, 255, .5)',
        }),
      ),
    ) as web.Element;
    final double x = (at.x - finger.downX).clamp(-WalkKeys.reach, WalkKeys.reach).toDouble(),
        y = (at.y - finger.downY).clamp(-WalkKeys.reach, WalkKeys.reach).toDouble();
    (ring as web.HTMLElement).style
      ..setProperty('left', '${finger.downX - WalkKeys.reach}px')
      ..setProperty('top', '${finger.downY - WalkKeys.reach}px');
    (ring.firstElementChild! as web.HTMLElement).style
      ..setProperty('left', '${WalkKeys.reach + x - 18}px')
      ..setProperty('top', '${WalkKeys.reach + y - 18}px');
  }
}

final class _Finger {
  _Finger(this.downX, this.downY, {required this.since, required this.button, required this.walks, required this.touches}) : x = downX, y = downY;

  final double downX, downY, since;
  final int button;
  final bool walks, touches;
  double x, y;
  bool moved = false;
}
