import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/page/pair_text.dart';
import '../../parts/fold_group.dart';
import '../../parts/form/on_off.dart';
import '../../services/server/error_copy.dart';
import '../../services/server/pairing.dart';
import '../../services/server/scope_words.dart';
import '../../services/server/server_pairing.dart';
import '../../services/server/server_profiles.dart';
import '../../state/server_hub.dart';
import '../../state/workspace_repository.dart';
import '../../state/workspace_route.dart';
import '../server/fact_row.dart';
import 'pair_link.dart';
import 'pair_return.dart';

/// Pairs a server from a link or a code, or pairs one again.
class PairScreen extends StatefulWidget {
  const PairScreen({this.code, this.serverId, super.key});

  /// The code of a pairing link.
  final String? code;

  /// The paired server that gets a new pairing.
  final String? serverId;

  @override
  State<PairScreen> createState() => _PairScreenState();
}

class _PairScreenState extends State<PairScreen> {
  static const String _nameId = 'pair-name', _pairId = 'pair-now';

  /// How the server takes a browser's name at most.
  static const int _nameLength = 128;

  Editor? _editor;
  EditorRoute? _back;
  String _code = '', _client = '';
  PairingPayload? _payload;
  PairProblem? _problem;
  bool _remember = true, _busy = false, _details = false;

  /// Runs while the server makes this browser wait.
  Timer? _wait;

