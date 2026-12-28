import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../config/docs_links.dart';
import '../../frame/editor_scope.dart';
import '../../logic/page/connection_words.dart';
import '../../logic/plural.dart';
import '../../model/display_name.dart';
import '../../parts/fold_group.dart';
import '../../services/server/connection_status.dart';
import '../../services/server/scope_words.dart';
import '../../services/server/server_profiles.dart';
import '../../services/server/transport.dart' show ConnectionPath;
import '../../state/live_session.dart';
import '../../state/workspace_route.dart';
import '../pair/pair_link.dart';
import '../server/fact_row.dart';

/// The paired server of the open workspace: how it stands, what this browser
/// may do on it and until when.
class ServerRows extends StatelessWidget {
  const ServerRows({super.key});

  @override
  Widget build(BuildContext context) => Watch<_Facts>(
        read: (Editor editor) {
          final LiveSession? session = editor.session;
          final Map<String, bool> open = editor.view.fileState(overviewKey).open;
          return (
            session: session,
            status: session == null ? null : editor.hub.link(session.serverId),
            profile: session == null ? null : editor.hub.server(session.serverId),
            token: session?.connection.token,
            able: session?.connection.capabilities,
            waiting: session?.waiting ?? false,
            advanced: editor.advanced,
            details: open['details'] ?? false,
            features: open['features'] ?? false,
          );
        },
        builder: (BuildContext context, Editor editor, _Facts now) {
          final LiveSession? session = now.session;
          final ServerProfile? profile = now.profile;
          if (session == null || profile == null) return const StyledBox();
          final ServerToken? token = now.token;
          return StyledBox(children: <Widget>[
            const WorkHeading('Server'),
            WorkProperties(children: <Widget>[
              _connection(editor, session, now),
              if (profile.scopes.isNotEmpty) WorkProperty(label: 'Allows', control: Fact(scopeSentences(profile.scopes).join(', '))),
              if (profile.folders case final List<String> folders) WorkProperty(label: 'Folders', control: Fact(folders.join(', '))),
              if (token != null)
                WorkProperty(
                  label: 'Pairing ends',
                  control: FactLine(Fact('${dayOf(token.expiresAt)} unless used${profile.remember ? '' : ', or with this tab'}'), act: _pairAgain(editor, profile)),
                ),
            ]),
            FoldGroup(
              label: 'Details',
              open: now.details,
              onToggle: (bool open) => editor.view.change(() => editor.view.fileState(overviewKey).open['details'] = open),
              builder: () => _details(session, profile, now.status!),
            ),
            if (now.advanced) _features(editor, now),
          ]);
        },
      );

  static Widget _pairAgain(Editor editor, ServerProfile profile) => Button.outline(label: 'Pair again', size: ButtonSize.sm, onPressed: () => editor.go(PairRoute('', profile.id)));

  static Widget _details(LiveSession session, ServerProfile profile, ConnectionStatus status) => WorkProperties(children: <Widget>[
        if (status.path case final ConnectionPath path when status.online) WorkProperty(label: 'Path', tip: 'Direct goes to the server itself, the relay stands between when that is not possible.', tipHref: Docs.connecting.url, control: Fact(path.label)),
        if (profile.directUrl case final String url) _copied('Direct', url),
        if (profile.relayUrl case final String url) _copied('Relay', url),
        if (serverLine(session.connection.hello) case final String line) WorkProperty(label: 'Version', control: Fact(line)),
        _copied('Fingerprint', profile.fingerprint),
        if (profile.client case final String client) WorkProperty(label: 'Browser name', control: Fact(client)),
        if (profile.label case final String label when label.trim().isNotEmpty) WorkProperty(label: 'Link name', control: Fact(label)),
      ]);

  static Widget _copied(String label, String value) => WorkProperty(label: label, control: FactLine(Fact.code(value), act: CopyButton(value, said: 'Copied ${label == 'Fingerprint' ? 'the fingerprint' : value}', name: 'Copy $label')));

