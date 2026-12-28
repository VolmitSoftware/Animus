import 'dart:async';

import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../logic/conversation/conversation_json.dart' show ConversationFits;
import '../../logic/gui/gui_json.dart';
import '../../logic/inspect/behavior_eval.dart' show displayValue;
import '../../logic/offline/dry_run.dart';
import '../../logic/plural.dart';
import '../../model/animus_document.dart';
import '../../model/document_kind.dart';
import '../../parts/form/json_field.dart' show FaultLine;
import '../../parts/form/number_field.dart';
import '../../parts/form/on_off.dart';
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/pick/pick_field.dart';
import '../../state/editor_store.dart';
import '../../state/live_session.dart';
import '../conversation/said_by.dart' show runnersOf;
import '../conversation/script_outline.dart' show conversationIn;
import 'test_chat.dart';
import 'test_plan.dart';
import 'test_play.dart';
import 'test_run.dart';
import 'test_stage_view.dart';

/// Tries behaviors as a player would meet them. All of it runs here, with a
/// sample player.
class TestPanel extends StatefulWidget {
  const TestPanel({required this.behaviorIds, this.npcId, super.key});

  /// Those that can run.
  final List<String> behaviorIds;

  /// The NPC that is clicked. Without one, those that run the behavior can be
  /// picked.
  final String? npcId;

  @override
  State<TestPanel> createState() => _TestPanelState();
}

class _TestPanelState extends State<TestPanel> {
  Editor? _editor;
  VoidCallback? _stop;
  String _asked = '';

  @override
  void didChangeDependencies() {
    final Editor editor = EditorScope.of(context);
    if (identical(editor, _editor)) return;
    _stop?.call();
    _editor = editor;
    _stop = editor.window.onKey(_pageKey);
    _read();
  }

  @override
  void didUpdateWidget(TestPanel oldWidget) => _read();

  @override
  void dispose() {
    _stop?.call();
    _shown?.leave();
  }

  /// Behaviors of a server that are not here yet.
  void _read() {
    final LiveSession? session = _editor!.session;
    final List<String> missing = <String>[for (final String id in widget.behaviorIds) if (_editor!.store.document(DocumentKind.behavior, id) == null && _editor!.store.libraryEntry(DocumentKind.behavior, id) != null) id];
    if (session == null || !session.online || missing.isEmpty || missing.join('\n') == _asked) return;
    _asked = missing.join('\n');
    unawaited(session.ensureLoaded(<DocumentRef>[for (final String id in missing) DocumentRef(DocumentKind.behavior, id)]));
  }

  /// The test that this panel shows, as long as it does.
  TestRun? _shown;