  static const BoxStyle _page = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(WorkSize.inset), grow: 1);
  static const BoxStyle _title = BoxStyle(fontSize: Length.px(16), weight: 600, margin: Insets.all(Length.zero), padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset)), wordBreaking: WordBreaking.breakWord);
  static const BoxStyle _buttons = BoxStyle(display: BoxDisplay.flex, justify: BoxAlign.end, columnGap: Length.px(WorkSize.gap), padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset)));
  static const BoxStyle _help = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(WorkSize.inset)));

  @override
  void didChangeDependencies() {
    if (_editor != null) return;
    final Editor editor = _editor = EditorScope.of(context);
    _back = takePairReturn(editor);
    _client = editor.host.browserName;
    if (widget.code case final String code) {
      _read(code);
    } else {
      editor.window.afterBuild(() => editor.window.focus(PairLinkForm.fieldId));
    }
  }

  @override
  void dispose() => _wait?.cancel();

  @override
  void didUpdateWidget(PairScreen oldWidget) {
    if (widget.code case final String code when code != oldWidget.code) _read(code);
  }

  /// Takes a code out of the address or the field. Whether it still works only
  /// the server can say.
  void _read(String code) {
    final Editor editor = _editor!;
    _wait?.cancel();
    _wait = null;
    _code = code;
    _payload = null;
    _problem = null;
    try {
      _payload = decodePairingCode(code, editor.hub.schemas);
    } on PairingCodeError {
      _problem = notALink;
    }
    editor.window.afterBuild(() {
      if (!mounted) return;
      if (editor.route case PairRoute(code: final String shown, :final String? serverId) when shown.isNotEmpty) editor.go(PairRoute('', serverId), replace: true);
    });
    editor.window.afterBuild(() => editor.window.focus(_problem == null ? _pairId : PairLinkForm.fieldId));
  }

  Future<void> _pair() async {
    final Editor editor = _editor!;
    final PairingPayload? payload = _payload;
    if (payload == null || _busy || _wait != null) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    PairProblem problem;
    try {
      final String client = _client.trim();
      final String id = await editor.hub.pair(_code, remember: _remember, client: client.isEmpty ? null : client);
      if (mounted) _paired(editor, id);
      return;
    } on PairingRefused catch (refused) {
      problem = pairProblem(refused, pageOrigin: '${editor.host.origin}', directUrl: payload.directUrl);
    } on PairingCodeError {
      problem = notALink;
    } on Object {
      problem = pairProblem(PairingRefused('dropped', transportCopy('dropped')), pageOrigin: '${editor.host.origin}', directUrl: payload.directUrl);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
    });
    if (problem.wait case final Duration wait) _countDown(wait);
    // The button was off while it paired.
    editor.moveOn(const <String>[_pairId, PairLinkForm.fieldId]);
  }

  /// Keeps Pair off for [wait] and says how much of it is left.
  void _countDown(Duration wait) {
    int seconds = 0;
    _wait = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      final Duration left = wait - Duration(seconds: ++seconds);
      if (left <= Duration.zero) timer.cancel();
      setState(() {
        if (left > Duration.zero) {
          _problem = pairingLimit(left);
        } else {
          _problem = null;
          _wait = null;
        }
      });
    });
  }

  void _paired(Editor editor, String id) {
    final String name = editor.hub.server(id)?.name ?? 'the server';
    editor.hub.storageRefused
        ? editor.toasts.say('Paired with $name for this tab only. The browser refused storage.', tone: WorkTone.warning)
        : editor.toasts.say('Paired with $name', tone: WorkTone.success);
    if (_back case final EditorRoute back) {
      editor.go(back, replace: true);
      return;
    }
    // The page of a link that is spent is no step that Back could lead to.
    editor.land(ServerHub.workspaceIdOf(id), replace: true);
  }

  void _leave() {
    final Editor editor = _editor!;
    if (_back case final EditorRoute back) {
      editor.go(back, replace: true);
    } else if (widget.serverId case final String id when editor.hub.server(id) != null) {
      editor.go(WorkspaceRoute(ServerHub.workspaceIdOf(id)), replace: true);
    } else {
      editor.go(const HomeRoute());
    }
  }

  bool _key(KeyPress press) {
    if (press.key != BoxKey.escape || _busy) return false;
    _leave();
    return true;
  }

  /// The link still leads to a pairing.
  bool get _works => _payload != null && !(_problem?.newLink ?? false);

  /// The name of the server that the link or the page is for.
  String? _server(Editor editor) {
    if (_works) {
      final PairingPayload payload = _payload!;
      return payload.serverName ?? editor.hub.server(payload.serverId)?.name ?? payload.label ?? 'a server';
    }
    final String? id = widget.serverId;
    if (id == null) return null;
    return editor.hub.server(id)?.name ?? editor.store.workspaces.where((WorkspaceSummary each) => each.serverId == id).firstOrNull?.name;
  }

  /// Makes a link that allows the same as the one that is spent, or as the
  /// pairing that ended.
  String _command(Editor editor) {
    if (_payload case final PairingPayload spent) return pairCommand(scopes: spent.scopes, folders: spent.folders);
    final ServerProfile? known = widget.serverId == null ? null : editor.hub.server(widget.serverId!);
    return pairCommand(scopes: known?.scopes ?? const <String>[], folders: known?.folders);
  }

  static String _time(DateTime at) => at.toLocal().toString().substring(11, 16);

  @override
  Widget build(BuildContext context) => Watch<(String?, String)>(
        read: (Editor editor) => (_server(editor), _command(editor)),
        also: (_payload, _problem, _busy, _wait != null, _details, _remember, _client, widget.serverId),
        builder: (BuildContext context, Editor editor, (String?, String) now) => StyledBox(
          onKey: _key,
          styles: const <BoxStyle>[BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minHeight: Length.zero)],
          children: <Widget>[
            WorkScroll(
              maxWidth: 560,
              padding: WorkSize.inset,
              child: StyledBox(styles: const <BoxStyle>[
                _page
              ], children: <Widget>[
                StyledBox.text(now.$1 == null ? 'Pair a server' : 'Pair ${now.$1}', tag: BoxTag.h1, styles: const <BoxStyle>[_title]),
                if (_problem case final PairProblem problem) _failure(editor, problem),
                if (_works) ..._form(_payload!) else PairLinkForm(key: ValueKey<String>(_code), command: now.$2, onCode: (String code) => setState(() => _read(code))),
                StyledBox(styles: const <BoxStyle>[
                  _buttons
                ], children: <Widget>[
                  Button.outline(label: 'Cancel', size: ButtonSize.sm, disabled: _busy, onPressed: _leave),
                  if (_works) Button.primary(id: _pairId, label: 'Pair', loadingLabel: 'Pairing', size: ButtonSize.sm, loading: _busy, disabled: _wait != null, onPressed: () => unawaited(_pair())),
                ]),
              ]),
            ),
          ],
        ),
      );

  Widget _failure(Editor editor, PairProblem problem) => StyledBox(children: <Widget>[
        WorkEmpty.failed(title: problem.title, reason: problem.next.isEmpty ? null : problem.next),
        if (problem.next.contains('allowedOrigins')) StyledBox(styles: const <BoxStyle>[_help], children: <Widget>[CommandLine('"${editor.host.origin}"')]),
      ]);

  List<Widget> _form(PairingPayload payload) => <Widget>[
        WorkProperties(children: <Widget>[
          WorkProperty(label: 'Link', control: Fact('Works until ${_time(payload.expiresAt)}, once')),
          if (payload.scopes.isNotEmpty) WorkProperty(label: 'Allows', control: Fact(scopeSentences(payload.scopes).join(', '))),
          if (payload.folders case final List<String> folders) WorkProperty(label: 'Folders', control: Fact(folders.join(', '))),
          WorkProperty(
            label: 'Remember this browser',
            tip: 'Off on a shared computer: the pairing then ends with this tab.',
            control: OnOff(label: 'Remember this browser', value: _remember, onChanged: _busy ? null : (bool next) => setState(() => _remember = next)),
          ),
        ]),
        FoldGroup(
          label: 'Details',
          open: _details,
          onToggle: (bool open) => setState(() => _details = open),
          builder: () => WorkProperties(children: <Widget>[
            WorkProperty(label: 'Fingerprint', control: Fact.code(payload.fingerprint)),
            if (payload.directUrl case final String url) WorkProperty(label: 'Direct', control: Fact.code(url)),
            if (payload.relayUrl case final String url) WorkProperty(label: 'Relay', control: Fact.code(url)),
            if (payload.label case final String label when label.trim().isNotEmpty) WorkProperty(label: 'Link name', control: Fact(label)),
            WorkProperty(
              label: 'Browser name',
              controlId: _nameId,
              control: WorkText(id: _nameId, value: _client, disabled: _busy, onChanged: (String next) => setState(() => _client = next.length > _nameLength ? next.substring(0, _nameLength) : next), onSubmitted: (String _) => unawaited(_pair())),
            ),
          ]),
        ),
      ];
}
