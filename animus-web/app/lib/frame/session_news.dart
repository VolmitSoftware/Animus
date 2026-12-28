import 'dart:async';

import 'package:arcane_ui/workbench.dart';

import '../logic/page/editor_mode.dart';
import '../logic/page/hidden_kinds.dart';
import '../model/server_binding.dart' show documentKey;
import '../state/live_session.dart';
import '../state/workspace_route.dart';
import '../state/save_state.dart';
import 'editor_scope.dart';

/// Turns what the live session reports into toasts, but for what the notice
/// strip or the footer says already.
final class SessionNews {
  SessionNews(this.editor) {
    _notices = editor.services.notices.listen(_noticed);
  }

  final Editor editor;
  late final StreamSubscription<LiveNotice> _notices;
  final ArrivalNotices _arrivals = ArrivalNotices(window: const Duration(seconds: 10));
  LiveSession? _session;
  StreamSubscription<List<DocumentRef>>? _arriving;
  StreamSubscription<List<UpdatedFile>>? _updating;

  /// Said while an apply runs. Kept until it is known whether a reminder
  /// tells the same.
  LiveNotice? _held;

  void look() {
    final LiveSession? session = editor.session;
    if (!identical(session, _session)) {
      _session = session;
      _held = null;
      _arrivals.clear();
      unawaited(_arriving?.cancel());
      _arriving = session?.arrivals.listen(_arrived);
      unawaited(_updating?.cancel());
      _updating = session?.updates.listen(_updated);
      editor.reveal.forget();
    }
    final LiveNotice? held = _held;
    if (held == null || session == null || session.busy != null) return;
    _held = null;
    final bool told = session.saveState.phase == SavePhase.failed || session.stale.isNotEmpty || session.conflicts.isNotEmpty || (session.binding?.pending.isNotEmpty ?? false);
    if (!told) _say(held);
  }

  void _noticed(LiveNotice notice) {
    if (!notice.toast || notice.connection) return;
    final String? busy = editor.session?.busy;
    final bool bad = notice.level == NoticeLevel.warning || notice.level == NoticeLevel.error;
    if (bad && (busy == 'Applying' || busy == 'Undoing')) {
      _held = notice;
    } else {
      _say(notice);
    }
  }

  void _say(LiveNotice notice) {
    final String? command = notice.copy;
    editor.toasts.say(
      notice.message,
      tone: switch (notice.level) {
        NoticeLevel.success => WorkTone.success,
        NoticeLevel.warning => WorkTone.warning,
        NoticeLevel.error => WorkTone.problem,
        NoticeLevel.info => WorkTone.neutral,
      },
      act: command == null ? null : 'Copy command',
      onAct: command == null ? null : () => unawaited(editor.actions.copyText(command, 'Copied $command')),
    );
  }

  void _arrived(List<DocumentRef> files) {
    if (editor.advanced) return;
    final String? workspaceId = editor.store.workspace?.id;
    final AdvancedNotice? notice = _arrivals.add(Arrival.server, <ArrivedDocument>[for (final DocumentRef file in files) (kind: file.kind, id: file.id)]);
    if (notice == null || workspaceId == null) return;
    editor.toasts.say(
      notice.message,
      act: 'Switch to Advanced',
      onAct: () {
        _arrivals.clear();
        editor.view.setMode(EditorMode.advanced);
        editor.go(notice.landing(workspaceId));
      },
    );
  }

  /// The rows of what somebody else wrote are lit once.
  void _updated(List<UpdatedFile> files) {
    final DocumentRoute? open = editor.file;
    editor.reveal.updated(files, open: open == null ? null : documentKey(open.kind, open.documentId));
  }

  Future<void> dispose() async {
    await _notices.cancel();
    await _arriving?.cancel();
    await _updating?.cancel();
  }
}