  TestRun get _run {
    final TestRun run = TestRun.of(_editor!, widget.npcId == null ? 'behavior ${widget.behaviorIds.join(' ')}' : 'npc ${widget.npcId}');
    if (!identical(run, _shown)) {
      _shown?.leave();
      _shown = run
        ..clock.seen = true
        ..changed = _redraw;
    }
    return run;
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  void _change(VoidCallback change) {
    setState(change);
    _editor!.window.afterBuild(() {
      if (mounted) _editor!.window.reveal(TestChat.endId, nearest: true);
    });
  }

  bool get _still => _editor!.host.page.reducedMotion;

  List<AnimusDocument> get _behaviors => <AnimusDocument>[for (final String id in widget.behaviorIds) ?_editor!.store.shown(DocumentKind.behavior, id)];

  static TestStart? _picked(List<TestStart> starts, TestRun run) =>
      starts.where((TestStart each) => each.key == run.start).firstOrNull ?? starts.where((TestStart each) => each.click).firstOrNull ?? starts.firstOrNull;

  void _play() {
    final TestStart? start = _picked(testStarts(_behaviors), _run);
    if (start != null) _change(() => _run.run(start, still: _still));
  }

  /// A click on the NPC: one more in the test that goes on, or its first.
  void _click(TestStart start) {
    final TestRun run = _run;
    if (run.session == null || run.behavior != start.behavior) {
      return _change(() => run
        ..start = start.key
        ..run(start, still: _still));
    }
    _change(() => run.goOn(run.inputs!.withTrigger(start.trigger), still: _still));
  }

  /// Mod+Enter runs, and a digit gives the answer at that place.
  bool _pageKey(KeyPress press) {
    if (press.alt || press.shift || press.covered) return false;
    final bool more = press.apple ? press.meta : press.control;
    if (press.key == BoxKey.enter && more) {
      _play();
      return true;
    }
    if (press.typing || press.control || press.meta) return false;
    final int? digit = int.tryParse(press.character ?? '');
    final DryRunStep? open = _run.session?.unanswered;
    if (digit == null || digit < 1 || open == null || open.tick > _run.tick || digit > open.options.length) return false;
    _answer(open, open.options[digit - 1]);
    return true;
  }

  void _answer(DryRunStep question, DryRunOption option) {
    _change(() => _run.goOn(_run.inputs!.withAnswer(question.dialogue!, option.id), still: _still));
    _focus();
  }

  /// The answers leave with their question, and a window with its buttons, so
  /// the focus goes on to what can be done next.
  void _focus() => _editor!.window.afterBuild(() {
        if (!mounted) return;
        final DryRunStep? open = _run.session?.unanswered;
        _editor!.window.focus(open == null || open.tick > _run.tick ? _runId : TestChat.answerId, scrolls: false);
      });

  static const String _runId = 'test-run';

  static const BoxStyle _page = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, grow: 1, minWidth: Length.zero, minHeight: Length.zero);
  static const BoxStyle _notes = BoxStyle(display: BoxDisplay.flex, direction: FlexDirection.column, rowGap: Length.px(4), padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(6)), fontSize: Length.px(12));
  static const BoxStyle _acts = BoxStyle(display: BoxDisplay.flex, wrap: true, columnGap: Length.px(6), rowGap: Length.px(6), padding: Insets.symmetric(horizontal: Length.px(8), vertical: Length.px(4)));
  static const BoxStyle _start = BoxStyle(minWidth: Length.zero, whiteSpace: WhiteSpace.nowrap, overflowX: BoxOverflow.hidden, ellipsis: true);

  @override
  Widget build(BuildContext context) => Watch<Object>(
        read: (Editor editor) => (
              <AnimusDocument?>[for (final String id in widget.behaviorIds) editor.store.shown(DocumentKind.behavior, id)].map((AnimusDocument? each) => identityHashCode(each)).join(' '),
              editor.store.libraryRevisionOf(DocumentKind.npc),
              editor.store.libraryRevisionOf(DocumentKind.shop),
              editor.store.libraryRevisionOf(DocumentKind.serverBehaviors),
              editor.advanced,
              editor.phone,
            ),
        also: (widget, _run.inputs, _run.start, _run.npc),
        builder: (BuildContext context, Editor editor, Object _) => _draw(editor),
      );

  Widget _draw(Editor editor) {
    final List<AnimusDocument> behaviors = _behaviors;
    if (behaviors.isEmpty) return WorkEmpty(title: widget.behaviorIds.isEmpty ? 'No behaviors to run' : 'Its behaviors are not in this workspace');
    final TestRun run = _run;
    final List<TestStart> starts = testStarts(behaviors);
    final TestStart? start = _picked(starts, run);
    final AnimusDocument ran = behaviors.where((AnimusDocument each) => each.id == run.behavior).firstOrNull ?? behaviors.first;
    final List<String> npcs = switch (widget.npcId) {
      final String npc => <String>[npc],
      null => <String>[for (final AnimusDocument each in runnersOf(editor.store.workspace?.documents ?? const <AnimusDocument>[], behaviors.first.id)) if (each.kind == DocumentKind.npc) each.id],
    };
    final String? npc = npcs.contains(run.npc) ? run.npc : npcs.firstOrNull;
    final String name = npc == null ? (asMap(behaviors.first.json)['server'] == true ? 'Player' : 'NPC') : editor.actions.nameOf(DocumentKind.npc, npc);
    run.npc = npc;
    final TestPlay play = run.play(npc);
    final DryRunSession? session = play.session;
    if (!run.fits(play)) editor.window.afterBuild(() => mounted && identical(run.play(run.npc), play) ? setState(() => run.fit(play)) : null);
    final TestStart? click = starts.where((TestStart each) => each.click).firstOrNull;
    final bool waits = widget.npcId == null && testPaneNote(ran, editor.store.workspace?.documents ?? const <AnimusDocument>[]) != null;
    return StyledBox(styles: const <BoxStyle>[
      _page
    ], children: <Widget>[
      TestStageView(run, play, label: name, who: _who(editor, npcs, npc, name), onClick: click == null ? null : () => _click(click), onClosed: _focus, circle: start?.radius),
      WorkProperties(children: <Widget>[
        WorkProperty(
          label: 'Starts',
          controlId: starts.length > 1 ? 'test-starts' : null,
          control: starts.length > 1 ? _starts(editor, behaviors, starts, start) : StyledBox.text(start?.label ?? '', styles: const <BoxStyle>[_start]),
          tools: <Widget>[
            if ((run.inputs?.events.length ?? 0) > 1) IconButton(icon: ArcaneIcon.undo2(size: IconSize.sm), tooltip: 'Take back the last answer', size: ButtonSize.iconSm, onPressed: () => _change(() => run.put(run.inputs!.withoutLast()))),
            WorkToolButton(WorkTool('Run', id: _runId, icon: ArcaneIcon.play, main: true, shortcut: const WorkShortcut('Mod+Enter', 'Run'), onPressed: _play)),
          ],
        ),
      ]),
      WorkScroll(
        id: 'test',
        child: StyledBox(children: <Widget>[
          if (waits) const StyledBox(styles: <BoxStyle>[_notes], children: <Widget>[FaultLine("Not on the server's list, so it does not run there", tone: WorkTone.warning)]),
          if (session == null) const StyledBox(styles: <BoxStyle>[_notes], children: <Widget>[MutedLine('Not run yet')]) else ..._ran(editor, play, ran, starts),
        ]),
      ),
    ]);
  }

  Widget _who(Editor editor, List<String> npcs, String? npc, String name) => npcs.length < 2
      ? StyledBox.text(name, styles: const <BoxStyle>[_start])
      : PickField<String>(
          id: 'test-npc',
          label: 'On stage',
          value: npc,
          shown: name,
          picks: () => <Pick<String>>[for (final String each in npcs) Pick<String>(each, editor.actions.nameOf(DocumentKind.npc, each), words: <String>[each])],
          onPicked: (String next) => setState(() => _run.npc = next),
        );

  Widget _starts(Editor editor, List<AnimusDocument> behaviors, List<TestStart> starts, TestStart? start) => PickField<String>(
        id: 'test-starts',
        label: 'Starts',
        value: start?.key,
        shown: start?.label,
        picks: () => <Pick<String>>[
          for (final TestStart each in starts) Pick<String>(each.key, each.label, group: behaviors.length > 1 ? editor.actions.nameOf(DocumentKind.behavior, each.behavior) : null, words: <String>[?each.trigger]),
        ],
        onPicked: (String next) => setState(() => _run.start = next),
      );

  List<Widget> _ran(Editor editor, TestPlay play, AnimusDocument behavior, List<TestStart> starts) {
    final TestRun run = _run;
    final DryRunSession session = play.session!;
    final JsonMap json = asMap(behavior.json);
    String summary(DryRunStep step) => checkWords(step, json, editor.actions.nameOf);

    // A step in a loop is asked about once.
    final Map<String, DryRunStep> asked = <String, DryRunStep>{
      for (final DryRunRun each in session.runs)
        for (final DryRunStep step in each.steps)
          if (step.assumption != null || step.sample != null) step.path: step,
    };
    final int server = session.serverOnly.length;
    // Simple shows no step that is not a line of a conversation.
    final bool shows = editor.advanced || conversationIn(behavior) is ConversationFits;
    final DryRunStep? question = session.unanswered;
    return <Widget>[
      TestChat(
        run,
        play,
        phone: editor.phone,
        skips: (DryRunStep step) => endsTalk(behavior, step),
        onAnswer: _answer,
        onShow: !shows ? null : (DryRunStep step) => editor.actions.openAt(DocumentKind.behavior, behavior.id, step.path),
      ),
      if (server > 0) StyledBox(styles: const <BoxStyle>[_notes], children: <Widget>[MutedLine('${countOf(server, 'step')} ${server == 1 ? 'runs' : 'run'} on the server only')]),
      if (editor.advanced && question == null) ...<Widget>[
        const WorkHeading('Run next'),
        StyledBox(styles: const <BoxStyle>[
          _acts
        ], children: <Widget>[
          for (final TestStart each in starts)
            if (each.behavior == behavior.id) Button.outline(label: each.label, size: ButtonSize.sm, onPressed: () => _change(() => run.goOn(run.inputs!.withTrigger(each.trigger), still: _still))),
        ]),
      ],
      if (asked.isNotEmpty) const WorkHeading('Assumed'),
      for (final DryRunStep step in asked.values)
        if (step.assumption case final bool value)
          _Assumed(summary(step), value: value, onChanged: (bool on) => setState(() => run.put(run.inputs!.withAssumption(step.path, on))))
        else
          _Sample(step, summary(step), onChanged: (JsonMap next) => setState(() => run.put(run.inputs!.withSample(step.path, next)))),
      if (editor.advanced && session.state.isNotEmpty) ...<Widget>[
        const WorkHeading('State after the test'),
        WorkProperties(children: <Widget>[for (final MapEntry<String, Object?> each in session.state.entries) WorkProperty(label: each.key, control: StyledBox.text('${each.value}', styles: const <BoxStyle>[_value]))]),
      ],
    ];
  }

  static const BoxStyle _value = BoxStyle(minWidth: Length.zero, wordBreaking: WordBreaking.breakWord);
}

