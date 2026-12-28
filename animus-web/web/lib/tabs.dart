import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:animus_editor/state/workspace_coordination.dart';
import 'package:web/web.dart' as web;

/// Save and delete notices between tabs over `BroadcastChannel`.
final class BrowserWorkspaceEvents implements WorkspaceEvents {
  BrowserWorkspaceEvents._(this._channel);

  static const String channelName = 'animus.workspace';

  final web.BroadcastChannel _channel;

  /// The channel, or no notices when the browser has no BroadcastChannel.
  static WorkspaceEvents open() {
    try {
      return BrowserWorkspaceEvents._(web.BroadcastChannel(channelName));
    } on Object {
      return const SilentWorkspaceEvents();
    }
  }

  @override
  void announce(WorkspaceEvent event) {
    try {
      _channel.postMessage(event.toJson().jsify());
    } on Object {
      return;
    }
  }

  @override
  void listen(void Function(WorkspaceEvent event) listener) {
    _channel.addEventListener('message', ((web.MessageEvent message) {
      final WorkspaceEvent? event = WorkspaceEvent.fromJson(message.data.dartify());
      if (event != null) listener(event);
    }).toJS);
  }
}

/// Named exclusive locks over Web Locks, held until [release] or until the
/// tab closes. [hold] waits for the tab that has the lock to let go.
final class BrowserWorkspaceLocks implements WorkspaceLocks {
  BrowserWorkspaceLocks._(this._manager);

  final web.LockManager _manager;
  final Map<String, Completer<void>> _held = <String, Completer<void>>{};
  final Map<String, web.AbortController> _waiting = <String, web.AbortController>{};

  /// The browser's locks, or locks every tab owns when Web Locks is missing.
  static WorkspaceLocks open() {
    try {
      final JSAny? manager = (web.window.navigator as JSObject)['locks'];
      if (manager == null || manager.isUndefinedOrNull) return const UnsharedWorkspaceLocks();
      return BrowserWorkspaceLocks._(manager as web.LockManager);
    } on Object {
      return const UnsharedWorkspaceLocks();
    }
  }

  JSFunction _granted(String name, void Function(bool granted) done) => ((JSAny? lock) {
        if (lock == null || lock.isUndefinedOrNull) {
          done(false);
          return null;
        }
        final Completer<void> release = Completer<void>();
        _held[name] = release;
        done(true);
        return release.future.toJS;
      }).toJS;

  @override
  Future<bool> tryHold(String name) {
    if (_held.containsKey(name)) return Future<bool>.value(true);
    final Completer<bool> result = Completer<bool>();
    void done(bool granted) {
      if (!result.isCompleted) result.complete(granted);
    }

    try {
      _manager.request(name, web.LockOptions(ifAvailable: true), _granted(name, done)).toDart.then((JSAny? _) {}, onError: (Object _) => done(false));
    } on Object {
      done(true);
    }
    return result.future;
  }

  @override
  Future<void> hold(String name) {
    if (_held.containsKey(name)) return Future<void>.value();
    final Completer<void> result = Completer<void>();
    final web.AbortController abort = web.AbortController();
    _waiting[name] = abort;
    void done(bool granted) {
      _waiting.remove(name);
      if (granted && !result.isCompleted) result.complete();
    }

    _manager.request(name, web.LockOptions(signal: abort.signal), _granted(name, done)).toDart.then((JSAny? _) {}, onError: (Object _) {});
    return result.future;
  }

  @override
  void release(String name) {
    _waiting.remove(name)?.abort();
    _held.remove(name)?.complete();
  }
}
