import 'dart:async';
import 'dart:js_interop';

import 'package:animus_editor/host/editor_host.dart';
import 'package:web/web.dart' as web;

/// The window as the browser reports it.
final class BrowserPageState implements PageState {
  BrowserPageState() {
    final JSFunction changed = ((web.Event _) => _changes.add(null)).toJS;
    for (final web.MediaQueryList query in <web.MediaQueryList>[_dark, _reducedMotion]) {
      query.addEventListener('change', changed);
    }
    for (final String event in const <String>['focus', 'blur', 'offline']) {
      web.window.addEventListener(event, changed);
    }
    web.window.addEventListener('pagehide', ((web.Event _) => _leaves.add(null)).toJS);
    web.window.addEventListener('online', ((web.Event _) => _woke()).toJS);
    web.document.addEventListener('visibilitychange', ((web.Event _) => hidden ? _changes.add(null) : _woke()).toJS);
  }

  final web.MediaQueryList _dark = web.window.matchMedia('(prefers-color-scheme: dark)');
  final web.MediaQueryList _reducedMotion = web.window.matchMedia('(prefers-reduced-motion: reduce)');
  final StreamController<void> _changes = StreamController<void>.broadcast(sync: true);
  final StreamController<void> _wakes = StreamController<void>.broadcast(sync: true);
  final StreamController<void> _leaves = StreamController<void>.broadcast(sync: true);

  void _woke() {
    _changes.add(null);
    _wakes.add(null);
  }

  @override
  bool get dark => _dark.matches;

  @override
  bool get hidden => web.document.visibilityState == 'hidden';

  @override
  bool get focused => web.document.hasFocus();

  @override
  bool get reducedMotion => _reducedMotion.matches;

  @override
  Stream<void> get changes => _changes.stream;

  @override
  Stream<void> get wakes => _wakes.stream;

  @override
  Stream<void> get leaves => _leaves.stream;
}