/// A check that only a server can answer, with the answer that counts here.
class _Assumed extends StatelessWidget {
  const _Assumed(this.words, {required this.value, required this.onChanged});

  final String words;
  final bool value;
  final ValueChanged<bool> onChanged;

  static const BoxStyle _row = BoxStyle(display: BoxDisplay.flex, align: BoxAlign.center, columnGap: Length.px(12), minHeight: Length.px(28), padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(2)), on: <BoxOn>[BoxOn(BoxWhen.coarsePointer, BoxStyle(minHeight: Length.px(44)))]);
  static const BoxStyle _words = BoxStyle(grow: 1, basis: Length.zero, minWidth: Length.zero, wordBreaking: WordBreaking.breakWord);

  @override
  Widget build(BuildContext context) => StyledBox(styles: const <BoxStyle>[
        _row
      ], children: <Widget>[
        StyledBox.text(words, styles: const <BoxStyle>[_words]),
        OnOff(value: value, label: words, onChanged: onChanged),
      ]);
}

/// What a step that reads the server gives here.
class _Sample extends StatelessWidget {
  const _Sample(this.step, this.words, {required this.onChanged});

  final DryRunStep step;
  final String words;
  final ValueChanged<JsonMap> onChanged;

  static const BoxStyle _words = BoxStyle(padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(4)), wordBreaking: WordBreaking.breakWord);

  @override
  Widget build(BuildContext context) {
    final JsonMap sample = step.sample!;
    void put(String key, Object? value) => onChanged(<String, Object?>{...sample, key: value});
    return StyledBox(children: <Widget>[
      StyledBox.text(words, styles: const <BoxStyle>[_words]),
      WorkProperties(depth: 1, children: <Widget>[
        for (final MapEntry<String, Object?> each in sample.entries)
          WorkProperty(
            label: each.key,
            control: switch (each.value) {
              final num number => NumberField(value: number.toDouble(), whole: number is int, required: true, label: each.key, onChanged: (double? next) => put(each.key, jsonNumber(next ?? 0))),
              final String text => WorkText(value: text, label: each.key, onChanged: (String next) => put(each.key, next)),
              final bool on => OnOff(value: on, label: each.key, onChanged: (bool next) => put(each.key, next)),
              final Object? other => MutedLine(displayValue(other)),
            },
          ),
      ]),
    ]);
  }
}
