import 'package:arcane_ui/arcane_ui.dart';
import 'package:arcane_ui/workbench.dart';

import '../../frame/editor_scope.dart';
import '../../frame/same.dart';
import '../../logic/gui/gui_json.dart';
import '../../parts/form/value_rows.dart' show MutedLine;
import '../../parts/game_text.dart';
import '../../parts/gui/chat_answers.dart';
import '../../parts/gui/chat_line.dart';
import '../../parts/stage/playback.dart';
import 'town.dart';
import 'town_quests.dart' show QuestJob;
import 'town_run.dart';

/// The last lines of the chat over the picture, as long as the game shows
/// them, with the answers to the last question.
class TownTalk extends StatelessWidget {
  const TownTalk(this.town, this.run, {super.key});

  final Town town;
  final TownRun run;

  /// Ticks a line stays, and how many there are at once.
  static const int _stays = 200, _most = 5;

  static const BoxStyle _corner = BoxStyle(
    position: BoxPosition.absolute,
    left: Length.px(8),
    bottom: Length.px(40),
    display: BoxDisplay.flex,
    direction: FlexDirection.column,
    align: BoxAlign.start,
    rowGap: Length.px(2),
    maxWidth: Length.percent(70),
    catchesPointer: false,
    layer: 2,
  );
  static const BoxStyle _presses = BoxStyle(catchesPointer: true);

  List<TownLine> get _lines {
    final List<TownLine> all = <TownLine>[
      for (final TownLine each in run.lines)
        if (each.spoken && each.label != 'You' && run.tick - each.tick < _stays) each,
    ];
    return all.length <= _most ? all : all.sublist(all.length - _most);
  }

  @override
  Widget build(BuildContext context) => AtTick<Same>(
    town.clock,
    read: (Playback _) => Same(<Object?>[..._lines, run.questions.lastOrNull, run.quests.offered]),
    builder: (BuildContext context, Same _) => StyledBox(
      styles: const <BoxStyle>[_corner],
      children: <Widget>[
        for (final TownLine each in _lines) GameText(each.label == null ? each.words : '${each.label}: ${each.words}', sample: false),
        StyledBox(styles: const <BoxStyle>[_presses], children: _acts(town, run, stacked: false)),
      ],
    ),
  );
}

/// What the player can answer now.
List<Widget> _acts(Town town, TownRun run, {required bool stacked, String? firstId}) => <Widget>[
  if (run.questions.lastOrNull case final TownQuestion question)
    ChatAnswers(question.options, firstId: firstId, stacked: stacked, onAnswer: (int at) => town.answers(question, at)),
  if (run.quests.offered != null)
    ChatAnswers(
      const <Object?>[
        <String, Object?>{'id': 'accept', 'text': '&a[Accept]'},
        <String, Object?>{'id': 'decline', 'text': '&c[Decline]'},
      ],
      stacked: stacked,
      onAnswer: (int at) => town.does((TownRun run) => run.answersQuest(accepts: at == 0)),
    ),
];

/// Everything the player has read, the open question, and what he can do for
/// his quests.
class TownChat extends StatelessWidget {
  const TownChat(this.town, {super.key});

  final Town town;

  static const String _end = 'town-chat-end';
  static const BoxStyle _list = BoxStyle(
    display: BoxDisplay.flex,
    direction: FlexDirection.column,
    minWidth: Length.zero,
    padding: Insets.symmetric(vertical: Length.px(4)),
  );
  static const BoxStyle _none = BoxStyle(
    padding: Insets.symmetric(horizontal: Length.px(12), vertical: Length.px(8)),
  );

  @override
  Widget build(BuildContext context) => Watch<Same>(
    read: (Editor editor) {
      final TownRun? run = town.run;
      return Same(<Object?>[
        run,
        ...?run?.lines,
        run?.questions.lastOrNull,
        run?.quests.offered,
        for (final QuestJob each in run?.quests.jobs ?? const <QuestJob>[]) each.line,
      ]);
    },
    also: town,
    builder: (BuildContext context, Editor editor, Same _) {
      final TownRun? run = town.run;
      if (run == null) return const StyledBox();
      editor.window.afterBuild(() => editor.window.reveal(_end, nearest: true));
      final List<QuestJob> jobs = run.quests.jobs;
      return WorkScroll(
        id: 'town-chat',
        child: StyledBox(
          children: <Widget>[
            StyledBox(
              semantics: const BoxSemantics(role: BoxRole.list, label: 'Chat', live: BoxLive.polite),
              styles: const <BoxStyle>[_list],
              children: <Widget>[
                for (final TownLine each in run.lines)
                  StyledBox(
                    semantics: const BoxSemantics(role: BoxRole.listItem),
                    children: <Widget>[ChatLine(name: each.label, words: each.words, own: each.label == 'You', quiet: !each.spoken)],
                  ),
                if (run.lines.isEmpty) const StyledBox(styles: <BoxStyle>[_none], children: <Widget>[MutedLine('Nothing said yet')]),
              ],
            ),
            ..._acts(town, run, stacked: editor.phone, firstId: 'town-answer'),
            if (jobs.isNotEmpty) ...<Widget>[
              const WorkHeading('Quests'),
              WorkList(
                label: 'Quests',
                children: <Widget>[
                  for (final QuestJob each in jobs)
                    WorkRow(
                      id: 'town-job-${each.quest}-${each.objective}',
                      name: each.line,
                      note: asString(run.quests.quests[each.quest]?['title']),
                      keepsTools: true,
                      tools: <Widget>[
                        if (each.type != 'reach')
                          Button.outline(label: 'Do one', size: ButtonSize.sm, onPressed: () => town.does((TownRun run) => run.does(each))),
                      ],
                    ),
                ],
              ),
            ],
            const StyledBox(id: _end),
          ],
        ),
      );
    },
  );
}