  static Widget _connection(Editor editor, LiveSession session, _Facts now) {
    final ConnectionStatus status = now.status!;
    final String reason = now.waiting ? '' : stateReason(status);
    final (String words, WorkTone tone) = now.waiting ? ('Another tab edits this server', WorkTone.warning) : serverState(status);
    return WorkProperty(
      id: 'server-connection',
      label: 'Connection',
      note: reason.isEmpty ? null : reason,
      control: FactLine(StateWord(words, tone), act: now.waiting ? Button.outline(label: 'Take over', size: ButtonSize.sm, onPressed: session.takeOver) : _act(editor, session, now.profile!, status)),
    );
  }

  static Widget _act(Editor editor, LiveSession session, ServerProfile profile, ConnectionStatus status) {
    // A key for each, so that a press that began on Try now never ends as Disconnect.
    Widget button(String label, VoidCallback act) => Button.outline(key: ValueKey<String>(label), label: label, size: ButtonSize.sm, onPressed: act);
    return switch (status.phase) {
      ConnectionPhase.needsPairing => _pairAgain(editor, profile),
      ConnectionPhase.offline => button('Connect', () => unawaited(editor.hub.connect(profile.id))),
      ConnectionPhase.online => button('Disconnect', () => unawaited(editor.hub.disconnect(profile.id))),
      ConnectionPhase.connecting when status.attempt == 0 => button('Disconnect', () => unawaited(editor.hub.disconnect(profile.id))),
      ConnectionPhase.connecting || ConnectionPhase.reconnecting || ConnectionPhase.refused => button('Try now', session.connection.retryNow),
    };
  }

  static final RegExp _hump = RegExp('[A-Z]');

  static Widget _features(Editor editor, _Facts now) {
    final Object? listed = now.able?['features'];
    if (listed is! Map<String, Object?>) return const StyledBox();
    final List<(String, bool, String?)> features = <(String, bool, String?)>[
      for (final MapEntry<String, Object?> each in listed.entries)
        if (each.value case final Map<String, Object?> about) (each.key, about['available'] == true, about['reason'] is String ? about['reason']! as String : null),
    ];
    if (features.isEmpty) return const StyledBox();
    final int on = features.where(((String, bool, String?) each) => each.$2).length;
    return FoldGroup(
      label: 'Server features',
      summary: on == features.length ? '${countOf(on, 'feature')}, all on' : '$on of ${features.length} on',
      open: now.features,
      onToggle: (bool open) => editor.view.change(() => editor.view.fileState(overviewKey).open['features'] = open),
      builder: () => WorkProperties(children: <Widget>[
        for (final (String name, bool on, String? reason) in features) WorkProperty(label: idWords(name.replaceAllMapped(_hump, (Match at) => ' ${at[0]!.toLowerCase()}')), control: on ? const StateWord('On', WorkTone.success) : Fact(reason == null ? 'Off' : 'Off: $reason')),
      ]),
    );
  }
}

typedef _Facts = ({LiveSession? session, ConnectionStatus? status, ServerProfile? profile, ServerToken? token, Map<String, Object?>? able, bool waiting, bool advanced, bool details, bool features});

/// Under which the open groups of Overview are kept.
const String overviewKey = 'overview';

/// "Animus 1.4.2, Paper 26.3" out of what the server says of itself.
String? serverLine(Map<String, Object?>? hello) {
  if (hello == null) return null;
  final Object? animus = hello['animus'], platform = hello['platform'], minecraft = hello['minecraft'];
  final String host = <String>[if (platform is String) platformName(platform), if (minecraft is String) minecraft].join(' ');
  final List<String> parts = <String>[if (animus is String) 'Animus $animus', if (host.isNotEmpty) host];
  return parts.isEmpty ? null : parts.join(', ');
}

const List<String> _months = <String>['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "4 Jan", with the year when it is another one.
String dayOf(DateTime at, {DateTime? now}) {
  final DateTime day = at.toLocal();
  final String words = '${day.day} ${_months[day.month - 1]}';
  return day.year == (now ?? DateTime.now()).year ? words : '$words ${day.year}';
}
