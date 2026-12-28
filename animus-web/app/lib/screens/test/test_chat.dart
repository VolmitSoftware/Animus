import 'package:arcane_ui/arcane_ui.dart';

import '../../frame/editor_scope.dart';
import '../../logic/gui/gui_json.dart';
import '../../logic/minecraft_ids.dart';
import '../../logic/motion/speech.dart';
import '../../logic/offline/dry_run.dart';
import '../../logic/offline/stage_event.dart';
import '../../parts/gui/chat_answers.dart';
import '../../parts/gui/chat_line.dart';
import '../../parts/items/item_icon.dart';
import '../../parts/stage/playback.dart';
import 'test_plan.dart';
import 'test_play.dart';
import 'test_run.dart';

/// What the player reads as the game writes it, and what happens beside it.
/// The lines come when their steps run.
class TestChat extends StatelessWidget {
  const TestChat(this.run, this.play, {required this.skips, required this.onAnswer, required this.onShow, required this.phone, super.key});

  final TestRun run;

  /// One that has run.
  final TestPlay play;

  /// Steps that need no line.
  final bool Function(DryRunStep step) skips;

  final void Function(DryRunStep question, DryRunOption option) onAnswer;

  /// Leads to the step that a line came from. Null where none can be shown.
  final void Function(DryRunStep step)? onShow;
  final bool phone;

  /// The last line, which a longer chat scrolls to.
  static const String endId = 'test-end';

  /// The first answer to the open question.
  static const String answerId = 'test-answer';

  static final RegExp _answer = RegExp(r'^Answer "(.*)"', dotAll: true);

  DryRunSession get _session => play.session!;
  JsonMap get _behavior => asMap(play.behavior!.json);

  @override
  Widget build(BuildContext context) {
    final List<(int, Widget)> lines = <(int, Widget)>[];
    for (final (int at, DryRunRun run) in _session.runs.indexed) {
      final String? said = _answer.firstMatch(run.title)?.group(1);
      if (said != null) {
        lines.add((run.started, ChatLine(name: 'You', words: said, own: true)));
      } else if (at > 0) {
        lines.add((run.started, const ChatLine(rule: true)));
      }
      for (final DryRunStep step in run.steps) {
        if (skips(step)) continue;
        lines.add((step.tick, _line(step)));
        if (identical(step, _session.unanswered)) lines.add((step.tick, _answers(run, step)));
      }
    }
    if (_session.unanswered == null) {
      final bool stepped = _session.runs.any((DryRunRun run) => run.steps.isNotEmpty);
      lines.add((_session.runs.lastOrNull?.ended ?? 0, ChatLine(words: stepped ? 'End' : 'No steps to run', quiet: true)));
    }
    return AtTick<int>(
      run.clock,
      read: (Playback _) => lines.where(((int, Widget) line) => line.$1 <= run.tick).length,
      builder: (BuildContext context, int _) => _Lines(<Widget>[
        for (final (int tick, Widget line) in lines)
          if (tick <= run.tick) line,
      ], follows: run.clock.playing),
    );
  }

  Widget _answers(DryRunRun run, DryRunStep question) => ChatAnswers(
    asList(run.events.where((StageEvent event) => event.kind == 'choices' && event.values['id'] == question.dialogue).last.values['options']),
    firstId: answerId,
    stacked: phone,
    onAnswer: (int at) => onAnswer(question, question.options[at]),
  );

  /// How the game writes what the NPC says, with the name it has then.
  String _said(DryRunStep step, String words) => speechLine(asString(play.theatre.at(step.tick.toDouble()).definition['name']) ?? 'NPC', words);

  Widget _line(DryRunStep step) {
    final StepLine line = stepLine(step, _behavior, play.names, said: (String words) => _said(step, words));
    return ChatLine(
      name: line.label,
      words: line.words,
      quiet: line.quiet,
      wrong: line.wrong,
      icon: line.item == null ? null : ItemIcon(normalizeMinecraftId(line.item)),
      onTap: onShow == null || !step.path.startsWith(r'$.routines') ? null : () => onShow!(step),
    );
  }
}

/// The lines so far. While it plays, the view goes along.
class _Lines extends StatefulWidget {
  const _Lines(this.lines, {required this.follows});

  final List<Widget> lines;
  final bool follows;

  @override
  State<_Lines> createState() => _LinesState();
}

class _LinesState extends State<_Lines> {
  static const BoxStyle _list = BoxStyle(
    display: BoxDisplay.flex,
    direction: FlexDirection.column,
    minWidth: Length.zero,
    padding: Insets.symmetric(vertical: Length.px(4)),
  );

  @override
  void didUpdateWidget(_Lines oldWidget) {
    if (!widget.follows || widget.lines.length <= oldWidget.lines.length) return;
    final PageWindow window = EditorScope.of(context).window;
    window.afterBuild(() {
      if (mounted) window.reveal(TestChat.endId, nearest: true);
    });
  }

  @override
  Widget build(BuildContext context) => StyledBox(
    semantics: const BoxSemantics(role: BoxRole.list, label: 'Chat', live: BoxLive.polite),
    styles: const <BoxStyle>[_list],
    children: <Widget>[
      for (final (int at, Widget line) in widget.lines.indexed)
        StyledBox(key: ValueKey<int>(at), semantics: const BoxSemantics(role: BoxRole.listItem), children: <Widget>[line]),
      const StyledBox(id: TestChat.endId),
    ],
  );
}
